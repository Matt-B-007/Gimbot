// SPDX-License-Identifier: MIT
// The settings table (every setting: its default, how it reaches the
// camera), and reading the camera's own values back into it.
#include "controller.hpp"
#include "controller_internal.hpp"
#include "settingsstore.hpp"

#include <QFileInfo>

#include "commands.hpp"

#include <QDir>
#include <QFile>
#include <QFileInfo>
#include <QJsonDocument>
#include <QJsonObject>
#include <QMetaObject>
#include <QStandardPaths>
#include <QThread>
#include <QUrl>

#include <algorithm>
#include <cmath>

using t2::Camera;

namespace {

// White balance choices shown in the app, in order.
constexpr int kWbCodes[] = {t2::wb::Auto,     t2::wb::Daylight,    t2::wb::Cloudy,
                            t2::wb::Tungsten, t2::wb::Fluorescent, t2::wb::Manual};
int wbCode(int index)
{
    return kWbCodes[std::clamp(index, 0, 5)];
}
int wbIndex(int code)
{
    for (int i = 0; i < 6; ++i)
        if (kWbCodes[i] == code) return i;
    return 0;
}

// Startup tracking choices shown in the app, in order.
struct BootChoice {
    t2::Mode mode;
    t2::Framing framing;
};
constexpr BootChoice kBoot[] = {
    {t2::Mode::Off, t2::Framing::UpperBody},   {t2::Mode::Person, t2::Framing::UpperBody},
    {t2::Mode::Person, t2::Framing::FullBody}, {t2::Mode::Person, t2::Framing::CloseUp},
    {t2::Mode::Group, t2::Framing::UpperBody}, {t2::Mode::Hand, t2::Framing::UpperBody},
    {t2::Mode::Desk, t2::Framing::UpperBody},  {t2::Mode::Whiteboard, t2::Framing::UpperBody}};
int bootIndexFromMode(int mode)
{
    switch (static_cast<t2::Mode>(mode)) {
    case t2::Mode::Person: return 1;
    case t2::Mode::Group: return 4;
    case t2::Mode::Hand: return 5;
    case t2::Mode::Desk: return 6;
    case t2::Mode::Whiteboard: return 7;
    default: return 0;
    }
}

QVariantMap rangeMap(const t2::Range &r, long fbMin, long fbMax, long fbDef)
{
    return {{"min", qlonglong(r.valid ? r.min : fbMin)},
            {"max", qlonglong(r.valid ? r.max : fbMax)},
            {"def", qlonglong(r.valid ? r.def : fbDef)},
            {"step", qlonglong(r.valid ? r.step : 1)}};
}

QVariantMap statusToMap(const t2::Status &s)
{
    // While the camera switches modes it reports a placeholder; keep showing
    // the previous mode until it settles (items further down still apply).
    QVariantMap m{{"asleep", s.asleep},
                  {"mode", static_cast<int>(s.mode)},
                  {"framing", s.framing},
                  {"zoom", s.zoomPercent},
                  {"hdr", s.hdr},
                  {"fov", s.fov},
                  {"mirrored", s.mirrored},
                  {"autoFocus", s.autoFocus},
                  {"faceFocus", s.faceFocus},
                  {"manualFocus", s.manualFocus},
                  {"faceExposure", s.faceExposure},
                  {"antiFlicker", s.antiFlicker},
                  {"micDuringSleep", s.micDuringSleep},
                  {"voiceLanguage", s.voiceLanguage},
                  {"audioAutoGain", s.audioAutoGain},
                  {"ledLevel", s.ledLevel},
                  {"hasSleepPicture", s.hasSleepPicture},
                  {"sleepPicture", s.sleepPicture},
                  {"sleepPictureMirrored", s.sleepPictureMirrored}};
    for (int i = 0; i < static_cast<int>(t2::Voice::Count); ++i)
        m[QStringLiteral("voice%1").arg(i)] = (s.voiceMask & (1 << i)) != 0;
    if (s.modeSwitching) {
        m.remove("mode");
        m.remove("framing");
    }
    return m;
}

// Settings captured by a profile.
} // namespace

