// SPDX-License-Identifier: GPL-3.0-or-later
pragma ComponentBehavior: Bound

import QtQuick

Page {
    id: root

    property string order: "name"
    property string kind: "all"
    readonly property var facts: root.sys?.appInfo ?? ({})
    readonly property var shown: {
        const words = search.text.trim().toLowerCase();
        const of = a => root.facts[a.id] ?? {};
        const list = (root.sys?.apps ?? []).filter(a => (words === "" || a.name.toLowerCase().includes(words) || a.id.toLowerCase().includes(words)) && (root.kind === "all" || of(a).kind === root.kind));
        const by = ({
                name: (a, b) => a.name.localeCompare(b.name),
                back: (a, b) => b.name.localeCompare(a.name),
                date: (a, b) => (of(b).date ?? 0) - (of(a).date ?? 0),
                large: (a, b) => (of(b).size ?? 0) - (of(a).size ?? 0),
                small: (a, b) => (of(a).size || Infinity) - (of(b).size || Infinity) || 0
            });
        return list.sort(by[root.order]);
    }

    Component.onCompleted: root.sys?.readApps?.()

    function size(bytes: real): string {
        return !(bytes > 0) ? "" : bytes >= 1e9 ? root.tr("%1 GB").arg((bytes / 1e9).toFixed(2)) : bytes >= 1e6 ? root.tr("%1 MB").arg((bytes / 1e6).toFixed(1)) : root.tr("%1 KB").arg(Math.ceil(bytes / 1e3));
    }

    SearchBox {
        id: search

        page: root
        hint: root.tr("Search apps")
    }

    Item {
        width: root.width
        height: root.narrow ? 72 : 44

        Label {
            y: 22 - height / 2
            page: root
            text: root.shown.length === 1 ? root.tr("1 app found") : root.tr("%1 apps found").arg(root.shown.length)
        }
        Row {
            y: root.narrow ? 38 : 6
            x: root.narrow ? -12 : parent.width - width

            MenuButton {
                page: root
                label: root.tr("Filter by:")
                value: root.kind
                choices: [
                    { text: root.tr("All apps"), value: "all" },
                    { text: root.tr("System packages"), value: "package" },
                    { text: root.tr("Flatpak"), value: "flatpak" },
                    { text: root.tr("Added by you"), value: "own" }
                ]
                onPicked: v => root.kind = v
            }
            MenuButton {
                page: root
                label: root.tr("Sort by:")
                value: root.order
                choices: [
                    { text: root.tr("Name (A to Z)"), value: "name" },
                    { text: root.tr("Name (Z to A)"), value: "back" },
                    { text: root.tr("Date installed"), value: "date" },
                    { text: root.tr("Size (Large to small)"), value: "large" },
                    { text: root.tr("Size (Small to large)"), value: "small" }
                ]
                onPicked: v => root.order = v
            }
        }
    }

    Repeater {
        model: root.shown

        AppRow {
            id: row

            required property var modelData
            readonly property var fact: root.facts[row.modelData.id] ?? null

            page: root
            picture: row.modelData.picture
            title: row.modelData.name
            sub: [row.fact?.version, row.fact?.date ? root.sys.dayText(row.fact.date, false) : ""].filter(Boolean).join("  |  ")
            value: root.size(row.fact?.size ?? 0)

            MenuButton {
                page: root
                icon: "more"
                choices: [
                    { text: root.tr("Advanced options"), value: "details" },
                    { text: root.tr("Uninstall"), value: "uninstall", enabled: Boolean(root.sys?.canUninstall?.(row.modelData.id)) }
                ]
                onPicked: v => {
                    if (v === "uninstall") {
                        gone.ask(row.modelData);
                        return;
                    }
                    root.nState.selectedApp = root.sys.desktopEntry(row.modelData.id);
                    root.go(1041, -1);
                }
            }
        }
    }

    UninstallDialog {
        id: gone

        page: root
    }
}
