// SPDX-License-Identifier: GPL-3.0-or-later
import QtQuick
import Caelestia.Config
import Caelestia.Scheme

QtObject {
    property bool soft: true
    property color ground: Colours.tPalette.surface
    property color bar: Colours.palette.secondaryContainer
    property color ink: Colours.palette.onSecondaryContainer
    property color quietInk: Colours.palette.onSurfaceVariant
    property color plate: Colours.palette.surfaceContainerHigh
    property color button: Colours.palette.primaryContainer
    property color buttonInk: Colours.palette.onPrimaryContainer
    property color strong: Colours.palette.primary
    property color strongInk: Colours.palette.onPrimary
    property int buttonRadius: GlobalConfig.appearance.rounding.large
    property int sheetRadius: GlobalConfig.appearance.rounding.extraExtraLarge
    property font words: Tokens.font.body.small
    property font letters: Tokens.font.body.medium
    property color pen: Colours.palette.error
    property color behindLetters: Colours.palette.surface
    property var pens: [Colours.palette.primary, Colours.palette.secondary, Colours.palette.tertiary, Colours.palette.error]
    property var grounds: [Colours.palette.surface, Colours.palette.surfaceContainerHighest, Colours.palette.primaryContainer, Colours.palette.errorContainer]
}
