// SPDX-License-Identifier: MIT
import QtQuick
import QtQuick.Controls
import Gimbot

// "… also on the Studio page": a section whose settings are in both places
// says so once, and takes you to the card there, which flashes.
AbstractButton {
    id: root
    property string key: "" // the card: "tracking" or "aim"
    text: qsTr("Also on the Studio page")
    implicitWidth: label.implicitWidth
    implicitHeight: label.implicitHeight + 2
    hoverEnabled: true
    focusPolicy: Qt.TabFocus
    Accessible.role: Accessible.Link
    Accessible.name: root.text
    onClicked: Highlight.goTo(root.key)
    background: Rectangle {
        radius: 3
        color: "transparent"
        border.width: root.visualFocus ? 2 : 0
        border.color: Theme.accent
    }
    contentItem: Text {
        id: label
        text: root.text
        color: Theme.accentText
        font.family: Theme.font
        font.pixelSize: Theme.small
        font.underline: root.hovered
    }
    HoverHandler { cursorShape: Qt.PointingHandCursor }
}
