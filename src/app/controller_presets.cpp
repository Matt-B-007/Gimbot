// SPDX-License-Identifier: MIT
// Presets (and the one the camera starts at), the tracking area's start
// and reset, and profiles.
#include "controller.hpp"
#include "controller_internal.hpp"

#include <QDir>
#include <QFile>
#include <QFileInfo>
#include <QJsonDocument>
#include <QJsonObject>
#include <QMetaObject>
#include <QStandardPaths>
#include <QUrl>

#include <algorithm>
#include <cmath>

using ctl::kImplies;
using ctl::kProfileKeys;
using t2::Camera;

QString Controller::thumbnailPath(int id) const
{
    const QString dir = QStandardPaths::writableLocation(QStandardPaths::AppDataLocation) + "/thumbnails";
    QDir().mkpath(dir);
    return dir + QStringLiteral("/%1-%2.png").arg(m_serial.isEmpty() ? QStringLiteral("camera") : m_serial).arg(id);
}

void Controller::thumbnailSaved(int id)
{
    m_thumbRev[id] += 1;
    buildPresetList(m_rawPresets);
}

void Controller::buildPresetList(const std::vector<t2::Preset> &list)
{
    // Show presets in the order the user arranged (kept per camera); new
    // ones go at the end.
    const QVariantList order =
        m_settings.value("presetOrder/" + (m_serial.isEmpty() ? QStringLiteral("camera") : m_serial)).toList();
    auto rank = [&](int id) {
        const int i = order.indexOf(id);
        return i < 0 ? 1000 + id : i;
    };
    std::vector<t2::Preset> sorted = list;
    std::stable_sort(sorted.begin(), sorted.end(),
                     [&](const t2::Preset &a, const t2::Preset &b) { return rank(a.id) < rank(b.id); });
    m_rawPresets = sorted;
    const auto &listInOrder = m_rawPresets;
    m_presets.clear();
    int index = 0;
    for (const auto &p : listInOrder) {
        const QString name = QString::fromStdString(p.name);
        const QString path = thumbnailPath(p.id);
        m_presets.append(
            QVariantMap{{"id", p.id},
                        {"index", index++},
                        {"name", name.isEmpty() ? tr("Preset %1").arg(p.id + 1) : name},
                        {"follow", presetFollows(p.id)},
                        {"thumbnail", QFileInfo::exists(path) ? QUrl::fromLocalFile(path).toString() +
                                                                    QStringLiteral("?r=%1").arg(m_thumbRev.value(p.id))
                                                              : QString()}});
    }
    emit presetsChanged();
}

void Controller::reloadPresets()
{
    m_worker.post([this] {
        if (!m_cam) return;
        auto list = m_cam->presets();
        QMetaObject::invokeMethod(this, [this, list] { buildPresetList(list); });
    });
}

int Controller::savePreset(const QString &name, bool follow)
{
    if (!m_connected) return -1;
    int id = -1;
    for (int n = 0; n < maxPresets() && id < 0; ++n)
        if (std::none_of(m_rawPresets.begin(), m_rawPresets.end(), [n](const t2::Preset &p) { return p.id == n; }))
            id = n;
    if (id < 0) {
        emit errorOccurred(tr("All %1 preset slots are in use. Delete one first.").arg(maxPresets()));
        return -1;
    }
    t2::Preset p;
    p.id = id;
    p.name = name.toStdString();
    m_settings.setValue(presetFollowKey(id), follow);
    m_rawPresets.push_back(p);
    std::sort(m_rawPresets.begin(), m_rawPresets.end(),
              [](const t2::Preset &a, const t2::Preset &b) { return a.id < b.id; });
    buildPresetList(m_rawPresets);
    const std::string n = name.toStdString();
    call("preset", tr("the preset"), [id, n](Camera &c) { return c.savePreset(id, n); }, false);
    reloadPresets();
    return id;
}

void Controller::updatePreset(int id)
{
    std::string name;
    for (const auto &p : m_rawPresets)
        if (p.id == id) name = p.name;
    call("preset", tr("the preset"), [id, name](Camera &c) { return c.savePreset(id, name); }, false);
    reloadPresets();
    emit notice(tr("Preset updated to the current view"));
}

void Controller::goToPreset(int id)
{
    if (m_values["asleep"].toBool()) {
        emit notice(tr("Wake the camera to use its presets"));
        return;
    }
    leaveTracking();
    m_resumeTimer.stop(); // the preset decides, not "Resume tracking by itself"
    const auto level = static_cast<t2::Smoothness>(std::clamp(m_values["smoothness"].toInt(), 0, 3));
    const float speed = glide();
    const int zoomSpeed = t2::glideZoomSpeed(level);
    call("move", tr("the preset"), [id, speed, zoomSpeed](Camera &c) { return c.glideToPreset(id, speed, zoomSpeed); });
    // Follow me: tracking waits until it's there, on or off before. Stay put:
    // tracking is off, not paused, so there is nothing to resume.
    const bool follow = presetFollows(id);
    setPaused(follow);
    setCurrentPreset(id, follow);
}

