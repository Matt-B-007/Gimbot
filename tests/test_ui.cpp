// SPDX-License-Identifier: MIT
// Tests for the parts of the desktop app that need Qt GUI: the theme's
// contrast, the tray icon states and report redaction.
#include "camerauser.hpp"
#include "directvideo.hpp"
#include "framedecode.hpp"
#include "redact.hpp"
#include "trayicon.hpp"

#include <QBuffer>
#include <QFile>
#include <QGuiApplication>
#include <QImageWriter>
#include <QMetaProperty>
#include <QProcess>
#include <QQmlComponent>
#include <QQmlEngine>
#include <QSignalSpy>
#include <QTemporaryFile>
#include <QtTest>

#include <cmath>

namespace {

double luminance(const QColor &c)
{
    auto ch = [](double v) { return v <= 0.03928 ? v / 12.92 : std::pow((v + 0.055) / 1.055, 2.4); };
    return 0.2126 * ch(c.redF()) + 0.7152 * ch(c.greenF()) + 0.0722 * ch(c.blueF());
}

double contrast(const QColor &a, const QColor &b)
{
    const double la = luminance(a), lb = luminance(b);
    return (std::max(la, lb) + 0.05) / (std::min(la, lb) + 0.05);
}

} // namespace

class UiTest : public QObject
{
    Q_OBJECT

private slots:
    // House standard v1.3: every text color on every surface (bg, sidebar,
    // card, control, hover), in the light and the dark theme, passes WCAG AA
    // (4.5:1), and so does the text on filled accent buttons (dark ink in the
    // dark theme, white in the light one). Gimbot's accent is purple.
    void themeContrast()
    {
        QFile f(QStringLiteral(GIMBOT_SOURCE_DIR "/qml/Theme.qml"));
        QVERIFY(f.open(QIODevice::ReadOnly));
        QByteArray qml = f.readAll();
        qml.replace("pragma Singleton", ""); // load it as a plain object
        QQmlEngine engine;
        QQmlComponent component(&engine);
        component.setData(qml, QUrl::fromLocalFile(QStringLiteral(GIMBOT_SOURCE_DIR "/qml/Theme.qml")));
        QScopedPointer<QObject> theme(component.create());
        QVERIFY2(theme, qPrintable(component.errorString()));

        const char *texts[] = {"text", "textMuted", "textFaint", "accentText", "danger", "success", "warning", "brand"};
        const char *backgrounds[] = {"bg", "sidebar", "surface", "surface2", "hover", "sunken"};
        for (int mode : {1, 2}) { // dark, light
            theme->setProperty("mode", mode);
            theme->setProperty("useSystemAccent", false);
            const QString name = mode == 1 ? QStringLiteral("dark") : QStringLiteral("light");
            QCOMPARE(theme->property("brand").value<QColor>(), QColor(mode == 1 ? "#c084fc" : "#7e22ce"));
            QCOMPARE(theme->property("accentInk").value<QColor>(), QColor(mode == 1 ? "#0c1016" : "#ffffff"));
            QCOMPARE(theme->property("bg").value<QColor>(), QColor(mode == 1 ? "#0c1016" : "#f5f7fa"));
            // The standard's own minimums on its worst surface.
            for (const char *bg : backgrounds) {
                const QColor b = theme->property(bg).value<QColor>();
                QVERIFY2(contrast(theme->property("text").value<QColor>(), b) >= 12.3, bg);
                QVERIFY2(contrast(theme->property("textMuted").value<QColor>(), b) >= 5.0, bg);
            }
            for (const char *fg : texts) {
                for (const char *bg : backgrounds) {
                    const QColor a = theme->property(fg).value<QColor>();
                    const QColor b = theme->property(bg).value<QColor>();
                    QVERIFY(a.isValid() && b.isValid());
                    const double r = contrast(a, b);
                    QVERIFY2(r >= 4.5, qPrintable(QStringLiteral("%1 theme: %2 %3 on %4 %5 is %6:1")
                                                      .arg(name, fg, a.name(), bg, b.name())
                                                      .arg(r, 0, 'f', 2)));
                }
            }
            // The selected look: its text on its fill, and on the card behind.
            for (const char *bg : {"selFill", "surface", "surface2"}) {
                const double r =
                    contrast(theme->property("selText").value<QColor>(), theme->property(bg).value<QColor>());
                QVERIFY2(r >= 4.5,
                         qPrintable(QStringLiteral("%1 theme: selText on %2 is %3:1").arg(name, bg).arg(r, 0, 'f', 2)));
            }
            // Text on filled accent buttons: 7.2:1 for dark ink, 5.1:1 for white.
            const double ink =
                contrast(theme->property("accentInk").value<QColor>(), theme->property("accent").value<QColor>());
            QVERIFY2(ink >= (mode == 1 ? 7.2 : 5.1),
                     qPrintable(
                         QStringLiteral("%1 theme: button text on the accent is %2:1").arg(name).arg(ink, 0, 'f', 2)));
        }
    }

