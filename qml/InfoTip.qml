// SPDX-License-Identifier: MIT
import QtQuick
import QtQuick.Controls
import Gimbot

// A small ⓘ beside a label: the longer explanation, on hover or keyboard
// focus, so the screen itself stays short.
AbstractButton {
    id: root
    property string explanation: ""
    implicitWidth: 16
    implicitHeight: 16
    hoverEnabled: true
    focusPolicy: Qt.TabFocus
    Accessible.role: Accessible.StaticText
    Accessible.name: root.explanation
    contentItem: Icon { name: "info"; size: 14; color: root.hovered || root.visualFocus ? Theme.text : Theme.textMuted }
    background: Rectangle {
        radius: 8
        color: "transparent"
        border.width: root.visualFocus ? 2 : 0
        border.color: Theme.accent
    }
    Tip { visible: (root.hovered || root.visualFocus) && root.explanation.length > 0; text: root.explanation }
}
