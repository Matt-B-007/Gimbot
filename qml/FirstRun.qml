// SPDX-License-Identifier: MIT
pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import Gimbot

// The first run: one question ("What will you mostly use it for?") that sets
// a sensible tracking mode and follow style, then an offer to save the view
// as the first preset. The full tour stays in Help.
Sheet {
    id: root
    title: step === 0 ? qsTr("Welcome to Gimbot") : qsTr("You're set up")
    iconName: "target"
    maxWidth: 560
    closePolicy: Popup.CloseOnEscape
    property int step: 0
    property int picked: -1
    signal saveFirstPreset()
    signal finished()

    // What each answer sets: mode (2 = Person), framing (1 = upper body) and
    // follow style (0 Balanced, 1 Room above head, 2 Quick).
    readonly property var uses: [
        { name: qsTr("Video calls"), icon: "camera", detail: qsTr("Follows you at your desk, upper body, calm"),
          done: qsTr("Following you, upper body, with Balanced style."), mode: 2, framing: 1, style: 0 },
        { name: qsTr("Streaming or recording"), icon: "layers", detail: qsTr("Follows you with room above your head"),
          done: qsTr("Following you with Room above head, good for standing or tall shots."), mode: 2, framing: 1, style: 1 },
        { name: qsTr("Teaching or desk demos"), icon: "hand", detail: qsTr("Keeps up as you move around"),
          done: qsTr("Following you with Quick style. For a whiteboard or your desk, choose them under Follow on the picture."), mode: 2, framing: 0, style: 2 }
    ]

    function choose(i) {
        const u = uses[i]
        picked = i
        Cam.set("trackStyle", u.style)
        Cam.set("framing", u.framing)
        Cam.set("mode", u.mode)
        step = 1
    }
    function finish() {
        Cam.set("tourDone", true) // the tour doesn't start by itself any more
        close()
        finished()
    }
    onOpened: { step = 0; picked = -1 }

    Text {
        Layout.fillWidth: true
        visible: root.step === 0
        text: qsTr("What will you mostly use it for?")
        color: Theme.text
        font.family: Theme.font
        font.pixelSize: Theme.fontSize + 1
        font.weight: Font.Medium
    }
    Repeater {
        model: root.uses // fixed: hidden on the second step, never rebuilt
        delegate: AbstractButtonLike {
            id: use
            required property var modelData
            required property int index
            visible: root.step === 0
            Layout.fillWidth: true
            implicitHeight: 62
            Accessible.name: modelData.name + ". " + modelData.detail
            onClicked: root.choose(index)
            RowLayout {
                anchors.fill: parent
                anchors.leftMargin: 14
                anchors.rightMargin: 14
                spacing: 14
                Rectangle {
                    implicitWidth: 36
                    implicitHeight: 36
                    radius: 10
                    color: Theme.accentSoft
                    Icon { anchors.centerIn: parent; name: use.modelData.icon; size: 18; color: Theme.accentText }
                }
                Column {
                    Layout.fillWidth: true
                    spacing: 2
                    Text { text: use.modelData.name; color: Theme.text; font.family: Theme.font; font.pixelSize: Theme.fontSize; font.weight: Font.DemiBold }
                    Text { text: use.modelData.detail; color: Theme.textMuted; font.family: Theme.font; font.pixelSize: Theme.small + 1 }
                }
                Icon { name: "chevron-right"; size: 16; color: Theme.textMuted }
            }
        }
    }
    Text {
        Layout.fillWidth: true
        visible: root.step === 0
        text: qsTr("You can change all of this later. The full tour is in Help.")
        color: Theme.textMuted
        font.family: Theme.font
        font.pixelSize: Theme.small + 1
        wrapMode: Text.WordWrap
    }

    // Step 2: what was set, the first preset, and where the tips are.
    Text {
        Layout.fillWidth: true
        visible: root.step === 1
        text: root.picked >= 0 ? root.uses[root.picked].done : ""
        color: Theme.text
        font.family: Theme.font
        font.pixelSize: Theme.fontSize
        wrapMode: Text.WordWrap
        lineHeight: 1.15
    }
    Text {
        Layout.fillWidth: true
        visible: root.step === 1
        text: qsTr("Point the camera where you like it (double-click the picture, or use the aim pad), then save it as a preset to come back to with one click.")
        color: Theme.textMuted
        font.family: Theme.font
        font.pixelSize: Theme.small + 1
        wrapMode: Text.WordWrap
        lineHeight: 1.15
    }
    RowLayout {
        visible: root.step === 1
        spacing: 8
        Kbd { text: "?" }
        Text {
            text: qsTr("Tips and shortcuts, any time")
            color: Theme.textMuted
            font.family: Theme.font
            font.pixelSize: Theme.small + 1
        }
    }

    buttons: [
        Btn {
            visible: root.step === 0
            text: qsTr("Skip")
            variant: "ghost"
            onClicked: root.finish()
        },
        Btn {
            visible: root.step === 1
            text: qsTr("Done")
            variant: "ghost"
            onClicked: root.finish()
        },
        Btn {
            visible: root.step === 1
            text: qsTr("Save this view as your first preset")
            iconName: "plus"
            variant: "primary"
            enabled: Cam.connected && Cam.presets.length < Cam.maxPresets
            onClicked: { root.finish(); root.saveFirstPreset() }
        }
    ]
}
