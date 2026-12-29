// SPDX-License-Identifier: GPL-3.0-or-later
// The menu of a widget: size, settings, desktop, away
pragma ComponentBehavior: Bound

import QtQuick
import "../kit"

Rectangle {
    id: root

    required property var card
    readonly property var engine: root.card.engine
    readonly property var context: root.card.context
    readonly property var look: root.engine.look
    readonly property bool pinned: Boolean(root.context.item?.desktop)
    readonly property var entries: {
        const c = root.context;
        const sizes = (c.info?.sizes ?? []).length < 2 ? [] : c.info.sizes.map(s => ({ text: ({ small: root.engine.tr("Small"), medium: root.engine.tr("Medium"), large: root.engine.tr("Large") })[s], on: s === c.size, act: () => root.engine.resize(c.key, s) }));
        const set = (c.info?.settings ?? []).length > 0 ? [{ text: root.engine.tr("Customize widget"), icon: "settings", stay: true, act: () => root.card.page = "settings" }] : [];
        const desk = root.pinned ? { text: root.engine.tr("Remove from desktop"), icon: "keep_off", act: () => root.engine.unpin(c.key) } : { text: root.engine.tr("Pin to desktop"), icon: "push_pin", act: () => root.engine.pin(c.key, c.screen) };
        const away = root.card.onDesktop ? [] : [{ text: root.engine.tr("Remove widget"), icon: "delete", act: () => root.engine.remove(c.key) }];
        return [...sizes, ...set, desk, ...away];
    }

    anchors.right: parent.right
    anchors.rightMargin: 8
    y: root.card.onDesktop ? 6 : 38
    width: 200
    height: Math.min(root.entries.length * 28 + 8, root.card.onDesktop ? root.card.height - 12 : 400)
    radius: root.look.windows ? 8 : 16
    color: root.look.over
    border.width: 1
    border.color: root.look.line

    Rows {
        anchors.fill: parent
        anchors.margins: 4
        spacing: 0
        model: root.visible ? root.entries : []

        delegate: Tile {
            id: entry

            required property var modelData

            width: ListView.view.width
            height: 28
            radius: root.look.windows ? 4 : 12
            button: true
            plain: true
            onClicked: {
                const act = entry.modelData.act;
                if (!entry.modelData.stay)
                    root.card.page = "";
                act(); // last: it may end this menu
            }

            Glyph {
                x: 8
                anchors.verticalCenter: parent.verticalCenter
                name: entry.modelData.icon ?? (entry.modelData.on ? "check" : "")
                size: 14
            }

            Txt {
                x: 32
                width: parent.width - 40
                height: parent.height
                text: entry.modelData.text
            }
        }
    }
}
