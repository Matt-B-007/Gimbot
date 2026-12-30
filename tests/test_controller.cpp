// SPDX-License-Identifier: MIT
// Behaviour of the app's controller with the simulated camera: the tracking
// switch, pausing on manual moves, resume, undo and the active profile.
#include "controller.hpp"

#include <QSettings>
#include <QSignalSpy>
#include <QStandardPaths>
#include <QTest>

#include <cmath>

class ControllerTest : public QObject
{
    Q_OBJECT
    Controller *cam = nullptr;

    void waitConnected()
    {
        QTRY_VERIFY_WITH_TIMEOUT(cam->connected(), 5000);
        QTest::qWait(300);
    }
    int mode() const { return cam->values().value("mode").toInt(); }

private slots:
    void init()
    {
        QStandardPaths::setTestModeEnabled(true);
        QSettings().clear();
        cam = new Controller(true);
        cam->start();
        waitConnected();
    }
    void cleanup()
    {
        delete cam;
        cam = nullptr;
    }

    // The status light's level comes from the camera status (read-only), and
    // the sleep picture can be chosen and mirrored.
    void statusLightAndSleepPicture()
    {
        QTRY_COMPARE(cam->values().value("ledLevel").toInt(), 2);
        QVERIFY(cam->values().value("hasSleepPicture").toBool());
        cam->set("sleepPicture", 2);
        QTRY_COMPARE(cam->values().value("sleepPicture").toInt(), 2);
        cam->set("sleepPictureMirrored", true);
        QTRY_VERIFY(cam->values().value("sleepPictureMirrored").toBool());
    }

    // Picture <-> angles from where the camera points now, so a zone drawn on
    // the picture lands on the right angles, mirrored or not.
    void pictureAnglesFollowPosition()
    {
        const QPointF centre = cam->pictureFromAngles(cam->rawYaw(), cam->rawPitch());
        QVERIFY(qAbs(centre.x() - 0.5) < 1e-6 && qAbs(centre.y() - 0.5) < 1e-6);
        for (bool mirrored : {false, true}) {
            cam->set("mirrored", mirrored);
            QTRY_COMPARE(cam->values().value("mirrored").toBool(), mirrored);
            const auto a = cam->anglesFromPicture(0.8, 0.3);
            const QPointF back = cam->pictureFromAngles(a["yaw"].toDouble(), a["pitch"].toDouble());
            QVERIFY(qAbs(back.x() - 0.8) < 1e-6 && qAbs(back.y() - 0.3) < 1e-6);
            // Above the centre is camera pitch up, which the SDK calls negative.
            QVERIFY(a["pitch"].toDouble() < cam->rawPitch());
            // Right of centre: negative SDK yaw unmirrored, positive mirrored.
            const double dyaw = a["yaw"].toDouble() - cam->rawYaw();
            QVERIFY2(mirrored ? dyaw > 0 : dyaw < 0, qPrintable(QString::number(dyaw)));
        }
    }

    void zoneEdgesFromPicture()
    {
        cam->set("mirrored", false);
        QTRY_VERIFY(!cam->values().value("mirrored").toBool());
        cam->recenter();
        // A box in the middle of the picture: edges inside the camera's reach,
        // in order whichever corners it's given, and whole degrees.
        cam->setZoneFromPicture(0.75, 0.7, 0.25, 0.3);
        const auto v = [this](const char *k) { return cam->values().value(k).toDouble(); };
        QTRY_VERIFY(v("zoneYawMin") < 0 && v("zoneYawMax") > 0);
        QVERIFY(v("zonePitchMin") < 0 && v("zonePitchMax") > 0);
        QCOMPARE(v("zoneYawMin"), std::round(v("zoneYawMin")));
        // Turned far to one side, the whole picture reaches past the camera's
        // limit: that edge is held at it, the other isn't.
        cam->aimAbsolute(115, 0); // screen right
        cam->setZoneFromPicture(0, 0, 1, 1);
        QTRY_COMPARE(v("zoneYawMin"), -120.0); // right is negative SDK yaw unmirrored
        QVERIFY(v("zoneYawMax") > -120 && v("zoneYawMax") < 120);
        QVERIFY(v("zonePitchMin") >= -90 && v("zonePitchMax") <= 90);
        cam->recenter();
    }

