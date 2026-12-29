// SPDX-License-Identifier: GPL-3.0-or-later
pragma ComponentBehavior: Bound

import QtQuick
import Caelestia.Config
import Caelestia.I18n
import qs.components
import qs.components.controls
import qs.services

Column {
    id: root

    width: Tokens.sizes.bar.batteryWidth
    spacing: Tokens.spacing.medium

    StyledText {
        text: Tr.tr("Keep awake")
        font: Tokens.font.body.builders.medium.weight(Font.Medium).build()
    }

    StyledText {
        width: parent.width
        wrapMode: Text.WordWrap
        text: AwakeText.status
    }

    Flow {
        width: parent.width
        spacing: Tokens.spacing.small

        Repeater {
            model: [
                ...AwakeText.times,
                {
                    text: Tr.tr("Off"),
                    value: -1
                }
            ]

            TextButton {
                required property var modelData

                type: TextButton.Tonal
                checked: modelData.value === 0 && Power.byHand && Power.awakeUntil === 0
                text: modelData.text
                onClicked: Power.keepAwake(modelData.value)
            }
        }
    }
}
