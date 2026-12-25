// SPDX-License-Identifier: MIT
#include "directvideo.hpp"

#include "framedecode.hpp"

#include <QDebug>
#include <QElapsedTimer>
#include <QMetaObject>
#include <QVideoFrame>
#include <QVideoFrameFormat>

#include <algorithm>
#include <cerrno>
#include <chrono>
#include <cstring>

#ifdef __linux__
#include <fcntl.h>
#include <linux/videodev2.h>
#include <poll.h>
#include <sys/ioctl.h>
#include <sys/mman.h>
#include <unistd.h>
#endif

namespace directvideo {

#ifdef __linux__
namespace {

int xioctl(int fd, unsigned long request, void *arg)
{
    int r;
    do r = ioctl(fd, request, arg);
    while (r == -1 && errno == EINTR);
    return r;
}

// The rates a size offers. Cameras usually list them one by one; a few give
// a range instead, which becomes the usual rates inside it.
std::vector<int> ratesOf(int fd, quint32 fourcc, int w, int h)
{
    std::vector<int> rates;
    v4l2_frmivalenum iv{};
    iv.pixel_format = fourcc;
    iv.width = quint32(w);
    iv.height = quint32(h);
    for (iv.index = 0; xioctl(fd, VIDIOC_ENUM_FRAMEINTERVALS, &iv) == 0; ++iv.index) {
        if (iv.type == V4L2_FRMIVAL_TYPE_DISCRETE) {
            if (iv.discrete.numerator == 0) continue;
            rates.push_back(int(double(iv.discrete.denominator) / iv.discrete.numerator + 0.5));
        } else {
            const auto &s = iv.stepwise;
            if (s.min.numerator == 0 || s.max.numerator == 0) break;
            const double fast = double(s.min.denominator) / s.min.numerator;
            const double slow = double(s.max.denominator) / s.max.numerator;
            for (int r : {60, 50, 30, 25, 24, 20, 15, 10, 5})
                if (r <= fast + 0.5 && r >= slow - 0.5) rates.push_back(r);
            break;
        }
    }
    std::sort(rates.begin(), rates.end(), std::greater<int>());
    rates.erase(std::unique(rates.begin(), rates.end()), rates.end());
    return rates;
}

std::vector<Mode> modesOf(int fd)
{
    std::vector<Mode> out;
    v4l2_fmtdesc fd_{};
    fd_.type = V4L2_BUF_TYPE_VIDEO_CAPTURE;
    for (fd_.index = 0; xioctl(fd, VIDIOC_ENUM_FMT, &fd_) == 0; ++fd_.index) {
        if (fd_.pixelformat != V4L2_PIX_FMT_MJPEG && fd_.pixelformat != V4L2_PIX_FMT_YUYV) continue;
        v4l2_frmsizeenum fs{};
        fs.pixel_format = fd_.pixelformat;
        for (fs.index = 0; xioctl(fd, VIDIOC_ENUM_FRAMESIZES, &fs) == 0; ++fs.index) {
            if (fs.type != V4L2_FRMSIZE_TYPE_DISCRETE) break; // webcams list sizes one by one
            Mode m{fd_.pixelformat, int(fs.discrete.width), int(fs.discrete.height), {}};
            m.rates = ratesOf(fd, m.fourcc, m.width, m.height);
            if (!m.rates.empty()) out.push_back(std::move(m));
        }
    }
    return out;
}

QString fourccName(quint32 f)
{
    return f == V4L2_PIX_FMT_MJPEG  ? QStringLiteral("MJPEG")
           : f == V4L2_PIX_FMT_YUYV ? QStringLiteral("YUYV")
                                    : QStringLiteral("?");
}

// Closes the device and frees its buffers however the reader leaves.
struct Device {
    int fd = -1;
    struct Buffer {
        void *start = MAP_FAILED;
        size_t length = 0;
    };
    std::vector<Buffer> buffers;
    bool streaming = false;
    ~Device()
    {
        if (fd < 0) return;
        if (streaming) {
            v4l2_buf_type t = V4L2_BUF_TYPE_VIDEO_CAPTURE;
            xioctl(fd, VIDIOC_STREAMOFF, &t);
        }
        for (auto &b : buffers)
            if (b.start != MAP_FAILED) munmap(b.start, b.length);
        if (!buffers.empty()) {
            v4l2_requestbuffers rb{};
            rb.count = 0;
            rb.type = V4L2_BUF_TYPE_VIDEO_CAPTURE;
            rb.memory = V4L2_MEMORY_MMAP;
            xioctl(fd, VIDIOC_REQBUFS, &rb);
        }
        ::close(fd);
    }
};

} // namespace

std::vector<Mode> modes(const QString &path)
{
    if (!path.startsWith(QLatin1String("/dev/video"))) return {};
    const int fd = ::open(path.toLocal8Bit().constData(), O_RDWR | O_NONBLOCK | O_CLOEXEC);
    if (fd < 0) return {};
    auto out = modesOf(fd);
    ::close(fd);
    return out;
}

bool available()
{
    return true;
}
#else
std::vector<Mode> modes(const QString &)
{
    return {};
}
bool available()
{
    return false;
}
#endif

} // namespace directvideo

