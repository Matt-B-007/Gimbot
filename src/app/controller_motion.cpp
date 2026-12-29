// SPDX-License-Identifier: MIT
// Moving the camera by hand, tracking on and off, aiming from the picture,
// the tracking area's edges, zoom, and the speed check.
#include "controller.hpp"

#include <QMetaObject>
#include <QThread>

#include <algorithm>
#include <cmath>

using t2::Camera;

void Controller::setLivePosition(bool on)
{
    if (m_livePosition == on) return;
    m_livePosition = on;
    if (on && m_connected)
        m_positionTimer.start();
    else
        m_positionTimer.stop();
    emit livePositionChanged();
}

void Controller::pollPosition()
{
    if (!m_connected || m_positionPending) return;
    m_positionPending = true;
    m_worker.post([this] {
        t2::GimbalPos p;
        const bool ok = m_cam && m_cam->position(p);
        QMetaObject::invokeMethod(this, [this, ok, p] {
            m_positionPending = false;
            if (!ok) return;
            if (!qFuzzyCompare(m_yaw + 1000, p.yaw + 1000.0) || !qFuzzyCompare(m_pitch + 1000, p.pitch + 1000.0)) {
                m_yaw = p.yaw;
                m_pitch = p.pitch;
                emit positionChanged();
            }
        });
    });
}

t2::axis::Orientation Controller::orientation() const
{
    t2::axis::Orientation o;
    o.mirrored = m_values["mirrored"].toBool();
    o.invertPan = m_values["invertPan"].toBool();
    o.invertTilt = m_values["invertTilt"].toBool();
    return o;
}

double Controller::pan() const
{
    return t2::axis::screenFromYaw(m_yaw, orientation());
}

double Controller::tilt() const
{
    return t2::axis::screenFromPitch(m_pitch, orientation());
}

float Controller::glide() const
{
    // Corrected like steering, so Preset speed's times are true too (0, the
    // camera's own top speed, stays 0).
    const double wanted = glideSpeedFor(m_values["smoothness"].toInt());
    return wanted > 0 ? std::max(1.f, float(toCamera(wanted))) : 0.f;
}

void Controller::setPaused(bool on)
{
    if (!on) {
        m_resumeTimer.stop();
        m_arrivalTimer.stop();
        m_heldPreset.clear();
    }
    if (m_trackingPaused == on) return;
    m_trackingPaused = on;
    emit trackingPausedChanged();
}

void Controller::leaveTracking()
{
    // AI tracking owns the gimbal; a manual move pauses it. The switch on the
    // main screen stays on and says Paused, with Resume on the picture.
    cancelSpeedCheck(); // it would fight the move that's about to start
    m_arrivalTimer.stop();
    if (!m_heldPreset.isEmpty()) {
        m_heldPreset.clear(); // moved away from it
        emit trackingPausedChanged();
    }
    if (m_values["mode"].toInt() != 0) {
        m_internalSet = true;
        set("mode", 0);
        m_internalSet = false;
        setPaused(true);
    }
    if (m_trackingPaused && m_values["autoResume"].toBool())
        m_resumeTimer.start(std::clamp(m_values["autoResumeSeconds"].toInt(), 1, 60) * 1000);
}

void Controller::toggleTracking()
{
    setTracking(m_values["mode"].toInt() == 0);
}

void Controller::setTracking(bool on)
{
    if (!on) setPaused(false); // switched off on purpose, even if it already was
    const int last = m_values["lastTrackingMode"].toInt();
    set("mode", on ? (last >= 1 && last <= 5 ? last : 2) : 0);
}

void Controller::resumeTracking()
{
    setTracking(true);
}

void Controller::move(double tilt, double pan, bool fine)
{
    const double len = std::hypot(tilt, pan);
    if (len < 1e-6) return stopMove();
    leaveTracking();
    // One speed in the direction given (a length past 1 is just the direction).
    const double share = std::min(1.0, len);
    const double speed = steeringSpeed() * share * (fine ? 0.25 : 1.0);
    const double up = tilt / len * speed, right = pan / len * speed;
    const auto o = orientation();
    const double pitch = toCamera(t2::axis::pitchFromScreen(up, o));
    const double yaw = toCamera(t2::axis::yawFromScreen(right, o));
    setMoveSpeed(speed);
    // The mouse reports every pixel; the camera only needs a new command when
    // the direction or speed really changes. "Really" is a hundredth of the
    // speed: a fixed amount would swallow a slow move's smaller axis.
    const double little = 0.01 * std::hypot(pitch, yaw);
    if (std::abs(pitch - m_sentPitch) < little && std::abs(yaw - m_sentYaw) < little) return;
    m_sentPitch = pitch;
    m_sentYaw = yaw;
    call("move", tr("the gimbal"), [pitch, yaw](Camera &c) { return c.move(pitch, yaw); });
}