namespace ctl {
const QStringList kProfileKeys = {
    "mode",      "framing",     "zoom",         "hdr",         "fov",          "mirrored",     "autoFocus",
    "faceFocus", "manualFocus", "faceExposure", "antiFlicker", "brightness",   "contrast",     "saturation",
    "sharpness", "hue",         "wbMode",       "wbKelvin",    "exposureAuto", "shutter",      "trackStyle",
    "autoZoom",  "zoneEnabled", "zoneYawMin",   "zoneYawMax",  "zonePitchMin", "zonePitchMax", "zoneAutoSelect"};

// Setting one key implies another (e.g. moving the focus slider means manual focus).
const QHash<QString, QPair<QString, QVariant>> kImplies = {{"framing", {"mode", 2}},
                                                           {"manualFocus", {"autoFocus", false}},
                                                           {"wbKelvin", {"wbMode", 5}},
                                                           {"shutter", {"exposureAuto", false}}};
} // namespace ctl

namespace {
// QML may read settings but not write them (that goes through set(), which
// checks and sends them to the camera).
class ReadOnlyMap : public QQmlPropertyMap
{
public:
    explicit ReadOnlyMap(QObject *parent) : QQmlPropertyMap(this, parent) {}

protected:
    QVariant updateValue(const QString &key, const QVariant &) override { return value(key); }
};
} // namespace

void Controller::def(const QString &key, Kind kind, const QVariant &d, const QString &label, Apply apply)
{
    m_table.insert(key, {kind, d, label, std::move(apply)});
}