DirectVideo::DirectVideo(QObject *parent) : QObject(parent)
{}

DirectVideo::~DirectVideo()
{
    stopThread();
}

void DirectVideo::setDevice(const QString &v)
{
    if (v == m_device) return;
    m_device = v;
    emit configChanged();
    scheduleRestart();
}

void DirectVideo::setFrameWidth(int v)
{
    if (v == m_width) return;
    m_width = v;
    emit configChanged();
    scheduleRestart();
}

void DirectVideo::setFrameHeight(int v)
{
    if (v == m_height) return;
    m_height = v;
    emit configChanged();
    scheduleRestart();
}

void DirectVideo::setFps(int v)
{
    if (v == m_fps) return;
    m_fps = v;
    emit configChanged();
    scheduleRestart();
}

void DirectVideo::setTargetHeight(int v)
{
    if (v == m_target.load()) return;
    m_target = v; // read by the reader for each frame: no restart
    emit configChanged();
}

void DirectVideo::setActive(bool v)
{
    if (v == m_active) return;
    m_active = v;
    emit configChanged();
    scheduleRestart();
}

void DirectVideo::setVideoSink(QVideoSink *v)
{
    if (v == m_sink) return;
    m_sink = v;
    emit configChanged();
}

void DirectVideo::scheduleRestart()
{
    // Several properties change together when a choice is made: start once.
    if (m_restartQueued) return;
    m_restartQueued = true;
    QMetaObject::invokeMethod(
        this,
        [this] {
            m_restartQueued = false;
            restart();
        },
        Qt::QueuedConnection);
}

void DirectVideo::stopThread()
{
    if (!m_thread.joinable()) return;
    m_stop = true;
    m_thread.join(); // the reader checks m_stop at least every 200 ms
    m_stop = false;
}

void DirectVideo::restart()
{
    stopThread();
    ++m_generation; // anything still queued from the old reader is ignored
    if (m_running) {
        m_running = false;
        emit runningChanged();
    }
    if (!m_active || m_device.isEmpty() || m_width <= 0 || m_height <= 0 || m_fps <= 0) return;
    if (!directvideo::available()) {
        emit failed(tr("Reading the video directly isn't possible on this system"));
        return;
    }
    m_framePending = false;
    m_thread = std::thread(&DirectVideo::run, this, m_device, m_width, m_height, m_fps, m_generation);
}

void DirectVideo::reportStarted(int generation, QSize size, double fps, const QString &format)
{
    QMetaObject::invokeMethod(
        this,
        [this, generation, size, fps, format] {
            if (generation != m_generation) return;
            m_size = size;
            m_actualFps = fps;
            m_pixelFormat = format;
            m_running = true;
            emit runningChanged();
        },
        Qt::QueuedConnection);
}

void DirectVideo::reportFailed(int generation, const QString &message)
{
    QMetaObject::invokeMethod(
        this,
        [this, generation, message] {
            if (generation != m_generation) return;
            qWarning().noquote() << "Preview: reading the video directly failed:" << message;
            if (m_running) {
                m_running = false;
                emit runningChanged();
            }
            emit failed(message);
        },
        Qt::QueuedConnection);
}

#ifdef __linux__
void DirectVideo::run(QString device, int width, int height, int fps, int generation)
{
    // Right after Qt's camera lets go, the device can still be busy for a
    // moment: try again for up to two seconds before giving up.
    for (int attempt = 0; runAttempt(device, width, height, fps, generation, attempt < 13); ++attempt) {
        for (int i = 0; i < 3 && !m_stop.load(); ++i) std::this_thread::sleep_for(std::chrono::milliseconds(50));
        if (m_stop.load()) return;
    }
}

