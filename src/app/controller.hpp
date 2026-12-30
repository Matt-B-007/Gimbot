// SPDX-License-Identifier: MIT
// The bridge between the interface and the camera.
//
// Every setting lives in one map, `values`, keyed by name ("hdr", "zoom",
// "zoneYawMin", ...). QML reads `cam.values.hdr` and writes with
// `cam.set("hdr", true)`. Changes show immediately, are sent to the camera on
// the worker thread, and are then confirmed or corrected by the status the
// camera pushes back. App preferences in the same map are saved to disk.
#pragma once

#include "camera.hpp"
#include "worker.hpp"

#include <QElapsedTimer>
#include <QHash>
#include <QObject>
#include <QPointF>
#include <QQmlPropertyMap>
#include <QSettings>
#include <QTimer>
#include <QUrl>
#include <QVariant>
#include <QtQml/qqmlregistration.h>

#include <atomic>
#include <functional>
#include <memory>
#include <optional>

class QQmlEngine;
class QJSEngine;

class Controller : public QObject
{
    Q_OBJECT
    // QML sees the app's single instance as `Cam` (see qmlsingletons.cpp).
    QML_NAMED_ELEMENT(Cam)
    QML_SINGLETON

public:
    static Controller *create(QQmlEngine *, QJSEngine *);

private:
    Q_PROPERTY(bool connected READ connected NOTIFY connectedChanged)
    Q_PROPERTY(bool usbAvailable READ usbAvailable NOTIFY deviceChanged)
    Q_PROPERTY(bool simulated READ simulated CONSTANT)
    Q_PROPERTY(QString model READ model NOTIFY deviceChanged)
    Q_PROPERTY(QString serial READ serial NOTIFY deviceChanged)
    Q_PROPERTY(QString firmware READ firmware NOTIFY deviceChanged)
    // Every setting, for QML: Cam.values.brightness and so on. Each setting
    // has its own change signal, so a binding updates only when its own
    // setting changes, not when any does (it's a QQmlPropertyMap; typed as
    // var so the QML linter doesn't expect fixed members). Read-only from QML:
    // change settings with set(). C++ uses values() instead.
    Q_PROPERTY(QVariant values READ valuesForQml CONSTANT)
    Q_PROPERTY(QVariantMap ranges READ ranges NOTIFY rangesChanged)
    Q_PROPERTY(QVariantList presets READ presets NOTIFY presetsChanged)
    Q_PROPERTY(int maxPresets READ maxPresets CONSTANT)
    // Where the camera points, as seen in the preview: up and right positive.
    Q_PROPERTY(double pan READ pan NOTIFY positionChanged)
    Q_PROPERTY(double tilt READ tilt NOTIFY positionChanged)
    // The same in the SDK's frame (for the tracking-area editor).
    Q_PROPERTY(double rawYaw READ rawYaw NOTIFY positionChanged)
    Q_PROPERTY(double rawPitch READ rawPitch NOTIFY positionChanged)
    Q_PROPERTY(bool trackingPaused READ trackingPaused NOTIFY trackingPausedChanged)
    // The preset you last went to, until you move the camera or change
    // tracking yourself: its id (-1: none) and name.
    Q_PROPERTY(int currentPreset READ currentPreset NOTIFY currentPresetChanged)
    Q_PROPERTY(QString currentPresetName READ currentPresetName NOTIFY currentPresetChanged)
    // On the way to a "Follow me" preset: tracking starts once it's there.
    Q_PROPERTY(bool presetArriving READ presetArriving NOTIFY currentPresetChanged)
    // How fast the camera is being steered by hand right now, in degrees per
    // second (0 when it isn't): the aim pad, arrow keys or dragging the picture.
    Q_PROPERTY(double moveSpeed READ moveSpeed NOTIFY moveSpeedChanged)
    // How fast steering would move it now, in degrees per second: the Steering
    // speed, slowed by the zoom and held to what this camera can do.
    Q_PROPERTY(double steeringSpeed READ steeringSpeed NOTIFY valuesChanged)
    // The fastest this camera really turns when steered (see checkSpeed()).
    Q_PROPERTY(double maxSpeed READ maxSpeed NOTIFY valuesChanged)
    // True while checkSpeed() is timing the camera.
    Q_PROPERTY(bool checkingSpeed READ checkingSpeed NOTIFY checkingSpeedChanged)
    Q_PROPERTY(QString activeProfile READ activeProfile NOTIFY activeProfileChanged)
    Q_PROPERTY(bool livePosition READ livePosition WRITE setLivePosition NOTIFY livePositionChanged)
    Q_PROPERTY(QStringList profiles READ profiles NOTIFY profilesChanged)
    Q_PROPERTY(QStringList shutterLabels READ shutterLabels CONSTANT)

public:
    explicit Controller(bool simulated, QObject *parent = nullptr);
    ~Controller() override;

