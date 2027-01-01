// SPDX-License-Identifier: GPL-3.0-or-later
pragma ComponentBehavior: Bound

import QtQuick
import Caelestia.Config
import Caelestia.I18n
import qs.components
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

    Chips {
        width: parent.width
        choices: [
            ...AwakeText.times,
            {
                text: Tr.tr("Off"),
                value: -1
            }
        ]
        chosen: Power.awakeByHand && Power.awakeUntil === 0 ? 0 : undefined
        onPicked: value => Power.keepAwake(value)
    }

    StyledText {
        text: Tr.tr("Switch off later")
        font: Tokens.font.body.builders.medium.weight(Font.Medium).build()
    }

    StyledText {
        width: parent.width
        wrapMode: Text.WordWrap
        text: Later.status
    }

    Chips {
        width: parent.width
        choices: Later.actions
        chosen: Later.what
        onPicked: value => Later.chooseWhat(value)
    }

    Chips {
        width: parent.width
        choices: Later.choices()
        chosen: Later.chosen
        onPicked: value => Later.choose(value)
    }
}