    void trayStates()
    {
        using trayicon::State;
        trayicon::Inputs in;
        QCOMPARE(trayicon::stateFor(in), State::Disconnected);
        in.connected = true;
        QCOMPARE(trayicon::stateFor(in), State::Idle);
        in.tracking = true;
        QCOMPARE(trayicon::stateFor(in), State::Active);
        in.updateReady = true;
        QCOMPARE(trayicon::stateFor(in), State::Attention);
        in.muted = true;
        QCOMPARE(trayicon::stateFor(in), State::Muted);
        in.connected = false;
        QCOMPARE(trayicon::stateFor(in), State::Disconnected);
        in.problem = true;
        QCOMPARE(trayicon::stateFor(in), State::Problem);

        // Each state draws something, and they all look different.
        QSet<QByteArray> seen;
        for (auto s :
             {State::Idle, State::Active, State::Muted, State::Attention, State::Problem, State::Disconnected}) {
            for (const QColor &panel : {QColor("#232629"), QColor("#fcfcfc")}) {
                const QImage img = trayicon::render(s, panel, 22);
                QCOMPARE(img.size(), QSize(22, 22));
                QVERIFY(!trayicon::tooltip(s).isEmpty());
                const QByteArray bytes(reinterpret_cast<const char *>(img.constBits()), img.sizeInBytes());
                QVERIFY2(!seen.contains(bytes), qPrintable(trayicon::name(s)));
                seen.insert(bytes);
                const QString out = qEnvironmentVariable("GIMBOT_TRAY_SHOTS");
                if (!out.isEmpty())
                    trayicon::render(s, panel, 64)
                        .save(QStringLiteral("%1/tray-%2-%3.png")
                                  .arg(out, trayicon::name(s), panel.lightness() > 128 ? "dark" : "light"));
            }
        }
    }

    // MJPEG frames from webcams often leave out the Huffman tables; Gimbot
    // puts the standard ones back so the frame can be decoded.
    void mjpegFrames()
    {
        QImage src(64, 48, QImage::Format_RGB32);
        for (int y = 0; y < 48; ++y)
            for (int x = 0; x < 64; ++x) src.setPixel(x, y, qRgb(x * 4, y * 5, 128));
        QByteArray jpeg;
        {
            QBuffer b(&jpeg);
            b.open(QIODevice::WriteOnly);
            QImageWriter w(&b, "jpeg");
            w.setQuality(90);
            QVERIFY(w.write(src));
        }
        // Split it into segments up to the image data, and drop every DHT.
        QByteArray stripped = jpeg.left(2), tables;
        qsizetype i = 2;
        while (i + 4 <= jpeg.size()) {
            const auto m = uchar(jpeg[i + 1]);
            if (m == 0xDA) break;
            const int len = (uchar(jpeg[i + 2]) << 8) | uchar(jpeg[i + 3]);
            if (m == 0xC4)
                tables += jpeg.mid(i + 4, len - 2);
            else
                stripped += jpeg.mid(i, 2 + len);
            i += 2 + len;
        }
        stripped += jpeg.mid(i);
        QVERIFY(!tables.isEmpty());
        // libjpeg wrote its standard tables: Gimbot's copy must be the same.
        const QByteArray fixed = framedecode::withHuffmanTables(stripped);
        QCOMPARE(fixed.mid(6, tables.size()), tables);
        // A frame with tables is left alone; one without decodes once fixed.
        QCOMPARE(framedecode::withHuffmanTables(jpeg), jpeg);
        const QImage full = framedecode::decodeJpeg(stripped);
        QCOMPARE(full.size(), QSize(64, 48));
        QCOMPARE(full.format(), QImage::Format_RGB32);
        QVERIFY(qAbs(qRed(full.pixel(40, 10)) - 160) < 12);
        // The camera's path: one copy with the tables put in, then decoded
        // straight into a frame's memory, the same picture as decodeJpeg.
        QByteArray prepared;
        framedecode::copyWithTables(stripped.constData(), stripped.size(), prepared);
        QCOMPARE(prepared, fixed);
        framedecode::copyWithTables(jpeg.constData(), jpeg.size(), prepared); // has tables: a plain copy
        QCOMPARE(prepared, jpeg);
        framedecode::copyWithTables(stripped.constData(), stripped.size(), prepared);
        const QSize half = framedecode::preparedSize(prepared, 2);
        QCOMPARE(half, QSize(32, 24));
        QByteArray mem(half.height() * 160, '\0'); // rows wider than the picture, like a video frame's
        bool inPlace = false;
        QVERIFY(framedecode::decodeInto(prepared, 2, reinterpret_cast<uchar *>(mem.data()), 160, half, &inPlace));
        QVERIFY(inPlace); // no second copy
        const QImage ref = framedecode::decodeJpeg(stripped, 2);
        for (int y = 0; y < half.height(); ++y)
            QCOMPARE(QByteArray(mem.constData() + y * 160, half.width() * 4),
                     QByteArray(reinterpret_cast<const char *>(ref.constScanLine(y)), half.width() * 4));
        QVERIFY(!framedecode::decodeInto(QByteArray("nope"), 1, reinterpret_cast<uchar *>(mem.data()), 160, half));
        // Shrunk while decoding, for a small window.
        QCOMPARE(framedecode::decodeJpeg(stripped, 2).size(), QSize(32, 24));
        QCOMPARE(framedecode::scaleFor(2160, 700), 2);
        QCOMPARE(framedecode::scaleFor(2160, 500), 4);
        QCOMPARE(framedecode::scaleFor(1080, 1080), 1);
        QCOMPARE(framedecode::scaleFor(1080, 0), 1);
        // Damaged frames give nothing (and are skipped), never a crash.
        (void)framedecode::decodeJpeg(
            stripped.left(stripped.size() / 3)); // cut off: may be partly grey, must not crash
        QVERIFY(framedecode::decodeJpeg(QByteArray("not a picture")).isNull());
        QVERIFY(framedecode::decodeJpeg(QByteArray()).isNull());
        QCOMPARE(framedecode::withHuffmanTables(QByteArray("\xff\xd8\xff", 3)), QByteArray("\xff\xd8\xff", 3));
        QVERIFY(framedecode::yuyvLooksComplete(640 * 480 * 2, 640, 480));
        QVERIFY(!framedecode::yuyvLooksComplete(640 * 480, 640, 480));
    }

