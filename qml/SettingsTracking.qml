// SPDX-License-Identifier: MIT
pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Layouts
import Gimbot

// Settings › Tracking: follow, gestures, microphone and voice, and the tracking area.
// One of the four groups on the Settings page (SettingsPage.qml), which
// passes itself in as page: its state (page.v, page.connected) and signals.
ColumnLayout {
    id: group
    required property var page // the SettingsPage (not typed: the two files would depend on each other)
    spacing: 20
    // ------------------------------------------------ tracking
    SettingsSection {
        sectionId: "tracking"
        navGroup: "tracking"
        title: qsTr("Tracking")
        help: qsTr("How the camera behaves while it follows you.")
        AlsoLink { key: "tracking"; text: qsTr("Follow style, framing and auto zoom are also on the Studio page") }
        SettingRow {
            label: qsTr("Follow style")
            description: qsTr("How the camera keeps you in the picture")
            showDescription: true
            Segmented {
                options: Names.styles
                tips: Names.styleTips
                accessibleName: qsTr("Follow style")
                currentIndex: group.page.v.trackStyle
                onActivated: (i) => Cam.set("trackStyle", i)
            }
        }
        SettingRow {
            // Framing belongs to Person; the reason it's grey stays on screen.
            readonly property bool person: (group.page.v.mode !== 0 ? group.page.v.mode : group.page.v.lastTrackingMode) === 2
            id: framingRow
            label: qsTr("Framing")
            description: person ? qsTr("How much of you stays in the picture")
                                : qsTr("Only when following a Person. Choose Person on the Studio page to use it.")
            showDescription: true
            Segmented {
                options: Names.framings
                accessibleName: qsTr("Framing")
                currentIndex: framingRow.person ? group.page.v.framing : -1
                enabled: group.page.connected && !group.page.v.asleep && framingRow.person
                onActivated: (i) => Cam.set("framing", i)
            }
        }
        SettingRow {
            label: qsTr("Zoom in automatically while tracking")
            Toggle { checked: group.page.v.autoZoom; onToggled: Cam.set("autoZoom", checked) }
        }
        SettingRow {
            label: qsTr("Resume tracking by itself")
            description: qsTr("After you move the camera by hand, turn tracking back on once you stop")
            Toggle { checked: group.page.v.autoResume; onToggled: Cam.set("autoResume", checked) }
        }
        SliderRow {
            Layout.fillWidth: true
            visible: group.page.v.autoResume
            label: qsTr("Resume after")
            from: 2; to: 30; stepSize: 1
            value: group.page.v.autoResumeSeconds
            valueText: qsTr("%1 s").arg(group.page.v.autoResumeSeconds)
            onMoved: (x) => Cam.set("autoResumeSeconds", Math.round(x))
        }
        SettingRow {
            label: qsTr("After going to a preset")
            description: qsTr("If tracking was on when you chose the preset. “Ask” offers both on the picture, and remembers what you pick.")
            divider: false
            Select {
                implicitWidth: 200
                model: [qsTr("Ask"), qsTr("Keep following me"), qsTr("Stay at the preset")]
                accessibleName: qsTr("After going to a preset")
                currentIndex: group.page.v.presetFollow
                onActivated: (i) => Cam.set("presetFollow", i)
            }
        }
    }
    // ------------------------------------------------ gestures
    SettingsSection {
        sectionId: "gestures"
        navGroup: "tracking"
        title: qsTr("Gestures")
        SettingRow {
            label: qsTr("Select or release the target")
            description: qsTr("Raise an open palm")
            Toggle { checked: group.page.v.gestureSelect; onToggled: Cam.set("gestureSelect", checked) }
        }
        SettingRow {
            label: qsTr("Zoom in and out")
            description: qsTr("Make an L shape with your thumb and finger")
            Toggle { checked: group.page.v.gestureZoom; onToggled: Cam.set("gestureZoom", checked) }
        }
        SettingRow {
            label: qsTr("Dynamic zoom")
            Toggle { checked: group.page.v.gestureDynamic; onToggled: Cam.set("gestureDynamic", checked) }
        }
        SettingRow {
            label: qsTr("Reverse dynamic zoom direction")
            divider: false
            dim: !group.page.v.gestureDynamic
            Toggle { checked: group.page.v.gestureReverse; enabled: group.page.v.gestureDynamic; onToggled: Cam.set("gestureReverse", checked) }
        }
    }
    // ------------------------------------------------ microphone and voice
    SettingsSection {
        sectionId: "voice"
        navGroup: "tracking"
        title: qsTr("Microphone and voice")
        help: qsTr("How the camera’s microphone sounds, and the commands you can say to it.")
        SettingRow {
            label: qsTr("Automatic mic volume")
            description: qsTr("Evens out loud and quiet speech")
            Toggle { checked: group.page.v.audioAutoGain; enabled: group.page.connected; onToggled: Cam.set("audioAutoGain", checked) }
        }
        SettingRow {
            id: voiceMaster
            label: qsTr("Voice commands")
            Toggle {
                checked: group.page.anyVoice
                enabled: group.page.connected
                onToggled: { for (let i = 0; i < 7; ++i) Cam.set("voice" + i, checked) }
            }
        }
        SettingRow {
            label: qsTr("Language")
            Segmented {
                implicitWidth: 220
                stretch: true
                options: [qsTr("English"), qsTr("Chinese")]
                currentIndex: group.page.v.voiceLanguage === 0 ? 1 : 0
                enabled: group.page.connected
                onActivated: (i) => Cam.set("voiceLanguage", i === 0 ? 1 : 0)
            }
        }
        GridLayout {
            Layout.fillWidth: true
            columns: group.page.width > 820 ? 2 : 1 // from the page, not itself (see SettingsCamera)
            columnSpacing: 8
            rowSpacing: 8
            Repeater {
                model: ["Hi Tiny", "Sleep Tiny", "Track me", "Unlock", "Zoom in", "Zoom out", qsTr("Preset position 1, 2, 3")]
                Rectangle {
                    id: voiceRow
                    required property int index
                    required property string modelData
                    Layout.fillWidth: true
                    Layout.preferredWidth: 1 // equal columns
                    implicitHeight: 52
                    radius: Theme.radius
                    color: Theme.surface2
                    RowLayout {
                        anchors.fill: parent
                        anchors.leftMargin: 14
                        anchors.rightMargin: 10
                        Text {
                            text: "“" + voiceRow.modelData + "”"
                            color: Theme.text
                            font.family: Theme.font
                            font.pixelSize: Theme.fontSize - 1
                            Layout.fillWidth: true
                            elide: Text.ElideRight
                        }
                        Toggle {
                            checked: group.page.v["voice" + voiceRow.index]
                            enabled: group.page.connected
                            Accessible.name: voiceRow.modelData
                            onToggled: Cam.set("voice" + voiceRow.index, checked)
                        }
                    }
                }
            }
        }
    }
    // ------------------------------------------------ tracking area
    SettingsSection {
        sectionId: "area"
        navGroup: "tracking"
        title: qsTr("Tracking area")
        help: qsTr("Keep tracking inside a set area, so the camera never turns toward a window or a door.")
        SettingRow {
            label: qsTr("Guide light while adjusting the tracking area")
            description: qsTr("The camera's light shows a pattern while you change the area")
            Toggle { checked: group.page.v.guideLight; onToggled: Cam.set("guideLight", checked) }
        }
        headerExtras: Toggle {
            checked: group.page.v.zoneEnabled
            enabled: group.page.connected
            Accessible.name: qsTr("Limit tracking to an area")
            onToggled: Cam.set("zoneEnabled", checked)
        }

        SettingRow {
            label: qsTr("Draw it on the picture")
            description: qsTr("Drag its corners over the live picture, with the whole turning range below it")
            Btn { text: qsTr("Draw on the picture"); iconName: "area"; compact: true; enabled: group.page.connected && !group.page.v.asleep; onClicked: group.page.drawArea() }
        }
        GridLayout {
            Layout.fillWidth: true
            columns: 2
            columnSpacing: 24
            rowSpacing: 16
            enabled: group.page.connected
            SliderRow {
                Layout.fillWidth: true
                Layout.preferredWidth: 1 // equal columns
                label: qsTr("Left edge")
                from: -120; to: 0; stepSize: 1
                value: group.page.v.zoneYawMin
                valueText: Math.round(-group.page.v.zoneYawMin) + "°"
                onMoved: (x) => Cam.setZoneEdges(Math.round(x), group.page.v.zoneYawMax, group.page.v.zonePitchMin, group.page.v.zonePitchMax)
            }
            SliderRow {
                Layout.fillWidth: true
                Layout.preferredWidth: 1 // equal columns
                label: qsTr("Right edge")
                from: 0; to: 120; stepSize: 1
                value: group.page.v.zoneYawMax
                valueText: Math.round(group.page.v.zoneYawMax) + "°"
                onMoved: (x) => Cam.setZoneEdges(group.page.v.zoneYawMin, Math.round(x), group.page.v.zonePitchMin, group.page.v.zonePitchMax)
            }
            SliderRow {
                Layout.fillWidth: true
                Layout.preferredWidth: 1 // equal columns
                label: qsTr("Top edge")
                from: 0; to: 90; stepSize: 1
                value: -group.page.v.zonePitchMin
                valueText: Math.round(-group.page.v.zonePitchMin) + "° " + qsTr("up")
                onMoved: (x) => Cam.setZoneEdges(group.page.v.zoneYawMin, group.page.v.zoneYawMax, -Math.round(x), group.page.v.zonePitchMax)
            }
            SliderRow {
                Layout.fillWidth: true
                Layout.preferredWidth: 1 // equal columns
                label: qsTr("Bottom edge")
                from: 0; to: 90; stepSize: 1
                value: group.page.v.zonePitchMax
                valueText: Math.round(group.page.v.zonePitchMax) + "° " + qsTr("down")
                onMoved: (x) => Cam.setZoneEdges(group.page.v.zoneYawMin, group.page.v.zoneYawMax, group.page.v.zonePitchMin, Math.round(x))
            }
        }
        SettingRow {
            label: qsTr("Pick who to follow")
            showDescription: true
            description: qsTr("Follows whoever is in the area. When off, you choose the person with a gesture.")
            Toggle { checked: group.page.v.zoneAutoSelect; enabled: group.page.connected; onToggled: Cam.set("zoneAutoSelect", checked) }
        }
        SettingRow {
            label: qsTr("Starting position in the area")
            divider: false
            Btn { text: qsTr("Use current view"); compact: true; enabled: group.page.connected; onClicked: Cam.zoneStart("use-current") }
            Btn { text: qsTr("Go there"); compact: true; enabled: group.page.connected; onClicked: Cam.zoneStart("go") }
            Btn { text: qsTr("Reset area"); variant: "ghost"; compact: true; enabled: group.page.connected; onClicked: { Cam.resetZone(); Cam.zoneStart("reset") } }
        }
    }
}
