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
    SettingsSection {
        sectionId: "image"
        navGroup: "camera"
        title: qsTr("Image")
        everyApp: true
        help: qsTr("Brightness, white balance, HDR, mirror and the face settings are also on the Studio page, in the Image card.")
        headerExtras: Btn { text: qsTr("Reset all"); variant: "ghost"; compact: true; enabled: group.page.connected; onClicked: Cam.resetImage() }

        AlsoLink { key: "image"; text: qsTr("The main image settings are also on the Studio page") }
        Row {
            spacing: 6
            SettingsLabel { text: qsTr("Field of view"); anchors.verticalCenter: parent.verticalCenter }
            AlsoLink { key: "fov"; anchors.verticalCenter: parent.verticalCenter }
        }
        Segmented {
            Layout.fillWidth: true
            stretch: true
            options: [qsTr("Wide 86°"), qsTr("Medium 78°"), qsTr("Narrow 65°")]
            currentIndex: group.page.v.fov
            enabled: group.page.connected
            onActivated: (i) => Cam.set("fov", i)
        }

        SettingRow {
            label: qsTr("Automatic exposure")
            Toggle { checked: group.page.v.exposureAuto; enabled: group.page.connected; onToggled: Cam.set("exposureAuto", checked) }
        }
        SettingRow {
            label: qsTr("Shutter speed")
            dim: group.page.v.exposureAuto
            Select {
                implicitWidth: 160
                model: Cam.shutterLabels
                currentIndex: group.page.v.shutter - 9
                enabled: group.page.connected
                onActivated: (i) => Cam.set("shutter", i + 9)
            }
        }
        SettingRow {
            label: qsTr("Expose for faces")
            Toggle { checked: group.page.v.faceExposure; enabled: group.page.connected; onToggled: Cam.set("faceExposure", checked) }
        }
        SettingRow {
            label: qsTr("Autofocus")
            Toggle { checked: group.page.v.autoFocus; enabled: group.page.connected; onToggled: Cam.set("autoFocus", checked) }
        }
        SliderRow {
            Layout.fillWidth: true
            label: qsTr("Manual focus")
            valueText: qsTr("Near ↔ far")
            from: 0; to: 100; stepSize: 1
            value: group.page.v.manualFocus
            dim: group.page.v.autoFocus
            enabled: group.page.connected
            onMoved: (x) => Cam.set("manualFocus", Math.round(x))
        }
        SettingRow {
            label: qsTr("Focus on faces")
            Toggle { checked: group.page.v.faceFocus; enabled: group.page.connected; onToggled: Cam.set("faceFocus", checked) }
        }

        SettingsLabel { text: qsTr("White balance") }
        Segmented {
            Layout.fillWidth: true
            stretch: true
            options: [qsTr("Auto"), qsTr("Daylight"), qsTr("Cloudy"), qsTr("Indoor"), qsTr("Fluorescent"), qsTr("Manual")]
            currentIndex: group.page.v.wbMode
            enabled: group.page.connected
            onActivated: (i) => Cam.set("wbMode", i)
        }
        SliderRow {
            Layout.fillWidth: true
            visible: group.page.v.wbMode === 5
            label: qsTr("Temperature")
            from: Cam.ranges.wb.min; to: Cam.ranges.wb.max; stepSize: 100
            value: group.page.v.wbKelvin
            valueText: group.page.v.wbKelvin + " K"
            onMoved: (x) => Cam.set("wbKelvin", Math.round(x / 100) * 100)
        }

        GridLayout {
            Layout.fillWidth: true
            Layout.topMargin: 4
            // From the page's width, not its own: a grid whose columns depend on
            // its own width can lay itself out again mid-layout (Qt 6.4 crashes).
            columns: group.page.width > 820 ? 2 : 1
            columnSpacing: 24
            rowSpacing: 16
            enabled: group.page.connected
            Repeater {
                model: [{ key: "brightness", label: qsTr("Brightness") }, { key: "contrast", label: qsTr("Contrast") },
                        { key: "saturation", label: qsTr("Saturation") }, { key: "sharpness", label: qsTr("Sharpness") },
                        { key: "hue", label: qsTr("Hue") }]
                SliderRow {
                    required property var modelData
                    Layout.fillWidth: true
                    label: modelData.label
                    from: Cam.ranges[modelData.key].min
                    to: Cam.ranges[modelData.key].max
                    stepSize: 1
                    value: group.page.v[modelData.key]
                    onMoved: (x) => Cam.set(modelData.key, Math.round(x))
                }
            }
        }

        SettingsLabel { text: qsTr("Anti-flicker"); Layout.topMargin: 6 }
        Segmented {
            Layout.fillWidth: true
            stretch: true
            options: [qsTr("Off"), qsTr("50 Hz"), qsTr("60 Hz"), qsTr("Auto")]
            currentIndex: group.page.v.antiFlicker
            enabled: group.page.connected
            onActivated: (i) => Cam.set("antiFlicker", i)
        }
        SettingRow {
            label: qsTr("HDR")
            Toggle { checked: group.page.v.hdr; enabled: group.page.connected; onToggled: Cam.set("hdr", checked) }
        }
        SettingRow {
            label: qsTr("Mirror image")
            divider: false
            Toggle { checked: group.page.v.mirrored; enabled: group.page.connected; onToggled: Cam.set("mirrored", checked) }
        }
    }
    // ------------------------------------------------ movement
    SettingsSection {
        sectionId: "motion"
        navGroup: "camera"
        title: qsTr("Movement and zoom")
        ZoomSpeedRow { Layout.fillWidth: true; alsoKey: "zoomSpeed" }
        SliderRow {
            Layout.fillWidth: true
            label: qsTr("Steering speed")
            alsoKey: "gimbalSpeed"
            tip: qsTr("The one speed for the dial, the arrow keys and dragging the picture (hold Shift for a quarter). Slower when zoomed in, so the picture moves at the same pace.")
            from: 5; to: 90; stepSize: 5
            value: group.page.v.gimbalSpeed
            valueText: qsTr("%1°/s · edge to edge in %2 s").arg(group.page.v.gimbalSpeed).arg(Math.round(240 / Math.max(1, group.page.v.gimbalSpeed) * 10) / 10)
            onMoved: (x) => Cam.set("gimbalSpeed", Math.round(x))
        }
        SettingRow {
            // Times a short turn so the speeds shown are the camera's real ones.
            id: speedCheckRow
            label: qsTr("Check the speeds")
            property string result: ""
            showDescription: true
            description: result.length > 0 ? result
                : Cam.checkingSpeed ? qsTr("Timing the camera… it turns left and right, then goes back.")
                : Math.abs(group.page.v.speedScale - 1) < 0.05 ? qsTr("Times a short turn so the speeds Gimbot shows match the camera. Takes about 10 seconds.")
                : qsTr("Corrected: the camera turns %1× as fast as it's asked, and Gimbot allows for it.").arg(group.page.v.speedScale)
            Btn {
                text: Cam.checkingSpeed ? qsTr("Checking…") : qsTr("Check")
                variant: "ghost"
                compact: true
                enabled: group.page.connected && !Cam.checkingSpeed && !group.page.v.asleep
                onClicked: { speedCheckRow.result = ""; Cam.checkSpeed() }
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
            alsoKey: "smoothness"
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
            Btn { text: qsTr("Check…"); iconName: "move"; compact: true; enabled: group.page.connected; onClicked: group.page.openDirectionCheck() }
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
