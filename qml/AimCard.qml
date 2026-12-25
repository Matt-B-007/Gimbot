// SPDX-License-Identifier: MIT
pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Layouts
import Gimbot

// The circle aim pad (drag to move, let go to stop), the live angles and
// speed, recenter, zoom and the steering speed.
Card {
    id: root
    title: qsTr("Aim")
    moreKey: "moreAim"
    openKey: "aimOpen"
    summary: qsTr("Pan %1 · Tilt %2 · Zoom %3").arg(fmt(shownPan)).arg(fmt(shownTilt)).arg(zoomText)
    readonly property string zoomText: (Math.round((1 + (zoomSteps.maxZoom - 1) * Cam.values.zoom / 100) * 10) / 10).toFixed(1) + "×"
    readonly property bool usable: Cam.connected && !Cam.values.asleep
    headerExtras: Btn {
        text: qsTr("Recenter")
        iconName: "target"
        compact: true
        pill: true
        enabled: root.usable
        tip: qsTr("Point the camera straight ahead")
        shortcut: "Home"
        onClicked: Cam.recenter()
    }

    readonly property real shownPan: Cam.pan
    readonly property real shownTilt: Cam.tilt

    // The camera turns 240 degrees from one side to the other.
    function edgeSeconds(speed) { return speed > 0 ? Math.round(240 / speed * 10) / 10 : 0 }
    function fmt(v) { return (v > 0.05 ? "+" : "") + v.toFixed(1) + "°" }

    RowLayout {
        spacing: 20
        Layout.fillWidth: true

        AimPad {
            usable: root.usable
        }
        // Pan, tilt and the live speed, lined up. Each number has a fixed
        // width, so it doesn't jump about as the digits change. (Plain rows,
        // not a Repeater in a GridLayout: that crashed Qt 6.4 when the card
        // was shown in a narrow window.)
        ColumnLayout {
            spacing: 8
            Layout.fillWidth: true
            Readout { label: qsTr("Pan"); value: root.fmt(root.shownPan); tip: qsTr("Left and right, in degrees: right is +") }
            Readout { label: qsTr("Tilt"); value: root.fmt(root.shownTilt); tip: qsTr("Up and down, in degrees: up is +") }
            Readout {
                label: qsTr("Speed")
                value: qsTr("%1°/s").arg(Cam.moveSpeed)
                live: Cam.moveSpeed > 0
                tip: qsTr("How fast the camera is moving while you steer it")
            }
        }
    }

    // Zoom: the slider, with one-click steps beside it.
    ColumnLayout {
        spacing: 8
        Layout.fillWidth: true
        RowLayout {
            Layout.fillWidth: true
            Text { text: qsTr("Zoom"); color: Theme.textMuted; font.family: Theme.font; font.pixelSize: Theme.small + 1 }
            EveryAppMark {}
            Item { Layout.fillWidth: true }
            Text {
                text: root.zoomText
                color: Theme.text; font.family: Theme.font; font.pixelSize: Theme.small + 1; font.weight: Font.DemiBold
            }
        }
        RowLayout {
            Layout.fillWidth: true
            spacing: 10
            SliderRow {
                Layout.fillWidth: true
                showHeader: false
                label: qsTr("Zoom")
                from: 0; to: 100; stepSize: 1
                value: Cam.values.zoom
                enabled: root.usable
                tip: qsTr("Also: + and − keys, or scroll on the picture")
                onMoved: (v) => Cam.set("zoom", Math.round(v))
            }
            Segmented {
                id: zoomSteps
                readonly property real maxZoom: Cam.ranges.zoomMax > 1 ? Cam.ranges.zoomMax : 4
                function percentFor(x) { return Math.round(Math.max(0, Math.min(1, (x - 1) / (maxZoom - 1))) * 100) }
                readonly property var levels: {
                    let l = [1]
                    if (maxZoom >= 2.5) l.push(2)
                    if (maxZoom >= 4.5) l.push(Math.round(maxZoom / 2))
                    l.push(maxZoom)
                    return l
                }
                itemHeight: 28
                options: levels.map((x) => (Math.round(x * 10) / 10) + "×")
                // Highlighted only when the zoom is exactly on a step.
                currentIndex: levels.findIndex((x) => Math.abs(Cam.values.zoom - percentFor(x)) <= 1)
                accessibleName: qsTr("Zoom steps")
                enabled: root.usable
                onActivated: (i) => Cam.set("zoom", percentFor(levels[i]))
            }
        }
    }

    // The one speed of the dial, the arrow keys and dragging the picture.
    SliderRow {
        Layout.fillWidth: true
        label: qsTr("Steering speed")
        flashKey: "gimbalSpeed"
        from: 5; to: 90; stepSize: 5
        value: Cam.values.gimbalSpeed
        valueText: qsTr("%1°/s · edge to edge in %2 s").arg(Cam.values.gimbalSpeed).arg(root.edgeSeconds(Cam.values.gimbalSpeed))
        tip: qsTr("The one speed for the dial, the arrow keys and dragging the picture (hold Shift for a quarter). Slower when zoomed in, so the picture moves at the same pace. Presets and double-click use Preset speed. Also in Settings › Camera › Movement and zoom.")
        onMoved: (x) => Cam.set("gimbalSpeed", Math.round(x))
    }

    more: [
        ZoomSpeedRow { Layout.fillWidth: true }
    ]

    component Readout: RowLayout {
        id: ro
        property string label: ""
        property string value: ""
        property string tip: ""
        property bool live: false
        Layout.fillWidth: true
        spacing: 12
        Text {
            text: ro.label
            color: Theme.textMuted
            font.family: Theme.font
            font.pixelSize: Theme.small
            Layout.fillWidth: true
            HoverHandler { id: roHover }
            Tip { visible: roHover.hovered; text: ro.tip }
        }
        Text {
            Layout.preferredWidth: widest.width + 4
            horizontalAlignment: Text.AlignRight
            text: ro.value
            color: ro.live ? Theme.accentText : Theme.text
            font.family: Theme.font
            font.pixelSize: 20
            font.weight: Font.DemiBold
            TextMetrics { id: widest; font.family: Theme.font; font.pixelSize: 20; font.weight: Font.DemiBold; text: "+888.8°" }
        }
    }
}
