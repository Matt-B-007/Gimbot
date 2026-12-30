// SPDX-License-Identifier: MIT
pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import QtMultimedia
import QtQuick.Window
import Gimbot

// Live video with double-click-to-aim, drag-to-steer, scroll-to-zoom, the framing
// grid, the preview bar (quality, aiming lock, grid, preview on/off) and the
// floating "Follow" tracking-mode dock.
Rectangle {
    id: root
    property bool windowVisible: true
    readonly property bool videoRunning: (qcam.active && error.length === 0 && device !== null) || direct.running
    property string error: ""
    signal openArea() // from the "Tracking area on" notice
    property real aimX: -1
    property real aimY: -1
    // The mouse hint shows until you've used the picture, and once more after
    // an update (Main clears the setting).
    readonly property bool clickedOnce: Cam.values.pictureHintSeen === true
    function used() { if (!clickedOnce) Cam.set("pictureHintSeen", true) }
    // Locked: double-click, drag and scroll on the picture leave the camera
    // alone (the aim pad and the keys still work).
    readonly property bool locked: Cam.values.aimLocked === true
    readonly property bool steering: pointer.steering // for the Follow row, which hides meanwhile
    function showLockedHint() { lockedHint.opacity = 1; lockedHintTimer.restart() }
    property bool zoneEditing: false // the zone is drawn on the picture to edit
    readonly property size videoSize: direct.running ? direct.size : videoRunning ? qcam.cameraFormat.resolution : Qt.size(0, 0)
    readonly property real videoFps: direct.running ? direct.actualFps : videoRunning ? qcam.cameraFormat.maxFrameRate : 0
    readonly property bool wantVideo: root.device !== null && Cam.values.previewEnabled && !Cam.values.asleep && root.windowVisible
                                      && !Platform.systemSleeping // let go before the computer sleeps; start afresh after

    // Pick the format: the user's resolution and frame rate if they chose one
    // the camera offers, otherwise the sharpest smooth one for the preview's
    // size on screen. Debounced so resizing doesn't restart the video on
    // every pixel.
    readonly property string choice: Cam.values.previewChoice || ""
    readonly property bool autoQuality: choice.length === 0
    // What the camera really offers, for the menu: one row per size with
    // every frame rate it lists. (The simulated camera has no video, so it
    // shows what a Tiny 2 offers.)
    readonly property var formatRows: {
        void Cam.values.directVideo // read again when direct reading is turned on or off
        return root.device !== null ? Platform.previewRows(root.device) : Cam.simulated ? Platform.simulatedPreviewRows() : []
    }
    // Every rate in the menu, fastest first: one column each.
    readonly property var rateColumns: {
        const all = []
        for (const r of root.formatRows)
            for (const fps of r.rates)
                if (all.indexOf(fps) < 0) all.push(fps)
        return all.sort((a, b) => b - a)
    }
    // The chosen size and rate ("1920x1080@30"), and its row.
    readonly property var picked: {
        const m = /^(\d+)x(\d+)@(\d+)$/.exec(root.choice)
        return m ? { w: Number(m[1]), h: Number(m[2]), fps: Number(m[3]) } : null
    }
    readonly property var pickedRow: {
        if (root.picked === null) return null
        for (const r of root.formatRows)
            if (r.width === root.picked.w && r.height === root.picked.h) return r
        return null
    }
    // A rate Qt can't ask for (anything but a size's top rate): Gimbot reads
    // the video itself. If that fails, Qt shows the size at its top rate.
    property string directFailedFor: ""
    readonly property bool useDirect: Platform.directVideoAvailable && Cam.values.directVideo !== false && root.device !== null
        && root.pickedRow !== null && root.picked.fps !== root.pickedRow.top
        && root.pickedRow.rates.indexOf(root.picked.fps) >= 0 && root.directFailedFor !== root.choice
    // The menu: Auto, then a heading before each shape's group, then a note.
    readonly property var menuRows: {
        const rows = [{ kind: "heading", key: "top", label: qsTr("This window only"), note: "" },
                      { kind: "choice", key: "", label: qsTr("Auto"),
                     note: root.autoQuality && root.currentLabel.length > 0 ? qsTr("now %1").arg(root.currentLabel) : qsTr("sharpest for this window") }]
        const headings = [qsTr("Widescreen 16:9"), qsTr("4:3 · black bars at the sides"), qsTr("Other sizes")]
        let shape = -1
        for (const r of formatRows) {
            if (r.shape !== shape) { shape = r.shape; rows.push({ kind: "heading", key: "h" + shape, label: headings[shape] || "", note: "" }) }
            rows.push({ kind: "rates", key: r.width + "x" + r.height, label: r.label, note: r.note, rates: r.rates, width: r.width, height: r.height })
        }
        if (root.directFailedFor.length > 0 && root.directFailedFor === root.choice && root.picked !== null && root.pickedRow !== null)
            rows.push({ kind: "footnote", key: "failed", label: qsTr("%1 fps didn't work here, so it's showing %2 fps").arg(root.picked.fps).arg(root.pickedRow.top), note: "" })
        rows.push({ kind: "footnote", key: "f", label: formatRows.length === 0 ? qsTr("More choices appear when the camera's video is available")
                                                                              : qsTr("Zoom, OBS and other apps choose their own."), note: "" })
        return rows
    }
    // For About and bug reports (not translated: it goes in the log).
    readonly property string methodText: !videoRunning || currentLabel.length === 0 ? ""
        : direct.running ? "direct, " + currentLabel.replace(" · ", " ") + " " + direct.pixelFormat
        : "Qt, " + currentLabel.replace(" · ", " ")
    onMethodTextChanged: Platform.previewMethod = methodText
    readonly property string currentLabel: videoRunning && videoSize.width > 0
        ? Platform.formatLabel(videoSize.width, videoSize.height, Math.round(videoFps)) : ""
    readonly property int targetHeight: Math.round(height * Screen.devicePixelRatio)
    onTargetHeightChanged: formatTimer.restart()
    onDeviceChanged: { directFailedFor = ""; formatTimer.restart() }
    Connections {
        target: Cam
        function onValuesChanged() { if (root.choice !== root.appliedFor) formatTimer.restart() }
    }
    Connections { // after the computer wakes: start afresh (any error was from going to sleep)
        target: Platform
        function onSystemSleepingChanged() { if (!Platform.systemSleeping) root.retry() }
    }
    property var appliedDevice: null
    property string appliedFor: "-" // the choice last applied ("-": none yet)
    function chooseFormat() {
        if (root.device === null || root.useDirect) return
        const f = Platform.previewFormat(root.device, root.targetHeight, root.choice)
        if (f.resolution.width <= 0) return
        const cur = qcam.cameraFormat
        if (cur.resolution.width === f.resolution.width && cur.resolution.height === f.resolution.height
                && cur.maxFrameRate === f.maxFrameRate && cur.pixelFormat === f.pixelFormat) return
        // Changing format restarts the video, so in Auto only step up when the
        // window grows; a sharper picture in a smaller window is fine.
        const sameChoice = appliedDevice === root.device && appliedFor === root.choice
        appliedDevice = root.device
        appliedFor = root.choice
        if (root.autoQuality && sameChoice && cur.resolution.height >= f.resolution.height) return
        qcam.cameraFormat = f
    }
    Timer { id: formatTimer; interval: 500; onTriggered: root.chooseFormat() }
    Component.onCompleted: formatTimer.start()

    color: Theme.video
    radius: 20
    clip: true
    border.width: 1
    border.color: Qt.rgba(1, 1, 1, 0.06)

    function retry() {
        root.error = ""
        qcam.active = false
        root.directFailedFor = ""
        qcam.active = Qt.binding(() => root.wantVideo && !root.useDirect)
    }

    function grabThumbnail(path, callback) {
        if (!videoRunning) { callback(false); return }
        output.grabToImage(function (result) { callback(result.saveToFile(path)) }, Qt.size(480, 270))
    }

    MediaDevices { id: devices }
    readonly property var device: {
        const inputs = devices.videoInputs
        for (let i = 0; i < inputs.length; ++i)
            if (/obsbot|tiny/i.test(inputs[i].description)) return inputs[i]
        return null
    }

    CaptureSession {
        camera: Camera {
            id: qcam
            cameraDevice: root.device !== null ? root.device : devices.defaultVideoInput
            active: root.wantVideo && !root.useDirect
            onErrorOccurred: (code, message) => {
                root.error = message.length > 0 ? message : qsTr("The camera couldn't start")
                console.warn("Preview error:", message)
            }
            onActiveChanged: if (active) root.error = ""
        }
        videoOutput: output
    }

    // The lower frame rates: Gimbot reads the camera itself (directvideo.hpp)
    // into the same picture.
    DirectVideo {
        id: direct
        device: root.device !== null ? Platform.devicePath(root.device) : ""
        frameWidth: root.useDirect ? root.picked.w : 0
        frameHeight: root.useDirect ? root.picked.h : 0
        fps: root.useDirect ? root.picked.fps : 0
        targetHeight: root.targetHeight
        active: root.useDirect && root.wantVideo
        videoSink: output.videoSink
        onFailed: (message) => {
            if (!root.useDirect) return
            const failedFps = root.picked.fps, top = root.pickedRow.top
            root.directFailedFor = root.choice
            Platform.notice(qsTr("The camera couldn't show %1 fps here, so the preview is at %2 fps").arg(failedFps).arg(top))
            formatTimer.restart()
        }
    }

    VideoOutput {
        id: output
        anchors.fill: parent
        fillMode: VideoOutput.PreserveAspectFit
        visible: root.videoRunning
    }

    // A faint dot grid behind the empty preview (the family detail); off with
    // "Plain background" or when animations are off.
    Canvas {
        anchors.fill: parent
        visible: !root.videoRunning && !Cam.values.plainBackground && !Platform.reduceMotion
        opacity: 0.045
        onWidthChanged: requestPaint()
        onHeightChanged: requestPaint()
        onPaint: {
            const ctx = getContext("2d")
            ctx.reset()
            ctx.fillStyle = "#ffffff"
            const step = 18
            for (let y = step / 2; y < height; y += step)
                for (let x = step / 2; x < width; x += step)
                    ctx.fillRect(x - 1, y - 1, 2, 2)
        }
    }

    // Shown when there is no picture: what's going on, and what to do.
    PreviewStatePanel { id: statePanel; preview: root }

    // Rule-of-thirds guide.
    Item {
        anchors.fill: parent
        visible: Cam.values.showGrid && !Cam.values.asleep
        Repeater {
            model: 2
            Rectangle { required property int index; x: root.width * (index + 1) / 3; width: 1; height: root.height; color: Qt.rgba(1, 1, 1, 0.07) }
        }
        Repeater {
            model: 2
            Rectangle { required property int index; y: root.height * (index + 1) / 3; height: 1; width: root.width; color: Qt.rgba(1, 1, 1, 0.07) }
        }
    }

    // Double-click to aim; press and drag to steer the way you drag, at the
    // Steering speed (Shift: a quarter); scroll to zoom.
    MouseArea {
        id: pointer
        anchors.fill: parent
        preventStealing: true // or the page's scrolling takes an up-and-down drag
        enabled: Cam.connected && !Cam.values.asleep && !root.zoneEditing
        hoverEnabled: true
        cursorShape: !enabled || root.locked ? Qt.ArrowCursor : steering ? Qt.SizeAllCursor : Qt.CrossCursor
        acceptedButtons: Qt.LeftButton
        property real pressX: 0
        property real pressY: 0
        property bool steering: false
        property bool hintedThisPress: false
        onPressed: (mouse) => { pressX = mouse.x; pressY = mouse.y; steering = false; hintedThisPress = false }
        property real lastDx: 0
        property real lastDy: 0
        function steer() { Cam.move(-lastDy, lastDx, Keyboard.shift) } // one speed, the way dragged
        Connections { // Shift pressed or let go mid-drag
            target: Keyboard
            function onShiftChanged() { if (pointer.steering) pointer.steer() }
        }
        onPositionChanged: (mouse) => {
            if (!pressed) return
            const dx = mouse.x - pressX, dy = mouse.y - pressY
            if (!steering && Math.hypot(dx, dy) < 8) return
            if (root.locked) {
                if (!hintedThisPress) { hintedThisPress = true; root.showLockedHint() }
                return
            }
            if (!steering) root.used()
            steering = true
            Keyboard.shift = (mouse.modifiers & Qt.ShiftModifier) !== 0
            lastDx = dx
            lastDy = dy
            steer()
        }
        onReleased: (mouse) => { if (steering) { steering = false; Cam.stopMove() } }
        // Double-click to point the camera there (a single click is too easy
        // to make by accident while reaching for something else).
        onDoubleClicked: (mouse) => {
            if (root.locked) { root.showLockedHint(); return }
            root.used()
            // Map to the picture itself, not the letterboxed area around it.
            const r = root.videoRunning ? output.contentRect : Qt.rect(0, 0, width, height)
            const x = (mouse.x - r.x) / r.width, y = (mouse.y - r.y) / r.height
            if (x < 0 || x > 1 || y < 0 || y > 1) return
            root.aimX = mouse.x
            root.aimY = mouse.y
            reticle.opacity = 1
            fade.restart()
            Cam.aimAt(x, y)
        }
        onCanceled: if (steering) { steering = false; Cam.stopMove() }
        onWheel: (wheel) => {
            // Locked: the scroll goes to the page instead.
            if (root.locked) { wheel.accepted = false; return }
            Cam.zoomBy(wheel.angleDelta.y > 0 ? 5 : -5)
        }
    }

    // Drag-to-steer: a line from where you pressed to the pointer.
    Canvas {
        id: steerLine
        anchors.fill: parent
        visible: pointer.steering
        onVisibleChanged: requestPaint()
        Connections {
            target: pointer
            function onMouseXChanged() { if (pointer.steering) steerLine.requestPaint() }
            function onMouseYChanged() { if (pointer.steering) steerLine.requestPaint() }
        }
        onPaint: {
            const ctx = getContext("2d")
            ctx.reset()
            if (!pointer.steering) return
            ctx.strokeStyle = Theme.accent
            ctx.lineWidth = 2
            ctx.globalAlpha = 0.9
            ctx.beginPath(); ctx.arc(pointer.pressX, pointer.pressY, 6, 0, Math.PI * 2); ctx.stroke()
            ctx.beginPath(); ctx.moveTo(pointer.pressX, pointer.pressY); ctx.lineTo(pointer.mouseX, pointer.mouseY); ctx.stroke()
        }
    }

    Tip {
        visible: !root.clickedOnce && !root.locked && pointer.containsMouse && !pointer.pressed && Cam.connected && !Cam.values.asleep && !bar.hovered
        // Inside the picture, bottom left: its usual place above would cover the top bar.
        x: 16
        y: root.height - height - 70
        text: qsTr("Double-click to point the camera here · drag to steer · scroll to zoom")
    }

    Item {
        id: reticle
        x: root.aimX - 22
        y: root.aimY - 22
        width: 44
        height: 44
        opacity: 0
        Behavior on opacity { NumberAnimation { duration: 400 } }
        Rectangle { anchors.fill: parent; radius: 22; color: "transparent"; border.width: 2; border.color: Theme.accent }
        Rectangle { anchors.centerIn: parent; width: 5; height: 5; radius: 2.5; color: Theme.accent }
        Timer { id: fade; interval: 900; onTriggered: reticle.opacity = 0 }
    }

    Rectangle { // a moment's reminder when the locked picture is clicked or dragged
        id: lockedHint
        anchors.centerIn: parent
        z: 3
        implicitWidth: lockedRow.implicitWidth + 28
        implicitHeight: 40
        radius: 10
        color: Qt.rgba(0.05, 0.07, 0.09, 0.92)
        border.width: 1
        border.color: Qt.rgba(0.984, 0.749, 0.141, 0.6)
        opacity: 0
        visible: opacity > 0
        Behavior on opacity { NumberAnimation { duration: Theme.fast } }
        Timer { id: lockedHintTimer; interval: 1800; onTriggered: lockedHint.opacity = 0 }
        Row {
            id: lockedRow
            anchors.centerIn: parent
            spacing: 8
            Icon { name: "lock"; size: 15; color: "#fde68a"; anchors.verticalCenter: parent.verticalCenter }
            Text {
                anchors.verticalCenter: parent.verticalCenter
                text: qsTr("Aiming is locked. Unlock it with the Lock button or Ctrl+Shift+A.")
                color: "#e8edf4"
                font.family: Theme.font
                font.pixelSize: Theme.small
                font.weight: Font.Medium
            }
        }
    }

    ZoneOverlay {
        // Over the video itself, not the black bars beside a picture that
        // isn't 16:9.
        readonly property rect picture: root.videoRunning ? output.contentRect : Qt.rect(0, 0, root.width, root.height)
        x: picture.x
        y: picture.y
        width: picture.width
        height: picture.height
        visible: root.zoneEditing && !Cam.values.asleep
        z: 5
    }
    // While tracking, blue corner brackets frame the picture, matching the
    // camera's status light.
    Brackets {
        anchors.fill: parent
        anchors.margins: 10
        arm: 26
        thickness: 2.5
        inset: 0
        color: Theme.ledBlue
        opacity: Cam.values.mode !== 0 && !Cam.trackingPaused && !Cam.values.asleep ? 0.9 : 0
    }
    Text { // the double-click hint, while there's room for it
        anchors.right: parent.right
        anchors.bottom: parent.bottom
        anchors.margins: 18
        visible: (root.width - dockBox.width) / 2 > implicitWidth + 36 && Cam.connected && !Cam.values.asleep && !pointer.steering && !root.clickedOnce && !root.locked
        text: qsTr("Double-click to point the camera there")
        color: "#9aa6b8"
        font.family: Theme.font
        font.pixelSize: Theme.small
    }

    // Top left: tracking state, with any notices under it. Top right: the
    // preview bar. Apart, so a wide notice never pushes the bar.
    ColumnLayout {
        anchors.top: parent.top
        anchors.left: parent.left
        anchors.margins: 14
        spacing: 6
        visible: !Cam.values.asleep
        Chip {
            showDot: true
            dotColor: Cam.values.mode !== 0 ? Theme.ledBlue : Cam.trackingPaused && !Cam.presetArriving ? Theme.warning : "#6b7a8f"
            readonly property string view: qsTr("%1° · %2×").arg(Names.fovDegrees[Math.max(0, Math.min(2, Cam.values.fov))])
                                                           .arg((1 + ((Cam.ranges.zoomMax || 4) - 1) * Cam.values.zoom / 100).toFixed(1))
            text: (Cam.values.mode !== 0
                  ? qsTr("Tracking: %1").arg(Names.mode(Cam.values.mode))
                  : Cam.presetArriving ? qsTr("On the way") : Cam.trackingPaused ? qsTr("Tracking paused") : qsTr("Tracking off")) + "  ·  " + view
        }
        PictureNotices {
            visible: !root.zoneEditing
            pausedOnly: root.error.length > 0 || !Cam.values.previewEnabled
            onOpenArea: root.openArea()
        }
    }
    Rectangle { // preview bar
        id: bar
        anchors.top: parent.top
        anchors.right: parent.right
        anchors.margins: 14
        visible: !Cam.values.asleep
        readonly property bool hovered: barHover.hovered
        HoverHandler { id: barHover }
        implicitHeight: 34
        implicitWidth: barRow.implicitWidth + 8
        radius: 17
        color: Theme.overlay
        border.width: 1
        border.color: Qt.rgba(1, 1, 1, 0.1)
        RowLayout {
            id: barRow
            anchors.centerIn: parent
            spacing: 2
            AbstractButton {
                id: qualityBtn
                implicitHeight: 28
                implicitWidth: qRow.implicitWidth + 20
                leftPadding: 10
                rightPadding: 10
                hoverEnabled: true
                focusPolicy: Qt.StrongFocus
                Accessible.name: qsTr("Preview quality: %1").arg(qText.text)
                onClicked: qualityMenu.popup(qualityBtn, 0, qualityBtn.height + 6)
                Tip { visible: qualityBtn.hovered && !qualityMenu.visible; text: qsTr("Resolution and frame rate of this preview only; Zoom, OBS and other apps choose their own.") }
                background: Rectangle {
                    radius: 14
                    color: qualityBtn.hovered || qualityMenu.visible ? Qt.rgba(1, 1, 1, 0.1) : "transparent"
                    border.width: qualityBtn.visualFocus ? 2 : 0
                    border.color: Theme.accentText
                }
                contentItem: RowLayout {
                    id: qRow
                    spacing: 6
                    Text {
                        id: qText
                        // What's running; before the picture starts, what was chosen.
                        text: root.currentLabel.length === 0 ? (root.picked !== null ? Platform.formatLabel(root.picked.w, root.picked.h, root.picked.fps) : qsTr("Auto"))
                            : root.autoQuality ? qsTr("Auto · %1").arg(root.currentLabel) : root.currentLabel
                        color: "#e8edf4"
                        font.family: Theme.font
                        font.pixelSize: Theme.small
                        font.weight: Font.Medium
                    }
                    Icon { name: "chevron-down"; size: 12; color: "#d5dce6" }
                }
            }
            PreviewLockButton { id: lockBtn; preview: root }
            BarIcon {
                iconName: "grid"
                active: Cam.values.showGrid
                tip: Cam.values.showGrid ? qsTr("Hide the framing grid") : qsTr("Show a rule-of-thirds grid")
                onClicked: Cam.set("showGrid", !Cam.values.showGrid)
            }
            BarButton { // the camera's video goes to one app at a time
                readonly property bool on: Cam.values.previewEnabled
                iconName: on ? "eye-off" : "eye"
                text: root.width < 700 ? "" : on ? qsTr("Free for calls") : qsTr("Show preview")
                tip: on ? qsTr("Turns this preview off, so a call or OBS can use the camera's video. Tracking, aiming and presets keep working.") : qsTr("Turn the preview on")
                Accessible.name: on ? qsTr("Free the camera for calls") : qsTr("Show the preview")
                onClicked: Cam.set("previewEnabled", !on)
            }
        }
    }

    PreviewQualityMenu { id: qualityMenu; preview: root }

    // Asleep: wake it, and choose what the camera shows meanwhile.
    Rectangle {
        z: 4 // covers everything else on the picture
        anchors.fill: parent
        radius: root.radius
        color: Qt.rgba(0.02, 0.03, 0.04, 0.94)
        visible: opacity > 0
        opacity: Cam.values.asleep ? 1 : 0
        Behavior on opacity { NumberAnimation { duration: Theme.normal } }
        ColumnLayout {
            anchors.centerIn: parent
            width: Math.min(parent.width - 48, 480)
            spacing: 12
            Rectangle {
                Layout.alignment: Qt.AlignHCenter
                implicitWidth: 60
                implicitHeight: 60
                radius: 30
                color: Qt.rgba(0.753, 0.518, 0.988, 0.14)
                border.color: Qt.rgba(0.753, 0.518, 0.988, 0.35)
                Icon { anchors.centerIn: parent; name: "moon"; size: 28; color: "#c084fc"; stroke: 1.8 }
            }
            Text {
                Layout.fillWidth: true
                horizontalAlignment: Text.AlignHCenter
                text: qsTr("The camera is asleep")
                color: "#e8edf4"
                font.family: Theme.displayFont
                font.pixelSize: 22
            }
            Text {
                Layout.fillWidth: true
                horizontalAlignment: Text.AlignHCenter
                wrapMode: Text.WordWrap
                text: qsTr("It has turned away and stopped tracking. Wake it to get the picture and tracking back. Shortcut: Ctrl+L.")
                color: "#9aa6b8"
                font.family: Theme.font
                font.pixelSize: Theme.fontSize
            }
            Btn {
                Layout.alignment: Qt.AlignHCenter
                Layout.topMargin: 4
                variant: "primary"
                glow: true
                text: qsTr("Wake camera")
                onClicked: Cam.set("asleep", false)
            }
            SleepPicturePicker {
                Layout.alignment: Qt.AlignHCenter
                Layout.topMargin: 10
                onVideo: true
                visible: Cam.values.hasSleepPicture // only when the camera is set to show a picture
            }
        }
    }
    PreviewDock { id: dockBox; preview: root }

    component BarButton: AbstractButton { // an icon with a word or two
        id: bb
        property string iconName: ""
        property string tip: ""
        implicitWidth: bbRow.implicitWidth + 18
        implicitHeight: 28
        leftPadding: 9
        rightPadding: 9
        hoverEnabled: true
        focusPolicy: Qt.StrongFocus
        Tip { visible: bb.hovered; text: bb.tip }
        background: Rectangle {
            radius: 14
            color: bb.hovered ? Qt.rgba(1, 1, 1, 0.26) : Qt.rgba(1, 1, 1, 0.16)
            border.width: bb.visualFocus ? 2 : 0
            border.color: Theme.accentText
        }
        contentItem: Row {
            id: bbRow
            spacing: 6
            Icon { name: bb.iconName; size: 15; color: "#e8edf4"; anchors.verticalCenter: parent.verticalCenter }
            Text {
                visible: text.length > 0
                anchors.verticalCenter: parent.verticalCenter
                text: bb.text
                color: "#e8edf4"
                font.family: Theme.font
                font.pixelSize: Theme.small
                font.weight: Font.Medium
            }
        }
    }
    component BarIcon: AbstractButton {
        id: bi
        property string iconName: ""
        property string tip: ""
        property bool active: false
        implicitWidth: 28
        implicitHeight: 28
        hoverEnabled: true
        focusPolicy: Qt.StrongFocus
        Accessible.name: tip
        Tip { visible: bi.hovered; text: bi.tip }
        background: Rectangle {
            radius: 14
            color: bi.active ? Qt.rgba(1, 1, 1, 0.16) : bi.hovered ? Qt.rgba(1, 1, 1, 0.1) : "transparent"
            border.width: bi.visualFocus ? 2 : 0
            border.color: Theme.accentText
        }
        contentItem: Item { Icon { anchors.centerIn: parent; name: bi.iconName; size: 15; color: "#e8edf4" } }
    }

    component Chip: Rectangle {
        id: chip
        property alias text: label.text
        property color dotColor: "transparent"
        property bool showDot: false
        implicitHeight: 30
        implicitWidth: chipRow.implicitWidth + 24
        radius: 15
        color: Theme.overlay
        border.width: 1
        border.color: Qt.rgba(1, 1, 1, 0.1)
        RowLayout {
            id: chipRow
            anchors.centerIn: parent
            spacing: 8
            Rectangle { visible: chip.showDot; implicitWidth: 8; implicitHeight: 8; radius: 4; color: chip.dotColor }
            Text { id: label; color: "#e8edf4"; font.family: Theme.font; font.pixelSize: Theme.small; font.weight: Font.Medium }
        }
    }
}
