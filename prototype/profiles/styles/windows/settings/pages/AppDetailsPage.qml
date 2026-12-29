// SPDX-License-Identifier: GPL-3.0-or-later
pragma ComponentBehavior: Bound

import QtQuick

// Advanced options of one app
Page {
    id: root

    readonly property string appId: root.nState?.selectedApp?.id ?? ""
    readonly property var app: root.sys?.app?.(root.appId) ?? null
    readonly property var fact: root.sys?.appInfo?.[root.appId] ?? null

    Component.onCompleted: root.sys?.readApps?.()

    function size(bytes: real): string {
        return bytes >= 1e9 ? root.tr("%1 GB").arg((bytes / 1e9).toFixed(2)) : root.tr("%1 MB").arg((bytes / 1e6).toFixed(1));
    }

    Item {
        width: root.width
        height: 80
        visible: root.app !== null

        Image {
            width: 64
            height: 64
            sourceSize.width: 128
            sourceSize.height: 128
            source: root.app?.picture ?? ""
            fillMode: Image.PreserveAspectFit
        }
        Column {
            x: 80
            y: 32 - height / 2
            width: parent.width - x
            spacing: 4

            Label {
                page: root
                width: parent.width
                text: root.app?.name ?? ""
                textFormat: Text.PlainText
                font.pixelSize: 20
                font.weight: Font.DemiBold
            }
            Label {
                page: root
                width: parent.width
                soft: true
                text: root.app?.comment ?? ""
                textFormat: Text.PlainText
            }
        }
    }
    Label {
        page: root
        visible: root.app === null
        text: root.tr("This app is not installed any more.")
    }

    Heading {
        page: root
        topPadding: 6
        visible: root.app !== null
        text: root.tr("Specifications")
    }
    Card {
        id: specs

        page: root
        visible: root.app !== null

        Column {
            width: specs.width - 32
            spacing: 10

            Repeater {
                model: [
                    [root.tr("Package"), root.fact?.package || (root.fact ? root.tr("None: added by you") : "")],
                    [root.tr("Version"), root.fact?.version ?? ""],
                    [root.tr("Size"), root.fact?.size > 0 ? root.size(root.fact.size) : ""],
                    [root.tr("Installed on"), root.fact?.date > 0 ? root.sys.dayText(root.fact.date, true) : ""],
                    [root.tr("Website"), root.fact?.url ?? ""],
                    [root.tr("App ID"), root.appId],
                    [root.tr("Command"), (root.app?.command ?? []).join(" ")]
                ].filter(r => r[1] !== "")

                Item {
                    id: spec

                    required property var modelData

                    width: parent.width
                    height: text.height

                    Label {
                        page: root
                        width: 140
                        text: spec.modelData[0]
                    }
                    Label {
                        id: text

                        x: 150
                        width: parent.width - x
                        page: root
                        soft: true
                        text: spec.modelData[1]
                        textFormat: Text.PlainText
                        wrapMode: Text.WrapAtWordBoundaryOrAnywhere
                        elide: Text.ElideNone
                    }
                }
            }
        }
    }

    Heading {
        page: root
        visible: root.app !== null
        text: root.tr("Start menu")
    }
    SwitchRow {
        page: root
        visible: root.app !== null
        icon: "bookmark"
        title: root.tr("Pin to Start")
        enabled: Boolean(root.sys?.canSwitchApp?.("favouriteApps", root.appId))
        sub: enabled ? "" : root.tr("Set by a pattern in the configuration file")
        on: Boolean(root.app?.pinned)
        onMoved: v => root.sys.setAppPinned(root.appId, v)
    }
    SwitchRow {
        page: root
        visible: root.app !== null
        icon: "eye"
        title: root.tr("Show in the list of all apps")
        enabled: Boolean(root.sys?.canSwitchApp?.("hiddenApps", root.appId))
        sub: enabled ? "" : root.tr("Set by a pattern in the configuration file")
        on: !root.app?.hidden
        onMoved: v => root.sys.setAppHidden(root.appId, !v)
    }

    Heading {
        page: root
        visible: defaults.visible
        text: root.tr("Defaults")
    }
    LinkRow {
        id: defaults

        page: root
        visible: root.app !== null && (root.sys?.fileTypes ?? []).some(t => t.apps.includes(root.appId))
        icon: "default_apps"
        title: root.tr("Set defaults for file types")
        sub: root.tr("The files and links that this app opens")
        onOpened: root.go(1045, -1)
    }

    Heading {
        page: root
        visible: root.app !== null
        text: root.tr("Uninstall")
    }
    LinkRow {
        page: root
        visible: root.app !== null
        enabled: Boolean(root.sys?.canUninstall?.(root.appId))
        arrow: false
        icon: "delete"
        title: root.tr("Uninstall this app")
        sub: enabled ? root.tr("Removes the app and what only this app needs") : root.fact ? root.tr("Added by you, not by the package manager") : ""
        onOpened: gone.ask(root.app)
    }

    UninstallDialog {
        id: gone

        page: root
    }
}
