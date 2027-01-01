// SPDX-License-Identifier: GPL-3.0-or-later
// From: AudioDeviceList.qml of this folder, the row of one device. One of several, chosen by a press
import QtQuick
import QtQuick.Layouts
import Caelestia.Config
import Caelestia.Scheme
import qs.components
import qs.modules.nexus

ConnectedRect {
    id: root

    property string icon
    property string picture // of a device; a style may show it
    property string label
    property bool active

    signal picked

    function activate(): void {
        root.picked();
    }

    useKitChrome: kitLoader.used
    Layout.fillWidth: true
    implicitHeight: kitLoader.used ? kitLoader.implicitHeight : body.implicitHeight + Tokens.padding.medium * 2

    KitLoader {
        id: kitLoader

        row: root
        name: "OptionRow"

        Binding {
            target: kitLoader.item
            property: "strings"
            value: SettingsKit.strings
            when: kitLoader.item !== null
        }
    }

    StateLayer {
        visible: !kitLoader.used
        onClicked: root.picked()
    }

    RowLayout {
        id: body

        visible: !kitLoader.used
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.verticalCenter: parent.verticalCenter
        anchors.leftMargin: Tokens.padding.largeIncreased
        anchors.rightMargin: Tokens.padding.largeIncreased
        spacing: Tokens.spacing.medium

        StyledRect {
            implicitWidth: implicitHeight
            implicitHeight: sign.implicitHeight + Tokens.padding.small * 2
            radius: Tokens.rounding.full
            color: root.active ? Colours.palette.primary : Colours.palette.secondaryContainer

            MaterialIcon {
                id: sign

                anchors.centerIn: parent
                text: root.icon
                color: root.active ? Colours.palette.onPrimary : Colours.palette.onSecondaryContainer
                fontStyle: Tokens.font.icon.medium
                fill: root.active ? 1 : 0

                Behavior on fill {
                    Anim {}
                }
            }
        }

        StyledText {
            Layout.fillWidth: true
            text: root.label
            font: Tokens.font.body.small
            elide: Text.ElideRight
        }

        MaterialIcon {
            text: "check"
            color: Colours.palette.primary
            fontStyle: Tokens.font.icon.medium
            opacity: root.active ? 1 : 0

            Behavior on opacity {
                Anim {
                    type: Anim.DefaultEffects
                }
            }
        }
    }
}
