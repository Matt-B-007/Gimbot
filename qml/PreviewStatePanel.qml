// SPDX-License-Identifier: MIT
pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Layouts
import Gimbot

// What the picture area shows when there is no video: why, and what to do
// (turn the preview on, try again, or which app has the camera).
ColumnLayout {
    id: statePanel
    required property var preview // the Preview it belongs to (not typed: they'd depend on each other)
    z: 3 // above the picture's click area, so its buttons can be pressed
    anchors.centerIn: parent
    width: Math.min(parent.width - 48, 480)
    spacing: 12
    visible: !statePanel.preview.videoRunning && !Cam.values.asleep
    readonly property bool busy: statePanel.preview.error.length > 0
    // Who has the camera, when it can be seen ({app, name, obs}).
    property var user: ({})
    readonly property string userName: user.name !== undefined ? user.name : ""
    function lookUp() { user = busy ? Platform.cameraUser(statePanel.preview.device !== null ? Platform.devicePath(statePanel.preview.device) : "") : ({}) }
    onBusyChanged: lookUp()
    readonly property bool off: !Cam.values.previewEnabled
    Rectangle {
        Layout.alignment: Qt.AlignHCenter
        implicitWidth: 60
        implicitHeight: 60
        radius: 30
        color: statePanel.busy ? Qt.rgba(0.984, 0.749, 0.141, 0.10) : "#1a212c"
        border.color: statePanel.busy ? Qt.rgba(0.984, 0.749, 0.141, 0.45) : "#364459"
        Icon {
            anchors.centerIn: parent
            name: statePanel.busy ? "alert" : statePanel.off ? "eye-off" : "camera"
            color: statePanel.busy ? "#fbbf24" : "#9aa6b8"
            size: 28
            stroke: 1.8
        }
    }
    Text {
        Layout.fillWidth: true
        horizontalAlignment: Text.AlignHCenter
        wrapMode: Text.WordWrap
        color: "#e8edf4"
        font.family: Theme.displayFont
        font.pixelSize: 22
        text: statePanel.busy ? (statePanel.userName.length > 0 ? qsTr("%1 is using the camera").arg(statePanel.userName)
                                                                 : qsTr("Another app is using the picture"))
            : statePanel.off ? qsTr("The camera is free for other apps")
            : Cam.simulated ? qsTr("Simulated camera, no video")
            : statePanel.preview.device === null ? qsTr("Looking for the camera's video…")
            : qsTr("Starting preview…")
    }
    Text {
        Layout.fillWidth: true
        visible: statePanel.busy || statePanel.off || Cam.simulated
        horizontalAlignment: Text.AlignHCenter
        wrapMode: Text.WordWrap
        lineHeight: 1.15
        color: "#9aa6b8"
        font.family: Theme.font
        font.pixelSize: Theme.fontSize
        text: statePanel.busy
            ? (statePanel.user.obs === true
               ? qsTr("To use the camera in a call as well, click Start Virtual Camera in OBS, then pick “OBS Virtual Camera” in the call app. Tracking, aiming, zoom and presets still work here.")
               : statePanel.userName.length > 0
                 ? qsTr("%1 has the camera's video, so the preview can't show it here. Tracking, aiming, zoom and presets still work.").arg(statePanel.userName)
                 : qsTr("A video call or recording app has the camera's video, so the preview can't show it here. Tracking, aiming, zoom and presets still work."))
            : statePanel.off ? qsTr("The preview is off, so a call, OBS or any other app can use the camera's video. Tracking, aiming, zoom and presets all still work here.")
            : qsTr("Every control works; settings are kept in memory.")
    }
    RowLayout {
        Layout.alignment: Qt.AlignHCenter
        Layout.topMargin: 4
        spacing: 10
        visible: statePanel.busy || statePanel.off
        Btn {
            variant: "primary"
            glow: true
            text: statePanel.busy ? qsTr("Try the preview again") : qsTr("Turn the preview on")
            onClicked: {
                if (statePanel.off) { Cam.set("previewEnabled", true); return }
                statePanel.preview.retry()
                statePanel.lookUp()
            }
        }
        Btn {
            visible: statePanel.busy
            variant: "ghost"
            onVideo: true
            text: qsTr("Hide the preview")
            onClicked: Cam.set("previewEnabled", false)
        }
    }
    Text {
        Layout.fillWidth: true
        visible: statePanel.busy
        horizontalAlignment: Text.AlignHCenter
        wrapMode: Text.WordWrap
        color: "#9aa6b8"
        font.family: Theme.font
        font.pixelSize: Theme.small
        text: qsTr("The preview comes back by itself when the other app lets go of the camera.")
    }
}
