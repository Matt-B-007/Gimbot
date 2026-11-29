// SPDX-License-Identifier: MIT
import QtQuick
import QtQuick.Controls

// A menu item in the app's style, for menus built from a list. kind
// "heading" is a small group title and "footnote" a faint line of help;
// note is advice shown faintly after the text.
MenuItem {
    id: item
    property string kind: "choice"
    property string note: ""
    implicitHeight: !visible ? 0 : kind === "heading" ? 28 : kind === "footnote" ? 30 : 34
    implicitWidth: Math.max(220, contentItem.implicitWidth + leftPadding + rightPadding + 8)
    font.family: Theme.font
    font.pixelSize: Theme.fontSize
    contentItem: Row {
        leftPadding: 8
        spacing: 10
        Text {
            anchors.verticalCenter: parent.verticalCenter
            text: item.text
            font.family: item.font.family
            font.pixelSize: item.kind === "choice" ? item.font.pixelSize : Theme.small
            font.weight: item.kind === "heading" ? Font.DemiBold : Font.Normal
            color: item.kind === "heading" ? Theme.textMuted : item.enabled ? Theme.text : Theme.textFaint
            topPadding: item.kind === "heading" ? 6 : 0
        }
        Text {
            anchors.verticalCenter: parent.verticalCenter
            visible: item.note.length > 0
            text: item.note
            font.family: item.font.family
            font.pixelSize: Theme.small
            color: Theme.textFaint
        }
    }
    background: Rectangle { radius: 6; color: item.highlighted && item.kind === "choice" ? Theme.hover : "transparent" }
}
