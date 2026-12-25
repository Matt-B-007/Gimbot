// SPDX-License-Identifier: MIT
pragma Singleton
import QtQuick

// Whether Shift is held, for fine steering (a quarter of the Steering
// speed). The Studio page keeps it up to date from its key events, and the
// mouse handlers from theirs, so pressing or letting go of Shift mid-drag
// changes the speed straight away.
QtObject {
    property bool shift: false
}
