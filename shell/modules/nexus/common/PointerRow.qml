// SPDX-License-Identifier: GPL-3.0-or-later
// From: the loaders of PointerPicker.qml in hardware/InputPage.qml and in TextPage.qml of the style nothing
import QtQuick
import QtQuick.Layouts
import Caelestia.Config
import Caelestia.I18n
import Caelestia.Scheme
import qs.modules.nexus

Item {
    id: root

    readonly property real side: SettingsKit.active ? 14 : 0

    Layout.fillWidth: true
    implicitHeight: picker.implicitHeight

    RowPlace {
        row: root
    }

    Loader {
        id: picker

        x: root.side
        width: root.width - root.side * 2
        source: SettingsKit.services?.access?.pointerPicker ?? ""
        onLoaded: {
            item.access = SettingsKit.services.access;
            item.tr = text => Tr.tr(text);
            item.radius = SettingsKit.active ? 14 : 16;
            item.fg = Qt.binding(() => SettingsKit.colorValue("fg", Colours.palette.onSurface));
            item.sub = Qt.binding(() => SettingsKit.colorValue("subfg", Colours.palette.onSurfaceVariant));
            item.tile = Qt.binding(() => SettingsKit.active ? "transparent" : Colours.tPalette.surfaceContainer);
            item.line = Qt.binding(() => SettingsKit.colorValue("cardBorderColor", Colours.palette.outlineVariant));
            item.accent = Qt.binding(() => SettingsKit.colorValue("accent", Colours.palette.primary));
            item.face = Qt.binding(() => SettingsKit.kit?.fontFamily ?? Tokens.font.body.small.family);
        }
    }
}
