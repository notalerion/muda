// SPDX-License-Identifier: GPL-3.0-or-later
// From: settings/Kit.qml of windows and nothing, where each had its own
// What a style gives to Settings. rows: the parts it draws itself, a file of that name in `folder`; aliases: names of signs and
// the name they have here; signs: what the style can draw, a name that is not in it has no sign; null when that is not asked
import QtQuick

QtObject {
    id: root

    property var tokens: ({})
    property var registry: null
    property string modeOverride: ""
    property var translate: null
    property string folder
    property var rows: []
    property var aliases: ({})
    property var signs: null

    readonly property bool dark: (root.modeOverride || String(root.tokens?.mode ?? "dark")) !== "light"
    readonly property var controls: root.rows.reduce((all, name) => Object.assign(all, { [name]: `${root.folder}/${name}.qml` }), {})

    function tr(text: string): string {
        return typeof root.translate === "function" ? String(root.translate(text) ?? text) : text;
    }

    function icon(materialName: string): string {
        const name = String(materialName ?? "").trim();
        const sign = root.aliases[name] ?? name;
        return root.signs && !(sign in root.signs) ? "" : sign;
    }
}
