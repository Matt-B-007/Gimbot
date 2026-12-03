// SPDX-License-Identifier: MIT
import QtQuick
import QtQuick.Controls
import Gimbot

// A small broadcast sign: this changes what every app sees (Zoom, OBS…), not
// only Gimbot's preview. Its tip says so.
AbstractButton {
    id: root
    property string explanation: qsTr("Changes what every app sees, not just this preview")
    implicitWidth: 16
    implicitHeight: 16
    hoverEnabled: true
    focusPolicy: Qt.TabFocus
    Accessible.role: Accessible.StaticText
    Accessible.name: root.explanation
    contentItem: Icon { name: "broadcast"; size: 14; color: root.hovered || root.visualFocus ? Theme.text : Theme.textMuted }
    background: Rectangle {
        radius: 8
        color: "transparent"
        border.width: root.visualFocus ? 2 : 0
        border.color: Theme.accent
    }
    Tip { visible: root.hovered || root.visualFocus; text: root.explanation }
}
