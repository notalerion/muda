pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import Caelestia.Config
import Caelestia.Scheme
import qs.components
import qs.modules.nexus

Item {
    id: root

    property bool first
    property alias text: fallbackText.text

    readonly property url kitUrl: SettingsKit.componentUrl("SectionHeader")
    readonly property bool useKit: kitUrl.toString() !== "" && kitLoader.status !== Loader.Error

    Layout.fillWidth: true
    Layout.topMargin: root.first ? 0 : Tokens.spacing.largeIncreased - ((parent as ColumnLayout)?.spacing ?? 0)
    Layout.bottomMargin: Tokens.spacing.extraSmall
    Layout.leftMargin: SettingsKit.active ? 0 : Tokens.padding.small

    implicitWidth: root.useKit ? kitLoader.implicitWidth : fallbackText.implicitWidth
    implicitHeight: root.useKit ? kitLoader.implicitHeight : fallbackText.implicitHeight

    Loader {
        id: kitLoader

        anchors.fill: parent
        active: root.kitUrl.toString() !== ""
        visible: root.useKit
        source: root.kitUrl
        onLoaded: {
            if (!kitLoader.item)
                return;
            kitLoader.item.control = root;
        }

        Binding {
            target: kitLoader.item
            property: "kit"
            value: SettingsKit.kit
            when: kitLoader.item !== null
        }

        Binding {
            target: kitLoader.item
            property: "tokens"
            value: SettingsKit.tokens
            when: kitLoader.item !== null
        }
    }

    StyledText {
        id: fallbackText

        visible: !root.useKit
        anchors.left: parent.left
        anchors.right: parent.right
        color: SettingsKit.active
            ? SettingsKit.colorValue("sectionColor", Colours.palette.onSurfaceVariant)
            : Colours.palette.onSurfaceVariant
        font: Tokens.font.label.medium
        elide: Text.ElideRight
    }
}
