// SPDX-License-Identifier: MIT
pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import Gimbot

// Notices on the picture, under its label: only when there's something to
// say, each with the one button that deals with it. Tracking paused comes
// first; then anything that isn't on its automatic or usual setting. (The
// camera's bigger states, asleep, busy and preview off, have the picture to
// themselves.)
ColumnLayout {
    id: root
    signal openArea()
    spacing: 6

    readonly property var v: Cam.values
    readonly property var wbNames: [qsTr("Auto"), qsTr("Daylight"), qsTr("Cloudy"), qsTr("Indoor"), qsTr("Fluorescent"), qsTr("Manual")]
    readonly property var modeNames: ["", qsTr("Group"), qsTr("Person"), qsTr("Hand"), qsTr("Whiteboard"), qsTr("Desk")]

    // One notice per kind, in a fixed list: each shows or hides itself. (A
    // list rebuilt on every camera update would remake the notices while
    // they're being laid out, which can crash Qt's layouts.)
    readonly property var kinds: ["paused", "profile", "focus", "exposure", "wb", "mirror", "zone", "flip"]
    function info(kind) {
        if (!Cam.connected) return { on: false, text: "", action: "", tip: "", warn: false, run: null }
        switch (kind) {
        case "paused": return { on: Cam.trackingPaused && v.mode === 0, warn: true, text: qsTr("Paused: you moved the camera"), action: qsTr("Resume"),
                                tip: qsTr("Track as %1 again (Ctrl+T)").arg(modeNames[v.lastTrackingMode] || qsTr("Person")), run: () => Cam.resumeTracking() }
        case "profile": return { on: Cam.activeProfile.length > 0, warn: false, text: qsTr("Profile: %1").arg(Cam.activeProfile), action: "",
                                 tip: qsTr("Change any setting to leave the profile"), run: null }
        case "focus": return { on: !v.autoFocus, warn: false, text: qsTr("Manual focus"), action: qsTr("Back to auto"), tip: "", run: () => Cam.set("autoFocus", true) }
        case "exposure": return { on: !v.exposureAuto, warn: false, text: qsTr("Manual exposure"), action: qsTr("Back to auto"), tip: "", run: () => Cam.set("exposureAuto", true) }
        case "wb": return { on: v.wbMode !== 0, warn: false, text: qsTr("White balance: %1").arg(wbNames[v.wbMode] || ""), action: qsTr("Back to auto"), tip: "", run: () => Cam.set("wbMode", 0) }
        case "mirror": return { on: !!v.mirrored, warn: false, text: qsTr("Mirrored for every app"), action: qsTr("Undo"), tip: qsTr("Other apps see the mirrored picture too"), run: () => Cam.set("mirrored", false) }
        case "zone": return { on: !!v.zoneEnabled, warn: false, text: qsTr("Tracking area on"), action: qsTr("Edit"), tip: qsTr("Tracking stays inside the area you set"), run: () => root.openArea() }
        case "flip": return { on: v.invertPan || v.invertTilt, warn: false, text: qsTr("Directions flipped"), action: qsTr("Undo"), tip: qsTr("You flipped the movement directions in Settings"),
                              run: () => { Cam.set("invertPan", false); Cam.set("invertTilt", false) } }
        }
        return { on: false, text: "", action: "", tip: "", warn: false, run: null }
    }

    Repeater {
        model: root.kinds
        Rectangle {
            id: notice
            required property string modelData // the kind
            readonly property var n: root.info(modelData)
            visible: n.on
            implicitHeight: 30
            implicitWidth: noticeRow.implicitWidth + 12 + (n.action.length > 0 ? 6 : 12)
            radius: 8
            color: Qt.rgba(0.1, 0.13, 0.17, 0.9)
            border.width: 1
            border.color: Qt.rgba(1, 1, 1, 0.08)
            Accessible.role: Accessible.StaticText
            Accessible.name: n.text
            HoverHandler { id: noticeHover }
            Tip { visible: noticeHover.hovered && notice.n.tip.length > 0; text: notice.n.tip }
            RowLayout {
                id: noticeRow
                anchors.left: parent.left
                anchors.leftMargin: 12
                anchors.verticalCenter: parent.verticalCenter
                spacing: 10
                Text {
                    text: notice.n.text
                    color: notice.n.warn ? "#fde68a" : "#e8edf4"
                    font.family: Theme.font
                    font.pixelSize: Theme.small
                    font.weight: Font.Medium
                }
                AbstractButton {
                    id: act
                    visible: notice.n.action.length > 0
                    implicitHeight: 22
                    implicitWidth: actText.implicitWidth + 16
                    hoverEnabled: true
                    focusPolicy: Qt.StrongFocus
                    Accessible.name: notice.n.action + ": " + notice.n.text
                    onClicked: if (notice.n.run) notice.n.run()
                    background: Rectangle {
                        radius: 6
                        color: notice.n.warn ? (act.hovered ? "#fef3c7" : "#fde68a") : (act.hovered ? "#344155" : "#263040")
                        border.width: act.visualFocus ? 2 : 0
                        border.color: Theme.accentText
                    }
                    contentItem: Text {
                        id: actText
                        text: notice.n.action
                        color: notice.n.warn ? "#0c1016" : "#e8edf4"
                        font.family: Theme.font
                        font.pixelSize: Theme.small - 1
                        font.weight: Font.DemiBold
                        horizontalAlignment: Text.AlignHCenter
                        verticalAlignment: Text.AlignVCenter
                    }
                }
            }
        }
    }
}
