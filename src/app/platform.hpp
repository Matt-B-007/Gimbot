// SPDX-License-Identifier: MIT
// Desktop integration: tray icon, system-wide shortcuts, autostart, crash
// detection, bug reports and the D-Bus interface used by gimbotctl.
// Uses KDE Frameworks when they were found at build time (GIMBOT_HAVE_KF6),
// and plain Qt otherwise.
#pragma once

#include <QCameraDevice>
#include <QCameraFormat>
#include <QDBusContext>
#include <QObject>
#include <QStringList>
#include <QWindow>
#include <QtQml/qqmlregistration.h>

class Controller;
class Updater;
class QMenu;
class QSystemTrayIcon;

class QQmlEngine;
class QJSEngine;

class Platform : public QObject
{
    Q_OBJECT
    // QML sees the app's single instance as `Platform` (see qmlsingletons.cpp).
    QML_NAMED_ELEMENT(Platform)
    QML_SINGLETON

public:
    static Platform *create(QQmlEngine *, QJSEngine *);

private:
    Q_PROPERTY(QString version READ version CONSTANT)
    Q_PROPERTY(QString sdkVersion READ sdkVersion CONSTANT)
    Q_PROPERTY(QString qtVersion READ qtVersion CONSTANT)
    Q_PROPERTY(QString system READ system CONSTANT)
    Q_PROPERTY(bool kdeIntegration READ kdeIntegration CONSTANT)
    // Plasma's "Animation speed" set to instant (reduced motion).
    Q_PROPERTY(bool reduceMotion READ reduceMotion CONSTANT)
    Q_PROPERTY(bool trayAvailable READ trayAvailable NOTIFY trayChanged)
    Q_PROPERTY(bool startHidden READ startHidden CONSTANT) // started with --hidden
    Q_PROPERTY(QString trayState READ trayState NOTIFY trayChanged)
    Q_PROPERTY(bool issuesConfigured READ issuesConfigured CONSTANT)
    Q_PROPERTY(QString lastReport READ lastReport NOTIFY reportSaved)
    Q_PROPERTY(bool repoPublic READ repoPublic CONSTANT)
    Q_PROPERTY(QString repoUrl READ repoUrl CONSTANT)
    Q_PROPERTY(bool previousSessionCrashed READ previousSessionCrashed NOTIFY crashChanged)
    Q_PROPERTY(QString logFile READ logFile CONSTANT)
    // The OBSBOT SDK zip kept in Gimbot's folder, and a newer one found in Downloads.
    Q_PROPERTY(QString sdkFolder READ sdkFolder CONSTANT)
    Q_PROPERTY(QString savedSdk READ savedSdk NOTIFY sdkChanged)
    Q_PROPERTY(QString newSdkPath READ newSdkPath NOTIFY sdkChanged)
    Q_PROPERTY(QString newSdkVersion READ newSdkVersion NOTIFY sdkChanged)
    // Whether the preview can read the video itself, for the lower frame rates.
    Q_PROPERTY(bool directVideoAvailable READ directVideoAvailable CONSTANT)
    // True while the computer is going to sleep and for a moment after it
    // wakes, so the preview lets go of the camera and starts afresh.
    Q_PROPERTY(bool systemSleeping READ systemSleeping NOTIFY systemSleepingChanged)
    // How the preview gets its video right now, for About and bug reports:
    // set by the preview ("Qt, 1080p · 60 fps", "direct, 1080p · 30 fps MJPEG"…).
    Q_PROPERTY(QString previewMethod READ previewMethod WRITE setPreviewMethod NOTIFY previewMethodChanged)

public:
    Platform(Controller *cam, Updater *updater, const QString &repo, QObject *parent = nullptr);
    ~Platform() override;

    QString version() const;
    QString sdkVersion() const;
    QString qtVersion() const;
    QString system() const;
    bool kdeIntegration() const;
    bool trayAvailable() const { return m_trayAvailable; }
    bool startHidden() const { return m_startHidden; }
    void setStartHidden(bool on) { m_startHidden = on; }
    bool reduceMotion() const;
    // For `gimbot --report` without a running copy: use the log file, which
    // has the earlier sessions, instead of this run's lines.
    void setReportFromFile(bool on) { m_reportFromFile = on; }
    QString trayState() const { return m_trayState; }
    bool issuesConfigured() const { return !m_repo.isEmpty(); }
    QString lastReport() const { return m_lastReport; }
    bool repoPublic() const;
    QString repoUrl() const;
    bool previousSessionCrashed() const { return m_crashed; }
    QString logFile() const;
    QString sdkFolder() const;
    QString savedSdk() const;
    QString newSdkPath() const { return m_newSdkPath; }
    QString newSdkVersion() const { return m_newSdkVersion; }
    bool directVideoAvailable() const;
    bool systemSleeping() const { return m_systemSleeping; }
    QString previewMethod() const { return m_previewMethod; }
    void setPreviewMethod(const QString &v);