    void zoneKeepsSidesThatWereNotMoved()
    {
        cam->set("mirrored", false);
        cam->recenter();
        const auto v = [this](const char *k) { return cam->values().value(k).toDouble(); };
        cam->setZoneEdges(-120, 120, -90, 90); // the whole range: every edge is far outside the picture
        QTRY_COMPARE(v("zoneYawMax"), 120.0);
        // Only the left side was dragged. The others can't be read back from
        // the picture (it stops short of 90 degrees), so they must not change.
        cam->setZoneFromPicture(0.3, 0.3, 0.7, 0.7, true, false, false, false);
        QTRY_VERIFY(std::abs(v("zoneYawMin")) < 120 || std::abs(v("zoneYawMax")) < 120);
        const bool minMoved = std::abs(v("zoneYawMin")) < 120;
        QCOMPARE(minMoved ? v("zoneYawMax") : v("zoneYawMin"), minMoved ? 120.0 : -120.0);
        QCOMPARE(v("zonePitchMin"), -90.0);
        QCOMPARE(v("zonePitchMax"), 90.0);
        cam->setZoneEdges(-120, 120, -90, 90);
    }

    void zoneEdgesStayInOrder()
    {
        const auto v = [this](const char *k) { return cam->values().value(k).toDouble(); };
        // The camera must never be handed a left edge past the right one, not
        // even between two steps: watch every change on the way.
        bool insideOut = false;
        const auto watch = connect(cam, &Controller::valuesChanged, this, [&] {
            if (v("zoneYawMin") > v("zoneYawMax") || v("zonePitchMin") > v("zonePitchMax")) insideOut = true;
        });
        cam->setZoneEdges(-100, -70, -80, -60);
        cam->setZoneEdges(60, 80, 40, 70);     // all the way across
        cam->setZoneEdges(-90, -85, -20, -10); // and back
        cam->setZoneEdges(50, -50, 30, -30);   // given the wrong way round
        QTRY_COMPARE(v("zoneYawMin"), -50.0);
        QCOMPARE(v("zoneYawMax"), 50.0);
        QCOMPARE(v("zonePitchMin"), -30.0);
        QCOMPARE(v("zonePitchMax"), 30.0);
        cam->setZoneEdges(-500, 500, -500, 500); // held at the camera's reach
        QTRY_COMPARE(v("zoneYawMax"), 120.0);
        QCOMPARE(v("zonePitchMin"), -90.0);
        disconnect(watch);
        QVERIFY(!insideOut);
    }

    // The speed check times the camera and corrects Gimbot's speeds: the
    // simulated camera turns exactly as asked, then twice as fast.
    void speedCheck()
    {
        QSignalSpy done(cam, &Controller::speedChecked);
        cam->checkSpeed();
        QVERIFY(cam->checkingSpeed());
        QVERIFY(done.wait(20000));
        QVERIFY2(done.first().at(0).toBool(), qPrintable(done.first().at(1).toString()));
        QVERIFY(qAbs(cam->values().value("speedScale").toDouble() - 1.0) < 0.06);
        QVERIFY(!cam->checkingSpeed());
        qputenv("GIMBOT_FAKE_SPEED", "2");
        done.clear();
        cam->checkSpeed();
        QVERIFY(done.wait(20000));
        qunsetenv("GIMBOT_FAKE_SPEED");
        QVERIFY2(done.first().at(0).toBool(), qPrintable(done.first().at(1).toString()));
        QVERIFY(qAbs(cam->values().value("speedScale").toDouble() - 2.0) < 0.12);
        // Now asking for 30 deg/s sends 15 to the camera; the readout says 30.
        cam->set("gimbalSpeed", 30);
        QTRY_COMPARE(cam->values().value("gimbalSpeed").toInt(), 30);
        cam->move(0, 1);
        QCOMPARE(cam->moveSpeed(), 30.0);
        cam->stopMove();
        cam->set("speedScale", 1.0);
    }

