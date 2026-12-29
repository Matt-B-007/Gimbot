// SPDX-License-Identifier: MIT
pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Controls
import Gimbot

// The Lock on the preview bar: while locked, double-click, drag and scroll
// on the picture leave the camera alone (the aim pad and keys still work).
AbstractButton { // aiming lock
    id: lockBtn
    required property var preview // the Preview it belongs to (not typed: they'd depend on each other)
    implicitHeight: 28
    implicitWidth: lockRow.implicitWidth + 18
    leftPadding: 9
    rightPadding: 9
    hoverEnabled: true
    focusPolicy: Qt.StrongFocus
    checkable: true
    checked: lockBtn.preview.locked
    onClicked: Cam.set("aimLocked", !lockBtn.preview.locked) // the setting stays the truth
    Accessible.name: lockBtn.preview.locked ? qsTr("Aiming locked. Unlock") : qsTr("Lock aiming on the picture")
    Tip {
        visible: lockBtn.hovered
        text: lockBtn.preview.locked ? qsTr("Unlock: double-click, drag and scroll on the picture move the camera again")
                          : qsTr("Lock aiming: double-click, drag and scroll on the picture won't move the camera. The aim pad and keys still work.")
        shortcut: "Ctrl Shift A"
    }
    background: Rectangle {
        radius: 14
        color: lockBtn.preview.locked ? Qt.rgba(0.984, 0.749, 0.141, 0.18) : lockBtn.hovered ? Qt.rgba(1, 1, 1, 0.1) : "transparent"
        border.width: lockBtn.visualFocus ? 2 : lockBtn.preview.locked ? 1 : 0
        border.color: lockBtn.visualFocus ? Theme.accentText : Qt.rgba(0.984, 0.749, 0.141, 0.6)
    }
    contentItem: Row {
        id: lockRow
        spacing: 6
        Icon { name: lockBtn.preview.locked ? "lock" : "unlock"; size: 14; color: lockBtn.preview.locked ? "#fde68a" : "#e8edf4"; anchors.verticalCenter: parent.verticalCenter }
        Text {
            anchors.verticalCenter: parent.verticalCenter
            text: lockBtn.preview.locked ? qsTr("Aiming locked") : qsTr("Lock")
            color: "#e8edf4"
            font.family: Theme.font
            font.pixelSize: Theme.small
            font.weight: Font.Medium
        }
    }
}
