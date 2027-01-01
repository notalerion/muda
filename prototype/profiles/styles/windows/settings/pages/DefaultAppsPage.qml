// SPDX-License-Identifier: GPL-3.0-or-later
pragma ComponentBehavior: Bound

import QtQuick
import qs.pieces

Page {
    id: root

    readonly property var types: root.sys?.fileTypes ?? []
    readonly property string wanted: typed.text.trim().toLowerCase()
    readonly property var found: root.wanted === "" ? [] : root.types.filter(t => t.ends.some(e => e.toLowerCase().replace(/^\./, "").startsWith(root.wanted.replace(/^\./, "")))).sort((a, b) => root.closeness(b) - root.closeness(a)).slice(0, 8)
    // Only apps that open something
    readonly property var able: {
        const ids = new Set();
        for (const t of root.types)
            t.apps.forEach(a => ids.add(a));
        return Find.find((root.sys?.apps ?? []).filter(a => ids.has(a.id)), search.text, a => a.name);
    }

    // The type whose own name was typed comes before those that only share it
    function closeness(type: var): int {
        const names = type.ends.map(e => e.toLowerCase().replace(/^\./, ""));
        const word = root.wanted.replace(/^\./, "");
        return names[0] === word ? 2 : names.includes(word) ? 1 : 0;
    }

    Component.onCompleted: root.sys?.readApps?.()

    Heading {
        page: root
        topPadding: 0
        text: root.tr("Choose an app for each job")
    }
    Repeater {
        model: jobs.list

        AppRow {
            id: job

            required property var modelData
            readonly property var app: root.sys?.app?.(root.sys?.roleApp?.(job.modelData.role) ?? "") ?? null

            page: root
            arrow: true
            picture: job.app?.picture ?? root.services?.apps?.identity(job.modelData.role)?.iconPath ?? ""
            title: job.modelData.title
            sub: job.app?.name ?? root.tr("None installed")
            onOpened: {
                root.sys.openedRole = job.modelData.role;
                root.go(1046, -1);
            }
        }
    }
    AppJobs {
        id: jobs

        page: root
    }

    Heading {
        page: root
        text: root.tr("Set a default for a file type or link type")
    }
    SearchBox {
        id: typed

        page: root
        width: root.width
        hint: root.tr("Enter a file type or link type")
    }
    Repeater {
        model: root.found

        TypeRow {
            required property var modelData

            page: root
            type: modelData
            onOpened: picker.ask(modelData)
        }
    }
    Label {
        page: root
        visible: root.wanted !== "" && root.found.length === 0 && root.types.length > 0
        topPadding: 8
        soft: true
        text: root.tr("No installed app opens this type")
    }
    ErrorLabel {
        page: root
        width: root.width
        text: root.sys?.appsError ?? ""
    }

    Heading {
        page: root
        text: root.tr("Set defaults for applications")
    }
    SearchBox {
        id: search

        page: root
        hint: root.tr("Search apps")
    }
    Item {
        width: 1
        height: 4
    }
    AppRows {
        page: root
        rows: root.able

        delegate: AppRow {
            id: row

            required property int index
            required property var modelData

            page: root
            arrow: true
            picture: row.modelData.picture
            title: row.modelData.name
            onOpened: {
                root.nState.selectedApp = root.sys.desktopEntry(row.modelData.id);
                root.go(1045, -1);
            }
        }
    }

    AppPicker {
        id: picker

        page: root
    }
}
