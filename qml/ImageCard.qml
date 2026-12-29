// SPDX-License-Identifier: MIT
pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import Gimbot

// Every image control, beside the picture that shows what it does: quick
// toggles, brightness and white balance; focus, exposure and the remaining
// sliders under More. Settings › Camera › Image only leads here.
Card {
    id: root
    title: qsTr("Image")
    moreKey: "moreImage"
    everyApp: true
    flashKey: "image"
    openKey: "imageOpen"
    summary: qsTr("Brightness %1 · %2 white balance").arg(v.brightness).arg(Names.whiteBalances[v.wbMode] || "")
             + (v.mirrored ? qsTr(" · Mirrored") : "")
    readonly property var v: Cam.values
    readonly property bool usable: Cam.connected && !v.asleep
    readonly property bool narrow: width < 380 // white balance becomes a drop-down
    readonly property var wbTips: [qsTr("The camera picks the color for you"), qsTr("Sunlight"), qsTr("Overcast daylight"),
                                   qsTr("Warm indoor bulbs (tungsten)"), qsTr("Office tube lights"), qsTr("Set the temperature yourself")]

    // How the search (Ctrl+K) finds them. Keep it in step with the controls below.
    readonly property var searchNames: [
        { title: qsTr("Brightness"), about: qsTr("image dark light") },
        { title: qsTr("White balance"), about: qsTr("image color temperature warm cool daylight") },
        { title: qsTr("HDR"), about: qsTr("image window contrast") },
        { title: qsTr("Mirror"), about: qsTr("image flip left right") },
        { title: qsTr("Face focus"), about: qsTr("image sharp blurry") },
        { title: qsTr("Face exposure"), about: qsTr("image brightness dark") },
        { title: qsTr("Focus"), about: qsTr("image autofocus manual sharp blurry"), inMore: true },
        { title: qsTr("Exposure and shutter speed"), about: qsTr("image automatic manual brightness"), inMore: true },
        { title: qsTr("Contrast"), about: qsTr("image"), inMore: true },
        { title: qsTr("Saturation"), about: qsTr("image color"), inMore: true },
        { title: qsTr("Hue"), about: qsTr("image color"), inMore: true },
        { title: qsTr("Anti-flicker"), about: qsTr("image stripes 50 60 hz lights"), inMore: true },
        { title: qsTr("Sharpness"), about: qsTr("image"), inMore: true }
    ]

    headerExtras: Btn {
        text: qsTr("Reset image")
        iconName: "refresh"
        variant: "ghost"
        compact: true
        enabled: Cam.connected
        tip: qsTr("Back to the camera's default picture settings. You can undo this.")
        onClicked: Cam.resetImage()
    }

    GridLayout {
        Layout.fillWidth: true
        columns: 2
        columnSpacing: 8
        rowSpacing: 8
        Repeater {
            model: [{ key: "hdr", label: qsTr("HDR"), tip: qsTr("Better detail in bright windows and dark corners") },
                    { key: "mirrored", label: qsTr("Mirror"), tip: qsTr("Flip the picture left to right, like a mirror. Other apps see it too.") },
                    { key: "faceFocus", label: qsTr("Face focus"), tip: qsTr("Keep faces sharp") },
                    { key: "faceExposure", label: qsTr("Face exposure"), tip: qsTr("Set brightness for faces, not the background") }]
            delegate: AbstractButton {
                id: tile
                required property var modelData
                readonly property bool on: root.v[modelData.key] === true
                Layout.fillWidth: true
                Layout.preferredWidth: 1
                implicitHeight: 58
                hoverEnabled: true
                focusPolicy: Qt.StrongFocus
                enabled: root.usable
                checkable: true
                checked: on
                Accessible.name: modelData.label
                Accessible.description: modelData.tip
                onClicked: Cam.set(modelData.key, !on)
                Tip { visible: tile.hovered; text: tile.modelData.tip }
                background: Rectangle {
                    radius: Theme.radius
                    color: tile.on ? Theme.selFill : tile.hovered ? Qt.lighter(Theme.surface2, Theme.dark ? 1.12 : 0.98) : Theme.surface2
                    border.width: tile.visualFocus ? 2 : 1
                    border.color: tile.visualFocus ? Theme.accent : tile.on ? Theme.selEdge : Theme.border
                    Behavior on color { ColorAnimation { duration: Theme.fast } }
                }
                contentItem: ColumnLayout {
                    spacing: 2
                    Text {
                        leftPadding: 12
                        text: tile.modelData.label
                        color: Theme.text
                        font.family: Theme.font
                        font.pixelSize: Theme.fontSize - 1
                        font.weight: Font.Medium
                    }
                    Text {
                        leftPadding: 12
                        text: tile.on ? qsTr("On") : qsTr("Off")
                        color: tile.on ? Theme.selText : Theme.textMuted
                        font.family: Theme.font
                        font.pixelSize: Theme.small
                    }
                }
                opacity: enabled ? 1 : 0.5
            }
        }
    }

    SliderRow {
        Layout.fillWidth: true
        label: qsTr("Brightness")
        from: Cam.ranges.brightness.min; to: Cam.ranges.brightness.max; stepSize: 1
        value: root.v.brightness
        enabled: root.usable
        onMoved: (x) => Cam.set("brightness", Math.round(x))
    }

    ColumnLayout {
        spacing: 8
        Layout.fillWidth: true
        Caption { text: qsTr("White balance") }
        Flow { // chips when there's room
            visible: !root.narrow
            Layout.fillWidth: true
            spacing: 6
            Repeater {
                model: Names.whiteBalances
                Chip {
                    required property int index
                    required property string modelData
                    text: modelData
                    selected: root.v.wbMode === index
                    enabled: root.usable
                    tip: root.wbTips[index]
                    onClicked: Cam.set("wbMode", index)
                }
            }
        }
        Select { // a drop-down in a narrow window
            visible: root.narrow
            Layout.fillWidth: true
            model: Names.whiteBalances
            currentIndex: root.v.wbMode
            enabled: root.usable
            accessibleName: qsTr("White balance")
            onActivated: (i) => Cam.set("wbMode", i)
        }
        SliderRow {
            Layout.fillWidth: true
            visible: root.v.wbMode === 5
            label: qsTr("Temperature")
            tip: qsTr("Lower is warmer (orange), higher is cooler (blue)")
            from: Cam.ranges.wb.min; to: Cam.ranges.wb.max; stepSize: 100
            value: root.v.wbKelvin
            valueText: root.v.wbKelvin + " K"
            enabled: root.usable
            onMoved: (x) => Cam.set("wbKelvin", Math.round(x / 100) * 100)
        }
    }

    more: [
        ColumnLayout {
            spacing: 8
            Layout.fillWidth: true
            RowLayout {
                Layout.fillWidth: true
                Caption { text: qsTr("Focus"); Layout.fillWidth: true }
                Segmented {
                    implicitWidth: 170
                    stretch: true
                    options: [qsTr("Auto"), qsTr("Manual")]
                    accessibleName: qsTr("Focus")
                    currentIndex: root.v.autoFocus ? 0 : 1
                    enabled: root.usable
                    onActivated: (i) => Cam.set("autoFocus", i === 0)
                }
            }
            SliderRow {
                Layout.fillWidth: true
                visible: !root.v.autoFocus
                label: qsTr("Manual focus")
                valueText: qsTr("Near ↔ far")
                from: 0; to: 100; stepSize: 1
                value: root.v.manualFocus
                enabled: root.usable
                onMoved: (x) => Cam.set("manualFocus", Math.round(x))
            }
        },
        ColumnLayout {
            spacing: 8
            Layout.fillWidth: true
            RowLayout {
                Layout.fillWidth: true
                Caption { text: qsTr("Exposure"); Layout.fillWidth: true }
                Segmented {
                    implicitWidth: 170
                    stretch: true
                    options: [qsTr("Auto"), qsTr("Manual")]
                    accessibleName: qsTr("Exposure")
                    currentIndex: root.v.exposureAuto ? 0 : 1
                    enabled: root.usable
                    onActivated: (i) => Cam.set("exposureAuto", i === 0)
                }
            }
            RowLayout {
                Layout.fillWidth: true
                visible: !root.v.exposureAuto
                Row {
                    spacing: 5
                    Layout.fillWidth: true
                    Text { text: qsTr("Shutter speed"); color: Theme.text; font.family: Theme.font; font.pixelSize: Theme.fontSize }
                    InfoTip { anchors.verticalCenter: parent.verticalCenter; explanation: qsTr("Faster is darker but sharper. Under room lights, 1/60 or 1/50 avoids flicker.") }
                }
                Select {
                    implicitWidth: 130
                    model: Cam.shutterLabels
                    currentIndex: root.v.shutter - 9
                    enabled: root.usable
                    Accessible.name: qsTr("Shutter speed")
                    onActivated: (i) => Cam.set("shutter", i + 9)
                }
            }
        },
        SliderRow {
            Layout.fillWidth: true
            label: qsTr("Contrast")
            from: Cam.ranges.contrast.min; to: Cam.ranges.contrast.max; stepSize: 1
            value: root.v.contrast
            enabled: root.usable
            onMoved: (x) => Cam.set("contrast", Math.round(x))
        },
        SliderRow {
            Layout.fillWidth: true
            label: qsTr("Saturation")
            from: Cam.ranges.saturation.min; to: Cam.ranges.saturation.max; stepSize: 1
            value: root.v.saturation
            enabled: root.usable
            onMoved: (x) => Cam.set("saturation", Math.round(x))
        },
        SliderRow {
            Layout.fillWidth: true
            label: qsTr("Hue")
            tip: qsTr("Shifts all colors around the color wheel. Usually best left in the middle.")
            from: Cam.ranges.hue.min; to: Cam.ranges.hue.max; stepSize: 1
            value: root.v.hue
            enabled: root.usable
            onMoved: (x) => Cam.set("hue", Math.round(x))
        },
        RowLayout {
            Layout.fillWidth: true
            Row {
                spacing: 5
                Layout.fillWidth: true
                Text { text: qsTr("Anti-flicker"); color: Theme.text; font.family: Theme.font; font.pixelSize: Theme.fontSize }
                InfoTip { anchors.verticalCenter: parent.verticalCenter; explanation: qsTr("Fixes stripes or flicker under room lights. North America: 60 Hz, most other places: 50 Hz.") }
            }
            Select {
                implicitWidth: 110
                model: Names.antiFlickers
                currentIndex: root.v.antiFlicker
                enabled: root.usable
                accessibleName: qsTr("Anti-flicker")
                onActivated: (i) => Cam.set("antiFlicker", i)
            }
        },
        SliderRow {
            Layout.fillWidth: true
            label: qsTr("Sharpness")
            from: Cam.ranges.sharpness.min; to: Cam.ranges.sharpness.max; stepSize: 1
            value: root.v.sharpness
            enabled: root.usable
            onMoved: (x) => Cam.set("sharpness", Math.round(x))
        }
    ]

    component Caption: Text {
        color: Theme.textMuted
        font.family: Theme.font
        font.pixelSize: Theme.small
    }
    component Chip: AbstractButton {
        id: chip
        property bool selected: false
        property string tip: ""
        implicitHeight: 30
        implicitWidth: chipText.implicitWidth + 24
        hoverEnabled: true
        focusPolicy: Qt.StrongFocus
        Accessible.role: Accessible.RadioButton
        Accessible.checked: selected
        Accessible.name: text
        Accessible.description: tip
        opacity: enabled ? 1 : 0.5
        Tip { visible: chip.hovered && chip.tip.length > 0; text: chip.tip }
        background: Rectangle {
            radius: height / 2
            color: chip.selected ? Theme.selFill : chip.hovered ? Theme.hover : Theme.surface2
            border.width: chip.visualFocus ? 2 : chip.selected ? 0 : 1
            border.color: chip.visualFocus ? Theme.accentText : chip.selected ? Theme.selEdge : Theme.border
            Behavior on color { ColorAnimation { duration: Theme.fast } }
        }
        contentItem: Text {
            id: chipText
            text: chip.text
            color: chip.selected ? Theme.selText : Theme.text
            font.family: Theme.font
            font.pixelSize: Theme.small + 1
            font.weight: chip.selected ? Font.DemiBold : Font.Medium
            horizontalAlignment: Text.AlignHCenter
            verticalAlignment: Text.AlignVCenter
        }
    }
}