    // "libdev_v2.1.0_8.zip" -> "2.1.0_8"; compare like versions.
    static QString sdkVersionOf(const QString &fileName);
    static int compareSdk(const QString &a, const QString &b);

    void setupTray();
    void setupShortcuts();
    void markRunning();
    void markCleanExit();
    void applyAutostart(bool on);

    Q_INVOKABLE QString diagnostics(bool includeSerial = false) const;
    Q_INVOKABLE void copyToClipboard(const QString &text);
    // The full report (summary, description, details and log), redacted.
    Q_INVOKABLE QString reportText(const QString &title, const QString &description, bool includeSerial) const;
    // Saves it to Downloads (or home); returns the path, or "" on failure.
    Q_INVOKABLE QString saveReport(const QString &title, const QString &description, bool includeSerial);
    Q_INVOKABLE void showSavedReport();
    Q_INVOKABLE bool openIssue(const QString &title, const QString &description, bool includeSerial);
    Q_INVOKABLE void openLogFolder();
    Q_INVOKABLE void openUrl(const QString &url);
    Q_INVOKABLE void dismissCrash();
    // Look in Downloads for an SDK newer than the one Gimbot uses.
    Q_INVOKABLE void checkForNewSdk();
    // Move an SDK zip (path or file:// URL) into Gimbot's folder, replacing
    // the older one. Returns false (with an error notice) if it isn't an SDK.
    Q_INVOKABLE bool adoptSdk(const QString &pathOrUrl);
    Q_INVOKABLE void openSdkFolder();
    // Before the tray remote is shown: puts it by the tray. False where only
    // the desktop decides where windows go, so it's an ordinary window there.
    Q_INVOKABLE bool placeRemote(QWindow *remote, int trayX, int trayY) const;
    // The sharpest smooth video format for the preview (see previewformat.hpp).
    // choice: "" for Auto, or a size and rate such as "1920x1080@60".
    Q_INVOKABLE QCameraFormat previewFormat(const QCameraDevice &device, int targetHeight, const QString &choice) const;
    // The quality menu's rows: one per size, with every frame rate the camera
    // lists for it: [{width, height, label, shape, note, top, rates}]. top is
    // the rate Qt runs it at; the others are read directly (directvideo.hpp).
    Q_INVOKABLE QVariantList previewRows(const QCameraDevice &device) const;
    Q_INVOKABLE QVariantList simulatedPreviewRows() const;
    // Which other app has the camera's video open (the preview can't have it
    // then): {app, name, obs}, or empty if none can be seen. devicePath
    // "/dev/videoN", or empty for any camera.
    Q_INVOKABLE QVariantMap cameraUser(const QString &devicePath) const;
    // The device file ("/dev/video0") for reading the video directly.
    Q_INVOKABLE QString devicePath(const QCameraDevice &device) const { return QString::fromUtf8(device.id()); }
    // "1080p · 60 fps", "4K · 30 fps", "1280×800 · 30 fps"…
    Q_INVOKABLE QString formatLabel(int width, int height, int fps) const;

signals:
    void showRequested();
    // The tray icon was clicked at this point on the screen (-1, -1: not
    // known), and it's set to open the small remote.
    void remoteRequested(int x, int y);
    void pageRequested(const QString &page);
    void quitRequested();
    void trayChanged();
    void crashChanged();
    void reportSaved();
    void sdkChanged();
    void notice(const QString &message);
    void error(const QString &message);
    void previewMethodChanged();
    void systemSleepingChanged();

protected:
    bool eventFilter(QObject *watched, QEvent *event) override;

private:
    void rebuildMenu();
    void trayClicked(const QPoint &pos);
    void updateTrayState();
    QString redactText(const QString &text, bool includeSerial) const;

    Controller *m_cam;
    Updater *m_updater;
    QString m_repo;
    QMenu *m_menu = nullptr;
    QObject *m_tray = nullptr; // KStatusNotifierItem or QSystemTrayIcon
    bool m_trayAvailable = false;
    bool m_menuOwnedByTray = false;
    bool m_crashed = false;
    bool m_problem = false; // the camera reported an error in the last minute
    QString m_trayState;
    QString m_lastReport;
    bool m_startHidden = false;
    bool m_reportFromFile = false;
    QString m_newSdkPath, m_newSdkVersion;
    QString m_previewMethod;
    bool m_systemSleeping = false;
    QTimer *m_wakeTimer = nullptr;
    Q_SLOT void onPrepareForSleep(bool sleeping);
};

// Exposed on the session bus as io.github.Matt_B_007.Gimbot at /Gimbot.
class DBusService : public QObject, protected QDBusContext
{
    Q_OBJECT
    Q_CLASSINFO("D-Bus Interface", "io.github.Matt_B_007.Gimbot1")
public:
    DBusService(Controller *cam, Platform *platform, QObject *parent = nullptr);

public slots:
    Q_SCRIPTABLE void Activate();
    Q_SCRIPTABLE int Run(const QStringList &args, QString &output);
    Q_SCRIPTABLE QString SaveReport();

private:
    Controller *m_cam;
    Platform *m_platform;
};
