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
    // A real check mark column (for choose-one menus), and a fixed width for
    // the text so notes line up in their own column.
    // (Not MenuItem's own checkable: clicking that flips it locally and
    // breaks the binding to the setting it shows.)
    property bool showCheck: false
    property bool selected: false
    property real labelWidth: 0
    property bool danger: false // red text, e.g. Delete
    readonly property bool ticked: showCheck && selected
    implicitHeight: !visible ? 0 : kind === "heading" ? 28 : kind === "footnote" ? 30 : 34
    implicitWidth: Math.max(220, contentItem.implicitWidth + leftPadding + rightPadding + 8)
    font.family: Theme.font
    font.pixelSize: Theme.fontSize
    indicator: null
    contentItem: Row {
        leftPadding: 8
        spacing: 8
        Item { // the check column, also under headings so everything lines up
            visible: item.showCheck
            width: 16
            height: 16
            anchors.verticalCenter: parent.verticalCenter
            Icon { anchors.centerIn: parent; name: "check"; size: 15; color: Theme.selText; visible: item.ticked }
        }
        Text {
            anchors.verticalCenter: parent.verticalCenter
            width: item.labelWidth > 0 && item.kind === "choice" ? Math.max(item.labelWidth, implicitWidth) : implicitWidth
            text: item.text
            font.family: item.font.family
            font.pixelSize: item.kind === "choice" ? item.font.pixelSize : Theme.small - (item.kind === "heading" ? 1 : 0)
            font.weight: item.kind === "heading" ? Font.DemiBold : Font.Normal
            font.capitalization: item.kind === "heading" ? Font.AllUppercase : Font.MixedCase
            font.letterSpacing: item.kind === "heading" ? 0.5 : 0
            color: item.kind === "heading" ? Theme.textMuted : !item.enabled ? Theme.textFaint : item.danger ? Theme.danger : Theme.text
            topPadding: item.kind === "heading" ? 6 : 0
        }
        Text {
            anchors.verticalCenter: parent.verticalCenter
            visible: item.note.length > 0
            text: item.note
            font.family: item.font.family
            font.pixelSize: Theme.small
            color: Theme.textMuted
        }
    }
    background: Rectangle { radius: 6; color: item.highlighted && item.kind === "choice" ? Theme.hover : item.ticked ? Theme.selFill : "transparent" }
}
