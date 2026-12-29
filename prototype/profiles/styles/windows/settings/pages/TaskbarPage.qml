// SPDX-License-Identifier: GPL-3.0-or-later
pragma ComponentBehavior: Bound

import QtQuick
import Quickshell

// Personalization > Taskbar. The choices live in services.taskbar and work at once
Page {
    id: root

    readonly property var options: root.services?.taskbar ?? null
    readonly property var tray: root.services?.tray ?? null
    readonly property bool several: Quickshell.screens.length > 1
    readonly property var combineChoices: [
        { text: root.tr("Always"), value: "always" },
        { text: root.tr("When taskbar is full"), value: "full" },
        { text: root.tr("Never"), value: "never" }
    ]

    component OptionSwitch: InnerRow {
        id: row

        required property string key

        page: root

        RowSwitch {
            page: root
            anchors.rightMargin: 16
            on: Boolean(root.options?.get(row.key))
            onMoved: on => root.options.set(row.key, on)
        }
    }

    component OptionCombo: InnerCombo {
        id: combo

        required property string key

        page: root
        value: root.options?.get(combo.key)
        onPicked: value => root.options.set(combo.key, value)
    }

    Expander {
        page: root
        open: true
        title: root.tr("Taskbar items")
        sub: root.tr("Show or hide buttons that appear on the taskbar")

        OptionSwitch {
            key: "search"
            title: root.tr("Search")
        }
        OptionSwitch {
            key: "taskView"
            title: root.tr("Task view")
        }
        OptionSwitch {
            key: "widgets"
            title: root.tr("Widgets")
        }
    }

    Expander {
        page: root
        title: root.tr("Other system tray icons")
        sub: root.tr("Show or hide additional system tray icons")

        OptionSwitch {
            key: "clipboard"
            title: root.tr("Clipboard history")
        }

        Repeater {
            model: root.tray?.items ?? []

            InnerRow {
                id: trayRow

                required property var modelData

                page: root
                title: trayRow.modelData.tooltipTitle || trayRow.modelData.title || trayRow.modelData.id

                Image {
                    x: 18
                    anchors.verticalCenter: parent.verticalCenter
                    width: 20
                    height: 20
                    sourceSize: Qt.size(40, 40)
                    source: root.services?.apps?.iconForTray?.(trayRow.modelData) ?? ""
                    fillMode: Image.PreserveAspectFit
                }
                RowSwitch {
                    page: root
                    anchors.rightMargin: 16
                    on: (root.tray?.pinnedIds ?? []).includes(trayRow.modelData.id)
                    onMoved: root.tray.togglePin(trayRow.modelData.id)
                }
            }
        }
    }

    Expander {
        page: root
        open: true
        title: root.tr("Taskbar behaviors")
        sub: root.tr("Taskbar alignment, badging, automatically hide, and multiple displays")

        OptionCombo {
            key: "alignment"
            title: root.tr("Taskbar alignment")
            choices: [
                { text: root.tr("Left"), value: "left" },
                { text: root.tr("Center"), value: "center" }
            ]
        }
        OptionSwitch {
            key: "autoHide"
            title: root.tr("Automatically hide the taskbar")
        }
        OptionSwitch {
            key: "badges"
            title: root.tr("Show badges on taskbar apps")
        }
        OptionSwitch {
            visible: root.several
            key: "allScreens"
            title: root.tr("Show my taskbar on all displays")
        }
        OptionCombo {
            visible: root.several && Boolean(root.options?.get("allScreens"))
            key: "appsOn"
            title: root.tr("When using multiple displays, show my taskbar apps on")
            choices: [
                { text: root.tr("All taskbars"), value: "all" },
                { text: root.tr("Main taskbar and taskbar where window is open"), value: "main" },
                { text: root.tr("Taskbar where window is open"), value: "open" }
            ]
        }
        InnerCombo {
            page: root
            visible: root.several
            title: root.tr("Main display")
            choices: Quickshell.screens.map(s => ({
                        text: s.model ? `${s.model} (${s.name})` : s.name,
                        value: s.name
                    }))
            value: root.options?.mainScreen ?? ""
            onPicked: value => root.options.set("mainScreen", value)
        }
        OptionSwitch {
            key: "corner"
            title: root.tr("Select the far corner of the taskbar to show the desktop")
        }
        OptionCombo {
            key: "combine"
            title: root.tr("Combine taskbar buttons and hide labels")
            choices: root.combineChoices
        }
        OptionCombo {
            visible: root.several && Boolean(root.options?.get("allScreens"))
            key: "combineOther"
            title: root.tr("Combine taskbar buttons and hide labels on other taskbars")
            choices: root.combineChoices
        }
        OptionSwitch {
            key: "seconds"
            title: root.tr("Show seconds in system tray clock (uses more power)")
        }
    }
}