    void start();

    bool connected() const { return m_connected; }
    bool usbAvailable() const { return m_usbAvailable; }
    bool simulated() const { return m_simulated; }
    QString model() const { return m_model; }
    QString serial() const { return m_serial; }
    QString firmware() const { return m_firmware; }
    QVariantMap values() const { return m_values; }
    QVariant valuesForQml() const;
    QVariantMap ranges() const { return m_ranges; }
    QVariantList presets() const { return m_presets; }
    int maxPresets() const { return 3; }
    double pan() const;
    double tilt() const;
    double rawYaw() const { return m_yaw; }
    double rawPitch() const { return m_pitch; }
    bool trackingPaused() const { return m_trackingPaused; }
    int currentPreset() const { return m_currentPreset; }
    QString currentPresetName() const;
    bool presetArriving() const { return m_arrivalTimer.isActive(); }
    QString activeProfile() const { return m_activeProfile; }
    bool livePosition() const { return m_livePosition; }
    void setLivePosition(bool on);
    QStringList profiles() const;
    QStringList shutterLabels() const;

    // Change a setting.
    Q_INVOKABLE void set(const QString &key, const QVariant &value);
    Q_INVOKABLE QVariant get(const QString &key) const { return m_values.value(key); }

    // Gimbal, in screen directions (up and right positive). Every way of
    // steering moves at one speed, the Steering speed (gimbalSpeed), in the
    // direction given; a length under 1 goes that much slower (the direction
    // check uses it). fine: a quarter of the speed (Shift held). Zoomed in,
    // it slows so the picture moves at the same pace.
    Q_INVOKABLE void move(double tilt, double pan, bool fine = false);
    // Move briefly in one direction (for the direction check).
    Q_INVOKABLE void nudge(double tilt, double pan);
    Q_INVOKABLE void stopMove();
    Q_INVOKABLE void recenter();
    Q_INVOKABLE void aimAt(double x, double y);            // point in the preview, 0..1
    Q_INVOKABLE void aimAbsolute(double pan, double tilt); // degrees, screen frame
    // Between the picture (x, y 0..1, may be outside) and the camera's own
    // angles (SDK frame, as the zone uses), from where it points now.
    Q_INVOKABLE QVariantMap anglesFromPicture(double x, double y) const; // {yaw, pitch}
    // Sets the tracking area from a box drawn on the picture (0..1, any two
    // opposite corners). Edges past the camera's reach are held at its limits.
    // The four flags say which of the box's sides to use; the others stay
    // as they are (a side outside the picture can't be read back exactly).
    Q_INVOKABLE void setZoneFromPicture(double x1, double y1, double x2, double y2, bool left = true, bool top = true,
                                        bool right = true, bool bottom = true);
    // Sets all four edges (camera angles), in an order that never gives the
    // camera an inside-out area on the way.
    Q_INVOKABLE void setZoneEdges(double yawMin, double yawMax, double pitchMin, double pitchMax);
    Q_INVOKABLE QPointF pictureFromAngles(double yaw, double pitch) const;
    // SDK yaw <-> degrees towards the picture's right (mirroring included).
    Q_INVOKABLE double screenFromYaw(double yaw) const;
    Q_INVOKABLE double yawFromScreen(double right) const;
    // Start moving the way the pad's knob points (screen frame), or stop in
    // its dead zone.
    Q_INVOKABLE void movePad(double dx, double dy, double radius, bool fine = false);
    // Times a short turn of the camera to learn how its real speed compares
    // with what Gimbot asks for, and saves the correction (speedScale), so
    // the speeds Gimbot shows are true. Takes about 10 s; the camera turns.
    // Any other move, or cancelSpeedCheck(), ends it early.
    Q_INVOKABLE void checkSpeed();
    Q_INVOKABLE void cancelSpeedCheck();
    // Speed in degrees per second for a Preset speed setting (0 Fast .. 3
    // Cinematic); 0 means the camera's own top speed.
    Q_INVOKABLE double glideSpeedFor(int level) const;
    // About how many seconds the camera takes to glide to a preset at the
    // current Preset speed; -1 when it moves at the camera's top speed.
    Q_INVOKABLE double glideSeconds(int presetId) const;
    double moveSpeed() const { return m_moveSpeed; }
    double steeringSpeed() const;
    double maxSpeed() const;
    // A speed as shown: whole degrees, with a decimal under 10 so a slow
    // move doesn't read 0.
    Q_INVOKABLE static double shownSpeed(double v);
    bool checkingSpeed() const { return m_checkingSpeed; }
    // The fastest it steers, in degrees per second: the camera's tilt limit,
    // so a diagonal keeps its angle.
    static constexpr int kMaxSteer = 90;
    Q_INVOKABLE void zoomBy(int delta);

