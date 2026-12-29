// SPDX-License-Identifier: GPL-3.0-or-later
pragma ComponentBehavior: Bound

import QtQuick

// What one app opens, and what it could open
Page {
    id: root

    readonly property string appId: root.nState?.selectedApp?.id ?? ""
    readonly property var app: root.sys?.app?.(root.appId) ?? null
    readonly property var types: (root.sys?.fileTypes ?? []).filter(t => t.apps.includes(root.appId))
    readonly property var web: ["x-scheme-handler/http", "x-scheme-handler/https", "text/html", "application/xhtml+xml"].filter(n => root.types.some(t => t.type === n))
    readonly property bool browser: root.web.includes("x-scheme-handler/https")
    readonly property var others: root.types.filter(t => t.app !== root.appId).map(t => t.type)
    readonly property bool webDone: root.web.every(n => !root.others.includes(n))

    Component.onCompleted: root.sys?.readApps?.()

    AppRow {
        page: root
        visible: root.app !== null
        picture: root.app?.picture ?? ""
        title: root.browser ? root.tr("Make %1 your default browser").arg(root.app?.name ?? "") : root.app?.name ?? ""
        sub: root.browser ? "" : root.tr("Use it for every type below")

        PushButton {
            readonly property bool done: root.browser ? root.webDone : root.others.length === 0

            page: root
            primary: !done
            enabled: !done && !root.sys?.appsBusy
            text: done ? root.tr("Default") : root.tr("Set default")
            onClicked: {
                if (enabled)
                    root.sys.setDefaultApp(root.appId, root.browser ? root.web : root.others);
            }
        }
    }
    ErrorLabel {
        page: root
        width: root.width
        text: root.sys?.appsError ?? ""
    }

    Heading {
        page: root
        visible: root.types.some(t => !t.link)
        bottomPadding: 0
        text: root.tr("File types")
    }
    Repeater {
        model: root.types.filter(t => !t.link)

        TypeRow {
            required property var modelData

            page: root
            type: modelData
            onOpened: picker.ask(modelData)
        }
    }
    Heading {
        page: root
        visible: root.types.some(t => t.link)
        bottomPadding: 0
        text: root.tr("Link types")
    }
    Repeater {
        model: root.types.filter(t => t.link)

        TypeRow {
            required property var modelData

            page: root
            type: modelData
            onOpened: picker.ask(modelData)
        }
    }
    Label {
        page: root
        visible: root.types.length === 0 && Boolean(root.sys?.appsReady)
        soft: true
        text: root.tr("This app opens no files or links")
    }

    AppPicker {
        id: picker

        page: root
    }
}
