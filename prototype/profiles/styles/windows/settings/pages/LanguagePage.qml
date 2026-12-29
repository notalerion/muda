// SPDX-License-Identifier: GPL-3.0-or-later
pragma ComponentBehavior: Bound

import QtQuick

Page {
    id: root

    Heading {
        page: root
        topPadding: 0
        text: root.tr("Language")
    }
    ComboRow {
        page: root
        icon: "globe"
        title: root.tr("Windows display language")
        sub: root.tr("Settings and the desktop appear in this language")
        value: root.sys?.language ?? ""
        choices: root.sys?.languages ?? []
        onPicked: v => root.sys.setLanguage(v)
    }
    LinkRow {
        page: root
        visible: Boolean(root.sys?.hasTool("kcm_regionandlang"))
        external: true
        icon: "link"
        title: root.tr("Language and formats of your apps")
        onOpened: root.sys.openTool("kcm_regionandlang")
    }

    Heading {
        page: root
        text: root.tr("Region")
    }
    Repeater {
        // Each: { key, icon, title, sub, value, choices }
        model: root.sys?.regionKeys ?? []

        ComboRow {
            id: row

            required property string modelData
            readonly property var entry: root.sys.regionEntry(row.modelData)

            page: root
            icon: row.entry.icon
            title: row.entry.title
            sub: row.entry.sub
            value: row.entry.value
            choices: row.entry.choices
            onPicked: v => root.sys.setRegion(row.modelData, v)
        }
    }
}
