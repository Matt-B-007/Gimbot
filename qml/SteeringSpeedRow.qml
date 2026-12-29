// SPDX-License-Identifier: MIT
import QtQuick
import Gimbot

// Steering speed: the one speed of the dial, the arrow keys and dragging the
// picture. Says what the camera will really do: held to what this camera
// can reach, and slower while zoomed in.
SliderRow {
    id: root
    // From one side to the other: the camera turns 240 degrees.
    readonly property real seconds: Math.round(240 / Math.max(0.1, Cam.steeringSpeed) * 10) / 10
    readonly property real reached: Cam.shownSpeed(Math.min(Cam.values.gimbalSpeed, Cam.maxSpeed))
    readonly property bool limited: Cam.values.gimbalSpeed > Cam.maxSpeed + 0.5
    readonly property bool zoomed: Cam.steeringSpeed < Math.min(Cam.values.gimbalSpeed, Cam.maxSpeed) * 0.99

    label: qsTr("Steering speed")
    from: 5; to: 90; stepSize: 5
    value: Cam.values.gimbalSpeed
    valueText: zoomed ? qsTr("%1°/s · %2°/s at this zoom").arg(reached).arg(Cam.shownSpeed(Cam.steeringSpeed))
             : limited ? qsTr("%1°/s, this camera's fastest").arg(reached)
             : qsTr("%1°/s · edge to edge in %2 s").arg(reached).arg(seconds)
    tip: qsTr("The one speed for the dial, the arrow keys and dragging the picture (hold Shift for a quarter). Slower when zoomed in, so the picture moves at the same pace. Presets and double-click use Preset speed.")
       + "\n" + qsTr("Edge to edge now: %1 s.").arg(seconds)
    onMoved: (v) => Cam.set("gimbalSpeed", Math.round(v))
}
