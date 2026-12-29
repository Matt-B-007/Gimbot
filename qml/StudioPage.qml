// SPDX-License-Identifier: MIT
import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import Gimbot

// The main screen: preview, presets and the control cards.
FocusScope {
    id: root
    property bool windowVisible: true
    property bool updateDismissed: false
    property bool sdkDismissed: false
    property string updatedFrom: "" // set once after an update
    signal openPalette()
    signal openReport()
    signal openTour()
    signal openShortcuts()
    signal openUpdate()
    signal savePreset()
    signal renamePreset(int id, string name)
    signal deletePreset(int id, string name)
    signal openProfiles()
    signal saveProfile()
    signal openSection(string section)

    readonly property alias preview: previewView
    readonly property bool wide: width >= 960
    // The picture leaves room for the presets under it, in any window height.
    readonly property real pictureRoom: scroller.availableHeight - presetStrip.implicitHeight - 16
    property string setupDone: "" // the first run's answer, while its card shows
    readonly property int barRoom: 12 // beside each column, for its scroll bar
    property int compactTab: 0 // which card shows in a narrow window
    property bool zoneEditing: false // drawing the tracking zone on the picture
    property bool updateDialogOpen: false // set by Main
    // Nothing to draw on without a picture: asleep or unplugged ends it.
    readonly property bool canEditZone: Cam.connected && !Cam.values.asleep
    onCanEditZoneChanged: if (!canEditZone) zoneEditing = false
    onZoneEditingChanged: if (zoneEditing && !canEditZone) zoneEditing = false
    property bool readmePicture: false // screenshots for the README: no pending update shown
    property alias previewError: previewView.error // screenshots of the "busy" state

    // Show a card (a link from Settings leads here): its tab in a narrow
    // window, and opened if it was folded.
    function reveal(key) {
        zoneEditing = false
        compactTab = Math.max(0, ["tracking", "aim", "image"].indexOf(key))
        if (key === "aim") Cam.set("aimOpen", true)
        if (key === "image") Cam.set("imageOpen", true)
    }

    // What's only on this page, for the search (Ctrl+K).
    function searchItems() {
        const from = (card) => card.searchNames.map((n) => ({ title: n.title, about: n.about, more: n.inMore ? card.moreKey : "",
                                                              card: card.flashKey, cardTitle: card.title }))
        return from(trackingCard).concat(from(imageCard))
    }

    readonly property alias tourTargets: tourTargets
    QtObject {
        id: tourTargets
        property Item tracking: trackingCard
        property Item preview: previewView
        property Item presets: presetStrip
        property Item bar: topBar
    }

    // Hold an arrow key to move the gimbal at the Steering speed, like the
    // dial and dragging the picture (two keys: diagonally; Shift: a quarter);
    // let go to stop.
    property int heldTilt: 0
    property int heldPan: 0
    property bool moving: false
    function updateMove() {
        if (heldTilt !== 0 || heldPan !== 0) {
            moving = true
            Cam.move(heldTilt, heldPan, Keyboard.shift)
        } else if (moving) {
            moving = false
            Cam.stopMove()
        }
    }
    onActiveFocusChanged: if (!activeFocus && (heldTilt !== 0 || heldPan !== 0)) { heldTilt = 0; heldPan = 0; updateMove() }
    Connections {
        target: Keyboard
        function onShiftChanged() { if (root.moving) root.updateMove() }
    }
    // The scrolling areas would otherwise take the arrow keys for themselves
    // once a button inside them has been clicked, so each of them hands its
    // keys here first (see "Keys.priority" below).
    Keys.onPressed: (e) => root.keyDown(e)
    Keys.onReleased: (e) => root.keyUp(e)
    function keyDown(e) {
        if (e.key === Qt.Key_Shift) { Keyboard.shift = true; return } // not taken: Shift still works for others
        if (e.isAutoRepeat) { e.accepted = [Qt.Key_Up, Qt.Key_Down, Qt.Key_Left, Qt.Key_Right].includes(e.key); return }
        Keyboard.shift = (e.modifiers & Qt.ShiftModifier) !== 0
        switch (e.key) {
        case Qt.Key_Up: heldTilt = 1; break
        case Qt.Key_Down: heldTilt = -1; break
        case Qt.Key_Left: heldPan = -1; break
        case Qt.Key_Right: heldPan = 1; break
        case Qt.Key_Home: Cam.recenter(); e.accepted = true; return
        case Qt.Key_Plus: case Qt.Key_Equal: Cam.zoomBy(10); e.accepted = true; return
        case Qt.Key_Minus: Cam.zoomBy(-10); e.accepted = true; return
        case Qt.Key_Question: root.openShortcuts(); e.accepted = true; return
        default: return
        }
        e.accepted = true
        updateMove()
    }
    function keyUp(e) {
        if (e.key === Qt.Key_Shift) { Keyboard.shift = false; return }
        if (e.isAutoRepeat) return
        if (e.key === Qt.Key_Up || e.key === Qt.Key_Down) heldTilt = 0
        else if (e.key === Qt.Key_Left || e.key === Qt.Key_Right) heldPan = 0
        else return
        e.accepted = true
        updateMove()
    }

    ColumnLayout {
        anchors.fill: parent
        anchors.margins: 20
        anchors.topMargin: 14
        spacing: 14

        TopBar {
            id: topBar
            Layout.fillWidth: true
            Layout.minimumWidth: 0 // never holds the page wider than the window
            room: root.width - 40
            hideUpdate: root.readmePicture
            onOpenPalette: root.openPalette()
            onOpenProfiles: root.openSection("profiles")
            onSaveProfile: root.saveProfile()
            onOpenUpdate: root.openUpdate()
        }


        Banner {
            Layout.fillWidth: true
            visible: Platform.previousSessionCrashed
            iconName: "alert"
            tint: Theme.warning
            text: qsTr("Gimbot closed unexpectedly last time. A report helps get it fixed.")
            actionText: qsTr("Report the problem")
            onAction: { root.openReport(); Platform.dismissCrash() }
            onDismissed: Platform.dismissCrash()
        }
        Banner { // once after an update
            Layout.fillWidth: true
            visible: root.updatedFrom.length > 0
            iconName: "check"
            tint: Theme.success
            text: qsTr("Gimbot was updated to %1.").arg(Platform.version)
            actionText: Platform.repoUrl ? qsTr("What's new") : ""
            onAction: Platform.openUrl(Platform.repoUrl + "/releases/tag/v" + Platform.version)
            secondaryText: qsTr("Show the tour")
            onSecondary: { root.updatedFrom = ""; root.openTour() }
            onDismissed: root.updatedFrom = ""
        }
        Banner {
            Layout.fillWidth: true
            // "available" is the top bar's Update ready button; while the update
            // window is open it shows the progress itself, so not both.
            visible: Updater.installState !== "idle" && !root.updateDialogOpen
            readonly property string install: Updater.installState
            tint: install === "done" ? Theme.success : install === "failed" ? Theme.danger : Theme.accent
            iconName: "download"
            text: {
                if (install === "running") return qsTr("Updating to Gimbot %1… %2%").arg(Updater.latestVersion).arg(Updater.installProgress)
                if (install === "done") return qsTr("Gimbot %1 is installed. Restart to start using it.").arg(Updater.latestVersion)
                if (install === "failed") return qsTr("The update didn't finish: %1").arg(Updater.installError)
                const name = Updater.latestIsBeta ? qsTr("Gimbot %1 (beta)").arg(Updater.latestVersion) : qsTr("Gimbot %1").arg(Updater.latestVersion)
                if (Updater.isSwitch) return qsTr("%1, the newest normal version, is available.").arg(name)
                return Updater.canInstall ? qsTr("%1 is available.").arg(name)
                                          : qsTr("%1 is available. Update it with your package manager.").arg(name)
            }
            secondaryText: install === "idle" && Updater.canInstall ? qsTr("What's new") : ""
            onSecondary: root.openUpdate()
            actionText: install === "running" ? qsTr("Show")
                      : install === "done" ? qsTr("Restart Gimbot")
                      : install === "failed" ? qsTr("Details")
                      : Updater.canInstall ? (Updater.isSwitch ? qsTr("Switch now") : qsTr("Update now")) : qsTr("What's new")
            onAction: {
                if (install === "done") Updater.restartApp()
                else if (Updater.canInstall) root.openUpdate()
                else Platform.openUrl(Updater.latestUrl)
            }
            onDismissed: root.updateDismissed = true
        }
        Banner { // a newer OBSBOT SDK was found in Downloads
            Layout.fillWidth: true
            visible: Platform.newSdkPath.length > 0 && !root.sdkDismissed && Updater.installState === "idle"
            iconName: "download"
            tint: Theme.accent
            text: qsTr("A newer OBSBOT SDK (%1) is in your Downloads. Move it into Gimbot's folder and rebuild Gimbot with it?").arg(Platform.newSdkVersion)
            actionText: Updater.canInstall ? qsTr("Move and rebuild") : qsTr("Move it")
            onAction: {
                if (Platform.adoptSdk(Platform.newSdkPath) && Updater.canInstall) Updater.rebuild()
            }
            onDismissed: root.sdkDismissed = true
        }

        // Wide window: the picture's column and the cards' column scroll
        // on their own, so the picture stays put while you change a card.
        // Narrow window: one column, and the whole page scrolls. It reaches
        // into the page's margin, where the scroll bars go, so the cards'
        // edge lines up with the top bar whether or not a bar shows.
        ScrollView {
            id: scroller
            Layout.fillWidth: true
            Layout.rightMargin: -root.barRoom
            Layout.fillHeight: true
            contentWidth: availableWidth
            clip: true
            ScrollBar.horizontal.policy: ScrollBar.AlwaysOff
            Keys.priority: Keys.BeforeItem
            Keys.onPressed: (e) => root.keyDown(e)
            Keys.onReleased: (e) => root.keyUp(e)

            GridLayout {
                width: scroller.availableWidth - (root.wide ? 0 : root.barRoom)
                columns: root.wide ? 2 : 1
                columnSpacing: 16 - root.barRoom // the left column's bar has the rest
                rowSpacing: 16

                ScrollView {
                    id: leftScroll
                    Layout.fillWidth: true
                    Layout.alignment: Qt.AlignTop
                    Layout.preferredHeight: root.wide ? scroller.availableHeight : leftColumn.implicitHeight
                    contentWidth: availableWidth
                    clip: root.wide
                    rightPadding: root.wide ? root.barRoom : 0
                    ScrollBar.horizontal.policy: ScrollBar.AlwaysOff
                    Keys.priority: Keys.BeforeItem
                    Keys.onPressed: (e) => root.keyDown(e)
                    Keys.onReleased: (e) => root.keyUp(e)
                    ColumnLayout {
                        id: leftColumn
                        width: leftScroll.availableWidth
                        spacing: 16
                        Preview {
                            id: previewView
                            Layout.fillWidth: true
                            Layout.preferredHeight: Math.min(width * 9 / 16, Math.max(280, root.pictureRoom))
                            windowVisible: root.windowVisible && root.visible
                            zoneEditing: root.zoneEditing
                            onOpenArea: root.zoneEditing = true
                        }
                        ZoneRangeBar {
                            Layout.fillWidth: true
                            visible: root.zoneEditing
                        }
                        PresetStrip {
                            id: presetStrip
                            Layout.fillWidth: true
                            onSaveRequested: root.savePreset()
                            onRenameRequested: (id, name) => root.renamePreset(id, name)
                            onDeleteRequested: (id, name) => root.deletePreset(id, name)
                        }
                    }
                }

                ScrollView {
                    id: rightScroll
                    Layout.alignment: Qt.AlignTop
                    Layout.fillWidth: !root.wide
                    Layout.preferredWidth: root.wide ? 340 + rightPadding : -1
                    Layout.preferredHeight: root.wide ? scroller.availableHeight : rightColumn.implicitHeight
                    contentWidth: availableWidth
                    clip: root.wide
                    rightPadding: root.wide ? root.barRoom : 0
                    ScrollBar.horizontal.policy: ScrollBar.AlwaysOff
                    Keys.priority: Keys.BeforeItem
                    Keys.onPressed: (e) => root.keyDown(e)
                    Keys.onReleased: (e) => root.keyUp(e)
                    ColumnLayout {
                        id: rightColumn
                        width: rightScroll.availableWidth
                        spacing: 12
                        SetupCard {
                            Layout.fillWidth: true
                            done: root.zoneEditing ? "" : root.setupDone
                            onFinished: root.setupDone = ""
                            onSaveView: { root.setupDone = ""; root.savePreset() }
                        }
                        // In a narrow window the cards share the space as tabs.
                        Segmented {
                            id: cardTabs
                            Layout.fillWidth: true
                            stretch: true
                            visible: !root.wide && !root.zoneEditing
                            options: [qsTr("Tracking"), qsTr("Aim"), qsTr("Image")]
                            accessibleName: qsTr("Controls")
                            currentIndex: root.compactTab
                            onActivated: (i) => root.compactTab = i
                        }
                        ZonePanel {
                            Layout.fillWidth: true
                            visible: root.zoneEditing
                            onDone: root.zoneEditing = false
                            onMoreSettings: { root.zoneEditing = false; root.openSection("area") }
                        }
                        TrackingCard {
                            id: trackingCard
                            visible: !root.zoneEditing && (root.wide || root.compactTab === 0)
                            Layout.fillWidth: true
                            onOpenTrackingSettings: root.openSection("tracking")
                        }
                        // Folded until opened (only side by side: on a tab each has the room to itself).
                        AimCard { Layout.fillWidth: true; canFold: root.wide; visible: !root.zoneEditing && (root.wide || root.compactTab === 1) }
                        ImageCard { id: imageCard; Layout.fillWidth: true; canFold: root.wide; visible: !root.zoneEditing && (root.wide || root.compactTab === 2) }
                    }
                }
            }
        }
    }
}
