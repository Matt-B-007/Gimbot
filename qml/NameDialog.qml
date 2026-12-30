// SPDX-License-Identifier: MIT
import QtQuick
import QtQuick.Layouts

// Asks for a name (new preset, rename, new profile) and, for a new preset,
// what the camera does there: follow you, or stay put.
Sheet {
    id: root
    property string placeholder: ""
    property string acceptText: qsTr("Save")
    property alias value: field.text
    property bool askFollow: false
    property bool follow: false
    signal accepted(string name)
    maxWidth: 420

    onOpened: { field.forceActiveFocus(); field.selectAll() }

    Field {
        id: field
        Layout.fillWidth: true
        placeholderText: root.placeholder
        maximumLength: 31
        onAccepted: if (text.trim().length > 0) { root.accepted(text.trim()); root.close() }
    }

    ColumnLayout {
        visible: root.askFollow
        Layout.fillWidth: true
        spacing: 8
        Text {
            text: qsTr("When the camera gets there")
            color: Theme.textMuted
            font.family: Theme.font
            font.pixelSize: Theme.small + 1
        }
        Segmented {
            Layout.fillWidth: true
            stretch: true
            options: [qsTr("Follow me"), qsTr("Stay put")]
            accessibleName: qsTr("When the camera gets there")
            currentIndex: root.follow ? 0 : 1
            onActivated: (i) => root.follow = i === 0
        }
        Text {
            Layout.fillWidth: true
            text: root.follow ? qsTr("Tracking starts when the camera arrives.") : qsTr("Tracking is off, so the camera holds this view.")
            color: Theme.textMuted
            font.family: Theme.font
            font.pixelSize: Theme.small
            wrapMode: Text.WordWrap
        }
    }

    buttons: [
        Item { Layout.fillWidth: true },
        Btn { text: qsTr("Cancel"); variant: "ghost"; onClicked: root.close() },
        Btn {
            text: root.acceptText
            variant: "primary"
            enabled: field.text.trim().length > 0
            onClicked: { root.accepted(field.text.trim()); root.close() }
        }
    ]
}
