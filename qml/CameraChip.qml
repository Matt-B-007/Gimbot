// SPDX-License-Identifier: MIT
import QtQuick
import QtQuick.Layouts
import Gimbot

// Which camera, and whether it's awake: the same chip on every page.
Rectangle {
    implicitHeight: 34
    implicitWidth: chip.implicitWidth + 24
    radius: 17
    color: Theme.surface
    border.color: Theme.border
    Accessible.role: Accessible.StaticText
    Accessible.name: chipText.text
    RowLayout {
        id: chip
        anchors.centerIn: parent
        spacing: 8
        Rectangle {
            implicitWidth: 8; implicitHeight: 8; radius: 4
            color: !Cam.connected ? Theme.textFaint : Cam.values.asleep ? Theme.warning : Theme.success
        }
        Text {
            id: chipText
            text: Cam.connected ? Cam.model : qsTr("No camera")
            color: Theme.text
            font.family: Theme.font
            font.pixelSize: Theme.small + 1
            font.weight: Font.Medium
        }
    }
}