    // Tracking on/off. Turning it on returns to the last mode used.
    Q_INVOKABLE void toggleTracking();
    Q_INVOKABLE void setTracking(bool on);
    Q_INVOKABLE void resumeTracking();

    // Undo the last reset, profile change or profile deletion.
    Q_INVOKABLE void undo();
    Q_INVOKABLE void resetTracking();

    // Presets. savePreset returns the slot used, or -1 if all are full.
    // follow: what the camera does there, follow you or stay put. Gimbot keeps
    // that itself; the camera only stores where a preset points.
    Q_INVOKABLE int savePreset(const QString &name, bool follow = false);
    Q_INVOKABLE void setPresetFollow(int id, bool follow);
    Q_INVOKABLE void updatePreset(int id);
    Q_INVOKABLE void goToPreset(int id);
    Q_INVOKABLE void goToPresetIndex(int index);
    Q_INVOKABLE void renamePreset(int id, const QString &name);
    // Move a preset to a new place on the strip (display order only).
    Q_INVOKABLE void movePreset(int id, int toIndex);
    // Where the camera points when it turns on: -1 straight ahead, or a preset.
    Q_INVOKABLE void setStartupPreset(int id);
    Q_INVOKABLE void deletePreset(int id);
    Q_INVOKABLE QString thumbnailPath(int id) const;
    Q_INVOKABLE void thumbnailSaved(int id);

    // One-shot camera actions.
    Q_INVOKABLE void zoneStart(const QString &action); // "use-current", "go", "reset"
    Q_INVOKABLE void resetZone();
    Q_INVOKABLE void startup(const QString &action); // "use-current", "go", "reset"
    Q_INVOKABLE void resetImage();
    Q_INVOKABLE void factoryReset();

    // Profiles: named snapshots of camera settings.
    Q_INVOKABLE void saveProfile(const QString &name);
    Q_INVOKABLE void applyProfile(const QString &name);
    Q_INVOKABLE void deleteProfile(const QString &name);
    Q_INVOKABLE bool exportProfiles(const QUrl &file);
    Q_INVOKABLE int importProfiles(const QUrl &file);