void Controller::defineSettings()
{
    using V = const QVariantMap &;
    auto b = [](V v, const char *k) { return v.value(k).toBool(); };
    auto i = [](V v, const char *k) { return v.value(k).toInt(); };

    // Reported continuously by the camera.
    def("asleep", Kind::Status, false, tr("sleep"), [=](Camera &c, V v) { return c.setAsleep(b(v, "asleep")); });
    def("mode", Kind::Status, 2, tr("tracking"), [=](Camera &c, V v) {
        return c.setMode(static_cast<t2::Mode>(i(v, "mode")), static_cast<t2::Framing>(i(v, "framing")));
    });
    def("framing", Kind::Status, 1, tr("framing"),
        [=](Camera &c, V v) { return c.setMode(t2::Mode::Person, static_cast<t2::Framing>(i(v, "framing"))); });
    def("zoom", Kind::Status, 0, tr("zoom"), [=](Camera &c, V v) { return c.setZoom(i(v, "zoom")); });
    def("hdr", Kind::Status, false, tr("HDR"), [=](Camera &c, V v) { return c.setHdr(b(v, "hdr")); });
    def("fov", Kind::Status, 0, tr("field of view"),
        [=](Camera &c, V v) { return c.setFov(static_cast<t2::Fov>(i(v, "fov"))); });
    def("mirrored", Kind::Status, false, tr("mirroring"),
        [=](Camera &c, V v) { return c.setMirror(b(v, "mirrored")); });
    def("autoFocus", Kind::Status, true, tr("focus"), [=](Camera &c, V v) {
        return b(v, "autoFocus") ? c.setAutoFocus(true) : c.setManualFocus(i(v, "manualFocus"));
    });
    def("manualFocus", Kind::Status, 50, tr("focus"),
        [=](Camera &c, V v) { return c.setManualFocus(i(v, "manualFocus")); });
    def("faceFocus", Kind::Status, false, tr("face focus"),
        [=](Camera &c, V v) { return c.setFaceFocus(b(v, "faceFocus")); });
    def("faceExposure", Kind::Status, false, tr("face exposure"),
        [=](Camera &c, V v) { return c.setFaceExposure(b(v, "faceExposure")); });
    def("antiFlicker", Kind::Status, 3, tr("anti-flicker"),
        [=](Camera &c, V v) { return c.setAntiFlicker(i(v, "antiFlicker")); });
    // Status light brightness, 0 off or 1..3 (-1 = the camera didn't say).
    // Read-only: the OBSBOT SDK reports it but has no call to change it.
    def("ledLevel", Kind::Status, -1, tr("status light"));
    def("hasSleepPicture", Kind::Status, false, tr("sleep picture"));
    def("sleepPicture", Kind::Status, 0, tr("sleep picture"),
        [=](Camera &c, V v) { return c.setSleepPicture(i(v, "sleepPicture")); });
    def("sleepPictureMirrored", Kind::Status, false, tr("sleep picture mirroring"),
        [=](Camera &c, V v) { return c.setSleepPictureMirrored(b(v, "sleepPictureMirrored")); });
    def("micDuringSleep", Kind::Status, false, tr("microphone during sleep"),
        [=](Camera &c, V v) { return c.setMicDuringSleep(b(v, "micDuringSleep")); });
    def("voiceLanguage", Kind::Status, 1, tr("voice language"),
        [=](Camera &c, V v) { return c.setVoiceLanguage(static_cast<t2::VoiceLanguage>(i(v, "voiceLanguage"))); });
    def("audioAutoGain", Kind::Status, true, tr("automatic mic volume"),
        [=](Camera &c, V v) { return c.setAudioAutoGain(b(v, "audioAutoGain")); });
    for (int n = 0; n < static_cast<int>(t2::Voice::Count); ++n) {
        const QString key = QStringLiteral("voice%1").arg(n);
        def(key, Kind::Status, true, tr("voice commands"),
            [n, key](Camera &c, V v) { return c.setVoiceCommand(static_cast<t2::Voice>(n), v.value(key).toBool()); });
    }

    // Read from the camera when it connects.
    def("bootMode", Kind::Read, 1, tr("startup tracking mode"), [=](Camera &c, V v) {
        const auto &bc = kBoot[std::clamp(i(v, "bootMode"), 0, 7)];
        return c.setBootMode(bc.mode, bc.framing);
    });
    auto image = [=, this](const char *key, t2::ImageParam p) {
        def(key, Kind::Read, 50, tr("image settings"), [=](Camera &c, V v) { return c.setImage(p, i(v, key)); });
    };
    image("brightness", t2::ImageParam::Brightness);
    image("contrast", t2::ImageParam::Contrast);
    image("saturation", t2::ImageParam::Saturation);
    image("sharpness", t2::ImageParam::Sharpness);
    image("hue", t2::ImageParam::Hue);
    auto wbApply = [=](Camera &c, V v) { return c.setWhiteBalance(wbCode(i(v, "wbMode")), i(v, "wbKelvin")); };
    def("wbMode", Kind::Read, 0, tr("white balance"), wbApply);
    def("wbKelvin", Kind::Read, 5000, tr("white balance"), wbApply);
    auto expApply = [=](Camera &c, V v) { return c.setExposure(b(v, "exposureAuto"), i(v, "shutter")); };
    def("exposureAuto", Kind::Read, true, tr("exposure"), expApply);
    def("shutter", Kind::Read, 30, tr("exposure"), expApply);
    def("zoneEnabled", Kind::Read, false, tr("tracking area"),
        [=](Camera &c, V v) { return c.setZoneEnabled(b(v, "zoneEnabled")); });
    auto zoneApply = [](Camera &c, V v) {
        return c.setZone({v.value("zoneYawMin").toFloat(), v.value("zoneYawMax").toFloat(),
                          v.value("zonePitchMin").toFloat(), v.value("zonePitchMax").toFloat()});
    };
    def("zoneYawMin", Kind::Read, -60.0, tr("tracking area"), zoneApply);
    def("zoneYawMax", Kind::Read, 60.0, tr("tracking area"), zoneApply);
    def("zonePitchMin", Kind::Read, -30.0, tr("tracking area"), zoneApply);
    def("zonePitchMax", Kind::Read, 30.0, tr("tracking area"), zoneApply);
    def("zoneAutoSelect", Kind::Read, true, tr("automatic target"),
        [=](Camera &c, V v) { return c.setZoneAutoSelect(b(v, "zoneAutoSelect")); });

    // Remembered by Gimbot and sent to the camera when it connects (the
    // camera can't report these back).
    def("trackStyle", Kind::Pushed, 0, tr("tracking style"),
        [=](Camera &c, V v) { return c.setTrackStyle(static_cast<t2::TrackStyle>(i(v, "trackStyle"))); });
    def("autoZoom", Kind::Pushed, true, tr("auto zoom"),
        [=](Camera &c, V v) { return c.setAutoZoom(b(v, "autoZoom")); });
    def("gestureSelect", Kind::Pushed, true, tr("gestures"),
        [=](Camera &c, V v) { return c.setGesture(0, b(v, "gestureSelect")); });
    def("gestureZoom", Kind::Pushed, true, tr("gestures"),
        [=](Camera &c, V v) { return c.setGesture(1, b(v, "gestureZoom")); });
    def("gestureDynamic", Kind::Pushed, false, tr("gestures"),
        [=](Camera &c, V v) { return c.setGesture(2, b(v, "gestureDynamic")); });
    def("gestureReverse", Kind::Pushed, false, tr("gestures"),
        [=](Camera &c, V v) { return c.setGesture(3, b(v, "gestureReverse")); });
    def("yawReverse", Kind::Pushed, false, tr("pan direction"),
        [=](Camera &c, V v) { return c.setYawReverse(b(v, "yawReverse")); });
    def("zoomSpeed", Kind::Pushed, 0, tr("zoom speed"),
        [=](Camera &c, V v) { return c.setZoomSpeed(i(v, "zoomSpeed")); });
    def("sleepTimer", Kind::Pushed, 0, tr("sleep timer"),
        [=](Camera &c, V v) { return c.setSleepTimer(i(v, "sleepTimer")); });

    // Gimbot's own preferences.
    def("invertPan", Kind::App, false, {});
    def("invertTilt", Kind::App, false, {});
    def("smoothness", Kind::App, 1, {});       // t2::Smoothness
    def("lastTrackingMode", Kind::App, 2, {}); // mode the tracking switch turns on
    def("autoResume", Kind::App, false, {});   // resume tracking after a manual move
    def("autoResumeSeconds", Kind::App, 5, {});
    def("previewChoice", Kind::App, QString(), {}); // "" auto, or e.g. "1920x1080@60"
    def("tourDone", Kind::App, false, {});
    def("lastRunVersion", Kind::App, QString(), {}); // for "Gimbot was updated" once after an update
    def("startupPreset", Kind::App, -2, {});         // -2 not chosen here, -1 straight ahead, else preset id
    def("moreAim", Kind::App, false, {});            // "More" sections on the main screen
    def("moreTracking", Kind::App, false, {});
    def("moreImage", Kind::App, false, {});
    def("gimbalSpeed", Kind::App, 30, {}); // Steering speed, degrees per second (5..90)
    def("speedScale", Kind::App, 1.0, {}); // the camera's real speed per speed asked (checkSpeed)
    def("guideLight", Kind::App, true, {});
    def("closeToTray", Kind::App, true, {});
    def("autostart", Kind::App, false, {});
    def("updateChannel", Kind::App, 1, {}); // 0 off, 1 stable, 2 beta
    def("verboseLogging", Kind::App, false, {});
    def("previewEnabled", Kind::App, true, {});
    def("showGrid", Kind::App, true, {});
    def("theme", Kind::App, 0, {}); // 0 follow system, 1 dark, 2 light
    def("systemAccent", Kind::App, false, {});
    def("plainBackground", Kind::App, false, {}); // no dot pattern behind empty areas
    def("aimLocked", Kind::App, false, {});       // the picture ignores double-click, drag and scroll
    def("pictureHintSeen", Kind::App, false, {}); // the picture's mouse hint, until used (again after an update)
    def("pauseExplained", Kind::App, false, {});  // the longer "paused" notice has been shown once
    def("directVideo", Kind::App, true, {});      // read the video directly for the lower preview frame rates
    def("aimOpen", Kind::App, false, {});         // the Studio's Aim card, folded until opened once
    def("imageOpen", Kind::App, false, {});       // the Studio's Image card, likewise
    def("foldSettled", Kind::App, false, {});     // existing installs keep their cards open (decided once)
    m_ranges = {{"brightness", rangeMap({}, 0, 100, 50)}, {"contrast", rangeMap({}, 0, 100, 50)},
                {"saturation", rangeMap({}, 0, 100, 50)}, {"sharpness", rangeMap({}, 0, 100, 50)},
                {"hue", rangeMap({}, 0, 100, 50)},        {"wb", rangeMap({}, 2000, 10000, 5000)}};
}

