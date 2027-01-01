// SPDX-License-Identifier: GPL-3.0-or-later
import QtQuick
import Caelestia.Config
import Caelestia.I18n
import qs.components
import qs.components.controls

MouseArea {
    id: root

    required property AnnotationLook look

    signal kept
    signal discarded

    hoverEnabled: true
    onWheel: event => event.accepted = true
    onVisibleChanged: {
        if (visible)
            keep.stateLayer.forceActiveFocus();
    }

    Rectangle {
        anchors.fill: parent
        color: Qt.alpha("black", 0.5)
    }

    StyledRect {
        anchors.centerIn: parent
        implicitWidth: column.implicitWidth + Tokens.padding.extraLarge * 2
        implicitHeight: column.implicitHeight + Tokens.padding.extraLarge * 2
        radius: root.look.sheetRadius
        color: root.look.bar

        Column {
            id: column

            anchors.centerIn: parent
            spacing: Tokens.spacing.large

            StyledText {
                text: Tr.tr("Discard what you drew?")
                color: root.look.ink
                font: root.look.letters
            }

            Row {
                anchors.right: parent.right
                spacing: Tokens.spacing.small

                WordButton {
                    look: root.look
                    icon: "delete"
                    text: Tr.tr("Discard")
                    onClicked: root.discarded()
                }
                WordButton {
                    id: keep

                    look: root.look
                    strong: true
                    icon: "edit"
                    text: Tr.tr("Keep drawing")
                    onClicked: root.kept()
                }
            }
        }
    }
}
