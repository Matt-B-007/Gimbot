// SPDX-License-Identifier: MIT
import QtQuick
import QtQuick.Layouts
import Gimbot

// Zoom speed: the camera's own default, or a speed from 1 (slowest) to 10
// (fastest) on the camera's scale. 0 in the setting means the default.
ColumnLayout {
    id: root
    spacing: 8
    readonly property bool useDefault: Cam.values.zoomSpeed === 0
    property string alsoKey: "" // Settings' copy: "Also on the Studio page"
    RowLayout {
        Layout.fillWidth: true
        spacing: 8
        Text { text: qsTr("Camera's default zoom speed"); color: Theme.text; font.family: Theme.font; font.pixelSize: Theme.fontSize - 1 }
        AlsoLink { visible: root.alsoKey.length > 0; key: root.alsoKey }
        Item { Layout.fillWidth: true }
        Toggle {
            checked: root.useDefault
            accessibleName: qsTr("Camera's default zoom speed")
            tip: qsTr("Switch off to choose a speed yourself")
            onToggled: Cam.set("zoomSpeed", checked ? 0 : 5)
            Flash { key: "zoomSpeed" }
        }
    }
    SliderRow {
        Layout.fillWidth: true
        visible: !root.useDefault
        label: qsTr("Zoom speed")
        from: 1; to: 10; stepSize: 1
        value: Math.max(1, Cam.values.zoomSpeed)
        valueText: qsTr("%1 of 10").arg(Cam.values.zoomSpeed)
        tip: qsTr("1 is slowest and 10 fastest, on the camera's own scale")
        onMoved: (x) => Cam.set("zoomSpeed", Math.round(x))
    }
}
