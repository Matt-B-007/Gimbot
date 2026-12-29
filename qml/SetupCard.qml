// SPDX-License-Identifier: MIT
import QtQuick
import QtQuick.Layouts
import Gimbot

// After the first-run question: what was set up, and what to do next. A card
// beside the picture rather than a window over it, because the next step is
// to point the camera, on the picture.
Card {
    id: root
    property string done: "" // what the answer set; empty hides the card
    signal finished()
    signal saveView()
    title: qsTr("You're set up")
    subtitle: done
    visible: done.length > 0

    component Step: RowLayout {
        id: line
        property int number: 1
        property string text: ""
        Layout.fillWidth: true
        spacing: 10
        Rectangle {
            Layout.alignment: Qt.AlignTop
            implicitWidth: 22
            implicitHeight: 22
            radius: 11
            color: Theme.accentSoft
            Text { anchors.centerIn: parent; text: line.number; color: Theme.accentText; font.family: Theme.font; font.pixelSize: Theme.small; font.weight: Font.DemiBold }
        }
        Text {
            Layout.fillWidth: true
            text: line.text
            color: Theme.text
            font.family: Theme.font
            font.pixelSize: Theme.small + 1
            wrapMode: Text.WordWrap
            lineHeight: 1.15
        }
    }
    Step { number: 1; text: qsTr("Point the camera: double-click the picture, or use the dial under Aim.") }
    Step { number: 2; text: qsTr("Save the view as a preset, to come back to it with one click.") }
    Step { number: 3; text: qsTr("Before a call, press “Free for calls” on the picture, so the call app gets the camera.") }

    RowLayout {
        Layout.fillWidth: true
        spacing: 8
        Btn {
            text: qsTr("Save this view")
            iconName: "plus"
            variant: "primary"
            compact: true
            enabled: Cam.connected && !Cam.values.asleep && Cam.presets.length < Cam.maxPresets
            onClicked: root.saveView()
        }
        Btn { text: qsTr("Done"); variant: "ghost"; compact: true; onClicked: root.finished() }
        Item { Layout.fillWidth: true }
    }
}
