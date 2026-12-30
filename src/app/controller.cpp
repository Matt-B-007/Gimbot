// SPDX-License-Identifier: MIT
#include "controller.hpp"
#include "commands.hpp"
#include "controller_internal.hpp"
#include "settingsstore.hpp"

#include <QFileInfo>
#include <QMetaObject>

#include <algorithm>
#include <cmath>

using ctl::kImplies;
using ctl::kProfileKeys;
using t2::Camera;

namespace {
constexpr int kHoldMs = 1500; // ignore camera echoes this long after a local change
} // namespace

Controller::Controller(bool simulated, QObject *parent) : QObject(parent), m_simulated(simulated)
{
    // Settings housekeeping first: version + migrations, then a backup.
    settingsstore::migrate(m_settings);
    const QString backups = QFileInfo(m_settings.fileName()).absolutePath() + "/backups";
    settingsstore::backup(m_settings.fileName(), backups);
    m_backupTimer.setSingleShot(true);
    m_backupTimer.setInterval(5000); // after changes settle; backup() itself waits 15 min between copies
    connect(&m_backupTimer, &QTimer::timeout, this, [this, backups] {
        m_settings.sync();
        settingsstore::backup(m_settings.fileName(), backups);
    });
    defineSettings();
    for (auto it = m_table.cbegin(); it != m_table.cend(); ++it) {
        const bool persisted = it->kind == Kind::Pushed || it->kind == Kind::App;
        m_values[it.key()] = persisted ? m_settings.value("settings/" + it.key(), it->def) : it->def;
        // QSettings returns strings for some types; keep the default's type.
        m_values[it.key()].convert(it->def.metaType());
    }
    // Steering tops out at the camera's tilt limit (it used to go to 120).
    if (m_values["gimbalSpeed"].toInt() > kMaxSteer) m_values["gimbalSpeed"] = kMaxSteer;
    publish(); // every setting exists for QML from the start (a key added later wouldn't be watched)

    m_positionTimer.setInterval(350);
    connect(&m_positionTimer, &QTimer::timeout, this, &Controller::pollPosition);
    m_guideLightTimer.setSingleShot(true);
    m_guideLightTimer.setInterval(4000);
    connect(&m_guideLightTimer, &QTimer::timeout, this,
            [this] { call("guide", tr("the guide light"), [](Camera &c) { return c.setGuideLight(false); }); });
    m_resumeTimer.setSingleShot(true);
    connect(&m_resumeTimer, &QTimer::timeout, this, [this] {
        if (m_trackingPaused && m_values["autoResume"].toBool()) resumeTracking();
    });
    m_arrivalTimer.setInterval(300);
    connect(&m_arrivalTimer, &QTimer::timeout, this, &Controller::checkArrival);
}

Controller::~Controller()
{
    if (!m_simulated) t2::Discovery::stop();
    m_cancelCheck = true; // don't wait for a speed check to finish
    // Release the camera on its own thread, and wait for that before any
    // member is destroyed (m_cam is destroyed before m_worker otherwise,
    // racing the worker and crashing on quit).
    m_worker.post([this] { m_cam.reset(); });
    m_worker.stop();
}

// ---------------------------------------------------------------- settings table

// ---------------------------------------------------------------- plumbing

void Controller::call(const QString &key, const QString &what, std::function<bool(Camera &)> fn, bool latest)
{
    if (!m_connected) return;
    auto job = [this, what, fn] {
        if (!m_cam) return;
        if (!fn(*m_cam))
            QMetaObject::invokeMethod(
                this, [this, what] { emit errorOccurred(tr("The camera didn't accept the change to %1.").arg(what)); });
    };
    if (latest)
        m_worker.postLatest(key, job);
    else
        m_worker.post(job);
}

void Controller::touch(const QString &key)
{
    m_touched[key].start();
}

bool Controller::held(const QString &key) const
{
    auto it = m_touched.constFind(key);
    return it != m_touched.cend() && it->isValid() && it->elapsed() < kHoldMs;
}

