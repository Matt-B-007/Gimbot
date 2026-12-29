// SPDX-License-Identifier: MIT
import QtQuick
import QtQuick.Layouts
import Gimbot

// One section of the Settings page: a card the side menu can find by its
// sectionId, in the side-menu group navGroup.
Card {
    property string sectionId: ""
    property string navGroup: sectionId
    property bool searchable: true
    Layout.fillWidth: true
    padding: 22
}