    // Steering, waking a mode or Stop ends the check at once, and the
    // correction stays as it was.
    void speedCheckCanBeStopped()
    {
        QSignalSpy done(cam, &Controller::speedChecked);
        const auto stops = {std::function<void()>([this] { cam->cancelSpeedCheck(); }),
                            std::function<void()>([this] { cam->move(0, 1); }),
                            std::function<void()>([this] { cam->stopMove(); }),
                            std::function<void()>([this] { cam->set("mode", 2); })};
        for (const auto &stop : stops) {
            done.clear();
            cam->checkSpeed();
            QTest::qWait(600);
            QVERIFY(cam->checkingSpeed());
            QElapsedTimer t;
            t.start();
            stop();
            QVERIFY(done.wait(2000));
            QVERIFY(t.elapsed() < 500);
            QVERIFY(!done.first().at(0).toBool());
            QVERIFY(!cam->checkingSpeed());
            QCOMPARE(cam->values().value("speedScale").toDouble(), 1.0);
            cam->stopMove();
        }
    }

    // The slowest move still goes the way it was asked, and doesn't read 0.
    void slowDiagonalKeepsItsAngle()
    {
        cam->recenter();
        cam->set("gimbalSpeed", 5);
        cam->set("zoom", 100);
        QTRY_COMPARE(cam->values().value("zoom").toInt(), 100);
        cam->setLivePosition(true);
        cam->move(0, 1, true);
        cam->move(1, 1, true); // a second key pressed: the change is under 0.3 deg/s
        QVERIFY(cam->moveSpeed() > 0.2 && cam->moveSpeed() < 0.5);
        QTest::qWait(1500);
        cam->stopMove();
        QTRY_VERIFY(qAbs(cam->pan()) > 0.1);
        QVERIFY2(qAbs(cam->tilt() - cam->pan()) < 0.1, qPrintable(QString("%1 %2").arg(cam->tilt()).arg(cam->pan())));
        cam->setLivePosition(false);
    }

    // A camera that turns half as fast as asked can't reach 90 deg/s: the
    // number shown is what it does, the same straight and diagonally.
    void slowCameraShowsItsRealSpeed()
    {
        cam->set("speedScale", 0.5);
        cam->set("gimbalSpeed", 90);
        QCOMPARE(cam->maxSpeed(), 45.0);
        QCOMPARE(cam->steeringSpeed(), 45.0);
        cam->move(0, 1);
        QCOMPARE(cam->moveSpeed(), 45.0);
        cam->move(1, 1);
        QCOMPARE(cam->moveSpeed(), 45.0);
        cam->move(0, 1, true); // Shift: a quarter of what it really does
        QCOMPARE(cam->moveSpeed(), 11.0);
        cam->stopMove();
        QCOMPARE(cam->glideSpeedFor(1), 45.0);
        QCOMPARE(cam->glideSpeedFor(0), 0.0);
        cam->set("gimbalSpeed", 30); // within its reach: as set
        QCOMPARE(cam->steeringSpeed(), 30.0);
        cam->set("speedScale", 1.0);
    }