    // Reading the video directly: without a camera, it must fail cleanly
    // (so the preview falls back to Qt), and stop and restart without
    // hanging. (Streaming itself needs a real camera: see
    // docs/real-camera-checklist.md.)
    void directVideoFailsCleanly()
    {
        DirectVideo v;
        QSignalSpy failed(&v, &DirectVideo::failed);
        v.setFrameWidth(1920);
        v.setFrameHeight(1080);
        v.setFps(30);
        v.setDevice(QStringLiteral("/dev/video-that-does-not-exist"));
        v.setActive(true);
        QVERIFY(failed.wait(3000));
        QVERIFY(!v.running());
        if (directvideo::available())
            QVERIFY(failed.first().first().toString().contains(QStringLiteral("couldn't open")));
        // A file that isn't a camera.
        failed.clear();
        v.setDevice(QStringLiteral("/dev/null"));
        QVERIFY(failed.wait(3000));
        QVERIFY(!v.running());
        // Turning it on and off quickly, and destroying it while on: no hang.
        for (int i = 0; i < 20; ++i) {
            v.setActive(i % 2 == 0);
            QCoreApplication::processEvents();
        }
        QVERIFY(directvideo::modes(QStringLiteral("/dev/null")).empty());
        QVERIFY(directvideo::modes(QStringLiteral("/nowhere")).empty());
    }

    // "OBS is using the camera": finds another program holding a file open
    // (a stand-in for /dev/video0) and gives its familiar name.
    void cameraUser()
    {
        QTemporaryFile f;
        QVERIFY(f.open());
        const QString path = QFileInfo(f.fileName()).canonicalFilePath();
        QVERIFY(camerauser::programUsing({path}).isEmpty()); // only this test has it: not counted
        QProcess holder;
        holder.start(QStringLiteral("/bin/sh"), {QStringLiteral("-c"), QStringLiteral("exec sleep 30 < \"$0\""), path});
        QVERIFY(holder.waitForStarted());
        QTRY_COMPARE(camerauser::programUsing({path}), QStringLiteral("sleep"));
        holder.kill();
        holder.waitForFinished();
        QVERIFY(camerauser::programUsing({path}).isEmpty());
        QCOMPARE(camerauser::friendlyName(QStringLiteral("obs")), QStringLiteral("OBS Studio"));
        QCOMPARE(camerauser::friendlyName(QStringLiteral("someapp")), QStringLiteral("someapp"));
    }

