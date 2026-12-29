// SPDX-License-Identifier: MIT
import QtQuick
import QtQml.Models
import QtQuick.Layouts
import Gimbot

// The Studio page's top bar: camera chip, profile switcher, command search,
// sleep, the sleep timer, and an update when one is ready.
RowLayout {
    id: root
    property bool hideUpdate: false // the README pictures show no pending update
    signal openPalette()
    signal openProfiles()
    signal saveProfile()
    signal openUpdate()
    spacing: 10
    // Icons only in a narrow window. Decided from the room the page gives it
    // (set by the Studio), not from its own width: its full-size buttons
    // would otherwise hold it wide, so it could never become compact once
    // the window had been wide.
    // The switch waits a moment: made during the page's own layout pass
    // (while the window is resized), Qt 6.4 can drop the re-layout and keep
    // the wide button sizes.
    property real room: width
    property bool compactBar: false
    // What the full buttons need: more while an update or a profile shows.
    readonly property bool updateShown: !hideUpdate && Updater.state === "available" && Updater.installState === "idle"
    readonly property real fullWidth: 990 + (updateShown ? 130 : 0) + (Cam.activeProfile.length > 0 ? 70 : 0)
    readonly property bool wantCompact: room < fullWidth
    onWantCompactChanged: compactTimer.restart()
    Component.onCompleted: compactBar = wantCompact
    Timer { id: compactTimer; interval: 0; onTriggered: root.compactBar = root.wantCompact }

    Text { // the logo lives in the strip on the left now
        text: qsTr("Studio")
        color: Theme.text
        font.family: Theme.displayFont
        font.pixelSize: 24
        font.letterSpacing: -0.2
        Accessible.role: Accessible.Heading
    }

    CameraChip { Layout.leftMargin: 6 }

    AbstractButtonLike { // profile switcher
        id: profileBtn
        implicitHeight: 34
        implicitWidth: profileRow.implicitWidth + 26
        corner: 17
        Accessible.name: Cam.activeProfile.length > 0 ? qsTr("Profile: %1. Switch profile").arg(Cam.activeProfile) : qsTr("Switch profile")
        onClicked: profileMenu.popup(profileBtn, 0, profileBtn.height + 6)
        Tip { visible: profileBtn.hovered && !profileMenu.visible; text: qsTr("Switch your whole setup at once, like “Meetings” or “Streaming”") }
        RowLayout {
            id: profileRow
            anchors.centerIn: parent
            spacing: 7
            Icon { name: "layers"; size: 15; color: Cam.activeProfile.length > 0 ? Theme.accentText : Theme.textMuted }
            Text {
                text: Cam.activeProfile.length > 0 ? Cam.activeProfile : qsTr("Profiles")
                color: Theme.text
                font.family: Theme.font
                font.pixelSize: Theme.small + 1
                font.weight: Font.Medium
                elide: Text.ElideRight
                Layout.maximumWidth: 140
            }
            Icon { name: "chevron-down"; size: 13; color: Theme.textMuted }
        }
    }
    StyledMenu {
        id: profileMenu
        Instantiator {
            model: Cam.profiles
            delegate: MenuEntry {
                required property string modelData
                text: (Cam.activeProfile === modelData ? "✓  " : "     ") + modelData
                enabled: Cam.connected
                onTriggered: Cam.applyProfile(modelData)
            }
            onObjectAdded: (index, object) => profileMenu.insertItem(index, object)
            onObjectRemoved: (index, object) => profileMenu.removeItem(object)
        }
        MenuEntry { text: Cam.profiles.length === 0 ? qsTr("No profiles yet") : ""; enabled: false; visible: Cam.profiles.length === 0; height: visible ? implicitHeight : 0 }
        MenuLine {}
        MenuEntry { text: qsTr("Save current setup as a profile…"); onTriggered: root.saveProfile() }
        MenuEntry { text: qsTr("Manage profiles…"); onTriggered: root.openProfiles() }
    }

    Item { Layout.fillWidth: true }

    AbstractButtonLike { // command search
        id: search
        Layout.preferredWidth: root.compactBar ? 44 : 240
        Layout.minimumWidth: root.compactBar ? 44 : 140
        implicitHeight: 36
        onClicked: root.openPalette()
        Accessible.name: qsTr("Search commands and settings")
        Tip { visible: search.hovered && root.compactBar; text: qsTr("Search commands and settings"); shortcut: "Ctrl K" }
        RowLayout {
            anchors.fill: parent
            anchors.leftMargin: 12
            anchors.rightMargin: 8
            spacing: 10
            Icon { name: "search"; size: 15; color: Theme.textMuted }
            Text {
                visible: !root.compactBar
                text: qsTr("Search")
                color: Theme.textMuted
                font.family: Theme.font
                font.pixelSize: Theme.small + 1
                Layout.fillWidth: true
                elide: Text.ElideRight
            }
            Kbd { text: "Ctrl K"; visible: !root.compactBar }
        }
    }

    Btn {
        text: root.compactBar ? "" : Cam.values.asleep ? qsTr("Wake") : qsTr("Sleep")
        iconName: "moon"
        compact: false
        implicitHeight: 36
        enabled: Cam.connected
        tip: Cam.values.asleep ? qsTr("Wake the camera") : qsTr("Put the camera to sleep. Other apps see a privacy screen.")
        shortcut: "Ctrl L"
        onClicked: Cam.set("asleep", !Cam.values.asleep)
    }
    Btn { // the sleep timer: its own button, apart from Sleep
        id: sleepMenuBtn
        readonly property int minutes: Math.round(Cam.values.sleepTimer / 60)
        text: root.compactBar ? "" : minutes <= 0 ? qsTr("Timer: off") : minutes >= 60 ? qsTr("Timer: %1 h").arg(minutes / 60) : qsTr("Timer: %1 min").arg(minutes)
        iconName: "clock"
        variant: "ghost"
        compact: true
        implicitHeight: 36
        tip: sleepMenu.visible ? "" // the menu says it itself
           : minutes > 0 ? qsTr("Sleep timer: sleeps after %1 minutes without use").arg(minutes) : qsTr("Sleep timer: off")
        Accessible.name: tip
        enabled: Cam.connected
        onClicked: sleepMenu.popup(sleepMenuBtn, 0, sleepMenuBtn.height + 6)
    }
    StyledMenu {
        id: sleepMenu
        MenuEntry { text: qsTr("Sleep when unused for"); kind: "heading"; showCheck: true; enabled: false }
        Instantiator {
            model: Names.sleepTimes
            delegate: MenuEntry {
                required property int index
                required property string modelData
                text: modelData
                showCheck: true
                selected: Cam.values.sleepTimer === Names.sleepSeconds[index]
                onTriggered: Cam.set("sleepTimer", Names.sleepSeconds[index])
            }
            onObjectAdded: (index, object) => sleepMenu.insertItem(index + 1, object)
            onObjectRemoved: (index, object) => sleepMenu.removeItem(object)
        }
    }
    Btn { // shown while an update is ready; opens the update dialog
        visible: root.updateShown
        text: root.compactBar ? "" : qsTr("Update ready")
        iconName: "download"
        variant: "secondary"
        tip: qsTr("Gimbot %1 is ready to install").arg(Updater.latestVersion)
        onClicked: root.openUpdate()
        Rectangle { // amber dot: needs attention
            anchors.right: parent.right
            anchors.top: parent.top
            anchors.margins: 5
            width: 8
            height: 8
            radius: 4
            color: Theme.warning
        }
    }
}