QString Controller::presetFollowKey(int id) const
{
    return QStringLiteral("presetFollow/%1-%2").arg(m_serial.isEmpty() ? QStringLiteral("camera") : m_serial).arg(id);
}

bool Controller::presetFollows(int id) const
{
    // Presets from before each had its own choice take the one answer
    // beta.24 and beta.25 kept for all of them (1: keep following me).
    return m_settings.value(presetFollowKey(id), m_settings.value("settings/presetFollow").toInt() == 1).toBool();
}

void Controller::setPresetFollow(int id, bool follow)
{
    m_settings.setValue(presetFollowKey(id), follow);
    m_backupTimer.start();
    buildPresetList(m_rawPresets);
}

QString Controller::currentPresetName() const
{
    for (const auto &p : m_presets)
        if (p.toMap()["id"].toInt() == m_currentPreset) return p.toMap()["name"].toString();
    return {};
}

void Controller::setCurrentPreset(int id, bool arriving)
{
    if (id == m_currentPreset && arriving == m_arrivalTimer.isActive() && !arriving) return;
    m_currentPreset = id;
    if (arriving) {
        m_tripPos.reset();
        m_tripTime.start();
        m_arrivalTimer.start();
    } else {
        m_arrivalTimer.stop();
    }
    emit currentPresetChanged();
}

void Controller::checkArrival()
{
    m_worker.postLatest("arrival", [this] {
        t2::GimbalPos p{};
        const bool ok = m_cam && m_cam->position(p);
        QMetaObject::invokeMethod(this, [this, p, ok] {
            if (!m_arrivalTimer.isActive()) return; // moved away meanwhile
            // Stopped between two looks: it's there. The first second is
            // left out, while it may not have started turning yet.
            const bool still =
                ok && m_tripPos && std::abs(p.pitch - m_tripPos->pitch) < 0.3 && std::abs(p.yaw - m_tripPos->yaw) < 0.3;
            if (ok) m_tripPos = p;
            if ((still && m_tripTime.elapsed() > 1000) || m_tripTime.elapsed() > 20000) {
                const int preset = m_currentPreset;
                resumeTracking();
                setCurrentPreset(preset); // still the one in use
            }
        });
    });
}

void Controller::goToPresetIndex(int index)
{
    if (index >= 0 && index < int(m_rawPresets.size())) goToPreset(m_rawPresets[index].id);
}

void Controller::movePreset(int id, int toIndex)
{
    QVariantList ids;
    for (const auto &p : m_rawPresets) ids << p.id;
    const int from = ids.indexOf(id);
    toIndex = std::clamp(toIndex, 0, int(ids.size()) - 1);
    if (from < 0 || from == toIndex) return;
    ids.move(from, toIndex);
    m_settings.setValue("presetOrder/" + (m_serial.isEmpty() ? QStringLiteral("camera") : m_serial), ids);
    buildPresetList(m_rawPresets);
}

void Controller::setStartupPreset(int id)
{
    // -1: straight ahead. Otherwise go to the preset, then save where the
    // camera is as its start position (the camera keeps one position).
    m_values["startupPreset"] = id;
    m_settings.setValue("settings/startupPreset", id);
    publish();
    if (id < 0) {
        startup("reset");
        emit notice(tr("The camera will start pointing straight ahead"));
        return;
    }
    leaveTracking();
    call("move", tr("the preset"), [id](Camera &c) { return c.goToPreset(id); });
    QTimer::singleShot(3000, this, [this] {
        call("startup", tr("the start position"), [](Camera &c) { return c.bootUseCurrent(); }, false);
    });
    for (const auto &p : m_rawPresets)
        if (p.id == id) emit notice(tr("The camera will start at “%1”").arg(QString::fromStdString(p.name)));
}

void Controller::renamePreset(int id, const QString &name)
{
    for (auto &p : m_rawPresets)
        if (p.id == id) p.name = name.toStdString();
    buildPresetList(m_rawPresets);
    const std::string n = name.toStdString();
    call("preset", tr("the preset name"), [id, n](Camera &c) { return c.renamePreset(id, n); }, false);
}

void Controller::deletePreset(int id)
{
    m_rawPresets.erase(
        std::remove_if(m_rawPresets.begin(), m_rawPresets.end(), [id](const t2::Preset &p) { return p.id == id; }),
        m_rawPresets.end());
    // Not left to the old answer for all presets: the slot's next one may be
    // saved by another app, and staying put is the calm choice.
    m_settings.setValue(presetFollowKey(id), false);
    if (id == m_currentPreset) setCurrentPreset(-1);
    buildPresetList(m_rawPresets);
    QFile::remove(thumbnailPath(id));
    call("preset", tr("deleting the preset"), [id](Camera &c) { return c.deletePreset(id); }, false);
    reloadPresets();
}

void Controller::zoneStart(const QString &action)
{
    if (action == "use-current") {
        call("zoneStart", tr("the area's starting position"), [](Camera &c) { return c.zoneStartUseCurrent(); }, false);
        emit notice(tr("Starting position saved"));
    } else if (action == "go") {
        leaveTracking();
        call("move", tr("the area's starting position"), [](Camera &c) { return c.zoneStartGo(); });
    } else if (action == "reset") {
        call("zoneStart", tr("the area's starting position"), [](Camera &c) { return c.zoneStartReset(); }, false);
    }
}

