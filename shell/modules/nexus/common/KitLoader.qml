// SPDX-License-Identifier: GPL-3.0-or-later
// New: looked at the eight rows beside it, each had this for itself
import QtQuick
import qs.modules.nexus

Loader {
    id: root

    required property Item row
    required property string name

    readonly property url kitUrl: SettingsKit.componentUrl(root.name)
    readonly property bool used: root.kitUrl.toString() !== "" && root.status !== Loader.Error

    anchors.fill: parent
    active: root.kitUrl.toString() !== ""
    visible: root.used
    onKitUrlChanged: root.dress()
    Component.onCompleted: root.dress()

    function dress(): void {
        if (root.row && root.source.toString() !== root.kitUrl.toString())
            root.setSource(root.kitUrl, { control: root.row });
    }

    RowPlace {
        row: root.row
        ownWidth: root.used ? root.item?.ownWidth ?? -1 : -1
    }

    Binding {
        target: root.item
        property: "kit"
        value: SettingsKit.kit
        when: root.item !== null
    }

    Binding {
        target: root.item
        property: "tokens"
        value: SettingsKit.tokens
        when: root.item !== null
    }
}
