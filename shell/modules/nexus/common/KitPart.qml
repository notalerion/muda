// SPDX-License-Identifier: GPL-3.0-or-later
// From: KitLoader.qml, PageBase.qml and Nexus.qml, where each had its own
import QtQuick
import qs.modules.nexus

Loader {
    id: root

    required property string name
    property var given: ({})

    readonly property url kitUrl: SettingsKit.componentUrl(root.name)
    readonly property bool used: root.kitUrl.toString() !== "" && root.status !== Loader.Error

    active: root.kitUrl.toString() !== ""
    visible: root.used
    Component.onCompleted: root.dress()

    function dress(): void {
        const url = SettingsKit.componentUrl(root.name);
        if (root.source.toString() !== url.toString())
            root.setSource(url, Object.assign({ kit: SettingsKit.kit, tokens: SettingsKit.tokens }, root.given));
        else if (root.item)
            root.item.kit = SettingsKit.kit;
    }

    Connections {
        target: SettingsKit

        function onKitChanged(): void {
            root.dress();
        }
    }

    Binding {
        target: root.item
        property: "tokens"
        value: SettingsKit.tokens
        when: root.item !== null && SettingsKit.active
        restoreMode: Binding.RestoreNone
    }
}