QVariant Controller::valuesForQml() const
{
    return QVariant::fromValue(static_cast<QObject *>(m_qmlValues));
}

void Controller::publish()
{
    if (!m_qmlValues) m_qmlValues = new ReadOnlyMap(this);
    for (auto it = m_values.cbegin(); it != m_values.cend(); ++it)
        if (m_qmlValues->value(it.key()) != it.value()) m_qmlValues->insert(it.key(), it.value());
    emit valuesChanged();
}

void Controller::applyStatus(const t2::Status &s)
{
    if (!s.valid) return;
    mergeFromCamera(statusToMap(s), false);
}

void Controller::mergeFromCamera(const QVariantMap &v, bool includeBootMode)
{
    bool changed = false;
    for (auto it = v.cbegin(); it != v.cend(); ++it) {
        if (!m_table.contains(it.key()) || held(it.key())) continue;
        if (it.key() == "bootMode" && !includeBootMode) continue;
        QVariant val = it.value();
        val.convert(m_table[it.key()].def.metaType());
        if (m_values.value(it.key()) != val) {
            m_values[it.key()] = val;
            changed = true;
            if (it.key() == "mirrored") emit positionChanged();
            if (it.key() == "mode" && val.toInt() != 0) {
                // Tracking started on the camera (a gesture, a voice command…).
                setPaused(false);
                m_values["lastTrackingMode"] = val;
                m_settings.setValue("settings/lastTrackingMode", val);
            }
        }
    }
    if (changed) publish();
}