double Controller::speedScale() const
{
    return std::clamp(m_values["speedScale"].toDouble(), 0.2, 5.0);
}

double Controller::toCamera(double degPerSec) const
{
    return std::clamp(degPerSec / speedScale(), -double(kMaxSteer), double(kMaxSteer));
}

double Controller::maxSpeed() const
{
    return std::min(double(kMaxSteer), kMaxSteer * speedScale());
}

double Controller::shownSpeed(double v)
{
    return v < 10 ? std::round(v * 10) / 10 : std::round(v);
}

double Controller::steeringSpeed() const
{
    // Held to the camera's reach first, so zoom and Shift slow what it really does.
    const double base = std::min(maxSpeed(), std::max(5.0, m_values["gimbalSpeed"].toDouble()));
    return base * t2::view::zoomSlowdown(m_values["fov"].toInt(), m_values["zoom"].toInt(), zoomMaxNow());
}

void Controller::setMoveSpeed(double v)
{
    v = shownSpeed(v);
    if (v == m_moveSpeed) return;
    m_moveSpeed = v;
    emit moveSpeedChanged();
}

double Controller::glideSpeedFor(int level) const
{
    return std::min(maxSpeed(), double(t2::glideSpeed(static_cast<t2::Smoothness>(std::clamp(level, 0, 3)))));
}

double Controller::glideSeconds(int presetId) const
{
    // The real speed (what Preset speed promises), not the corrected command.
    const double speed = glideSpeedFor(m_values["smoothness"].toInt());
    if (speed <= 0) return -1;
    for (const auto &p : m_rawPresets)
        if (p.id == presetId) {
            // Both axes move together, so the longer one sets the time.
            const double far = std::max(std::abs(p.yaw - m_yaw), std::abs(p.pitch - m_pitch));
            return far / speed;
        }
    return -1;
}

void Controller::nudge(double tilt, double pan)
{
    move(tilt, pan);
    QTimer::singleShot(600, this, [this] { stopMove(); });
}

void Controller::stopMove()
{
    cancelSpeedCheck();
    m_sentPitch = m_sentYaw = 0;
    call("move", tr("the gimbal"), [](Camera &c) { return c.move(0, 0); });
    setMoveSpeed(0);
    if (m_trackingPaused && m_heldPreset.isEmpty() && m_values["autoResume"].toBool())
        m_resumeTimer.start(std::clamp(m_values["autoResumeSeconds"].toInt(), 1, 60) * 1000);
}

void Controller::recenter()
{
    leaveTracking();
    const float speed = glide();
    m_yaw = m_pitch = 0;
    emit positionChanged();
    call("move", tr("recentering"), [speed](Camera &c) { return speed > 0 ? c.moveTo(0, 0, speed) : c.recenter(); });
}

void Controller::aimAt(double x, double y)
{
    leaveTracking();
    const auto o = orientation();
    const float speed = glide();
    call("move", tr("aiming"), [x, y, o, speed](Camera &c) { return c.aimAt(x, y, o, speed); });
}

void Controller::aimAbsolute(double pan, double tilt)
{
    leaveTracking();
    const auto o = orientation();
    m_yaw = t2::axis::yawFromScreen(pan, o);
    m_pitch = t2::axis::pitchFromScreen(tilt, o);
    emit positionChanged();
    const float pitch = float(m_pitch), yaw = float(m_yaw), speed = glide();
    call("move", tr("aiming"), [pitch, yaw, speed](Camera &c) { return c.moveTo(pitch, yaw, speed); });
}

