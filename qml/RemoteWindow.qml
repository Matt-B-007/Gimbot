// SPDX-License-Identifier: MIT
pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import Gimbot

// The small remote that a click on the tray icon opens: presets, follow,
// aim, zoom and sleep, for use during a call. It has no picture and never
// opens the camera's video. It closes when you click elsewhere, press Esc or
// click the tray icon again. Platform.placeRemote puts it by the tray where
// the desktop allows that; otherwise it's an ordinary small window.
Window {
    id: root
    property bool pictureOpen: false // the main window is showing the camera's video now
    signal openMain()

    transientParent: null // its own window: hiding the main one mustn't hide it
    flags: Qt.Tool | Qt.FramelessWindowHint | Qt.WindowStaysOnTopHint
    title: qsTr("Gimbot remote")
    color: "transparent"
    width: 320
    height: content.implicitHeight + 28

    readonly property var v: Cam.values
    readonly property bool usable: Cam.connected && !v.asleep
    readonly property string status: !Cam.connected ? qsTr("No camera connected")
        : v.asleep ? qsTr("Asleep")
        : Cam.presetArriving ? qsTr("Going to %1, then following you").arg(Cam.currentPresetName)
        : v.mode !== 0 ? (Cam.currentPreset >= 0 ? qsTr("%1 · following you").arg(Cam.currentPresetName) : qsTr("Tracking: %1").arg(Names.mode(v.mode)))
        : Cam.trackingPaused ? qsTr("Tracking paused")
        : Cam.currentPreset >= 0 ? qsTr("%1 · staying put").arg(Cam.currentPresetName)
        : qsTr("Tracking off")

    // The click that closes it (by taking the focus away) can be the one on
    // the tray icon, which would then open it again.
    property double hiddenAt: 0
    property bool wasActive: false
    property bool placed: false // by the tray, so not dragged about
    property point tray: Qt.point(-1, -1)
    // Its height settles once it's shown, and changes with the presets.
    onHeightChanged: if (visible && placed) Platform.placeRemote(root, tray.x, tray.y)
    function toggle(trayX, trayY) {
        if (visible) { hide(); return }
        if (Date.now() - hiddenAt < 300) return
        tray = Qt.point(trayX, trayY)
        // Lay it out before it shows, so it opens at its full height: beside
        // the tray on Wayland, it can keep the height it opened with.
        settle(content)
        placed = Platform.placeRemote(root, trayX, trayY)
        wasActive = false
        show()
        raise()
        requestActivate()
        keys.forceActiveFocus()
    }
    function settle(item) {
        for (let i = 0; i < item.children.length; ++i) settle(item.children[i])
        item.ensurePolished()
    }
    onActiveChanged: {
        if (active) wasActive = true
        else if (wasActive && visible) hide()
    }
    onVisibleChanged: if (!visible) { hiddenAt = Date.now(); steer.letGo() }

    Rectangle {
        anchors.fill: parent
        radius: 14
        color: Theme.surface
        border.width: 1
        border.color: Theme.borderStrong
    }

    Item {
        id: keys
        anchors.fill: parent
        focus: true
        SteerKeys { id: steer; usable: root.usable }
        Keys.onPressed: (e) => {
            if (e.key === Qt.Key_Escape) { root.hide(); e.accepted = true; return }
            const n = e.key - Qt.Key_1
            if (n >= 0 && n < Cam.presets.length && root.usable) { Cam.goToPresetIndex(n); e.accepted = true; return }
            steer.keyDown(e)
        }
        Keys.onReleased: (e) => steer.keyUp(e)

        ColumnLayout {
            id: content
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.top: parent.top
            anchors.margins: 14
            spacing: 12

            Item { // the header: also what you drag it by, when it's an ordinary window
                Layout.fillWidth: true
                implicitHeight: 38
                DragHandler {
                    target: null
                    enabled: !root.placed
                    onActiveChanged: if (active) root.startSystemMove()
                }
                Column {
                    anchors.left: parent.left
                    anchors.right: closeButton.left
                    anchors.verticalCenter: parent.verticalCenter
                    spacing: 1
                    Text {
                        width: parent.width
                        text: Cam.connected ? Cam.model : qsTr("Gimbot")
                        color: Theme.text
                        font.family: Theme.font
                        font.pixelSize: Theme.fontSize
                        font.weight: Font.DemiBold
                        elide: Text.ElideRight
                    }
                    Text {
                        width: parent.width
                        text: root.status
                        color: Theme.textMuted
                        font.family: Theme.font
                        font.pixelSize: Theme.small
                        elide: Text.ElideRight
                        Accessible.role: Accessible.StaticText
                        Accessible.name: text
                    }
                }
                IconBtn {
                    id: closeButton
                    anchors.right: parent.right
                    anchors.verticalCenter: parent.verticalCenter
                    iconName: "x"
                    iconSize: 14
                    implicitWidth: 28
                    implicitHeight: 28
                    tip: qsTr("Close")
                    onClicked: root.hide()
                }
            }

            Column { // the presets: one row each
                id: presetRows
                visible: Cam.connected && Cam.presets.length > 0
                Layout.fillWidth: true
                spacing: 6
                Repeater {
                    model: Cam.presets
                    AbstractButton {
                        id: presetRow
                        required property var modelData
                        readonly property bool current: Cam.currentPreset === modelData.id
                        width: presetRows.width
                        height: 40
                        enabled: root.usable
                        opacity: enabled ? 1 : 0.5
                        hoverEnabled: true
                        focusPolicy: Qt.StrongFocus
                        text: modelData.name
                        Accessible.name: modelData.follow ? qsTr("Go to preset %1 and follow me").arg(modelData.name)
                                                          : qsTr("Go to preset %1 and stay put").arg(modelData.name)
                        onClicked: Cam.goToPreset(modelData.id)
                        background: Rectangle {
                            radius: Theme.radius
                            color: presetRow.current ? Theme.selFill : presetRow.hovered ? Theme.hover : Theme.surface2
                            border.width: presetRow.visualFocus ? 2 : 1
                            border.color: presetRow.visualFocus ? Theme.accent : presetRow.current ? Theme.selEdge : Theme.border
                        }
                        contentItem: Item {
                            Text {
                                anchors.left: parent.left
                                anchors.leftMargin: 12
                                anchors.right: does.left
                                anchors.rightMargin: 8
                                anchors.verticalCenter: parent.verticalCenter
                                text: presetRow.text
                                color: presetRow.current ? Theme.selText : Theme.text
                                font.family: Theme.font
                                font.pixelSize: Theme.fontSize - 1
                                font.weight: presetRow.current ? Font.DemiBold : Font.Medium
                                elide: Text.ElideRight
                            }
                            FollowMark {
                                id: does
                                anchors.right: parent.right
                                anchors.rightMargin: 12
                                anchors.verticalCenter: parent.verticalCenter
                                follow: presetRow.modelData.follow
                                plain: true
                            }
                        }
                    }
                }
            }
            Text {
                visible: Cam.connected && Cam.presets.length === 0
                Layout.fillWidth: true
                text: qsTr("No presets yet. Save one in Gimbot, and it shows here.")
                color: Theme.textMuted
                font.family: Theme.font
                font.pixelSize: Theme.small
                wrapMode: Text.WordWrap
            }

            RowLayout { // tracking on or off, without a preset
                visible: Cam.connected
                Layout.fillWidth: true
                Layout.preferredHeight: 32 // the same with and without Resume
                spacing: 8
                Text {
                    Layout.fillWidth: true
                    text: qsTr("Follow me")
                    color: Theme.text
                    font.family: Theme.font
                    font.pixelSize: Theme.fontSize - 1
                }
                Btn {
                    visible: Cam.trackingPaused && !Cam.presetArriving && root.usable
                    text: qsTr("Resume")
                    compact: true
                    tip: qsTr("Tracking is paused because you moved the camera")
                    onClicked: Cam.resumeTracking()
                }
                Toggle {
                    checked: root.v.mode !== 0 || Cam.trackingPaused
                    enabled: root.usable
                    accessibleName: qsTr("Follow me")
                    onToggled: Cam.setTracking(checked)
                }
            }

            RowLayout { // aim and zoom
                visible: Cam.connected
                Layout.fillWidth: true
                spacing: 16
                AimPad {
                    implicitWidth: 112
                    implicitHeight: 112
                    knobSize: 36
                    usable: root.usable
                }
                ColumnLayout {
                    Layout.fillWidth: true
                    spacing: 10
                    SliderRow {
                        Layout.fillWidth: true
                        label: qsTr("Zoom")
                        from: 0; to: 100; stepSize: 1
                        value: root.v.zoom
                        valueText: (1 + ((Cam.ranges.zoomMax || 4) - 1) * root.v.zoom / 100).toFixed(1) + "×"
                        enabled: root.usable
                        onMoved: (z) => Cam.set("zoom", Math.round(z))
                    }
                    Btn {
                        text: qsTr("Recenter")
                        iconName: "target"
                        compact: true
                        enabled: root.usable
                        onClicked: Cam.recenter()
                    }
                }
            }

            RowLayout {
                visible: Cam.connected
                Layout.fillWidth: true
                spacing: 8
                Btn {
                    Layout.fillWidth: true
                    Layout.preferredWidth: 1
                    compact: true
                    iconName: root.pictureOpen ? "eye-off" : "check"
                    text: root.pictureOpen ? qsTr("Free for calls") : qsTr("Video is free")
                    enabled: root.pictureOpen
                    tip: qsTr("Turns Gimbot's preview off, so a call can use the camera's video")
                    onClicked: Cam.set("previewEnabled", false)
                }
                Btn {
                    Layout.fillWidth: true
                    Layout.preferredWidth: 1
                    compact: true
                    iconName: "moon"
                    text: root.v.asleep ? qsTr("Wake") : qsTr("Sleep")
                    variant: root.v.asleep ? "primary" : "secondary"
                    onClicked: Cam.set("asleep", !root.v.asleep)
                }
            }
            Btn {
                Layout.fillWidth: true
                compact: true
                variant: "ghost"
                text: qsTr("Open Gimbot")
                onClicked: { root.hide(); root.openMain() }
            }
        }
    }
}