void Controller::resetZone()
{
    m_worker.post([this] {
        if (!m_cam) return;
        const bool ok = m_cam->resetZone();
        t2::Zone z;
        const bool got = m_cam->zone(z);
        QMetaObject::invokeMethod(this, [=, this] {
            if (!ok) emit errorOccurred(tr("The camera didn't reset the tracking area."));
            if (got)
                mergeFromCamera({{"zoneYawMin", double(z.yawMin)},
                                 {"zoneYawMax", double(z.yawMax)},
                                 {"zonePitchMin", double(z.pitchMin)},
                                 {"zonePitchMax", double(z.pitchMax)}},
                                false);
        });
    });
}

void Controller::startup(const QString &action)
{
    // Saving or resetting the start here means no preset is the start any
    // more, so the presets' Start badge goes too.
    auto noPreset = [this](int value) {
        if (m_values.value("startupPreset").toInt() == value) return;
        m_values["startupPreset"] = value;
        m_settings.setValue("settings/startupPreset", value);
        publish();
    };
    if (action == "use-current") {
        noPreset(-2);
        call("startup", tr("the start position"), [](Camera &c) { return c.bootUseCurrent(); }, false);
        emit notice(tr("Start position saved"));
    } else if (action == "go") {
        leaveTracking();
        call("move", tr("the start position"), [](Camera &c) { return c.bootGo(); });
    } else if (action == "reset") {
        noPreset(-1);
        call("startup", tr("the start position"), [](Camera &c) { return c.bootReset(); }, false);
    }
}

QStringList Controller::profiles() const
{
    QSettings s;
    s.beginGroup("profiles");
    QStringList names = s.childKeys();
    names.sort(Qt::CaseInsensitive);
    return names;
}

void Controller::saveProfile(const QString &name)
{
    if (name.trimmed().isEmpty()) return;
    QVariantMap snap;
    for (const auto &k : kProfileKeys) snap[k] = m_values.value(k);
    m_settings.setValue("profiles/" + name.trimmed(), snap);
    m_backupTimer.start();
    emit profilesChanged();
    emit notice(tr("Saved profile “%1”").arg(name.trimmed()));
}

void Controller::applyProfile(const QString &name)
{
    const QVariantMap snap = m_settings.value("profiles/" + name).toMap();
    if (snap.isEmpty()) return;
    snapshotForUndo(kProfileKeys, tr("Applied profile “%1”").arg(name));
    // Mode last, so framing doesn't switch tracking on when the profile has it off.
    for (const auto &k : kProfileKeys)
        if (k != "mode" && snap.contains(k)) set(k, snap.value(k));
    if (snap.contains("mode")) set("mode", snap.value("mode"));
    m_activeProfile = name;
    emit activeProfileChanged();
}

void Controller::deleteProfile(const QString &name)
{
    const QVariantMap data = m_settings.value("profiles/" + name).toMap();
    m_settings.remove("profiles/" + name);
    if (m_activeProfile == name) {
        m_activeProfile.clear();
        emit activeProfileChanged();
    }
    emit profilesChanged();
    m_undo.clear();
    m_undoProfile = name;
    m_undoProfileData = data;
    emit undoAvailable(tr("Deleted profile “%1”").arg(name));
}

bool Controller::exportProfiles(const QUrl &file)
{
    QJsonObject root;
    for (const auto &name : profiles())
        root.insert(name, QJsonObject::fromVariantMap(m_settings.value("profiles/" + name).toMap()));
    QFile f(file.toLocalFile());
    if (!f.open(QIODevice::WriteOnly | QIODevice::Truncate)) {
        emit errorOccurred(tr("Couldn't write %1").arg(f.fileName()));
        return false;
    }
    f.write(QJsonDocument(QJsonObject{{"gimbotProfiles", 1}, {"profiles", root}}).toJson());
    emit notice(tr("Exported %n profile(s)", nullptr, root.size()));
    return true;
}

int Controller::importProfiles(const QUrl &file)
{
    QFile f(file.toLocalFile());
    if (!f.open(QIODevice::ReadOnly)) {
        emit errorOccurred(tr("Couldn't read %1").arg(f.fileName()));
        return 0;
    }
    const auto doc = QJsonDocument::fromJson(f.readAll());
    const auto root = doc.object().value("profiles").toObject();
    if (root.isEmpty()) {
        emit errorOccurred(tr("That file doesn't contain any Gimbot profiles."));
        return 0;
    }
    int n = 0;
    for (auto it = root.begin(); it != root.end(); ++it) {
        QVariantMap snap;
        const auto obj = it.value().toObject().toVariantMap();
        for (const auto &k : kProfileKeys)
            if (obj.contains(k)) snap[k] = obj.value(k); // ignore anything unknown
        if (snap.isEmpty()) continue;
        m_settings.setValue("profiles/" + it.key(), snap);
        ++n;
    }
    emit profilesChanged();
    emit notice(tr("Imported %n profile(s)", nullptr, n));
    return n;
}
