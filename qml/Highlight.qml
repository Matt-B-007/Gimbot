// SPDX-License-Identifier: MIT
pragma Singleton
import QtQuick

// "Also on the Studio page" links: goTo asks Main to open the page and show
// a card ("tracking", "aim" or "image"); flash then outlines it briefly so
// the eye finds it.
QtObject {
    signal goTo(string key)
    signal flash(string key)
}