void Controller::set(const QString &key, const QVariant &value)
{
    auto it = m_table.constFind(key);
    if (it == m_table.cend()) {
        qWarning() << "Unknown setting" << key;
        return;
    }
    QVariant v = value;
    v.convert(it->def.metaType());
    const auto implied = kImplies.value(key);
    if (m_values.value(key) == v && (implied.first.isEmpty() || m_values.value(implied.first) == implied.second))
        return;

    m_values[key] = v;
    touch(key);
    if (!implied.first.isEmpty()) {
        m_values[implied.first] = implied.second;
        touch(implied.first);
    }
    if (key == "mode") touch("framing");

    if (key == "mode" || key == "asleep") cancelSpeedCheck();
    if (key == "asleep") setCurrentPreset(-1); // it turns away to sleep
    if ((key == "mode" || implied.first == "mode") && !m_internalSet) {
        // The user chose a mode (or turned tracking off) themselves.
        setPaused(false);
        const int mode = m_values["mode"].toInt();
        if (mode != 0 && m_values["lastTrackingMode"].toInt() != mode) {
            m_values["lastTrackingMode"] = mode;
            m_settings.setValue("settings/lastTrackingMode", mode);
        }
    }
    if (!m_activeProfile.isEmpty() && !m_internalSet && kProfileKeys.contains(key)) {
        m_activeProfile.clear();
        emit activeProfileChanged();
    }
    publish();
    if (key == "mirrored" || key == "invertPan" || key == "invertTilt") emit positionChanged();

    if (it->kind == Kind::Pushed || it->kind == Kind::App) {
        m_settings.setValue("settings/" + key, v);
        m_backupTimer.start();
    }
    if (it->kind == Kind::App) emit appSettingChanged(key, v);
    if (key.startsWith("zone") && key != "zoneEnabled" && key != "zoneAutoSelect" && m_values["guideLight"].toBool()) {
        // Light the camera's guide pattern while the area is being adjusted.
        if (!m_guideLightTimer.isActive())
            call("guide", tr("the guide light"), [](Camera &c) { return c.setGuideLight(true); });
        m_guideLightTimer.start();
    }
    sendToCamera(key);
}

void Controller::sendToCamera(const QString &key)
{
    const auto &s = m_table[key];
    if (!s.apply) return;
    const QVariantMap snapshot = m_values;
    // Keys that share one camera call also share a queue slot.
    QString slot = key;
    if (key.startsWith("zoneYaw") || key.startsWith("zonePitch"))
        slot = "zoneLimits";
    else if (key == "wbMode" || key == "wbKelvin")
        slot = "wb";
    else if (key == "exposureAuto" || key == "shutter")
        slot = "exposure";
    else if (key == "mode" || key == "framing")
        slot = "mode";
    else if (key == "autoFocus" || key == "manualFocus")
        slot = "focus";
    auto apply = s.apply;
    call(slot, s.label, [apply, snapshot](Camera &c) { return apply(c, snapshot); });
}

// ---------------------------------------------------------------- connection

void Controller::start()
{
    if (m_simulated) {
        tryOpen(QString());
        return;
    }
    m_usbAvailable = t2::Discovery::start([this](const std::string &sn, bool in) {
        const QString serial = QString::fromStdString(sn);
        QMetaObject::invokeMethod(this, [this, serial, in] { onHotplug(serial, in); }, Qt::QueuedConnection);
    });
    if (!m_usbAvailable) {
        qWarning() << "No USB bus found; camera detection is disabled";
        emit deviceChanged();
        return;
    }
    // Retry in case the plug-in event for an already-connected camera was missed.
    auto *retry = new QTimer(this);
    retry->setInterval(4000);
    connect(retry, &QTimer::timeout, this, [this] {
        if (!m_connected) tryOpen(QString());
    });
    retry->start();
}

void Controller::onHotplug(const QString &serial, bool in)
{
    qInfo() << "Camera" << serial << (in ? "connected" : "disconnected");
    if (in) {
        if (!m_connected) tryOpen(serial);
        return;
    }
    if (serial != m_serial) return;
    cancelSpeedCheck();
    setCurrentPreset(-1);
    m_connected = false;
    m_serial.clear();
    m_worker.post([this] { m_cam.reset(); });
    emit connectedChanged();
    emit deviceChanged();
    emit notice(tr("Camera disconnected"));
}