QVariantMap Controller::anglesFromPicture(double x, double y) const
{
    const auto o = orientation();
    const auto off = t2::view::offsetFromPicture(x, y, m_values["fov"].toInt(), m_values["zoom"].toInt(), zoomMaxNow());
    return {{"yaw", m_yaw + t2::axis::yawFromScreen(off.rightDeg, o)},
            {"pitch", m_pitch + t2::axis::pitchFromScreen(off.upDeg, o)}};
}

void Controller::setZoneFromPicture(double x1, double y1, double x2, double y2, bool left, bool top, bool right,
                                    bool bottom)
{
    const auto a = anglesFromPicture(std::min(x1, x2), std::min(y1, y2)); // top left
    const auto c = anglesFromPicture(std::max(x1, x2), std::max(y1, y2)); // bottom right
    const double leftYaw = a["yaw"].toDouble(), rightYaw = c["yaw"].toDouble();
    const double topPitch = a["pitch"].toDouble(), bottomPitch = c["pitch"].toDouble();
    const double yawMin = m_values["zoneYawMin"].toDouble(), yawMax = m_values["zoneYawMax"].toDouble();
    const double pitchMin = m_values["zonePitchMin"].toDouble(), pitchMax = m_values["zonePitchMax"].toDouble();
    // Which picture side is the lower angle depends on mirroring and flips.
    const bool leftIsMin = leftYaw <= rightYaw, topIsMin = topPitch <= bottomPitch;
    setZoneEdges(leftIsMin ? (left ? leftYaw : yawMin) : (right ? rightYaw : yawMin),
                 leftIsMin ? (right ? rightYaw : yawMax) : (left ? leftYaw : yawMax),
                 topIsMin ? (top ? topPitch : pitchMin) : (bottom ? bottomPitch : pitchMin),
                 topIsMin ? (bottom ? bottomPitch : pitchMax) : (top ? topPitch : pitchMax));
}

void Controller::setZoneEdges(double yawMin, double yawMax, double pitchMin, double pitchMax)
{
    const t2::Zone reach; // the defaults are the camera's whole range
    const auto held = [](double v, double lo, double hi) { return std::round(std::clamp(v, lo, hi)); };
    const auto apply = [this](const char *minKey, const char *maxKey, double lo, double hi) {
        if (lo > hi) std::swap(lo, hi);
        // Moving the whole range up: raise the top first, so min never passes max.
        if (lo > m_values[maxKey].toDouble()) {
            set(maxKey, hi);
            set(minKey, lo);
        } else {
            set(minKey, lo);
            set(maxKey, hi);
        }
    };
    apply("zoneYawMin", "zoneYawMax", held(yawMin, reach.yawMin, reach.yawMax),
          held(yawMax, reach.yawMin, reach.yawMax));
    apply("zonePitchMin", "zonePitchMax", held(pitchMin, reach.pitchMin, reach.pitchMax),
          held(pitchMax, reach.pitchMin, reach.pitchMax));
}

double Controller::zoomMaxNow() const
{
    const double m = m_ranges.value("zoomMax").toDouble();
    return m > 1 ? m : 4.0;
}

QPointF Controller::pictureFromAngles(double yaw, double pitch) const
{
    const auto o = orientation();
    t2::view::Offset off{t2::axis::screenFromYaw(yaw - m_yaw, o), t2::axis::screenFromPitch(pitch - m_pitch, o)};
    double x = 0.5, y = 0.5;
    t2::view::pictureFromOffset(off, m_values["fov"].toInt(), m_values["zoom"].toInt(), x, y, zoomMaxNow());
    return {x, y};
}

double Controller::screenFromYaw(double yaw) const
{
    return t2::axis::screenFromYaw(yaw, orientation());
}

double Controller::yawFromScreen(double right) const
{
    return t2::axis::yawFromScreen(right, orientation());
}

void Controller::movePad(double dx, double dy, double radius, bool fine)
{
    const auto s = t2::view::padSpeed(dx, dy, radius);
    if (s.up == 0 && s.right == 0)
        stopMove();
    else
        move(s.up, s.right, fine);
}

void Controller::cancelSpeedCheck()
{
    if (m_checkingSpeed) m_cancelCheck = true;
}

