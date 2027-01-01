// SPDX-License-Identifier: GPL-3.0-or-later
// From: AppList.qml, where it lay over the rows as the header of the list
// Which files the search looks for, by kind and age. A click goes on to the next one
import QtQuick
import Caelestia.Config
import Caelestia.I18n
import Caelestia.Scheme
import qs.components
import qs.components.controls

Row {
    id: root

    required property var finder

    spacing: Tokens.spacing.small

    component Pick: StyledRect {
        id: pick

        property var names: []
        property int chosen: 0

        signal picked(index: int)

        implicitWidth: pickText.implicitWidth + Tokens.padding.medium * 2
        implicitHeight: pickText.implicitHeight + Tokens.padding.small * 2
        radius: Tokens.rounding.full
        color: pick.chosen > 0 ? Colours.palette.primary : Colours.palette.surfaceContainerHigh

        StateLayer {
            onClicked: pick.picked((pick.chosen + 1) % pick.names.length)
        }

        StyledText {
            id: pickText

            anchors.centerIn: parent
            text: Tr.tr(pick.names[pick.chosen] ?? "")
            font: Tokens.font.body.small
            color: pick.chosen > 0 ? Colours.palette.onPrimary : Colours.palette.onSurface
        }
    }

    Pick {
        names: root.finder?.kindNames ?? []
        chosen: Math.max(0, (root.finder?.kinds ?? []).indexOf(root.finder?.kind ?? ""))
        onPicked: index => root.finder.kind = root.finder.kinds[index]
    }

    Pick {
        names: root.finder?.ageNames ?? []
        chosen: Math.max(0, (root.finder?.ages ?? []).indexOf(root.finder?.since ?? 0))
        onPicked: index => root.finder.since = root.finder.ages[index]
    }
}
