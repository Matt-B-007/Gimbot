// SPDX-License-Identifier: MIT
import QtQuick
import QtQuick.Layouts
import Gimbot

// One line in a settings list: label on the left (its description as an ⓘ
// tip, or under it when showDescription is set: for status lines, warnings
// and lines too important to hide; and "Also on the Studio page"), a control on the right, and a divider underneath. Positioned
// with anchors (not a layout) so wrapping text can never make it resize in a
// loop.
Item {
    id: root
    property string label: ""
    property string description: ""
    property bool showDescription: false
    property bool divider: true
    property bool dim: false
    property string alsoKey: "" // also on the Studio page: a link that shows it there
    default property alias control: slot.data
    readonly property bool hasTip: !showDescription && description.length > 0

    Layout.fillWidth: true
    implicitHeight: Math.max(56, labels.implicitHeight + 20, slot.implicitHeight + 16)
    opacity: dim ? 0.45 : 1

    Column {
        id: labels
        anchors.left: parent.left
        anchors.right: slot.left
        anchors.rightMargin: (slot.width > 0 ? 16 : 0) + (root.hasTip ? 24 : 0) // room for the ⓘ
        anchors.verticalCenter: parent.verticalCenter
        spacing: 2
        Text {
            id: labelText
            width: parent.width
            text: root.label
            color: Theme.text
            font.family: Theme.font
            font.pixelSize: Theme.fontSize
            wrapMode: Text.WordWrap
        }
        Text {
            width: parent.width
            visible: root.showDescription && root.description.length > 0
            text: root.description
            color: Theme.textMuted
            font.family: Theme.font
            font.pixelSize: Theme.small + 1
            wrapMode: Text.WordWrap
        }
        AlsoLink { visible: root.alsoKey.length > 0; key: root.alsoKey }
    }
    InfoTip { // just after the label's first line
        visible: root.hasTip
        explanation: root.description
        x: labels.x + Math.min(labelText.implicitWidth, labels.width) + 6
        y: labels.y + 2
    }
    Row {
        id: slot
        anchors.right: parent.right
        anchors.verticalCenter: parent.verticalCenter
        spacing: 8
    }
    Rectangle {
        visible: root.divider
        anchors.bottom: parent.bottom
        width: parent.width
        height: 1
        color: Theme.border
    }
}
