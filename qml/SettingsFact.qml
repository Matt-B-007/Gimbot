// SPDX-License-Identifier: MIT
import QtQuick
import Gimbot

// A read-only line in Settings: label on the left, its value on the right.
SettingRow {
    id: fact
    property string value: ""
    Text {
        text: fact.value
        color: Theme.textMuted
        font.family: Theme.font
        font.pixelSize: Theme.fontSize
    }
}
