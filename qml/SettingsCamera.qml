// SPDX-License-Identifier: MIT
pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Layouts
import Gimbot

// Settings › Camera: image, movement and zoom, and when the camera turns on.
// One of the four groups on the Settings page (SettingsPage.qml), which
// passes itself in as page: its state (page.v, page.connected) and signals.
ColumnLayout {
    id: group
    required property var page // the SettingsPage (not typed: the two files would depend on each other)
    spacing: 20
    // ------------------------------------------------ image
    // Only a way there: the controls are on the Studio page, where the
    // picture shows what each one does.
    SettingsSection {
        sectionId: "image"
        navGroup: "camera"
        title: qsTr("Image")
        searchable: false // search goes straight to the controls
        SettingRow {
            label: qsTr("Image controls are on the Studio page")
            description: qsTr("Brightness, white balance, focus, exposure, HDR, mirror and the rest are beside the picture, so you can see what they do. Field of view is in the Tracking card there.")
            showDescription: true
            divider: false
            Btn {
                text: qsTr("Open image controls")
                iconName: "sliders"
                compact: true
                enabled: group.page.connected
                onClicked: { Cam.set("moreImage", true); Highlight.goTo("image") }
            }
        }
    }
    // ------------------------------------------------ movement
    SettingsSection {
        sectionId: "motion"
        navGroup: "camera"
        title: qsTr("Movement and zoom")
        AlsoLink { key: "aim"; text: qsTr("Steering, zoom and preset speed are also on the Studio page") }
        ZoomSpeedRow { Layout.fillWidth: true }
        SteeringSpeedRow { Layout.fillWidth: true }
        SettingRow {
            // Times a short turn so the speeds shown are the camera's real ones.
            id: speedCheckRow
            label: qsTr("Check the speeds")
            property string result: ""
            showDescription: true
            description: result.length > 0 ? result
                : Cam.checkingSpeed ? qsTr("Timing the camera… it turns to one side and across, then goes back. Steering stops it.")
                : Math.abs(group.page.v.speedScale - 1) < 0.05 ? qsTr("Times a short turn so the speeds Gimbot shows match the camera. Takes about 10 seconds.")
                : qsTr("Corrected: the camera turns %1× as fast as it's asked, and Gimbot allows for it.").arg(group.page.v.speedScale)
            Btn {
                text: Cam.checkingSpeed ? qsTr("Stop") : qsTr("Check speed")
                variant: "ghost"
                compact: true
                enabled: group.page.connected && !group.page.v.asleep
                onClicked: {
                    speedCheckRow.result = ""
                    if (Cam.checkingSpeed) Cam.cancelSpeedCheck()
                    else Cam.checkSpeed()
                }
            }
            Btn {
                visible: Math.abs(group.page.v.speedScale - 1) >= 0.05 && !Cam.checkingSpeed
                text: qsTr("Undo")
                variant: "ghost"
                compact: true
                onClicked: { speedCheckRow.result = ""; Cam.set("speedScale", 1.0) }
            }
            Connections {
                target: Cam
                function onSpeedChecked(ok, message) { speedCheckRow.result = message }
            }
        }
        SettingRow {
            label: qsTr("Preset speed")
            description: qsTr("How fast presets, double-click aiming and Recenter move the camera. When you steer it yourself, Steering speed applies instead.")
            GlideSelect { implicitWidth: 200; enabled: group.page.connected }
        }
        SettingRow {
            label: qsTr("Camera mounted upside down")
            description: qsTr("Tells the camera to reverse its turning direction")
            Toggle { checked: group.page.v.yawReverse; onToggled: Cam.set("yawReverse", checked) }
        }

        SettingsLabel { text: qsTr("Advanced"); Layout.topMargin: 8 }
        SettingRow {
            label: qsTr("Check movement directions")
            description: qsTr("Up should move the camera up and Right should move it right. If they don't, this fixes it in two steps.")
            Btn { text: qsTr("Check directions…"); iconName: "move"; compact: true; enabled: group.page.connected; onClicked: group.page.openDirectionCheck() }
        }
        SettingRow {
            label: qsTr("Flip left and right")
            description: qsTr("For every control: arrow keys, the aim pad, double-click aiming and dragging. Normally off.")
            Toggle { checked: group.page.v.invertPan; onToggled: Cam.set("invertPan", checked) }
        }
        SettingRow {
            label: qsTr("Flip up and down")
            description: qsTr("For every control. Normally off.")
            divider: false
            Toggle { checked: group.page.v.invertTilt; onToggled: Cam.set("invertTilt", checked) }
        }
    }

    // ------------------------------------------------ start position
    SettingsSection {
        sectionId: "startup"
        navGroup: "camera"
        title: qsTr("When the camera turns on")
        help: qsTr("Where the camera points and how it tracks when it turns on.")
        SettingRow {
            label: qsTr("Camera starts at")
            readonly property string startName: {
                for (const p of Cam.presets) if (p.id === group.page.v.startupPreset) return p.name
                return ""
            }
            showDescription: true
            description: (startName.length > 0 ? qsTr("Now: the “%1” preset. ").arg(startName) : group.page.v.startupPreset === -1 ? qsTr("Now: straight ahead. ") : "")
                         + qsTr("Saved on the camera. A preset can be the start too: choose Start here in its menu in the Studio.")
            Btn { text: qsTr("Use current view"); compact: true; enabled: group.page.connected; onClicked: Cam.startup("use-current") }
            Btn { text: qsTr("Go there"); compact: true; enabled: group.page.connected; onClicked: Cam.startup("go") }
            Btn { text: qsTr("Reset"); variant: "ghost"; compact: true; enabled: group.page.connected; onClicked: Cam.startup("reset") }
        }
        SettingRow {
            label: qsTr("Tracking mode at startup")
            divider: false
            Select {
                // The camera's own list: Person comes in three framings.
                model: [qsTr("Off"), Names.mode(2) + " · " + Names.framings[1], Names.mode(2) + " · " + Names.framings[0],
                        Names.mode(2) + " · " + Names.framings[2], Names.mode(1), Names.mode(3), Names.mode(5), Names.mode(4)]
                currentIndex: group.page.v.bootMode
                enabled: group.page.connected
                onActivated: (i) => Cam.set("bootMode", i)
            }
        }
    }
}
