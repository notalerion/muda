pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Services.Pipewire
import Caelestia.Config
import Caelestia.I18n
import Caelestia.Scheme
import qs.components
import qs.modules.nexus
import qs.modules.nexus.common

ItemList {
    id: root

    property var nodes: []
    property int currentId: -1
    property string iconName: "speaker"

    readonly property url optionRowUrl: SettingsKit.componentUrl("OptionRow")

    signal selected(node: PwNode)

    last: true
    showList: true
    useKitChrome: SettingsKit.active

    model: ScriptModel {
        values: [...root.nodes].sort((a, b) => (a.description || a.name || "").localeCompare(b.description || b.name || ""))
    }

    delegate: Item {
        id: device

        required property PwNode modelData
        required property int index
        readonly property bool active: device.modelData?.id === root.currentId
        readonly property string label: device.modelData?.description || device.modelData?.name || Tr.trCtx("Unknown", "unknown audio device")
        readonly property string icon: root.iconName
        readonly property bool useKitRow: root.optionRowUrl.toString() !== "" && kitRowLoader.status !== Loader.Error

        function activate(): void {
            root.selected(device.modelData);
        }

        anchors.left: root.list.contentItem.left
        anchors.right: root.list.contentItem.right
        implicitHeight: device.useKitRow
            ? kitRowLoader.implicitHeight
            : (deviceLayout.implicitHeight + deviceLayout.anchors.margins * 2)

        Loader {
            id: kitRowLoader

            anchors.fill: parent
            active: root.optionRowUrl.toString() !== ""
            visible: device.useKitRow
            source: root.optionRowUrl
            onLoaded: {
                if (!kitRowLoader.item)
                    return;
                kitRowLoader.item.control = device;
            }

            Binding {
                target: kitRowLoader.item
                property: "kit"
                value: SettingsKit.kit
                when: kitRowLoader.item !== null
            }

            Binding {
                target: kitRowLoader.item
                property: "tokens"
                value: SettingsKit.tokens
                when: kitRowLoader.item !== null
            }

            Binding {
                target: kitRowLoader.item
                property: "strings"
                value: SettingsKit.strings
                when: kitRowLoader.item !== null
            }
        }

        StateLayer {
            visible: !device.useKitRow
            radius: Tokens.rounding.extraSmall
            bottomLeftRadius: device.index === root?.list.count - 1 ? Tokens.rounding.extraLarge : radius
            bottomRightRadius: device.index === root?.list.count - 1 ? Tokens.rounding.extraLarge : radius
            onClicked: root.selected(device.modelData)
        }

        RowLayout {
            id: deviceLayout

            visible: !device.useKitRow
            anchors.fill: parent
            anchors.margins: Tokens.padding.medium
            anchors.leftMargin: Tokens.padding.largeIncreased
            anchors.rightMargin: Tokens.padding.largeIncreased
            spacing: Tokens.spacing.medium

            StyledRect {
                implicitWidth: implicitHeight
                implicitHeight: devIcon.implicitHeight + Tokens.padding.small * 2
                radius: Tokens.rounding.full
                color: root.kitStyled
                    ? (device.active ? SettingsKit.colorValue("accent", Colours.palette.primary) : SettingsKit.colorValue("cardHover", Colours.palette.secondaryContainer))
                    : (device.active ? Colours.palette.primary : Colours.palette.secondaryContainer)

                MaterialIcon {
                    id: devIcon

                    anchors.centerIn: parent
                    text: root.iconName
                    color: root.kitStyled
                        ? (device.active ? SettingsKit.colorValue("accentFg", Colours.palette.onPrimary) : SettingsKit.colorValue("fg", Colours.palette.onSecondaryContainer))
                        : (device.active ? Colours.palette.onPrimary : Colours.palette.onSecondaryContainer)
                    fontStyle: Tokens.font.icon.medium
                    fill: device.active ? 1 : 0

                    Behavior on fill {
                        Anim {}
                    }
                }
            }

            StyledText {
                Layout.fillWidth: true
                text: device.label
                color: root.kitStyled ? SettingsKit.colorValue("fg", Colours.palette.onSurface) : Colours.palette.onSurface
                font: Tokens.font.body.small
                elide: Text.ElideRight
            }

            MaterialIcon {
                text: "check"
                color: root.kitStyled ? SettingsKit.colorValue("accent", Colours.palette.primary) : Colours.palette.primary
                fontStyle: Tokens.font.icon.medium
                opacity: device.active ? 1 : 0

                Behavior on opacity {
                    Anim {
                        type: Anim.DefaultEffects
                    }
                }
            }
        }
    }
}