    void speedNumbers()
    {
        QCOMPARE(cam->values().value("gimbalSpeed").toInt(), 30); // the default
        cam->set("gimbalSpeed", 60);
        QTRY_COMPARE(cam->values().value("gimbalSpeed").toInt(), 60);
        // One speed whichever way: right, or diagonally, it's the Steering speed.
        cam->move(0, 1);
        QCOMPARE(cam->moveSpeed(), 60.0);
        cam->move(1, 1);
        QCOMPARE(cam->moveSpeed(), 60.0);
        cam->movePad(6, 0, 60); // a short push on the dial: same speed
        QCOMPARE(cam->moveSpeed(), 60.0);
        cam->move(0, 1, true); // Shift: a quarter
        QCOMPARE(cam->moveSpeed(), 15.0);
        cam->stopMove();
        QCOMPARE(cam->moveSpeed(), 0.0);
        // At most the camera's tilt limit, so diagonals keep their angle.
        cam->set("gimbalSpeed", 120);
        QTRY_COMPARE(cam->values().value("gimbalSpeed").toInt(), 120);
        cam->move(1, 0);
        QCOMPARE(cam->moveSpeed(), 90.0);
        cam->stopMove();
        // Zoomed in, slower, so the picture moves at the same pace.
        cam->set("gimbalSpeed", 60);
        cam->set("zoom", 100);
        QTRY_COMPARE(cam->values().value("zoom").toInt(), 100);
        cam->move(0, 1);
        QVERIFY(cam->moveSpeed() >= 12 && cam->moveSpeed() <= 18);
        cam->stopMove();
        cam->set("zoom", 0);
        QTRY_COMPARE(cam->values().value("zoom").toInt(), 0);
        // Glide speeds, as shown beside each choice.
        QCOMPARE(cam->glideSpeedFor(0), 0.0); // the camera's own top speed
        QCOMPARE(cam->glideSpeedFor(1), 60.0);
        QCOMPARE(cam->glideSpeedFor(2), 30.0);
        QCOMPARE(cam->glideSpeedFor(3), 12.0);
        QCOMPARE(cam->glideSeconds(-12345), -1.0); // no such preset
        cam->set("smoothness", 0);
        QTRY_COMPARE(cam->values().value("smoothness").toInt(), 0);
        if (!cam->presets().isEmpty())
            QCOMPARE(cam->glideSeconds(cam->presets().first().toMap().value("id").toInt()), -1.0);
        cam->set("smoothness", 2);
        QTRY_COMPARE(cam->values().value("smoothness").toInt(), 2);
        if (!cam->presets().isEmpty())
            QVERIFY(cam->glideSeconds(cam->presets().first().toMap().value("id").toInt()) >= 0);
        cam->set("smoothness", 1);
        cam->recenter();
    }

    void switchRemembersLastMode()
    {
        cam->set("mode", 3); // Hand
        QCOMPARE(mode(), 3);
        cam->setTracking(false);
        QCOMPARE(mode(), 0);
        QVERIFY(!cam->trackingPaused());
        cam->setTracking(true);
        QCOMPARE(mode(), 3); // back to Hand, not Person
        cam->toggleTracking();
        QCOMPARE(mode(), 0);
        cam->toggleTracking();
        QCOMPARE(mode(), 3);
    }

    void manualMovePausesAndResumes()
    {
        cam->set("mode", 1); // Group
        cam->aimAt(0.8, 0.2);
        QCOMPARE(mode(), 0);
        QVERIFY(cam->trackingPaused());
        cam->resumeTracking();
        QCOMPARE(mode(), 1);
        QVERIFY(!cam->trackingPaused());
        // Turning tracking off yourself is not "paused".
        cam->move(1, 0);
        cam->stopMove();
        QVERIFY(cam->trackingPaused());
        cam->setTracking(false);
        QVERIFY(!cam->trackingPaused());
    }

    void autoResume()
    {
        cam->set("autoResume", true);
        cam->set("autoResumeSeconds", 1);
        cam->set("mode", 2);
        cam->recenter();
        QVERIFY(cam->trackingPaused());
        QTRY_COMPARE_WITH_TIMEOUT(mode(), 2, 3000);
        QVERIFY(!cam->trackingPaused());
    }

