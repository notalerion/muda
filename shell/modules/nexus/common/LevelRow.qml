// SPDX-License-Identifier: GPL-3.0-or-later
// New: looked at the head of StoragePage.qml of the style nothing. How full something is
import qs.modules.nexus

InfoRow {
    property string headline
    property string detail
    property string sign
    property real level: 0
    property bool bad: level > 0.9
    property bool bar: true

    kitName: SettingsKit.hasComponent("LevelRow") ? "LevelRow" : "InfoRow"
}
