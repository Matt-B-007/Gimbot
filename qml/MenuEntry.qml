// SPDX-License-Identifier: MIT
pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Controls

// A menu item in the app's style, for menus built from a list. kind
// "heading" is a small group title and "footnote" a faint line of help;
// note is advice shown faintly after the text. kind "rates" is a size with
// its frame rates as small buttons (the preview quality menu): click one, or
// pick with ← → and Enter.
MenuItem {
    id: item
    property string kind: "choice"
    property string note: ""
    // A real check mark column (for choose-one menus), and a fixed width for
    // the text so notes line up in their own column.
    // (Not MenuItem's own checkable: clicking that flips it locally and
    // breaks the binding to the setting it shows.)
    property bool showCheck: false
    property bool selected: false
    property real labelWidth: 0
    property bool danger: false // red text, e.g. Delete
    property var rates: []         // kind "rates": the frame rates, fastest first
    property var columns: []       // every rate in the menu, so each sits in its own column (gaps where missing)
    property int selectedRate: 0   // the one in use (0: none in this row)
    property int focusRate: Math.max(0, rates.indexOf(selectedRate)) // for the keyboard
    signal rateChosen(int fps)
    onTriggered: if (kind === "rates" && rates.length > 0) rateChosen(rates[focusRate])
    Keys.onLeftPressed: (event) => { if (kind !== "rates") { event.accepted = false; return } focusRate = Math.max(0, focusRate - 1) }
    Keys.onRightPressed: (event) => { if (kind !== "rates") { event.accepted = false; return } focusRate = Math.min(rates.length - 1, focusRate + 1) }
    Accessible.name: kind === "rates" ? qsTr("%1, %2 fps").arg(text).arg(rates.length > 0 ? rates[focusRate] : 0) : text
    readonly property bool ticked: showCheck && selected
    implicitHeight: !visible ? 0 : kind === "heading" ? 28 : kind === "footnote" ? 30 : kind === "rates" ? 36 : 34
    implicitWidth: Math.max(220, contentItem.implicitWidth + leftPadding + rightPadding + 8)
    font.family: Theme.font
    font.pixelSize: Theme.fontSize
    indicator: null
    contentItem: Row {
        leftPadding: 8
        spacing: 8
        Item { // the check column, also under headings so everything lines up
            visible: item.showCheck
            width: 16
            height: 16
            anchors.verticalCenter: parent.verticalCenter
            Icon { anchors.centerIn: parent; name: "check"; size: 15; color: Theme.selText; visible: item.ticked }
        }
        Text {
            anchors.verticalCenter: parent.verticalCenter
            width: item.labelWidth > 0 && (item.kind === "choice" || item.kind === "rates") ? Math.max(item.labelWidth, implicitWidth) : implicitWidth
            text: item.text
            font.family: item.font.family
            font.pixelSize: item.kind === "choice" || item.kind === "rates" ? item.font.pixelSize : Theme.small - (item.kind === "heading" ? 1 : 0)
            font.weight: item.kind === "heading" ? Font.DemiBold : Font.Normal
            font.capitalization: item.kind === "heading" ? Font.AllUppercase : Font.MixedCase
            font.letterSpacing: item.kind === "heading" ? 0.5 : 0
            color: item.kind === "heading" ? Theme.textMuted : !item.enabled ? Theme.textFaint : item.danger ? Theme.danger : Theme.text
            topPadding: item.kind === "heading" ? 6 : 0
        }
        Row { // kind "rates": one small button per frame rate
            visible: item.kind === "rates"
            anchors.verticalCenter: parent.verticalCenter
            spacing: 3
            Repeater {
                model: item.kind !== "rates" ? [] : item.columns.length > 0 ? item.columns : item.rates
                delegate: AbstractButton {
                    id: chip
                    required property int modelData
                    readonly property bool offered: item.rates.indexOf(modelData) >= 0
                    readonly property bool chosen: modelData === item.selectedRate
                    readonly property bool keyed: item.highlighted && modelData === item.rates[item.focusRate]
                    enabled: offered
                    opacity: offered ? 1 : 0 // a gap keeps the columns lined up
                    implicitWidth: 34
                    implicitHeight: 24
                    hoverEnabled: true
                    focusPolicy: Qt.NoFocus // the row takes the keys
                    text: String(modelData)
                    Accessible.name: qsTr("%1 fps").arg(modelData)
                    onClicked: { item.rateChosen(modelData); if (item.menu) item.menu.close() }
                    onHoveredChanged: if (hovered && offered) item.focusRate = item.rates.indexOf(modelData)
                    background: Rectangle {
                        radius: 6
                        color: chip.chosen ? Theme.selFill : chip.hovered || chip.keyed ? Theme.hover : "transparent"
                        border.width: chip.chosen ? 1 : chip.keyed ? 1 : 0
                        border.color: chip.chosen ? Theme.selEdge : Theme.border
                    }
                    contentItem: Text {
                        text: chip.text
                        horizontalAlignment: Text.AlignHCenter
                        verticalAlignment: Text.AlignVCenter
                        font.family: Theme.font
                        font.pixelSize: Theme.small
                        font.weight: chip.chosen ? Font.DemiBold : Font.Normal
                        color: chip.chosen ? Theme.selText : Theme.text
                    }
                }
            }
        }
        Text {
            anchors.verticalCenter: parent.verticalCenter
            visible: item.note.length > 0
            text: item.note
            font.family: item.font.family
            font.pixelSize: Theme.small
            color: Theme.textMuted
        }
    }
    background: Rectangle {
        radius: 6
        // A rates row shows the keyboard's place on its buttons instead.
        color: item.kind === "rates" ? "transparent"
             : item.highlighted && item.kind === "choice" ? Theme.hover : item.ticked ? Theme.selFill : "transparent"
    }
}
