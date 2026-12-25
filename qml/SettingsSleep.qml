// SPDX-License-Identifier: MIT
pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Layouts
import Gimbot

// Settings › Sleep: the sleep timer, the picture while asleep, the microphone.
// One of the four groups on the Settings page (SettingsPage.qml), which
// passes itself in as page: its state (page.v, page.connected) and signals.
ColumnLayout {
    id: group
    required property var page // the SettingsPage (not typed: the two files would depend on each other)
    spacing: 20
    // ------------------------------------------------ sleep
    SettingsSection {
        sectionId: "sleep"
        navGroup: "sleep"
        title: qsTr("Sleep")
        help: qsTr("When the camera goes to sleep, and what it shows and hears meanwhile.")
        SettingRow {
            label: qsTr("Go to sleep when idle")
            Select {
                readonly property var seconds: [0, 300, 600, 1800, 3600]
                model: [qsTr("Never"), qsTr("After 5 minutes"), qsTr("After 10 minutes"), qsTr("After 30 minutes"), qsTr("After 1 hour")]
                currentIndex: Math.max(0, seconds.indexOf(group.page.v.sleepTimer))
                onActivated: (i) => Cam.set("sleepTimer", seconds[i])
            }
        }
        SettingRow {
            label: qsTr("Picture on the camera while asleep")
            description: qsTr("One of the three pictures saved on the camera")
            SleepPicturePicker { enabled: group.page.connected && group.page.v.hasSleepPicture; showLabel: false }
        }
        SettingRow {
            label: qsTr("Keep the microphone on while asleep")
            showDescription: true
            divider: false
            description: qsTr("Other apps can still hear you while the camera sleeps")
            Toggle { checked: group.page.v.micDuringSleep; enabled: group.page.connected; onToggled: Cam.set("micDuringSleep", checked) }
        }
    }
}
