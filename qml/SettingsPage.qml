// SPDX-License-Identifier: MIT
pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Controls
import QtQuick.Dialogs
import QtCore
import QtQuick.Layouts
import Gimbot

// Every camera and app setting, in four groups with a side menu. Each group
// is its own file (SettingsCamera, SettingsTracking, SettingsSleep,
// SettingsGimbot), made of SettingsSection cards.
Rectangle {
    id: root
    color: Theme.bg
    signal back()
    signal openReport()
    signal openAbout()
    signal confirmFactoryReset()
    signal confirmGoBack()
    signal toast(string message)
    signal saveProfileRequested()
    signal openUpdate()
    signal openTour()
    signal openDirectionCheck()
    signal openUninstall()
    signal drawArea() // open the tracking area on the Studio picture

    readonly property bool connected: Cam.connected
    readonly property var v: Cam.values
    readonly property bool anyVoice: v.voice0 || v.voice1 || v.voice2 || v.voice3 || v.voice4 || v.voice5 || v.voice6

    // Every section card, in order, with where it sits on the page.
    function allSections() {
        const out = []
        for (let g = 0; g < sections.children.length; ++g) {
            const group = sections.children[g]
            for (let i = 0; i < group.children.length; ++i) {
                const s = group.children[i]
                if (s.sectionId) out.push({ id: s.sectionId, group: s.navGroup, y: group.y + s.y })
            }
        }
        return out
    }
    function scrollTo(name, groupTop) { // groupTop: the side menu, which goes to the top of a group
        const all = allSections()
        for (let pass = groupTop ? 1 : 0; pass < 2; ++pass)
        for (const s of all) {
            // A section by its own name first ("app" is the App card, though
            // Profiles sits above it in the same group); else the group's first.
            if (pass === 0 ? s.id === name : s.group === name) {
                scrollAnim.to = Math.min(s.y, Math.max(0, flick.contentHeight - flick.height))
                scrollAnim.restart()
                return
            }
        }
    }
    function openImport() { importDialog.open() }
    function openExport() { exportDialog.open() }
    function openSdkDialog() { sdkDialog.open() }

    // The side menu: four groups, each with its sections under it (a group
    // with one section shows just the group).
    readonly property var navItems: [
        { id: "camera", label: qsTr("Camera"), icon: "camera", group: true },
        { id: "image", label: qsTr("Image"), group: false },
        { id: "motion", label: qsTr("Movement and zoom"), group: false },
        { id: "startup", label: qsTr("When it turns on"), group: false },
        { id: "tracking", label: qsTr("Tracking"), icon: "area", group: true },
        { id: "tracking", label: qsTr("Follow"), group: false },
        { id: "gestures", label: qsTr("Gestures"), group: false },
        { id: "voice", label: qsTr("Microphone and voice"), group: false },
        { id: "area", label: qsTr("Tracking area"), group: false },
        { id: "sleep", label: qsTr("Sleep"), icon: "moon", group: true },
        { id: "app", label: qsTr("Gimbot"), icon: "sliders", group: true },
        { id: "profiles", label: qsTr("Profiles"), group: false },
        { id: "app", label: qsTr("App and updates"), group: false },
        { id: "sdk", label: qsTr("OBSBOT SDK"), group: false },
        { id: "device", label: qsTr("About this camera"), group: false },
        { id: "reset", label: qsTr("Reset and remove"), group: false }
    ]
    // Which section is in view, and its group, for highlighting the side menu.
    readonly property var current: {
        let section = "image", group = "camera"
        void sections.height // read again as the page lays out
        for (const s of allSections())
            if (s.y - 40 <= flick.contentY) { section = s.id; group = s.group }
        return { section: section, group: group }
    }
    readonly property string currentSection: current.group

    ColumnLayout {
        anchors.fill: parent
        spacing: 0

        RowLayout { // header: the same as the Studio's (Esc goes back)
            Layout.fillWidth: true
            Layout.leftMargin: 24
            Layout.rightMargin: 24
            Layout.topMargin: 16
            Layout.bottomMargin: 14
            spacing: 12
            Text { text: qsTr("Settings"); color: Theme.text; font.family: Theme.displayFont; font.pixelSize: 24; font.weight: Font.DemiBold }
            CameraChip {}
            Item { Layout.fillWidth: true }
        }

        RowLayout {
            Layout.fillWidth: true
            Layout.fillHeight: true
            spacing: 0

            ListView { // side menu
                id: nav
                Layout.preferredWidth: root.width > 900 ? 230 : 0
                visible: root.width > 900
                Layout.fillHeight: true
                Layout.topMargin: 16
                Layout.leftMargin: 16
                spacing: 1
                clip: true
                model: root.navItems
                Rectangle { // the sidebar surface
                    parent: nav
                    anchors.fill: parent
                    anchors.margins: -8
                    anchors.bottomMargin: 16
                    z: -1
                    radius: Theme.radius
                    color: Theme.sidebar
                }
                interactive: contentHeight > height // scrolls only in a short window
                delegate: AbstractButtonLike {
                    id: navItem
                    required property var modelData
                    readonly property bool isGroup: modelData.group === true
                    readonly property bool inGroup: root.current.group === modelData.id
                    width: nav.width - 16
                    implicitHeight: isGroup ? 38 : 30
                    // A section is highlighted when in view; a group when it's
                    // a single section (Sleep) and in view.
                    selected: isGroup ? (inGroup && modelData.id === "sleep") : root.current.section === modelData.id
                    Accessible.name: isGroup ? qsTr("%1 settings").arg(modelData.label) : modelData.label
                    background: Rectangle {
                        radius: Theme.radiusSm + 2
                        color: navItem.selected ? Theme.selFill : navItem.hovered ? Theme.hover : "transparent"
                        border.width: navItem.visualFocus ? 2 : navItem.selected ? 1 : 0
                        border.color: navItem.visualFocus ? Theme.accent : Theme.selEdge
                    }
                    onClicked: root.scrollTo(modelData.id, isGroup)
                    RowLayout {
                        anchors.fill: parent
                        anchors.leftMargin: navItem.isGroup ? 12 : 38 // sections line up under the group's name
                        spacing: 10
                        Icon {
                            visible: navItem.isGroup
                            name: navItem.isGroup ? navItem.modelData.icon : "check"
                            size: 16
                            color: navItem.selected || navItem.inGroup ? Theme.selText : Theme.textMuted
                        }
                        Text {
                            text: navItem.modelData.label
                            color: navItem.selected ? Theme.selText : navItem.isGroup ? (navItem.inGroup ? Theme.text : Theme.textMuted) : Theme.textMuted
                            font.family: Theme.font
                            font.pixelSize: navItem.isGroup ? Theme.fontSize : Theme.fontSize - 1
                            font.weight: navItem.isGroup || navItem.selected ? Font.DemiBold : Font.Normal
                            elide: Text.ElideRight
                            Layout.fillWidth: true
                        }
                    }
                }
            }

            Flickable {
                id: flick
                Layout.fillWidth: true
                Layout.fillHeight: true
                contentHeight: sections.implicitHeight + 48
                clip: true
                boundsBehavior: Flickable.StopAtBounds
                ScrollBar.vertical: ScrollBar {}
                NumberAnimation on contentY { id: scrollAnim; duration: 350; easing.type: Easing.OutCubic; running: false }

                ColumnLayout {
                    id: sections
                    x: 24
                    y: 24
                    width: Math.min(flick.width - 48, 860)
                    spacing: 20

                    SettingsCamera { page: root; Layout.fillWidth: true }
                    SettingsTracking { page: root; Layout.fillWidth: true }
                    SettingsSleep { page: root; Layout.fillWidth: true }
                    SettingsGimbot { page: root; Layout.fillWidth: true }
                }
            }
        }
    }

    FileDialog {
        id: sdkDialog
        title: qsTr("Choose the OBSBOT SDK zip")
        fileMode: FileDialog.OpenFile
        nameFilters: [qsTr("OBSBOT SDK (libdev*.zip)")]
        currentFolder: StandardPaths.writableLocation(StandardPaths.DownloadLocation)
        onAccepted: {
            if (Platform.adoptSdk(selectedFile) && Updater.canInstall) { Updater.rebuild(); root.openUpdate() }
        }
    }
    FileDialog {
        id: exportDialog
        fileMode: FileDialog.SaveFile
        nameFilters: [qsTr("Gimbot profiles (*.json)")]
        defaultSuffix: "json"
        onAccepted: Cam.exportProfiles(selectedFile)
    }
    FileDialog {
        id: importDialog
        fileMode: FileDialog.OpenFile
        nameFilters: [qsTr("Gimbot profiles (*.json)")]
        onAccepted: Cam.importProfiles(selectedFile)
    }
}
