// SPDX-License-Identifier: MIT
import QtQuick
import QtQuick.Controls
import Gimbot

// "Also on the Studio page": a setting that is in both places says so, and
// takes you to the other copy, which flashes.
AbstractButton {
    id: root
    property string key: ""          // the setting, as Flash names it
    property string page: "studio"   // where the other copy is
    text: page === "studio" ? qsTr("Also on the Studio page") : qsTr("Also in Settings")
    implicitWidth: label.implicitWidth
    implicitHeight: label.implicitHeight + 2
    hoverEnabled: true
    focusPolicy: Qt.TabFocus
    Accessible.role: Accessible.Link
    Accessible.name: root.text
    onClicked: Highlight.goTo(root.page, root.key)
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