QVariantMap Controller::gatherAll(Camera &cam) const
{
    QVariantMap v = statusToMap(cam.status());
    v["bootMode"] = bootIndexFromMode(cam.status().bootMode);
    static const std::pair<const char *, t2::ImageParam> params[] = {{"brightness", t2::ImageParam::Brightness},
                                                                     {"contrast", t2::ImageParam::Contrast},
                                                                     {"saturation", t2::ImageParam::Saturation},
                                                                     {"sharpness", t2::ImageParam::Sharpness},
                                                                     {"hue", t2::ImageParam::Hue}};
    QVariantMap ranges;
    for (auto &p : params) {
        int x = 0;
        if (cam.image(p.second, x)) v[p.first] = x;
        ranges[p.first] = rangeMap(cam.imageRange(p.second), 0, 100, 50);
    }
    ranges["wb"] = rangeMap(cam.whiteBalanceRange(), 2000, 10000, 5000);
    ranges["zoomMax"] = double(cam.maxZoom());
    v["_ranges"] = ranges;
    int wbMode = 0, kelvin = 5000;
    if (cam.whiteBalance(wbMode, kelvin)) {
        v["wbMode"] = wbIndex(wbMode);
        if (kelvin > 0) v["wbKelvin"] = kelvin;
    }
    bool ae = true;
    int sh = 30;
    if (cam.exposure(ae, sh)) {
        v["exposureAuto"] = ae;
        if (sh >= t2::shutter::First && sh <= t2::shutter::Last) v["shutter"] = sh;
    }
    bool on = false;
    if (cam.zoneEnabled(on)) v["zoneEnabled"] = on;
    if (cam.zoneAutoSelect(on)) v["zoneAutoSelect"] = on;
    t2::Zone z;
    if (cam.zone(z)) {
        v["zoneYawMin"] = double(z.yawMin);
        v["zoneYawMax"] = double(z.yawMax);
        v["zonePitchMin"] = double(z.pitchMin);
        v["zonePitchMax"] = double(z.pitchMax);
    }
    return v;
}

QStringList Controller::shutterLabels() const
{
    QStringList out;
    for (int v = t2::shutter::First; v <= t2::shutter::Last; ++v) out << QString::fromLatin1(t2::shutter::label(v));
    return out;
}
