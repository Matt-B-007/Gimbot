// SPDX-License-Identifier: MIT
import QtQuick
import QtQuick.Layouts
import Gimbot

// A rounded surface with an optional title row, an optional "More" section
// that expands in place, optional folding (just the title and a one-line
// summary until opened), and an optional note that explains why controls are
// unavailable (with a button that fixes it). Corner brackets are kept for the
// picture alone, where they mean "tracking".
Rectangle {
    id: root
    property string title: ""
    property string subtitle: ""
    property string help: "" // a longer explanation, as an ⓘ beside the title
    default property alias content: column.data
    property alias headerExtras: extras.data
    property alias more: moreColumn.data
    property int padding: Theme.pad + 2
    property bool everyApp: false // a broadcast sign: these change what every app sees
    property string flashKey: ""  // outlined briefly when a link elsewhere leads here

    // "More" section. moreKey names the app setting that remembers whether
    // it is open; leave it empty for no "More" section.
    property string moreKey: ""
    property string moreLabel: qsTr("More")
    readonly property bool expanded: moreKey.length > 0 && Cam.values[moreKey] === true

    // Folding. openKey names the app setting that remembers it was opened;
    // until then only the title and summary show. canFold: off where the
    // card has the room to itself (a tab in a narrow window).
    property string openKey: ""
    property string summary: ""
    property bool canFold: true
    readonly property bool folded: canFold && openKey.length > 0 && Cam.values[openKey] !== true

    // Shown above the content when set, e.g. "The camera is asleep".
    property string note: ""
    property string noteAction: ""
    signal noteActivated()


    color: Theme.surface
    radius: Theme.radiusLg
    border.width: 1
    border.color: Theme.cardEdge // the accent at 18%, like the logo's edge

    implicitHeight: outer.implicitHeight + padding * 2
    implicitWidth: 320
    Accessible.role: Accessible.Grouping
    Accessible.name: title

    Flash { key: root.flashKey; anchors.margins: 0; radius: root.radius }

    ColumnLayout {
        id: outer
        x: root.padding
        y: root.padding
        width: root.width - root.padding * 2
        spacing: 14

        // The title with its buttons at the right edge, and one line under
        // both, so the line has the card's whole width.
        ColumnLayout {
            visible: root.title.length > 0
            Layout.fillWidth: true
            spacing: 2
            RowLayout {
                Layout.fillWidth: true
                spacing: 8
                Row {
                    spacing: 6
                    Text {
                        text: root.title
                        color: Theme.text
                        font.family: Theme.font
                        font.pixelSize: Theme.large
                        font.weight: Font.DemiBold
                        Accessible.role: Accessible.Heading
                    }
                    InfoTip { visible: root.help.length > 0; explanation: root.help; anchors.verticalCenter: parent.verticalCenter }
                    EveryAppMark {
                        visible: root.everyApp
                        explanation: qsTr("Everything here changes what every app sees, not just this preview")
                        anchors.verticalCenter: parent.verticalCenter
                    }
                }
                Item { Layout.fillWidth: true }
                Row { id: extras; spacing: 8; Layout.alignment: Qt.AlignVCenter }
                IconBtn { // open or fold
                    visible: root.canFold && root.openKey.length > 0
                    iconName: "chevron-down"
                    iconSize: 15
                    implicitWidth: 30
                    implicitHeight: 30
                    rotation: root.folded ? 0 : 180
                    tip: root.folded ? qsTr("Show %1").arg(root.title) : qsTr("Fold %1 to one line").arg(root.title)
                    Accessible.name: tip
                    onClicked: Cam.set(root.openKey, root.folded)
                }
            }
            Text {
                visible: root.folded ? root.summary.length > 0 : root.subtitle.length > 0
                text: root.folded ? root.summary : root.subtitle
                color: Theme.textMuted
                font.family: Theme.font
                font.pixelSize: Theme.small + 1
                wrapMode: Text.WordWrap
                maximumLineCount: root.folded ? 1 : 99
                elide: Text.ElideRight
                Layout.fillWidth: true
            }
        }
        TapHandler { // the folded card opens with a click anywhere on it
            enabled: root.folded
            onTapped: Cam.set(root.openKey, true)
        }

        Rectangle { // why controls are unavailable
            visible: root.note.length > 0 && !root.folded
            Layout.fillWidth: true
            implicitHeight: noteRow.implicitHeight + 16
            radius: Theme.radius
            color: Theme.surface2
            RowLayout {
                id: noteRow
                anchors.fill: parent
                anchors.leftMargin: 12
                anchors.rightMargin: 8
                spacing: 10
                Icon { name: "info"; size: 15; color: Theme.textMuted }
                Text {
                    text: root.note
                    color: Theme.textMuted
                    font.family: Theme.font
                    font.pixelSize: Theme.small + 1
                    wrapMode: Text.WordWrap
                    Layout.fillWidth: true
                }
                Btn {
                    visible: root.noteAction.length > 0
                    text: root.noteAction
                    variant: "outline"
                    compact: true
                    onClicked: root.noteActivated()
                }
            }
        }

        ColumnLayout {
            id: column
            Layout.fillWidth: true
            visible: !root.folded
            spacing: 14
        }

        ColumnLayout {
            id: moreColumn
            Layout.fillWidth: true
            visible: root.expanded && !root.folded
            spacing: 14
        }

        AbstractButtonLike { // More / Less
            id: moreButton
            visible: root.moreKey.length > 0 && !root.folded
            Layout.fillWidth: true
            implicitHeight: 30
            corner: Theme.radiusSm
            background: Rectangle {
                radius: Theme.radiusSm
                color: moreButton.hovered ? Theme.hover : "transparent"
                border.width: moreButton.visualFocus ? 2 : 0
                border.color: Theme.accent
            }
            Accessible.name: root.expanded ? qsTr("Show fewer %1 settings").arg(root.title) : qsTr("Show more %1 settings").arg(root.title)
            onClicked: Cam.set(root.moreKey, !root.expanded)
            RowLayout {
                anchors.centerIn: parent
                spacing: 6
                Text {
                    text: root.expanded ? qsTr("Less") : root.moreLabel
                    color: Theme.textMuted
                    font.family: Theme.font
                    font.pixelSize: Theme.small + 1
                    font.weight: Font.Medium
                }
                Icon {
                    name: "chevron-down"
                    size: 14
                    color: Theme.textMuted
                    rotation: root.expanded ? 180 : 0
                    Behavior on rotation { NumberAnimation { duration: Theme.fast } }
                }
            }
        }
    }
}