void Controller::tryOpen(const QString &serial)
{
    if (m_opening) return;
    m_opening = true;
    const QVariantMap pushed = m_values;
    QList<Apply> pushes;
    for (auto it = m_table.cbegin(); it != m_table.cend(); ++it)
        if (it->kind == Kind::Pushed) pushes << it->apply;
    const bool sim = m_simulated;

    m_worker.post([=, this] {
        auto cam = sim ? t2::openFakeCamera() : t2::openSdkCamera(serial.toStdString());
        if (!cam) {
            QMetaObject::invokeMethod(this, [this] { m_opening = false; });
            return;
        }
        const QString model = QString::fromStdString(cam->model());
        const QString sn = QString::fromStdString(cam->serial());
        const QString fw = QString::fromStdString(cam->firmware());
        const QVariantMap all = gatherAll(*cam);
        const auto presets = cam->presets();
        for (const auto &apply : pushes) apply(*cam, pushed);
        cam->onStatus([this](const t2::Status &s) {
            QMetaObject::invokeMethod(this, [this, s] { applyStatus(s); }, Qt::QueuedConnection);
        });
        m_cam = std::move(cam);

        QMetaObject::invokeMethod(this, [=, this] {
            m_opening = false;
            m_model = model;
            m_serial = sn;
            m_firmware = fw;
            m_ranges = all.value("_ranges").toMap();
            m_touched.clear();
            mergeFromCamera(all, true);
            m_connected = true;
            buildPresetList(presets);
            qInfo() << "Opened" << model << sn << "firmware" << fw;
            emit deviceChanged();
            emit rangesChanged();
            emit connectedChanged();
            if (m_livePosition) m_positionTimer.start();
        });
    });
}

void Controller::runCommand(const QStringList &args, std::function<void(int, QString)> reply)
{
    std::vector<std::string> a;
    for (const auto &s : args) a.push_back(s.toStdString());
    m_worker.post([this, a, reply] {
        if (!m_cam) {
            QMetaObject::invokeMethod(this, [reply] { reply(1, QStringLiteral("no camera connected\n")); });
            return;
        }
        std::string out;
        const int code = t2::runCommand(*m_cam, a, out);
        const QVariantMap all = gatherAll(*m_cam);
        const auto presets = m_cam->presets();
        QMetaObject::invokeMethod(this, [=, this] {
            mergeFromCamera(all, true);
            buildPresetList(presets);
            reply(code, QString::fromStdString(out));
        });
    });
}

// ---------------------------------------------------------------- actions

void Controller::snapshotForUndo(const QStringList &keys, const QString &message)
{
    m_undo.clear();
    m_undoProfile.clear();
    for (const auto &k : keys) m_undo[k] = m_values.value(k);
    emit undoAvailable(message);
}

void Controller::undo()
{
    if (!m_undoProfile.isEmpty()) {
        m_settings.setValue("profiles/" + m_undoProfile, m_undoProfileData);
        m_undoProfile.clear();
        emit profilesChanged();
        return;
    }
    const QVariantMap restore = m_undo;
    m_undo.clear();
    // Mode last, as when applying a profile.
    for (auto it = restore.cbegin(); it != restore.cend(); ++it)
        if (it.key() != "mode") set(it.key(), it.value());
    if (restore.contains("mode")) set("mode", restore.value("mode"));
}

void Controller::resetImage()
{
    snapshotForUndo({"brightness", "contrast", "saturation", "sharpness", "hue", "wbMode", "wbKelvin", "exposureAuto",
                     "shutter", "hdr", "faceExposure", "autoFocus", "manualFocus"},
                    tr("Image settings reset"));
    for (const char *k : {"brightness", "contrast", "saturation", "sharpness", "hue"})
        set(k, m_ranges.value(k).toMap().value("def").toInt());
    set("wbMode", 0);
    set("exposureAuto", true);
    set("hdr", false);
    set("faceExposure", false);
    set("autoFocus", true);
}

void Controller::resetTracking()
{
    snapshotForUndo({"framing", "trackStyle", "fov", "autoZoom"}, tr("Tracking settings reset"));
    m_internalSet = true; // keep tracking as it is
    if (m_values["mode"].toInt() == 2)
        set("framing", 1);
    else
        m_values["framing"] = 1;
    m_internalSet = false;
    set("trackStyle", 0);
    set("fov", 0);
    set("autoZoom", true);
    publish();
}

void Controller::factoryReset()
{
    m_worker.post([this] {
        if (!m_cam) return;
        const bool ok = m_cam->factoryReset();
        const QVariantMap all = gatherAll(*m_cam);
        const auto presets = m_cam->presets();
        QMetaObject::invokeMethod(this, [=, this] {
            if (!ok) {
                emit errorOccurred(tr("The camera didn't accept the factory reset."));
                return;
            }
            m_touched.clear();
            mergeFromCamera(all, true);
            buildPresetList(presets);
            emit notice(tr("Camera reset to factory settings"));
        });
    });
}

// ---------------------------------------------------------------- profiles
