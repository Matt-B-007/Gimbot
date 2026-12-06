// SPDX-License-Identifier: MIT
// Reads the camera's video directly (Linux V4L2), for preview frame rates Qt
// can't ask for.
//
// Qt's camera runs each size at the top of its frame-rate range, so 1080p is
// always 60 fps. The camera itself lists 60, 30, 25, 24, 20 and 15 fps for
// it, and this asks for exactly the chosen one. It's only used for those
// lower rates: Auto and each size's top rate still go through Qt. If it
// fails, the preview falls back to Qt at that size's top rate.
//
// The frames go into the same VideoOutput as Qt's, through its videoSink.
#pragma once

#include <QObject>
#include <QPointer>
#include <QSize>
#include <QString>
#include <QVideoSink>
#include <QtQml/qqmlregistration.h>

#include <atomic>
#include <thread>
#include <vector>

namespace directvideo {

// One pixel format and size the camera offers, with every frame rate it
// lists for it (fastest first).
struct Mode {
    quint32 fourcc = 0; // V4L2 pixel format: MJPG or YUYV (the ones Gimbot can show)
    int width = 0, height = 0;
    std::vector<int> rates;
};

// What the camera at path offers (empty if it can't be opened, or not Linux).
std::vector<Mode> modes(const QString &path);

// Whether this system can read video directly at all.
bool available();

} // namespace directvideo

class DirectVideo : public QObject
{
    Q_OBJECT
    QML_ELEMENT
    Q_PROPERTY(QString device READ device WRITE setDevice NOTIFY configChanged)
    Q_PROPERTY(int frameWidth READ frameWidth WRITE setFrameWidth NOTIFY configChanged)
    Q_PROPERTY(int frameHeight READ frameHeight WRITE setFrameHeight NOTIFY configChanged)
    Q_PROPERTY(int fps READ fps WRITE setFps NOTIFY configChanged)
    // The window's height in pixels: big MJPEG frames are shrunk while decoding.
    Q_PROPERTY(int targetHeight READ targetHeight WRITE setTargetHeight NOTIFY configChanged)
    Q_PROPERTY(bool active READ active WRITE setActive NOTIFY configChanged)
    Q_PROPERTY(QVideoSink *videoSink READ videoSink WRITE setVideoSink NOTIFY configChanged)
    // True once frames are arriving.
    Q_PROPERTY(bool running READ running NOTIFY runningChanged)
    Q_PROPERTY(QSize size READ size NOTIFY runningChanged) // what the camera agreed to
    Q_PROPERTY(double actualFps READ actualFps NOTIFY runningChanged)
    Q_PROPERTY(QString pixelFormat READ pixelFormat NOTIFY runningChanged) // "MJPEG" or "YUYV"

public:
    explicit DirectVideo(QObject *parent = nullptr);
    ~DirectVideo() override;

    QString device() const { return m_device; }
    void setDevice(const QString &v);
    int frameWidth() const { return m_width; }
    void setFrameWidth(int v);
    int frameHeight() const { return m_height; }
    void setFrameHeight(int v);
    int fps() const { return m_fps; }
    void setFps(int v);
    int targetHeight() const { return m_target.load(); }
    void setTargetHeight(int v);
    bool active() const { return m_active; }
    void setActive(bool v);
    QVideoSink *videoSink() const { return m_sink; }
    void setVideoSink(QVideoSink *v);

    bool running() const { return m_running; }
    QSize size() const { return m_size; }
    double actualFps() const { return m_actualFps; }
    QString pixelFormat() const { return m_pixelFormat; }

signals:
    void configChanged();
    void runningChanged();
    // It couldn't start or stopped working; the preview falls back to Qt.
    void failed(const QString &message);

private:
    void scheduleRestart();
    void restart();
    void stopThread();
    void run(QString device, int width, int height, int fps, int generation);
    // One try; true means the camera was busy and it's worth trying again.
    bool runAttempt(const QString &device, int width, int height, int fps, int generation, bool mayRetry);
    // Called on the reader thread; hop to this object's thread.
    // Each start has a number, so news from a reader that was already
    // replaced is ignored.
    void reportStarted(int generation, QSize size, double fps, const QString &format);
    void reportFailed(int generation, const QString &message);

    QString m_device;
    int m_width = 0, m_height = 0, m_fps = 0;
    std::atomic<int> m_target{720};
    bool m_active = false;
    QPointer<QVideoSink> m_sink;
    bool m_restartQueued = false;
    int m_generation = 0;

    std::thread m_thread;
    std::atomic<bool> m_stop{false};
    std::atomic<bool> m_framePending{false}; // a frame is on its way to the screen: drop newer ones meanwhile

    bool m_running = false;
    QSize m_size;
    double m_actualFps = 0;
    QString m_pixelFormat;
};