    // "Stay put": tracking goes off (not paused), and the preset is named
    // until the camera moves away or tracking changes.
    void presetStaysPut()
    {
        cam->setTracking(false);
        cam->recenter();
        cam->aimAbsolute(30, 0);
        QTest::qWait(800);
        const int id = cam->savePreset("Shelf", false);
        QVERIFY(id >= 0);
        const auto follows = [&] {
            for (const auto &p : cam->presets())
                if (p.toMap()["id"].toInt() == id) return p.toMap()["follow"].toBool();
            return true;
        };
        QVERIFY(!follows());
        cam->recenter();
        QCOMPARE(cam->currentPreset(), -1);
        cam->set("autoResume", true); // the preset wins over resuming by itself
        cam->set("autoResumeSeconds", 1);
        cam->set("mode", 2);
        cam->goToPreset(id);
        QCOMPARE(mode(), 0);
        QVERIFY(!cam->trackingPaused());
        QVERIFY(!cam->presetArriving());
        QCOMPARE(cam->currentPresetName(), QString("Shelf"));
        QTest::qWait(2500);
        QCOMPARE(mode(), 0);
        cam->set("autoResume", false);
        cam->resumeTracking(); // the picture's Follow me
        QCOMPARE(mode(), 2);
        QCOMPARE(cam->currentPreset(), -1);

        cam->goToPreset(id);
        cam->move(0, 1);
        cam->stopMove();
        QCOMPARE(cam->currentPreset(), -1); // moved away
        QVERIFY(!cam->trackingPaused());
        cam->goToPreset(id);
        cam->set("asleep", true);
        QCOMPARE(cam->currentPreset(), -1);
        cam->goToPreset(id); // asleep: nothing happens
        QCOMPARE(cam->currentPreset(), -1);
        cam->set("asleep", false);

        cam->setPresetFollow(id, true); // changed later, from its menu
        QVERIFY(follows());
        cam->deletePreset(id);
    }

    // "Follow me": tracking starts once it's there, even if it was off.
    void presetFollowsMe()
    {
        cam->setTracking(false);
        cam->recenter();
        cam->aimAbsolute(30, 0);
        QTest::qWait(800);
        const int id = cam->savePreset("Desk", true);
        QVERIFY(id >= 0);
        cam->recenter();
        QTest::qWait(500);
        cam->goToPreset(id);
        QCOMPARE(mode(), 0);
        QVERIFY(cam->trackingPaused() && cam->presetArriving());
        QTest::qWait(600);
        QCOMPARE(mode(), 0); // not before it's there
        QTRY_COMPARE_WITH_TIMEOUT(mode(), 2, 6000);
        QVERIFY(!cam->presetArriving() && !cam->trackingPaused());
        QCOMPARE(cam->currentPreset(), id); // still the one in use

        cam->goToPreset(id); // moved away on the way: paused, like any move
        cam->move(0, 1);
        cam->stopMove();
        QCOMPARE(cam->currentPreset(), -1);
        QTest::qWait(2500);
        QCOMPARE(mode(), 0);
        QVERIFY(cam->trackingPaused());

        cam->goToPreset(id); // switched off on the way: it stays off
        cam->setTracking(false);
        QVERIFY(!cam->presetArriving() && !cam->trackingPaused());
        QTest::qWait(2500);
        QCOMPARE(mode(), 0);
        cam->deletePreset(id);
    }

    // Presets from before each had its own choice take the old answer.
    void presetsTakeTheOldAnswer()
    {
        cam->setTracking(false);
        const int id = cam->savePreset("Old", false);
        const auto follows = [&] {
            for (const auto &p : cam->presets())
                if (p.toMap()["id"].toInt() == id) return p.toMap()["follow"].toBool();
            return false;
        };
        QSettings s;
        s.remove("presetFollow"); // as beta.25 left it
        s.setValue("settings/presetFollow", 1);
        s.sync();
        cam->updatePreset(id); // reads the list again
        QTRY_VERIFY(follows());
        s.setValue("settings/presetFollow", 2);
        s.sync();
        cam->updatePreset(id); // reads the list again
        QTRY_VERIFY(!follows());
        s.remove("settings/presetFollow");
        cam->deletePreset(id);
    }

    void screenDirections()
    {
        // The dial and live angles are in screen terms whatever the mirror says.
        for (bool mirrored : {false, true}) {
            cam->set("mirrored", mirrored);
            cam->aimAbsolute(30, 10); // 30° right, 10° up
            QCOMPARE(cam->pan(), 30.0);
            QCOMPARE(cam->tilt(), 10.0);
            QCOMPARE(cam->rawPitch(), -10.0); // SDK: down is positive
            QCOMPARE(cam->rawYaw(), mirrored ? 30.0 : -30.0);
        }
    }