    // For the D-Bus interface: run a gimbotctl command on the worker thread.
    void runCommand(const QStringList &args, std::function<void(int, QString)> reply);

signals:
    void connectedChanged();
    void deviceChanged();
    void valuesChanged();
    void rangesChanged();
    void presetsChanged();
    void positionChanged();
    void livePositionChanged();
    void profilesChanged();
    void trackingPausedChanged();
    void currentPresetChanged();
    void moveSpeedChanged();
    void checkingSpeedChanged();
    // checkSpeed() finished: ok, and a sentence saying what it found.
    void speedChecked(bool ok, const QString &message);
    void activeProfileChanged();
    void errorOccurred(const QString &message);
    // Something was changed that can be undone with undo().
    void undoAvailable(const QString &message);
    void notice(const QString &message);
    // A setting handled by the app itself changed (autostart, logging, ...).
    void appSettingChanged(const QString &key, const QVariant &value);

private:
    using Apply = std::function<bool(t2::Camera &, const QVariantMap &)>;
    enum class Kind { Status, Read, Pushed, App };
    struct Setting {
        Kind kind;
        QVariant def;
        QString label;
        Apply apply; // null for app-only settings
    };

    void defineSettings();
    void def(const QString &key, Kind kind, const QVariant &def, const QString &label, Apply apply = {});
    void sendToCamera(const QString &key);
    void touch(const QString &key);
    bool held(const QString &key) const;
    void applyStatus(const t2::Status &s);
    void mergeFromCamera(const QVariantMap &v, bool includeBootMode);
    QVariantMap gatherAll(t2::Camera &cam) const; // worker thread
    void onHotplug(const QString &serial, bool connected);
    void tryOpen(const QString &serial);
    void reloadPresets();
    void buildPresetList(const std::vector<t2::Preset> &list);
    void leaveTracking();
    t2::axis::Orientation orientation() const;
    float glide() const;
    void setPaused(bool on);
    void snapshotForUndo(const QStringList &keys, const QString &message);
    void call(const QString &key, const QString &what, std::function<bool(t2::Camera &)> fn, bool latest = true);
    void pollPosition();

    Worker m_worker;
    std::unique_ptr<t2::Camera> m_cam; // touched only on the worker thread
    QSettings m_settings;
    QTimer m_positionTimer;
    QTimer m_guideLightTimer;

    const bool m_simulated;
    bool m_usbAvailable = true;
    bool m_connected = false;
    bool m_opening = false;
    bool m_livePosition = false;
    bool m_positionPending = false;
    QString m_model, m_serial, m_firmware;
    double m_yaw = 0, m_pitch = 0; // SDK frame
    double m_moveSpeed = 0;
    void setMoveSpeed(double v);
    // The last steering command sent (SDK frame, as sent), so the same one
    // isn't sent again for every pixel the mouse moves.
    double m_sentPitch = 0, m_sentYaw = 0;
    bool m_checkingSpeed = false;
    std::atomic<bool> m_cancelCheck{false}; // read on the worker thread
    double speedScale() const;              // measured, or 1
    // Degrees per second as the camera should be told: corrected by the
    // measured speedScale, at most what it accepts.
    double toCamera(double degPerSec) const;
    bool m_trackingPaused = false;
    bool m_internalSet = false; // set() called by the app itself, not the user
    QString m_activeProfile;
    QTimer m_resumeTimer;
    // Tracking after a "Follow me" preset waits until the camera has stopped there.
    int m_currentPreset = -1;
    void setCurrentPreset(int id, bool arriving = false);
    QString presetFollowKey(int id) const;
    bool presetFollows(int id) const;
    QTimer m_arrivalTimer;
    QElapsedTimer m_tripTime;
    std::optional<t2::GimbalPos> m_tripPos; // where it was at the last look
    void checkArrival();
    QTimer m_backupTimer;
    QVariantMap m_undo;    // settings to restore
    QString m_undoProfile; // deleted profile to restore
    QVariantMap m_undoProfileData;

    QHash<QString, Setting> m_table;
    QVariantMap m_values;
    QQmlPropertyMap *m_qmlValues = nullptr; // m_values, setting by setting, for QML
    // Copies the settings that changed into m_qmlValues, then announces it.
    void publish();
    QVariantMap m_ranges;
    double zoomMaxNow() const;
    QHash<QString, QElapsedTimer> m_touched;

    std::vector<t2::Preset> m_rawPresets;
    QVariantList m_presets;
    QHash<int, int> m_thumbRev;
};
