// SPDX-License-Identifier: MIT
import QtQuick
import Gimbot

// What the camera does at a preset, follow you or stay put: a small label
// for the preset's card, or (plain) just the icon and words in a list.
Rectangle {
    id: root
    property bool follow: false
    property bool plain: false
    implicitWidth: row.implicitWidth + (plain ? 0 : 12)
    implicitHeight: 20
    radius: 6
    color: plain ? "transparent" : follow ? Theme.selFill : Theme.surface2
    border.width: plain ? 0 : 1
    border.color: follow ? Theme.selEdge : Theme.border
    Row {
        id: row
        anchors.centerIn: parent
        spacing: 5
        Icon {
            anchors.verticalCenter: parent.verticalCenter
            name: root.follow ? "person" : "pin"
            size: 12
            color: words.color
        }
        Text {
            id: words
            anchors.verticalCenter: parent.verticalCenter
            text: root.follow ? qsTr("Follows me") : qsTr("Stays put")
            color: root.follow && !root.plain ? Theme.selText : Theme.textMuted
            font.family: Theme.font
            font.pixelSize: Theme.small - 1
            font.weight: Font.Medium
        }
    }
}