    void redaction_data()
    {
        QTest::addColumn<QString>("in");
        QTest::addColumn<QString>("out");
        QTest::newRow("home") << "Log: /home/matt/.local/state/gimbot/gimbot.log"
                              << "Log: ~/.local/state/gimbot/gimbot.log";
        QTest::newRow("windows home") << R"(Z:\home\matt\Games\x.exe)" << R"(~\Games\x.exe)";
        QTest::newRow("windows profile") << R"(C:\users\matt\AppData)" << R"(~\AppData)";
        QTest::newRow("user") << "user matt logged in" << "user <user> logged in";
        QTest::newRow("user inside a word stays") << "mattress" << "mattress";
        QTest::newRow("host") << "Hostname: cachy-desk" << "Hostname: <host>";
        QTest::newRow("ipv4") << "connect to 192.168.1.20:8080 failed" << "connect to <ip>:8080 failed";
        // A camera's firmware number looks like an address; it's a version.
        QTest::newRow("firmware") << "Camera: OBSBOT Tiny 2, firmware 6.2.0.3"
                                  << "Camera: OBSBOT Tiny 2, firmware 6.2.0.3";
        QTest::newRow("firmware in the log")
            << "Opened \"OBSBOT Tiny 2\" firmware \"6.2.0.3\"" << "Opened \"OBSBOT Tiny 2\" firmware \"6.2.0.3\"";
        QTest::newRow("ipv6") << "resolved to 2606:4700:4700::1111" << "resolved to <ip>";
        QTest::newRow("ipv6 link-local") << "fe80::1c2b:3aff:fe4d%wlan0 up" << "<ip> up";
        QTest::newRow("mac") << "usb0 at 3c:22:fb:01:ab:9e" << "usb0 at <mac>";
        QTest::newRow("token") << "token=ghp_abcdefghijklmnopqrstuvwxyz0123" << "token=<secret>";
        QTest::newRow("bare github token") << "using ghp_abcdefghijklmnopqrstuvwxyz0123 now" << "using <secret> now";
        QTest::newRow("password") << R"("password": "hunter22")" << R"("password": "<secret>")";
        QTest::newRow("bearer") << "Authorization: Bearer abc.def.ghi123" << "Authorization: <secret>";
        // (split so the web address check doesn't read "bob" as a host)
        QTest::newRow("url password") << QStringLiteral("https:") + "//bob:pa55@example.invalid/x"
                                      << QStringLiteral("https:") + "//bob:<secret>@example.invalid/x";
        QTest::newRow("steam account") << "steamid 76561198012345678" << "steamid <steamid>";
        QTest::newRow("steam game id stays") << "appid 1245620" << "appid 1245620";
        QTest::newRow("serial") << "serial RMOWGHM1234" << "serial <serial>";
        // Version numbers aren't addresses or secrets.
        QTest::newRow("pip pin") << "shellcheck-py==0.11.0.1" << "shellcheck-py==0.11.0.1";
        QTest::newRow("four-part version") << "version 0.11.0.1" << "version 0.11.0.1";
        QTest::newRow("v prefix") << "Gimbot v1.2.3.4 started" << "Gimbot v1.2.3.4 started";
        QTest::newRow("version with suffix") << "kernel 6.17.8.2-cachyos" << "kernel 6.17.8.2-cachyos";
        QTest::newRow("app version") << "Gimbot 0.1.0-beta.11 (Qt 6.8.1)" << "Gimbot 0.1.0-beta.11 (Qt 6.8.1)";
        QTest::newRow("library") << "libdev.so.1.0.3" << "libdev.so.1.0.3";
        QTest::newRow("clock") << "21:33:05.123 I Camera ready" << "21:33:05.123 I Camera ready";
        QTest::newRow("public key stays") << "key RWQcs3jtP2jTiAMafwQX8UwciSjOH4o9tQcCVvYl2NkdnOeVupKPlhvC"
                                          << "key RWQcs3jtP2jTiAMafwQX8UwciSjOH4o9tQcCVvYl2NkdnOeVupKPlhvC";
    }

    void redaction()
    {
        QFETCH(QString, in);
        QFETCH(QString, out);
        redact::Context ctx;
        ctx.home = QStringLiteral("/home/matt");
        ctx.user = QStringLiteral("matt");
        ctx.host = QStringLiteral("cachy-desk");
        ctx.extra.append({QStringLiteral("RMOWGHM1234"), QStringLiteral("<serial>")});
        QCOMPARE(redact::apply(in, ctx), out);
    }
};

QTEST_MAIN(UiTest)
#include "test_ui.moc"
