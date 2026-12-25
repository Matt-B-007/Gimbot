// SPDX-License-Identifier: MIT
pragma Singleton
import QtQuick

// The names Gimbot shows in more than one place, kept here so a rename
// happens once: tracking modes, follow styles and framings.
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
}
