// SPDX-License-Identifier: MIT
import QtQuick
import Gimbot

// A brief outline around its parent when Highlight.flash(key) names it, after
// scrolling it into view. Put it inside the control it marks.
Rectangle {
    id: root
    property string key: ""
    anchors.fill: parent
    anchors.margins: -6
    z: 20
    radius: Theme.radius
    color: "transparent"
    border.width: 2
    border.color: Theme.accent
    opacity: 0
    visible: opacity > 0
    enabled: false // never takes a click

    function scrollIntoView() {
        // Each scrolling area it sits in (one or two) scrolls just enough.
        for (let p = root.parent; p; p = p.parent) {
            const f = p as Flickable
            if (!f) continue
            const y = root.parent.mapToItem(f.contentItem, 0, 0).y
            const h = root.parent.height
            if (y < f.contentY || y + h > f.contentY + f.height)
                f.contentY = Math.max(0, Math.min(f.contentHeight - f.height, y - 40))
        }
    }
    Connections {
        target: Highlight
        function onFlash(k) {
            if (k !== root.key || !root.parent || !root.parent.visible) return
            root.scrollIntoView()
            pulse.restart()
        }
    }
    SequentialAnimation {
        id: pulse
        NumberAnimation { target: root; property: "opacity"; to: 1; duration: Theme.fast }
        PauseAnimation { duration: Platform.reduceMotion ? 1200 : 500 }
        NumberAnimation { target: root; property: "opacity"; to: 0; duration: Platform.reduceMotion ? 0 : 900 }
    }
}
