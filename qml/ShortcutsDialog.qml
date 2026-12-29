// SPDX-License-Identifier: MIT
pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Layouts

// What the mouse does on the picture and the presets, and every keyboard
// shortcut, on one page. Opens with ? or Help › Tips and shortcuts.
Sheet {
    id: root
    title: qsTr("Tips and shortcuts")
    iconName: "help"
    maxWidth: 560
    readonly property var groups: [
        { name: qsTr("Mouse"), keys: [
            [qsTr("Double-click"), qsTr("Point the camera at that spot in the picture")],
            [qsTr("Drag"), qsTr("Steer from the picture, at the Steering speed, the way you drag")],
            [qsTr("Shift + drag"), qsTr("Fine moves: a quarter of the speed (the dial and arrow keys too)")],
            [qsTr("Scroll"), qsTr("Zoom in and out on the picture")],
            [qsTr("Right-click a preset"), qsTr("Update, rename, start here or delete it (or use its ⋯)")],
            [qsTr("Drag a preset"), qsTr("Put the presets in a different order")] ] },
        { name: qsTr("Keyboard"), keys: [
            ["↑ ↓ ← →", qsTr("Move the camera (hold; two keys go diagonally)")],
            ["Home", qsTr("Point straight ahead")],
            ["+  −", qsTr("Zoom in and out")],
            ["Ctrl T", qsTr("Tracking on or off")],
            ["Ctrl L", qsTr("Sleep or wake")],
            ["Ctrl 1–3", qsTr("Go to a preset")],
            ["Ctrl Shift A", qsTr("Lock or unlock aiming on the picture (or its Lock button)")] ] },
        { name: qsTr("App"), keys: [
            ["Ctrl K", qsTr("Search commands and settings")],
            ["Ctrl ,", qsTr("Settings")],
            ["?", qsTr("This page")],
            ["Esc", qsTr("Close / back")],
            ["Ctrl Q", qsTr("Quit")] ] }
    ]

    Repeater {
        model: root.groups
        ColumnLayout {
            id: group
            required property var modelData
            Layout.fillWidth: true
            spacing: 6
            Text {
                text: group.modelData.name
                color: Theme.textMuted
                font.family: Theme.font
                font.pixelSize: Theme.small
                font.weight: Font.DemiBold
                font.capitalization: Font.AllUppercase
                Layout.topMargin: 4
            }
            Repeater {
                model: group.modelData.keys
                RowLayout {
                    id: keyRow
                    required property var modelData
                    Layout.fillWidth: true
                    spacing: 12
                    Text {
                        text: keyRow.modelData[1]
                        color: Theme.text
                        font.family: Theme.font
                        font.pixelSize: Theme.fontSize - 1
                        Layout.fillWidth: true
                        wrapMode: Text.WordWrap
                    }
                    Kbd { text: keyRow.modelData[0] }
                }
            }
        }
    }

    buttons: [
        Item { Layout.fillWidth: true },
        Btn { text: qsTr("Close"); variant: "primary"; onClicked: root.close() }
    ]
}
