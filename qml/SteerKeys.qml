// SPDX-License-Identifier: MIT
import QtQuick
import Gimbot

// Hold an arrow key to move the camera at the Steering speed, like the dial
// and dragging the picture (two keys: diagonally; Shift: a quarter); let go
// to stop. Also Home, + and −. The Studio page and the tray remote hand
// their key presses here.
Item {
    id: root
    property bool usable: true
    property int heldTilt: 0
    property int heldPan: 0
    property bool moving: false

    function update() {
        if (heldTilt !== 0 || heldPan !== 0) {
            moving = true
            Cam.move(heldTilt, heldPan, Keyboard.shift)
        } else if (moving) {
            moving = false
            Cam.stopMove()
        }
    }
    // Everything let go: the focus went elsewhere, so no key-up will come.
    function letGo() {
        if (heldTilt === 0 && heldPan === 0) return
        heldTilt = 0
        heldPan = 0
        update()
    }
    function keyDown(e) {
        if (e.key === Qt.Key_Shift) { Keyboard.shift = true; return } // not taken: Shift still works for others
        if (!usable) return
        if (e.isAutoRepeat) { e.accepted = [Qt.Key_Up, Qt.Key_Down, Qt.Key_Left, Qt.Key_Right].includes(e.key); return }
        Keyboard.shift = (e.modifiers & Qt.ShiftModifier) !== 0
        switch (e.key) {
        case Qt.Key_Up: heldTilt = 1; break
        case Qt.Key_Down: heldTilt = -1; break
        case Qt.Key_Left: heldPan = -1; break
        case Qt.Key_Right: heldPan = 1; break
        case Qt.Key_Home: Cam.recenter(); e.accepted = true; return
        case Qt.Key_Plus: case Qt.Key_Equal: Cam.zoomBy(10); e.accepted = true; return
        case Qt.Key_Minus: Cam.zoomBy(-10); e.accepted = true; return
        default: return
        }
        e.accepted = true
        update()
    }
    function keyUp(e) {
        if (e.key === Qt.Key_Shift) { Keyboard.shift = false; return }
        if (e.isAutoRepeat) return
        if (e.key === Qt.Key_Up || e.key === Qt.Key_Down) heldTilt = 0
        else if (e.key === Qt.Key_Left || e.key === Qt.Key_Right) heldPan = 0
        else return
        e.accepted = true
        update()
    }
    Connections {
        target: Keyboard
        function onShiftChanged() { if (root.moving) root.update() }
    }
}
