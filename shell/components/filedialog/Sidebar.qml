pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import Caelestia.Config
import Caelestia.I18n
import Caelestia.Scheme
import qs.components

Item {
    id: root

    required property DialogState dState

    implicitWidth: Tokens.sizes.fileDialog.sidebarWidth
    implicitHeight: inner.implicitHeight + Tokens.padding.medium * 2

    ColumnLayout {
        id: inner

        anchors.left: parent.left
        anchors.right: parent.right
        anchors.top: parent.top
        anchors.margins: Tokens.padding.medium
        spacing: Tokens.spacing.extraSmall

        StyledText {
            Layout.alignment: Qt.AlignHCenter
            Layout.topMargin: Tokens.padding.extraSmall / 2
            Layout.bottomMargin: Tokens.spacing.medium
            text: Tr.trCtx("Files", "file dialog sidebar heading")
            font: Tokens.font.title.medium
        }

        Repeater {
            model: root.dState.places

            Place {}
        }
    }

    component Place: StyledRect {
        id: place

        required property var modelData
        readonly property bool selected: modelData.path === root.dState.cwd.join("/")

        Layout.fillWidth: true
        implicitHeight: placeInner.implicitHeight + Tokens.padding.medium * 2

        radius: Tokens.rounding.full
        color: Qt.alpha(Colours.palette.secondaryContainer, selected ? 1 : 0)

        StateLayer {
            color: place.selected ? Colours.palette.onSecondaryContainer : Colours.palette.onSurface
            onClicked: root.dState.cdTo(place.modelData.path.split("/"))
        }

        RowLayout {
            id: placeInner

            anchors.fill: parent
            anchors.margins: Tokens.padding.medium
            anchors.leftMargin: Tokens.padding.large
            anchors.rightMargin: Tokens.padding.large

            spacing: Tokens.spacing.medium

            MaterialIcon {
                text: place.modelData.icon
                color: place.selected ? Colours.palette.onSecondaryContainer : Colours.palette.onSurfaceVariant
                fontStyle: Tokens.font.icon.medium
                fill: place.selected ? 1 : 0

                Behavior on fill {
                    Anim {
                        type: Anim.DefaultEffects
                    }
                }
            }

            StyledText {
                Layout.fillWidth: true
                text: place.modelData.label
                color: place.selected ? Colours.palette.onSecondaryContainer : Colours.palette.onSurface
                font: Tokens.font.body.small
                elide: Text.ElideRight
            }
        }
    }
}
