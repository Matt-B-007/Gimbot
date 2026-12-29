// SPDX-License-Identifier: MIT
pragma ComponentBehavior: Bound
import QtQuick
import Gimbot

// The floating "Follow" row on the picture: Off, then the tracking modes.
Rectangle {
    // Floating tracking-mode dock, labelled "Follow": Off, then the
    // modes. Choosing a mode turns tracking on; Off (or the Tracking
    // switch, or Ctrl+T) turns it off.
    id: dockBox
    required property var preview // the Preview it belongs to (not typed: they'd depend on each other)
    anchors.horizontalCenter: parent.horizontalCenter
    anchors.bottom: parent.bottom
    anchors.bottomMargin: 16
    visible: !Cam.values.asleep && !dockBox.preview.steering && !dockBox.preview.zoneEditing
    implicitWidth: dockRow.implicitWidth + 6
    implicitHeight: dock.implicitHeight
    radius: height / 2
    color: Theme.overlay
    border.width: 1
    border.color: Qt.rgba(1, 1, 1, 0.1)
    Row {
        id: dockRow
        x: 2
        Text {
            anchors.verticalCenter: parent.verticalCenter
            leftPadding: 14
            rightPadding: 2
            text: qsTr("Follow")
            color: "#9aa6b8"
            font.family: Theme.font
            font.pixelSize: Theme.fontSize - 1
            font.weight: Font.Medium
        }
        Segmented {
            id: dock
            onVideo: true
            pill: true
            itemHeight: 38
            color: "transparent" // the box around it is the background
            border.width: 0
            readonly property var modes: [0].concat(Names.followOrder) // 0: Off
            options: modes.map((m) => m === 0 ? qsTr("Off") : Names.mode(m))
            tips: modes.map((m) => m === 0 ? qsTr("Stop tracking (Ctrl+T)") : Names.modeTips[m])
            accessibleName: qsTr("Follow: tracking mode, or Off")
            // Paused is not off, as on the Tracking switch: the mode it
            // will resume in stays marked.
            currentIndex: modes.indexOf(Cam.values.mode === 0 && Cam.trackingPaused ? Cam.values.lastTrackingMode : Cam.values.mode)
            onActivated: (i) => {
                if (modes[i] === 0) Cam.setTracking(false)
                else Cam.set("mode", modes[i])
            }
            enabled: Cam.connected
        }
    }
}