bool DirectVideo::runAttempt(const QString &device, int width, int height, int fps, int generation, bool mayRetry)
{
    using namespace directvideo;
    const auto fail = [this, generation](const QString &what, int err = 0) {
        reportFailed(generation,
                     err ? QStringLiteral("%1 (%2)").arg(what, QString::fromLocal8Bit(std::strerror(err))) : what);
        return false;
    };

    Device dev;
    dev.fd = ::open(device.toLocal8Bit().constData(), O_RDWR | O_NONBLOCK | O_CLOEXEC);
    if (dev.fd < 0) return fail(tr("couldn't open %1").arg(device), errno);

    v4l2_capability cap{};
    if (xioctl(dev.fd, VIDIOC_QUERYCAP, &cap) < 0) return fail(tr("not a video device"), errno);
    const quint32 caps = (cap.capabilities & V4L2_CAP_DEVICE_CAPS) ? cap.device_caps : cap.capabilities;
    if (!(caps & V4L2_CAP_VIDEO_CAPTURE) || !(caps & V4L2_CAP_STREAMING))
        return fail(tr("this device doesn't stream video"));

    // Raw YUYV if the camera offers this size and rate that way (no decoding),
    // otherwise MJPEG.
    quint32 fourcc = 0;
    for (const auto &m : modesOf(dev.fd)) {
        if (m.width != width || m.height != height) continue;
        if (std::find(m.rates.begin(), m.rates.end(), fps) == m.rates.end()) continue;
        if (fourcc == 0 || m.fourcc == V4L2_PIX_FMT_YUYV) fourcc = m.fourcc;
    }
    if (fourcc == 0) return fail(tr("the camera doesn't offer %1×%2 at %3 fps").arg(width).arg(height).arg(fps));

    v4l2_format fmt{};
    fmt.type = V4L2_BUF_TYPE_VIDEO_CAPTURE;
    fmt.fmt.pix.width = quint32(width);
    fmt.fmt.pix.height = quint32(height);
    fmt.fmt.pix.pixelformat = fourcc;
    fmt.fmt.pix.field = V4L2_FIELD_ANY;
    if (xioctl(dev.fd, VIDIOC_S_FMT, &fmt) < 0) {
        const int err = errno;
        if (err == EBUSY && mayRetry) return true;
        return fail(err == EBUSY ? tr("another app is using the camera") : tr("the camera refused the format"), err);
    }
    if (int(fmt.fmt.pix.width) != width || int(fmt.fmt.pix.height) != height || fmt.fmt.pix.pixelformat != fourcc)
        return fail(tr("the camera chose %1×%2 instead").arg(fmt.fmt.pix.width).arg(fmt.fmt.pix.height));
    const int stride = fmt.fmt.pix.bytesperline > 0 ? int(fmt.fmt.pix.bytesperline) : width * 2;

    v4l2_streamparm parm{};
    parm.type = V4L2_BUF_TYPE_VIDEO_CAPTURE;
    parm.parm.capture.timeperframe.numerator = 1;
    parm.parm.capture.timeperframe.denominator = quint32(fps);
    double actual = fps;
    if (xioctl(dev.fd, VIDIOC_S_PARM, &parm) == 0 && parm.parm.capture.timeperframe.numerator > 0)
        actual = double(parm.parm.capture.timeperframe.denominator) / parm.parm.capture.timeperframe.numerator;

    v4l2_requestbuffers rb{};
    rb.count = 4;
    rb.type = V4L2_BUF_TYPE_VIDEO_CAPTURE;
    rb.memory = V4L2_MEMORY_MMAP;
    if (xioctl(dev.fd, VIDIOC_REQBUFS, &rb) < 0 || rb.count < 2) return fail(tr("no video buffers"), errno);
    dev.buffers.resize(rb.count);
    for (quint32 i = 0; i < rb.count; ++i) {
        v4l2_buffer b{};
        b.type = V4L2_BUF_TYPE_VIDEO_CAPTURE;
        b.memory = V4L2_MEMORY_MMAP;
        b.index = i;
        if (xioctl(dev.fd, VIDIOC_QUERYBUF, &b) < 0) return fail(tr("no video buffers"), errno);
        dev.buffers[i].length = b.length;
        dev.buffers[i].start = mmap(nullptr, b.length, PROT_READ | PROT_WRITE, MAP_SHARED, dev.fd, b.m.offset);
        if (dev.buffers[i].start == MAP_FAILED) return fail(tr("no video buffers"), errno);
        if (xioctl(dev.fd, VIDIOC_QBUF, &b) < 0) return fail(tr("no video buffers"), errno);
    }
    v4l2_buf_type type = V4L2_BUF_TYPE_VIDEO_CAPTURE;
    if (xioctl(dev.fd, VIDIOC_STREAMON, &type) < 0) {
        const int err = errno;
        if (err == EBUSY && mayRetry) return true;
        return fail(err == EBUSY ? tr("another app is using the camera") : tr("the video wouldn't start"), err);
    }
    dev.streaming = true;
    qInfo().noquote() << QStringLiteral("Preview: reading the video directly, %1x%2 %3 at %4 fps")
                             .arg(width)
                             .arg(height)
                             .arg(fourccName(fourcc))
                             .arg(actual, 0, 'g', 3);

    QElapsedTimer sinceFrame;
    sinceFrame.start();
    QByteArray jpeg; // reused for every frame
    bool started = false;
    int badFrames = 0;
    while (!m_stop.load()) {
        pollfd pfd{dev.fd, POLLIN, 0};
        const int pr = poll(&pfd, 1, 200);
        if (pr < 0 && errno != EINTR) return fail(tr("the video stopped"), errno);
        if (pfd.revents & (POLLERR | POLLHUP)) return fail(tr("the camera went away"));
        if (pr <= 0) {
            // No picture for a while: something's wrong; let Qt try instead.
            if (sinceFrame.elapsed() > (started ? 3000 : 4000)) return fail(tr("no picture arrived"));
            continue;
        }
        v4l2_buffer b{};
        b.type = V4L2_BUF_TYPE_VIDEO_CAPTURE;
        b.memory = V4L2_MEMORY_MMAP;
        if (xioctl(dev.fd, VIDIOC_DQBUF, &b) < 0) {
            if (errno == EAGAIN) continue;
            return fail(errno == ENODEV ? tr("the camera went away") : tr("the video stopped"), errno);
        }
        // Behind? Skip to the newest frame, giving older ones back.
        for (;;) {
            v4l2_buffer next{};
            next.type = V4L2_BUF_TYPE_VIDEO_CAPTURE;
            next.memory = V4L2_MEMORY_MMAP;
            if (xioctl(dev.fd, VIDIOC_DQBUF, &next) < 0) break;
            xioctl(dev.fd, VIDIOC_QBUF, &b);
            b = next;
        }
        sinceFrame.restart();
        QVideoFrame frame;
        const bool wanted = !m_framePending.load() && !(b.flags & V4L2_BUF_FLAG_ERROR);
        if (wanted) {
            const auto *data = static_cast<const char *>(dev.buffers[b.index].start);
            const qsizetype used = qsizetype(b.bytesused);
            if (fourcc == V4L2_PIX_FMT_MJPEG) {
                // One copy out of the camera's buffer (with the standard
                // tables put in if missing), so the buffer goes straight back;
                // then it decodes straight into the video frame.
                framedecode::copyWithTables(data, used, jpeg);
                xioctl(dev.fd, VIDIOC_QBUF, &b);
                const int scale = framedecode::scaleFor(height, m_target.load());
                const QSize size = framedecode::preparedSize(jpeg, scale);
                if (size.isValid()) {
                    frame = QVideoFrame(QVideoFrameFormat(size, QVideoFrameFormat::Format_BGRX8888));
                    if (frame.map(QVideoFrame::WriteOnly)) {
                        const bool ok =
                            framedecode::decodeInto(jpeg, scale, frame.bits(0), frame.bytesPerLine(0), size);
                        frame.unmap();
                        if (!ok) frame = {};
                    } else {
                        frame = {};
                    }
                }
            } else {
                if (framedecode::yuyvLooksComplete(used, width, height)) {
                    frame = QVideoFrame(QVideoFrameFormat(QSize(width, height), QVideoFrameFormat::Format_YUYV));
                    if (frame.map(QVideoFrame::WriteOnly)) {
                        const int rowBytes = std::min(width * 2, frame.bytesPerLine(0));
                        for (int y = 0; y < height; ++y)
                            std::memcpy(frame.bits(0) + y * frame.bytesPerLine(0), data + qsizetype(y) * stride,
                                        size_t(rowBytes));
                        frame.unmap();
                    } else {
                        frame = {};
                    }
                }
                xioctl(dev.fd, VIDIOC_QBUF, &b);
            }
            if (!frame.isValid()) {
                // A cut-off frame now and then is normal; a run of them isn't.
                if (++badFrames > 30) return fail(tr("the camera's frames couldn't be read"));
                continue;
            }
            badFrames = 0;
        } else {
            xioctl(dev.fd, VIDIOC_QBUF, &b);
            continue;
        }
        if (!started) {
            started = true;
            reportStarted(generation, QSize(width, height), actual, fourccName(fourcc));
        }
        m_framePending = true;
        QMetaObject::invokeMethod(
            this,
            [this, generation, frame] {
                m_framePending = false;
                if (generation == m_generation && m_sink && m_running) m_sink->setVideoFrame(frame);
            },
            Qt::QueuedConnection);
    }
    return false; // stopped
}
#else
void DirectVideo::run(QString, int, int, int, int generation)
{
    reportFailed(generation, tr("Reading the video directly isn't possible on this system"));
}
#endif