void Controller::checkSpeed()
{
    if (!m_connected || m_checkingSpeed) return;
    leaveTracking();
    m_cancelCheck = false;
    m_checkingSpeed = true;
    emit checkingSpeedChanged();
    m_sentPitch = m_sentYaw = 0;
    // On the camera's thread: from one side, turn at a known command and
    // time 60 degrees of it, away from where it speeds up and slows down.
    m_worker.post([this] {
        constexpr double kAsk = 30; // degrees per second asked for
        double measured = 0;
        QString problem;
        auto finish = [this](bool ok, const QString &msg, double scale) {
            QMetaObject::invokeMethod(this, [this, ok, msg, scale] {
                m_checkingSpeed = false;
                emit checkingSpeedChanged();
                if (ok) set("speedScale", scale);
                emit speedChecked(ok, msg);
            });
        };
        if (!m_cam) return finish(false, tr("The camera isn't connected."), 1);
        t2::GimbalPos start{};
        m_cam->position(start);
        const auto waitFor = [this](auto done, int ms) {
            QElapsedTimer t;
            t.start();
            t2::GimbalPos p{};
            while (t.elapsed() < ms && !m_cancelCheck) {
                if (m_cam->position(p) && done(p)) return true;
                QThread::msleep(20);
            }
            return false;
        };
        for (const float from : {-60.f, 60.f}) {
            if (!m_cam->moveTo(0, from)) {
                problem = tr("The camera didn't turn.");
                break;
            }
            waitFor([from](const t2::GimbalPos &p) { return std::abs(p.yaw - from) < 2; }, 6000);
            waitFor([](const t2::GimbalPos &) { return false; }, 300); // let it settle
            if (m_cancelCheck) break;
            t2::GimbalPos p0{};
            m_cam->position(p0);
            const double towards = from < 0 ? kAsk : -kAsk; // towards the middle and past it
            m_cam->move(0, towards);
            QElapsedTimer t;
            t.start();
            qint64 t10 = -1, t70 = -1;
            bool wrongWay = false;
            t2::GimbalPos p{};
            while (t.elapsed() < 8000 && !m_cancelCheck) {
                if (!m_cam->position(p)) {
                    QThread::msleep(20);
                    continue;
                }
                const double d = (p.yaw - p0.yaw) * (towards > 0 ? 1 : -1);
                if (d < -5) {
                    wrongWay = true;
                    break;
                } // yaw reversed: try from the other side
                if (t10 < 0 && d >= 10) t10 = t.elapsed();
                if (t70 < 0 && d >= 70) {
                    t70 = t.elapsed();
                    break;
                }
                QThread::msleep(10);
            }
            m_cam->move(0, 0);
            if (wrongWay) continue;
            if (t10 >= 0 && t70 > t10)
                measured = 60.0 / ((t70 - t10) / 1000.0);
            else
                problem = tr("The camera didn't turn far enough to time it.");
            break;
        }
        if (m_cancelCheck) {
            // Stop where it is: what cancelled it may be a move of its own.
            m_cam->move(0, 0);
            return finish(false, tr("Stopped before it finished. Nothing was changed."), 1);
        }
        m_cam->moveTo(start.pitch, start.yaw); // back where it was
        if (measured <= 0) return finish(false, problem.isEmpty() ? tr("Couldn't time the camera.") : problem, 1);
        const double scale = measured / kAsk;
        if (scale < 0.2 || scale > 5)
            return finish(false,
                          tr("The camera turned at %1°/s when asked for %2°/s, which is too far off to be right. "
                             "Nothing was changed.")
                              .arg(measured, 0, 'f', 0)
                              .arg(kAsk),
                          1);
        const double rounded = std::round(scale * 100) / 100;
        finish(true,
               std::abs(rounded - 1) < 0.05
                   ? tr("The camera's speeds match what Gimbot shows (%1°/s asked, %2°/s measured).")
                         .arg(kAsk)
                         .arg(measured, 0, 'f', 0)
                   : tr("The camera turns %1× as fast as asked (%2°/s for %3°/s). Gimbot now corrects for it, so the "
                        "speeds it shows are true.")
                         .arg(rounded)
                         .arg(measured, 0, 'f', 0)
                         .arg(kAsk),
               rounded);
    });
}

void Controller::zoomBy(int delta)
{
    set("zoom", std::clamp(m_values["zoom"].toInt() + delta, 0, 100));
}
