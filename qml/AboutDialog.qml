// SPDX-License-Identifier: MIT
import QtQuick
import QtQuick.Layouts
import Gimbot

Sheet {
    id: root
    maxWidth: 460

    ColumnLayout {
        Layout.fillWidth: true
        spacing: 10
        Image {
            Layout.alignment: Qt.AlignHCenter
            source: "icons/gimbot.svg"
            sourceSize: Qt.size(84, 84)
        }
        Text {
            Layout.alignment: Qt.AlignHCenter
            text: "Gimbot"
            color: Theme.text
            font.family: Theme.font
            font.pixelSize: 34
            font.weight: Font.Bold
            font.letterSpacing: -1
        }
        Text {
            Layout.alignment: Qt.AlignHCenter
            text: qsTr("Version %1").arg(Platform.version)
            color: Theme.textMuted
            font.family: Theme.font
            font.pixelSize: Theme.fontSize
        }
        Text {
            Layout.fillWidth: true
            Layout.topMargin: 6
            horizontalAlignment: Text.AlignHCenter
            wrapMode: Text.WordWrap
            text: qsTr("An unofficial Linux control app for OBSBOT cameras. Not affiliated with OBSBOT or Remo Tech.")
            color: Theme.text
            font.family: Theme.font
            font.pixelSize: Theme.fontSize - 1
            lineHeight: 1.2
        }
        // Plain rows (not a grid filled by a list): the values change while the
        // dialog is open, and a rebuilt list inside a grid crashed Qt 6.4.
        ColumnLayout {
            Layout.fillWidth: true
            Layout.topMargin: 10
            spacing: 6
            InfoLine { label: qsTr("OBSBOT SDK"); value: Platform.sdkVersion }
            InfoLine { label: qsTr("Qt"); value: Platform.qtVersion }
            InfoLine { label: qsTr("KDE integration"); value: Platform.kdeIntegration ? qsTr("Yes") : qsTr("No") }
            InfoLine { label: qsTr("Camera firmware"); value: Cam.connected ? Cam.firmware : "—" }
            InfoLine { label: qsTr("License"); value: "MIT" }
        }
        Text { // how the preview gets its video: a plain line, as it changes while open
            Layout.fillWidth: true
            text: qsTr("Preview video: %1").arg(Platform.previewMethod.length > 0 ? Platform.previewMethod : qsTr("off"))
            color: Theme.textMuted
            font.family: Theme.font
            font.pixelSize: Theme.small + 1
            elide: Text.ElideRight
        }
        Text {
            Layout.fillWidth: true
            Layout.topMargin: 8
            wrapMode: Text.WordWrap
            text: qsTr("Uses the Inter and Space Grotesk typefaces (SIL Open Font License) and the OBSBOT SDK, which is © Remo Tech and not covered by Gimbot's license.")
            color: Theme.textFaint
            font.family: Theme.font
            font.pixelSize: Theme.small - 1
        }
    }

    buttons: [
        Btn { visible: Platform.repoUrl.length > 0; text: qsTr("Project page"); iconName: "external"; variant: "ghost"; onClicked: Platform.openUrl(Platform.repoUrl) },
        Item { Layout.fillWidth: true },
        Btn { text: qsTr("Close"); variant: "primary"; onClicked: root.close() }
    ]

    component InfoLine: RowLayout {
        id: line
        property string label: ""
        property string value: ""
        Layout.fillWidth: true
        spacing: 16
        Text {
            text: line.label
            Layout.preferredWidth: 130
            color: Theme.textMuted
            font.family: Theme.font
            font.pixelSize: Theme.small + 1
        }
        Text {
            text: line.value
            Layout.fillWidth: true
            color: Theme.text
            font.family: Theme.font
            font.pixelSize: Theme.small + 1
            elide: Text.ElideRight
        }
    }
}