    void undoReset()
    {
        cam->set("brightness", 80);
        cam->set("wbMode", 2);
        QSignalSpy spy(cam, &Controller::undoAvailable);
        cam->resetImage();
        QCOMPARE(spy.count(), 1);
        QCOMPARE(cam->values().value("wbMode").toInt(), 0);
        QVERIFY(cam->values().value("brightness").toInt() != 80);
        cam->undo();
        QCOMPARE(cam->values().value("brightness").toInt(), 80);
        QCOMPARE(cam->values().value("wbMode").toInt(), 2);
    }

    void undoProfileDelete()
    {
        cam->saveProfile("Meetings");
        cam->deleteProfile("Meetings");
        QVERIFY(!cam->profiles().contains("Meetings"));
        cam->undo();
        QVERIFY(cam->profiles().contains("Meetings"));
    }

    void reorderPresets()
    {
        QTRY_VERIFY_WITH_TIMEOUT(cam->presets().size() >= 2, 3000);
        const int first = cam->presets()[0].toMap()["id"].toInt();
        const int second = cam->presets()[1].toMap()["id"].toInt();
        cam->movePreset(first, 1);
        QCOMPARE(cam->presets()[0].toMap()["id"].toInt(), second);
        QCOMPARE(cam->presets()[1].toMap()["id"].toInt(), first);
        QCOMPARE(cam->presets()[1].toMap()["index"].toInt(), 1); // Ctrl+2 follows the new order
        cam->movePreset(first, -5);                              // clamped to the start
        QCOMPARE(cam->presets()[0].toMap()["id"].toInt(), first);
    }

    void startupPreset()
    {
        QTRY_VERIFY_WITH_TIMEOUT(cam->presets().size() >= 1, 3000);
        const int id = cam->presets()[0].toMap()["id"].toInt();
        cam->set("mode", 2);
        cam->setStartupPreset(id);
        QCOMPARE(cam->values().value("startupPreset").toInt(), id);
        QCOMPARE(mode(), 0); // moving to the preset pauses tracking
        cam->setStartupPreset(-1);
        QCOMPARE(cam->values().value("startupPreset").toInt(), -1);
        // Saving the start in Settings means no preset is the start (no badge).
        cam->setStartupPreset(id);
        cam->startup("use-current");
        QCOMPARE(cam->values().value("startupPreset").toInt(), -2);
        cam->startup("reset");
        QCOMPARE(cam->values().value("startupPreset").toInt(), -1);
    }

    // The aiming lock and the one-time hints start off and are remembered
    // across restarts, and changing them doesn't leave the active profile.
    void uxSettingsRemembered()
    {
        for (const char *key : {"aimLocked", "pictureHintSeen", "pauseExplained"})
            QCOMPARE(cam->values().value(key).toBool(), false);
        cam->set("fov", 1);
        cam->saveProfile("Calls");
        cam->applyProfile("Calls");
        cam->set("aimLocked", true);
        cam->set("pauseExplained", true);
        QCOMPARE(cam->activeProfile(), QString("Calls"));
        delete cam;
        cam = new Controller(true);
        cam->start();
        waitConnected();
        QCOMPARE(cam->values().value("aimLocked").toBool(), true);
        QCOMPARE(cam->values().value("pauseExplained").toBool(), true);
        QCOMPARE(cam->values().value("pictureHintSeen").toBool(), false);
    }

    void activeProfile()
    {
        cam->set("fov", 2);
        cam->saveProfile("Streaming");
        cam->set("fov", 0);
        cam->applyProfile("Streaming");
        QCOMPARE(cam->activeProfile(), QString("Streaming"));
        QCOMPARE(cam->values().value("fov").toInt(), 2);
        cam->set("fov", 1); // any change leaves the profile
        QCOMPARE(cam->activeProfile(), QString());
    }
};

QTEST_MAIN(ControllerTest)
#include "test_controller.moc"
