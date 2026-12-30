// SPDX-License-Identifier: MIT
pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Layouts
import Gimbot

// Everything about tracking in one card: on/off, what to follow (the Follow
// row on the picture is the quick way to the same choice), framing, field of
// view, and (under More) follow style and auto zoom, with a link to the rest
// in Settings › Tracking.
Card {
    id: root
    title: qsTr("Tracking")
    moreKey: "moreTracking"
    flashKey: "tracking"
    signal openTrackingSettings()

    readonly property var v: Cam.values
    // How the search (Ctrl+K) finds what's only here, not in Settings too.
    readonly property var searchNames: [{ title: qsTr("Field of view"), about: qsTr("image wide narrow angle") }]
    readonly property bool on: v.mode !== 0
    // The mode the switch shows/uses: the current one, or the one it will turn on.
    readonly property int shownMode: on ? v.mode : v.lastTrackingMode
    readonly property bool usable: Cam.connected && !v.asleep

    // Paused (you moved the camera by hand) is not off: the switch stays on,
    // and Resume is on the picture.
    readonly property bool paused: !on && Cam.trackingPaused
    subtitle: !Cam.connected ? "" : on ? qsTr("On · %1").arg(Names.mode(v.mode))
                                       : Cam.presetArriving ? qsTr("Starts at %1 · %2").arg(Cam.currentPresetName).arg(Names.mode(shownMode))
                                       : paused ? qsTr("Paused · %1").arg(Names.mode(shownMode))
                                       : qsTr("Off · turns on as %1").arg(Names.mode(shownMode) || Names.mode(2))

    headerExtras: Toggle {
        id: master
        checked: root.on || root.paused
        enabled: root.usable
        accessibleName: qsTr("Tracking")
        tip: root.paused ? qsTr("Paused while the camera stays where you put it. Switch off to stop tracking (Ctrl+T resumes).")
           : root.on ? qsTr("Turn tracking off (Ctrl+T)") : qsTr("Turn tracking on in %1 mode (Ctrl+T)").arg(Names.mode(root.shownMode))
        onToggled: Cam.setTracking(checked)
    }

    ColumnLayout {
        spacing: 8
        Layout.fillWidth: true
        Caption { text: qsTr("Follow") }
        Segmented {
            Layout.fillWidth: true
            stretch: true
            options: Names.followOrder.map((m) => Names.mode(m))
            tips: Names.followOrder.map((m) => Names.modeTips[m])
            accessibleName: qsTr("What to follow")
            // Nothing is marked while tracking is off, as on the picture.
            currentIndex: root.on || root.paused ? Names.followOrder.indexOf(root.shownMode) : -1
            enabled: root.usable
            onActivated: (i) => Cam.set("mode", Names.followOrder[i])
        }
    }
    ColumnLayout {
        spacing: 8
        Layout.fillWidth: true
        Caption { text: qsTr("Framing") }
        Segmented {
            Layout.fillWidth: true
            stretch: true
            options: Names.framings
            tips: [qsTr("Keep your whole body in the picture"), qsTr("Head and shoulders down to the waist"), qsTr("Head and shoulders")]
            accessibleName: qsTr("Framing")
            currentIndex: root.shownMode === 2 ? root.v.framing : -1
            enabled: root.usable && root.shownMode === 2
            onActivated: (i) => Cam.set("framing", i)
        }
        Text { // said on screen, not hidden in a tip: it's why the buttons are grey
            visible: root.shownMode !== 2
            Layout.fillWidth: true
            text: qsTr("Only when following a Person.")
            color: Theme.textMuted
            font.family: Theme.font
            font.pixelSize: Theme.small
            wrapMode: Text.WordWrap
        }
    }
    ColumnLayout {
        spacing: 8
        Layout.fillWidth: true
        Caption { text: qsTr("Field of view"); everyApp: true }
        Segmented {
            Layout.fillWidth: true
            stretch: true
            options: Names.fovs
            tips: [qsTr("Shows the most of the room"), qsTr("A little tighter"), qsTr("Tightest view, less background")]
            accessibleName: qsTr("Field of view")
            currentIndex: root.v.fov
            enabled: root.usable
            onActivated: (i) => Cam.set("fov", i)
        }
    }

    more: [
        ColumnLayout {
            spacing: 8
            Layout.fillWidth: true
            Caption { text: qsTr("Follow style"); tip: qsTr("How the camera keeps you in the picture. Also in Settings › Tracking.") }
            Segmented {
                Layout.fillWidth: true
                stretch: true
                options: Names.styles
                tips: Names.styleTips
                accessibleName: qsTr("Follow style")
                currentIndex: root.v.trackStyle
                enabled: root.usable
                onActivated: (i) => Cam.set("trackStyle", i)
            }
        },
        QuickToggle {
            label: qsTr("Zoom in automatically")
            tip: qsTr("Keeps you a steady size in the picture while tracking")
            checked: root.v.autoZoom
            onToggled: (on) => Cam.set("autoZoom", on)
        },
        Btn {
            text: qsTr("More tracking settings")
            iconName: "sliders"
            variant: "ghost"
            compact: true
            tip: qsTr("Resuming by itself, gestures, voice commands, the tracking area and reset, in Settings")
            onClicked: root.openTrackingSettings()
        }
    ]

    // A small label, with an ⓘ that explains it on hover when there's more to say.
    component Caption: Row {
        id: cap
        property string text: ""
        property string tip: ""
        property bool everyApp: false
        spacing: 5
        Text { text: cap.text; color: Theme.textMuted; font.family: Theme.font; font.pixelSize: Theme.small }
        EveryAppMark { visible: cap.everyApp; anchors.verticalCenter: parent.verticalCenter }
        InfoTip { visible: cap.tip.length > 0; explanation: cap.tip; anchors.verticalCenter: parent.verticalCenter }
    }
    component QuickToggle: Item {
        id: qt
        property string label: ""
        property string tip: ""
        property bool checked: false
        signal toggled(bool on)
        Layout.fillWidth: true
        implicitHeight: Math.max(44, texts.implicitHeight + 8)
        ColumnLayout {
            id: texts
            anchors.left: parent.left
            anchors.right: controls.left
            anchors.rightMargin: 10
            anchors.verticalCenter: parent.verticalCenter
            spacing: 1
            Row {
                spacing: 5
                Text { text: qt.label; color: Theme.text; font.family: Theme.font; font.pixelSize: Theme.fontSize - 1 }
                InfoTip { visible: qt.tip.length > 0; explanation: qt.tip; anchors.verticalCenter: parent.verticalCenter }
            }
        }
        Row {
            id: controls
            anchors.right: parent.right
            anchors.verticalCenter: parent.verticalCenter
            spacing: 6
            Toggle {
                anchors.verticalCenter: parent.verticalCenter
                checked: qt.checked
                enabled: root.usable
                accessibleName: qt.label
                onToggled: qt.toggled(checked)
            }
        }
    }
}
