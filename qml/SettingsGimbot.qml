// SPDX-License-Identifier: MIT
pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Layouts
import Gimbot

// Settings › Gimbot: profiles, app and updates, the OBSBOT SDK, about this camera, reset and remove.
// One of the four groups on the Settings page (SettingsPage.qml), which
// passes itself in as page: its state (page.v, page.connected) and signals.
ColumnLayout {
    id: group
    required property var page // the SettingsPage (not typed: the two files would depend on each other)
    spacing: 20
    // ------------------------------------------------ profiles
    SettingsSection {
        sectionId: "profiles"
        navGroup: "app"
        title: qsTr("Profiles")
        help: qsTr("Save your whole setup, like “Meetings” or “Streaming”, and switch in one click.")
        headerExtras: Btn { text: qsTr("Save current…"); iconName: "plus"; compact: true; onClicked: group.page.saveProfileRequested() }

        Text {
            visible: Cam.profiles.length === 0
            text: qsTr("No profiles yet.")
            color: Theme.textMuted
            font.family: Theme.font
            font.pixelSize: Theme.fontSize - 1
        }
        Repeater {
            model: Cam.profiles
            SettingRow {
                id: profileRow
                required property string modelData
                label: modelData
                Btn { text: qsTr("Apply"); variant: "outline"; compact: true; enabled: group.page.connected; onClicked: Cam.applyProfile(profileRow.modelData) }
                IconBtn { iconName: "trash"; tip: qsTr("Delete profile"); implicitWidth: 32; implicitHeight: 32; iconSize: 15; onClicked: Cam.deleteProfile(profileRow.modelData) }
            }
        }
        RowLayout {
            spacing: 8
            Btn { text: qsTr("Import…"); iconName: "upload"; variant: "ghost"; compact: true; onClicked: group.page.openImport() }
            Btn { text: qsTr("Export…"); iconName: "download"; variant: "ghost"; compact: true; enabled: Cam.profiles.length > 0; onClicked: group.page.openExport() }
        }
    }
    // ------------------------------------------------ app
    SettingsSection {
        sectionId: "app"
        navGroup: "app"
        title: qsTr("App and updates")
        SettingsLabel { text: qsTr("Appearance") }
        SettingRow {
            label: qsTr("Theme")
            Segmented {
                implicitWidth: 260
                stretch: true
                options: [qsTr("System"), qsTr("Dark"), qsTr("Light")]
                currentIndex: group.page.v.theme
                onActivated: (i) => Cam.set("theme", i)
            }
        }
        SettingRow {
            label: qsTr("Accent color")
            description: qsTr("Use Gimbot's color or your Plasma accent")
            Segmented {
                implicitWidth: 260
                stretch: true
                options: [qsTr("Gimbot"), qsTr("System")]
                currentIndex: group.page.v.systemAccent ? 1 : 0
                onActivated: (i) => Cam.set("systemAccent", i === 1)
            }
        }
        SettingRow {
            label: qsTr("Lower preview frame rates")
            description: Platform.directVideoAvailable
                ? qsTr("Lets the quality menu offer every frame rate the camera lists, like 1080p at 30 fps, by reading the video directly. Turn off if the preview misbehaves at those rates.")
                : qsTr("Not available on this system.")
            Toggle {
                enabled: Platform.directVideoAvailable
                checked: group.page.v.directVideo !== false && Platform.directVideoAvailable
                onToggled: Cam.set("directVideo", checked)
            }
        }
        SettingRow {
            label: qsTr("Plain background")
            description: qsTr("Hides the faint dot pattern behind the preview when there's no picture. It's also hidden when animations are turned off in System Settings.")
            Toggle { checked: group.page.v.plainBackground; onToggled: Cam.set("plainBackground", checked) }
        }
        SettingRow {
            label: qsTr("Show framing grid on the preview")
            Toggle { checked: group.page.v.showGrid; onToggled: Cam.set("showGrid", checked) }
        }
        SettingRow {
            label: qsTr("Show live preview")
            description: qsTr("Turn off to leave the camera's video free for calls and other apps")
            Toggle { checked: group.page.v.previewEnabled; onToggled: Cam.set("previewEnabled", checked) }
        }

        SettingsLabel { text: qsTr("Behavior"); Layout.topMargin: 8 }
        SettingRow {
            label: qsTr("Keep running in the tray when closed")
            showDescription: true
            description: Platform.trayAvailable ? "" : qsTr("No system tray was found")
            Toggle { checked: group.page.v.closeToTray; enabled: Platform.trayAvailable; onToggled: Cam.set("closeToTray", checked) }
        }
        SettingRow {
            visible: Platform.trayAvailable
            searchable: Platform.trayAvailable
            label: qsTr("Tray icon opens the small remote")
            description: qsTr("Presets, aim, zoom and sleep, for use during a call. Turn off to open this window instead.")
            Toggle { checked: group.page.v.trayRemote; onToggled: Cam.set("trayRemote", checked) }
        }
        SettingRow {
            label: qsTr("Start Gimbot when you log in")
            description: qsTr("Starts hidden in the tray")
            Toggle { checked: group.page.v.autostart; onToggled: Cam.set("autostart", checked) }
        }
        SettingRow {
            visible: Platform.kdeIntegration
            searchable: Platform.kdeIntegration
            label: qsTr("Keyboard shortcuts")
            description: qsTr("Assign keys that work in any app in System Settings › Shortcuts › Gimbot")
            Btn { text: qsTr("Open"); iconName: "external"; compact: true; onClicked: Platform.openUrl("systemsettings://kcm_keys") }
        }

        SettingsLabel { text: qsTr("Updates"); Layout.topMargin: 8 }
        SettingRow {
            label: qsTr("Tell me about new versions")
            showDescription: true
            description: !Updater.configured ? qsTr("Not available in this build")
                        : group.page.v.updateChannel === 2 ? qsTr("Includes beta versions, which may have bugs. Switching back offers the newest normal version.")
                        : Updater.installType === "aur" ? qsTr("Installed from the AUR, so it updates with your AUR helper")
                        : Updater.canInstall ? qsTr("Gimbot installs signed updates for you with one click")
                        : qsTr("Update with your package manager")
            Segmented {
                implicitWidth: 260
                stretch: true
                enabled: Updater.configured
                options: [qsTr("Off"), qsTr("Normal"), qsTr("Beta")]
                currentIndex: group.page.v.updateChannel
                onActivated: (i) => Cam.set("updateChannel", i)
            }
        }
        SettingRow {
            visible: Updater.configured && group.page.v.updateChannel > 0
            searchable: false // "Check for updates" is a command
            label: Updater.state === "checking" ? qsTr("Checking…")
                 : Updater.state === "available" ? qsTr("Version %1 is available").arg(Updater.latestVersion)
                 : Updater.state === "upToDate" ? qsTr("You're up to date (%1)").arg(Platform.version)
                 : Updater.state === "error" ? qsTr("Couldn't check for updates")
                 : qsTr("Current version: %1").arg(Platform.version)
            showDescription: true
            description: {
                let d = []
                if (Updater.state === "error") d.push(Updater.checkError)
                else if (Updater.usedDnsFallback)
                    d.push(qsTr("This computer's DNS isn't working, so Gimbot checked through a public DNS service. Other apps may not connect."))
                if (Updater.lastChecked.length > 0) d.push(qsTr("Last checked %1").arg(Updater.lastChecked))
                return d.join("\n")
            }
            Btn {
                visible: (Updater.state === "error" && Updater.checkError.indexOf("DNS") >= 0) || Updater.usedDnsFallback
                text: qsTr("How to fix")
                iconName: "external"
                variant: "ghost"
                compact: true
                onClicked: Platform.openUrl(Platform.repoUrl + "#cant-reach-github")
            }
            Btn {
                visible: Updater.state === "available"
                text: Updater.canInstall ? (Updater.isSwitch ? qsTr("Switch now") : qsTr("Update now")) : qsTr("What's new")
                iconName: Updater.canInstall ? "download" : "external"
                variant: Updater.canInstall ? "primary" : "outline"
                compact: true
                onClicked: Updater.canInstall ? group.page.openUpdate() : Platform.openUrl(Updater.latestUrl)
            }
            Btn {
                text: Updater.state === "checking" ? qsTr("Checking…")
                    : Updater.state === "error" ? (Updater.retryIn > 0 ? qsTr("Try again in %1 s").arg(Updater.retryIn) : qsTr("Try again"))
                    : qsTr("Check now")
                iconName: "refresh"
                compact: true
                enabled: Updater.state !== "checking" && !(Updater.state === "error" && Updater.retryIn > 0)
                tip: Updater.retryIn > 0 ? qsTr("Waiting a moment before asking GitHub again") : ""
                onClicked: Updater.check()
            }
        }
        SettingRow { // AUR installs update through the AUR helper
            visible: Updater.installType === "aur"
            searchable: Updater.installType === "aur"
            label: qsTr("Update from the AUR")
            showDescription: true
            description: qsTr("Run this in a terminal: %1").arg(Updater.aurCommand)
            Btn {
                text: qsTr("Copy command")
                iconName: "copy"
                compact: true
                onClicked: { Platform.copyToClipboard(Updater.aurCommand); group.page.toast(qsTr("Copied")) }
            }
        }
        SettingRow {
            visible: Updater.canInstall && Updater.previousVersion.length > 0
            searchable: Updater.canInstall && Updater.previousVersion.length > 0
            label: qsTr("Go back to Gimbot %1").arg(Updater.previousVersion)
            description: qsTr("Reinstall the version you had before the last update, if this one misbehaves. Your settings stay.")
            Btn {
                text: qsTr("Go back…")
                iconName: "undo"
                compact: true
                enabled: Updater.installState !== "running"
                onClicked: group.page.confirmGoBack()
            }
        }

        SettingsLabel { text: qsTr("Help"); Layout.topMargin: 8 }
        SettingRow {
            label: qsTr("Tour")
            description: qsTr("A quick look at the main controls")
            Btn { text: qsTr("Show the tour"); iconName: "help"; compact: true; onClicked: group.page.openTour() }
        }
        SettingRow {
            label: qsTr("Report a problem")
            description: qsTr("Collects version and log details for a bug report. Nothing is sent without you.")
            Btn { text: qsTr("Report…"); iconName: "bug"; compact: true; onClicked: group.page.openReport() }
        }
        SettingRow {
            label: qsTr("Detailed logging")
            description: qsTr("Records more detail to help track down hard bugs")
            Toggle { checked: group.page.v.verboseLogging; onToggled: Cam.set("verboseLogging", checked) }
        }
        SettingRow {
            label: qsTr("Log files")
            divider: false
            Btn { text: qsTr("Open folder"); iconName: "folder"; variant: "ghost"; compact: true; onClicked: Platform.openLogFolder() }
            Btn { text: qsTr("About Gimbot"); iconName: "info"; variant: "ghost"; compact: true; onClicked: group.page.openAbout() }
        }
    }
    // ------------------------------------------------ sdk
    SettingsSection {
        sectionId: "sdk"
        navGroup: "app"
        title: qsTr("OBSBOT SDK")
        help: qsTr("The camera maker's library that Gimbot is built with. Gimbot keeps a copy so updates can rebuild without your Downloads folder.")
        SettingRow {
            id: sdkRow
            readonly property string saved: Platform.savedSdk
            readonly property string savedVersion: saved.replace(/^libdev_?v?/, "").replace(/\.zip$/, "")
            readonly property bool newer: saved.length > 0 && savedVersion !== Platform.sdkVersion
            label: qsTr("Built with version %1").arg(Platform.sdkVersion)
            divider: false
            showDescription: true
            description: saved.length > 0
                ? (newer ? qsTr("Saved: %1 (newer than this build). Rebuild Gimbot to use it.").arg(saved)
                         : qsTr("Saved in Gimbot's folder: %1. You can delete it from Downloads.").arg(saved))
                : qsTr("No SDK saved in Gimbot's folder yet. Add it so updates work without your Downloads folder.")
            Btn { text: qsTr("Open folder"); iconName: "folder"; variant: "ghost"; compact: true; onClicked: Platform.openSdkFolder() }
            Btn { text: qsTr("Add SDK…"); iconName: "plus"; compact: true; onClicked: group.page.openSdkDialog() }
            Btn {
                visible: sdkRow.newer && Updater.canInstall
                text: qsTr("Rebuild")
                iconName: "refresh"
                variant: "primary"
                compact: true
                onClicked: { Updater.rebuild(); group.page.openUpdate() }
            }
        }
    }
    // ------------------------------------------------ device
    SettingsSection {
        sectionId: "device"
        navGroup: "app"
        title: qsTr("About this camera")
        // Facts about the camera, one per row. (Not a Repeater in a
        // GridLayout with wrapping text: on Qt 6.4 that re-entered its
        // own layout pass when the window narrowed, and crashed.)
        SettingsFact { label: qsTr("Model"); value: group.page.connected ? Cam.model : "—" }
        SettingsFact { label: qsTr("Serial number"); value: group.page.connected ? Cam.serial : "—" }
        SettingsFact {
            label: qsTr("Firmware")
            value: group.page.connected ? Cam.firmware : "—"
            description: qsTr("Firmware updates need OBSBOT Center on Windows or macOS: the SDK can't update firmware.")
        }
        SettingsFact { label: qsTr("Gimbot"); value: Platform.version }
        // The camera's status light: shown, not set (the SDK can read
        // its level but has no way to change it).
        SettingRow {
            label: qsTr("Status light")
            description: qsTr("Its brightness, Off or 1 to 3. The OBSBOT SDK can read it but not change it: set it in OBSBOT Center on Windows or macOS.")
            divider: false
            Text {
                text: !group.page.connected || group.page.v.ledLevel < 0 ? "—" : group.page.v.ledLevel === 0 ? qsTr("Off") : qsTr("Level %1 of 3").arg(group.page.v.ledLevel)
                color: Theme.textMuted
                font.family: Theme.font
                font.pixelSize: Theme.fontSize
            }
        }
    }
    // ------------------------------------------------ reset and remove
    // Away from everyday settings, at the very end.
    SettingsSection {
        sectionId: "reset"
        navGroup: "app"
        title: qsTr("Reset and remove")
        SettingRow {
            label: qsTr("Reset tracking settings")
            description: qsTr("Upper body, Balanced style, wide view, auto zoom on. You can undo this.")
            Btn { text: qsTr("Reset tracking"); iconName: "refresh"; variant: "ghost"; compact: true; enabled: group.page.connected; onClicked: Cam.resetTracking() }
        }
        SettingRow {
            label: qsTr("Reset the camera to factory settings")
            showDescription: true
            description: qsTr("Erases presets and every camera setting")
            Btn { text: qsTr("Reset camera…"); variant: "danger"; compact: true; enabled: group.page.connected; onClicked: group.page.confirmFactoryReset() }
        }
        SettingRow {
            label: qsTr("Uninstall Gimbot")
            showDescription: true
            description: qsTr("Removes the app. You choose whether to keep your settings.")
            divider: false
            Btn { text: qsTr("Uninstall…"); variant: "danger"; compact: true; onClicked: group.page.openUninstall() }
        }
    }

    Text {
        Layout.fillWidth: true
        Layout.topMargin: 4
        horizontalAlignment: Text.AlignHCenter
        text: qsTr("Gimbot is not affiliated with OBSBOT or Remo Tech.")
        color: Theme.textFaint
        font.family: Theme.font
        font.pixelSize: Theme.small
    }
}
