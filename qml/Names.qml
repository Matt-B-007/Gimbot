// SPDX-License-Identifier: MIT
pragma Singleton
import QtQuick

// The names Gimbot shows in more than one place, kept here so a rename
// happens once: tracking modes, follow styles, framings, and the choices
// that are on both the Studio page and in Settings.
QtObject {
    // By the camera's mode number: 0 off, 1 Group, 2 Person, 3 Hand,
    // 4 Whiteboard, 5 Desk.
    readonly property var modes: ["", qsTr("Group"), qsTr("Person"), qsTr("Hand"), qsTr("Whiteboard"), qsTr("Desk")]
    function mode(m) { return modes[m] || "" }
    // The Follow row on the picture, in its order.
    readonly property var followOrder: [2, 1, 3, 5, 4]
    readonly property var modeTips: ["", qsTr("Keep everyone in the picture"), qsTr("Follow one person"), qsTr("Follow your raised hand"),
                                     qsTr("Frame a whiteboard"), qsTr("Look down at your desk")]

    // Follow style (trackStyle), by number.
    readonly property var styles: [qsTr("Balanced"), qsTr("Room above head"), qsTr("Quick")]
    readonly property var styleTips: [qsTr("Keeps you near the middle, with even space around you"),
                                      qsTr("Leaves more space above your head, for standing or tall shots"),
                                      qsTr("Reacts faster, for when you move around a lot")]

    // Framing (Person only), by number.
    readonly property var framings: [qsTr("Full body"), qsTr("Upper body"), qsTr("Close-up")]

    // Field of view (fov), by number.
    readonly property var fovDegrees: [86, 78, 65]
    readonly property var fovs: [qsTr("Wide %1°").arg(fovDegrees[0]), qsTr("Medium %1°").arg(fovDegrees[1]), qsTr("Narrow %1°").arg(fovDegrees[2])]

    // White balance (wbMode) and anti-flicker (antiFlicker), by number.
    readonly property var whiteBalances: [qsTr("Auto"), qsTr("Daylight"), qsTr("Cloudy"), qsTr("Indoor"), qsTr("Fluorescent"), qsTr("Manual")]
    readonly property var antiFlickers: [qsTr("Off"), qsTr("50 Hz"), qsTr("60 Hz"), qsTr("Auto")]

    // The sleep timer's choices (sleepTimer is in seconds), and their names.
    readonly property var sleepSeconds: [0, 300, 600, 1800, 3600]
    readonly property var sleepTimes: [qsTr("Never"), qsTr("5 minutes"), qsTr("10 minutes"), qsTr("30 minutes"), qsTr("1 hour")]

    // Preset speed (smoothness), by number.
    readonly property var presetSpeeds: [qsTr("Fast"), qsTr("Normal"), qsTr("Smooth"), qsTr("Cinematic")]
}
