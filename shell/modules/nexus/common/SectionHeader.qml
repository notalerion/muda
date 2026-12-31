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

    readonly property bool useKit: kitLoader.used

    Layout.fillWidth: true
    Layout.topMargin: root.first ? 0 : Tokens.spacing.largeIncreased - ((parent as ColumnLayout)?.spacing ?? 0)
    Layout.bottomMargin: Tokens.spacing.extraSmall
    Layout.leftMargin: SettingsKit.active ? 0 : Tokens.padding.small

    implicitWidth: root.useKit ? kitLoader.implicitWidth : fallbackText.implicitWidth
    implicitHeight: root.useKit ? kitLoader.implicitHeight : fallbackText.implicitHeight

    KitLoader {
        id: kitLoader

        row: root
        name: "SectionHeader"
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
