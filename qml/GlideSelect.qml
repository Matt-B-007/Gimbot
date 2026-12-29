// SPDX-License-Identifier: MIT
import QtQuick
import Gimbot

// Preset speed: how fast the camera travels on the moves it makes for you (presets,
// double-click aiming, Recenter). Each choice shows its speed.
Select {
    id: root
    function speedText(i) {
        void (Cam.maxSpeed) // a slow camera can't reach them all
        const v = Cam.shownSpeed(Cam.glideSpeedFor(i))
        return v > 0 ? qsTr("%1°/s").arg(v) : qsTr("top speed")
    }
    model: [0, 1, 2, 3].map((i) => qsTr("%1 · %2").arg(Names.presetSpeeds[i]).arg(speedText(i)))
    readonly property int wanted: Math.max(0, Math.min(3, Cam.values.smoothness))
    Binding { target: root; property: "currentIndex"; value: root.wanted }
    onCurrentIndexChanged: if (currentIndex !== wanted) currentIndex = wanted
    accessibleName: qsTr("Preset speed: how fast presets, double-click and Recenter move the camera")
    onActivated: (i) => Cam.set("smoothness", i)
    Tip {
        visible: root.hovered && !root.popup.visible
        text: qsTr("How fast presets, double-click aiming and Recenter move the camera. Cinematic is a slow glide for live streams.")
    }
}
