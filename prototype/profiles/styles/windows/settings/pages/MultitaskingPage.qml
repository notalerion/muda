// SPDX-License-Identifier: GPL-3.0-or-later
pragma ComponentBehavior: Bound

import QtQuick
import qs.pieces

// System > Multitasking: what this desktop has of it. The choices live in services.multitasking
Page {
    id: root

    readonly property var options: root.services?.multitasking ?? null
    readonly property var desktops: [
        { text: root.tr("Only on the desktop I'm using"), value: "current" },
        { text: root.tr("On all desktops"), value: "all" }
    ]

    component Option: InnerRow {
        id: row

        required property string key

        page: root
        enabled: Boolean(root.options?.get("snap"))
        opacity: enabled ? 1 : 0.4

        RowSwitch {
            page: root
            anchors.rightMargin: 16
            on: Boolean(root.options?.get(row.key))
            onMoved: on => root.options.set(row.key, on)
        }
    }

    SwitchRow {
        page: root
        icon: "multitasking"
        title: root.tr("Snap windows")
        sub: root.tr("Offer places at the edges. Off: windows stay where I let them go")
        on: Boolean(root.options?.get("snap"))
        onMoved: on => root.options.set("snap", on)
    }
    Expander {
        page: root
        open: true
        icon: "dashboard"
        title: root.tr("Snap options")
        sub: root.tr("Dragging, layouts and neighbours")

        Option {
            key: "snapAssist"
            title: root.tr("When I snap a window, suggest what I can snap next to it")
        }
        Option {
            key: "snapLayouts"
            title: root.tr("Show snap layouts when I press Win + Z or rest on the maximize button")
        }
        Option {
            key: "snapBar"
            title: root.tr("Show snap layouts when I drag a window to the top of my screen")
        }
        Option {
            key: "snapTop"
            title: root.tr("Maximize a window when I drag it to the top of the screen")
        }
        Option {
            key: "snapResize"
            title: root.tr("When I resize a snapped window, resize the ones next to it")
        }
    }
    Expander {
        page: root
        open: true
        icon: "workspaces"
        title: root.tr("Desktops")
        sub: root.tr("Which open windows the taskbar and Alt + Tab show")

        InnerRow {
            page: root
            heading: true
            title: root.tr("With several screens")
        }
        Item {
            width: parent.width
            height: ways.height + 12

            ScreenWays {
                id: ways

                x: 16
                width: parent.width - 32
                kit: root.kit
                value: root.options?.get("desktops") ?? "separate"
                onPicked: value => root.options.set("desktops", value)
            }
        }
        InnerCombo {
            page: root
            title: root.tr("On the taskbar, show all the open windows")
            choices: root.desktops
            value: root.options?.get("taskbarWindows")
            onPicked: value => root.options.set("taskbarWindows", value)
        }
        InnerCombo {
            page: root
            title: root.tr("Show all open windows when I press Alt + Tab")
            choices: root.desktops
            value: root.options?.get("altTabWindows")
            onPicked: value => root.options.set("altTabWindows", value)
        }
    }
}
