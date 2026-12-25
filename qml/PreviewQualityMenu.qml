// SPDX-License-Identifier: MIT
pragma ComponentBehavior: Bound
import QtQuick
import QtQml.Models
import Gimbot

// The preview quality menu: Auto, then each size the camera offers with its
// frame rates as buttons, grouped 16:9, then 4:3. For this window only.
StyledMenu {
    id: qualityMenu
    required property var preview // the Preview it belongs to (not typed: they\'d depend on each other)
    // Auto first, then each size the camera offers with its frame
    // rates as buttons, grouped 16:9, then 4:3.
    Instantiator {
        model: qualityMenu.preview.menuRows
        delegate: MenuEntry {
            required property var modelData
            readonly property bool isChoice: modelData.kind === "choice"
            readonly property bool isRates: modelData.kind === "rates"
            kind: modelData.kind
            text: modelData.label
            note: modelData.note
            showCheck: true
            rates: isRates ? modelData.rates : []
            columns: isRates ? qualityMenu.preview.rateColumns : []
            // The rate in use in this row, if the choice is this size.
            selectedRate: isRates && qualityMenu.preview.picked !== null && qualityMenu.preview.picked.w === modelData.width && qualityMenu.preview.picked.h === modelData.height ? qualityMenu.preview.picked.fps : 0
            selected: isChoice ? qualityMenu.preview.choice === modelData.key : isRates && selectedRate > 0
            labelWidth: isRates ? 84 : 150
            enabled: isChoice || isRates
            onTriggered: if (isChoice) Cam.set("previewChoice", modelData.key)
            onRateChosen: (fps) => Cam.set("previewChoice", modelData.width + "x" + modelData.height + "@" + fps)
        }
        onObjectAdded: (index, object) => qualityMenu.insertItem(index, object)
        onObjectRemoved: (index, object) => qualityMenu.removeItem(object)
    }
}
