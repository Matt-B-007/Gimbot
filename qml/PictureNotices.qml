// SPDX-License-Identifier: MIT
pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import Gimbot

// Notices on the picture, under its label: only when there's something to
// say, each with the one button that deals with it. Tracking paused comes
// first; then anything that isn't on its automatic or usual setting. (The
// camera's bigger states, asleep, busy and preview off, have the picture to
// themselves.)
ColumnLayout {
    id: root
    signal openArea()
    property bool pausedOnly: false // no video (a call has it, say): only what needs you
    spacing: 6

    readonly property var v: Cam.values

    // One notice per kind, in a fixed list: each shows or hides itself. (A
    // list rebuilt on every camera update would remake the notices while
    // they're being laid out, which can crash Qt's layouts.)
    readonly property var kinds: ["paused", "profile", "focus", "exposure", "wb", "mirror", "zone", "flip"]
    function info(kind) {
        if (!Cam.connected) return { on: false, text: "", detail: "", action: "", tip: "", warn: false, run: null }
        switch (kind) {
        case "paused": {
            const paused = Cam.trackingPaused && v.mode === 0
            if (paused && Cam.heldPreset.length > 0) {
                // At a preset: the first time, ask what presets should do.
                const held = qsTr("Holding preset: %1").arg(Cam.heldPreset)
                if (v.presetFollow === 1) return { on: true, warn: false, text: qsTr("Going to %1, then following you").arg(Cam.heldPreset), action: "", tip: "", run: null }
                if (v.presetFollow === 0 && !v.autoResume)
                    return { on: true, warn: true, text: held,
                             action: qsTr("Keep following me"), tip: qsTr("Gimbot remembers what you choose. Change it in Settings › Tracking."),
                             run: () => Cam.followAfterPreset(true),
                             action2: qsTr("Stay here"), run2: () => Cam.followAfterPreset(false) }
                return { on: true, warn: true, text: held, action: qsTr("Resume"), tip: qsTr("Track again (Ctrl+T)"), run: () => Cam.resumeTracking() }
            }
            // The first time, it says what happened and what to do; after
            // that, the short form.
            const first = !v.pauseExplained
            return { on: paused, warn: true,
                     text: first ? qsTr("Tracking paused because you moved the camera.") : qsTr("Paused: you moved the camera"),
                     detail: !first ? "" : v.autoResume ? qsTr("It resumes by itself after %1 s, or press Resume now.").arg(v.autoResumeSeconds)
                                                        : qsTr("Press Resume, or let it resume by itself: Settings › Tracking."),
                     action: qsTr("Resume"),
                     tip: qsTr("Track as %1 again (Ctrl+T)").arg(Names.mode(v.lastTrackingMode) || Names.mode(2)), run: () => Cam.resumeTracking() }
        }
        case "profile": return { on: Cam.activeProfile.length > 0, warn: false, text: qsTr("Profile: %1").arg(Cam.activeProfile), action: "",
                                 tip: qsTr("Change any setting to leave the profile"), run: null }
        case "focus": return { on: !v.autoFocus, warn: false, text: qsTr("Manual focus"), action: qsTr("Back to auto"), tip: "", run: () => Cam.set("autoFocus", true) }
        case "exposure": return { on: !v.exposureAuto, warn: false, text: qsTr("Manual exposure"), action: qsTr("Back to auto"), tip: "", run: () => Cam.set("exposureAuto", true) }
        case "wb": return { on: v.wbMode !== 0, warn: false, text: qsTr("White balance: %1").arg(Names.whiteBalances[v.wbMode] || ""), action: qsTr("Back to auto"), tip: "", run: () => Cam.set("wbMode", 0) }
        case "mirror": return { on: !!v.mirrored, warn: false, text: qsTr("Mirrored for every app"), action: qsTr("Undo"), tip: qsTr("Other apps see the mirrored picture too"), run: () => Cam.set("mirrored", false) }
        case "zone": return { on: !!v.zoneEnabled, warn: false, text: qsTr("Tracking area on"), action: qsTr("Edit"), tip: qsTr("Tracking stays inside the area you set"), run: () => root.openArea() }
        case "flip": return { on: v.invertPan || v.invertTilt, warn: false, text: qsTr("Directions flipped"), action: qsTr("Undo"), tip: qsTr("You flipped the movement directions in Settings"),
                              run: () => { Cam.set("invertPan", false); Cam.set("invertTilt", false) } }
        }
        return { on: false, text: "", action: "", tip: "", warn: false, run: null }
    }
    function detailOf(n) { return n.detail === undefined ? "" : n.detail }

    Repeater {
        model: root.kinds
        Rectangle {
            id: notice
            required property string modelData // the kind
            readonly property var n: root.info(modelData)
            visible: n.on && (!root.pausedOnly || modelData === "paused")
            readonly property string detail: root.detailOf(n)
            implicitHeight: Math.max(30, noticeRow.implicitHeight + 12)
            implicitWidth: noticeRow.implicitWidth + 12 + (n.action.length > 0 ? 6 : 12)
            radius: 8
            color: Qt.rgba(0.1, 0.13, 0.17, 0.9)
            border.width: 1
            border.color: Qt.rgba(1, 1, 1, 0.08)
            Accessible.role: Accessible.StaticText
            Accessible.name: detail.length > 0 ? n.text + " " + detail : n.text
            HoverHandler { id: noticeHover }
            Tip { visible: noticeHover.hovered && notice.n.tip.length > 0; text: notice.n.tip }
            // Once the longer "paused" notice has been seen and goes away,
            // the short one is used from then on.
            readonly property bool longShown: detail.length > 0 && notice.visible
            property bool seen: false
            onLongShownChanged: {
                if (longShown) seen = true
                else if (seen) Cam.set("pauseExplained", true)
            }
            Component.onCompleted: if (longShown) seen = true
            Row { // positioners, not layouts: the wrapped line can't make it re-lay itself out
                id: noticeRow
                anchors.left: parent.left
                anchors.leftMargin: 12
                anchors.verticalCenter: parent.verticalCenter
                spacing: 10
                Column {
                    anchors.verticalCenter: parent.verticalCenter
                    spacing: 2
                    Text {
                        text: notice.n.text
                        color: notice.n.warn ? "#fde68a" : "#e8edf4"
                        font.family: Theme.font
                        font.pixelSize: Theme.small
                        font.weight: notice.detail.length > 0 ? Font.DemiBold : Font.Medium
                    }
                    Text {
                        visible: notice.detail.length > 0
                        width: 380
                        text: notice.detail
                        color: "#e8edf4"
                        font.family: Theme.font
                        font.pixelSize: Theme.small
                        wrapMode: Text.WordWrap
                    }
                }
                NoticeButton {
                    anchors.verticalCenter: parent.verticalCenter
                    text: notice.n.action
                    about: notice.n.text
                    warn: notice.n.warn
                    onClicked: if (notice.n.run) notice.n.run()
                }
                NoticeButton {
                    anchors.verticalCenter: parent.verticalCenter
                    text: notice.n.action2 === undefined ? "" : notice.n.action2
                    about: notice.n.text
                    onClicked: if (notice.n.run2) notice.n.run2()
                }
            }
        }
    }

    component NoticeButton: AbstractButton {
        id: act
        property string about: ""  // the notice it belongs to
        property bool warn: false  // stands out in amber
        visible: text.length > 0
        implicitHeight: 22
        implicitWidth: actText.implicitWidth + 16
        hoverEnabled: true
        focusPolicy: Qt.StrongFocus
        Accessible.name: text + ": " + about
        background: Rectangle {
            radius: 6
            color: act.warn ? (act.hovered ? "#fef3c7" : "#fde68a") : (act.hovered ? "#344155" : "#263040")
            border.width: act.visualFocus ? 2 : 0
            border.color: Theme.accentText
        }
        contentItem: Text {
            id: actText
            text: act.text
            color: act.warn ? "#0c1016" : "#e8edf4"
            font.family: Theme.font
            font.pixelSize: Theme.small - 1
            font.weight: Font.DemiBold
            horizontalAlignment: Text.AlignHCenter
            verticalAlignment: Text.AlignVCenter
        }
    }
}
