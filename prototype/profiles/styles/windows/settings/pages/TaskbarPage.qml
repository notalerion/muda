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

    // The situations that are being changed, together
    property var chosen: ["desktop"]
    property string shownState: "desktop"
    readonly property string lookNow: root.same("look") ?? ""

    // The value they share, or undefined
    function same(kind: string): var {
        const all = root.chosen.map(s => root.options?.get(`${kind}.${s}`));
        return all.every(v => v === all[0]) ? all[0] : undefined;
    }

    readonly property var partNames: ({ start: root.tr("Start"), search: root.tr("Search"), taskView: root.tr("Task view"), apps: root.tr("Apps"), widgets: root.tr("Widgets"), tray: root.tr("Tray"), clipboard: root.tr("Clipboard"), system: root.tr("System"), clock: root.tr("Clock") })

    component OptionSlider: InnerSlider {
        id: slider

        required property string key

        page: root
        from: root.options?.ranges[slider.key.split(".")[0]][0] ?? 0
        to: root.options?.ranges[slider.key.split(".")[0]][1] ?? 100
        value: root.options?.get(slider.key) ?? 0
        onPicked: value => root.options.set(slider.key, value)
    }

    component OptionColor: InnerColor {
        id: tint

        required property string key

        page: root
        value: root.options?.get(tint.key) ?? ""
        onPicked: value => root.options.set(tint.key, value)
    }

    // The last row of a group
    component ResetRow: InnerRow {
        id: again

        required property string group

        page: root
        title: root.tr("Reset this group")

        PushButton {
            anchors.right: parent.right
            anchors.rightMargin: 16
            anchors.verticalCenter: parent.verticalCenter
            page: root
            text: root.tr("Reset")
            enabled: Boolean(root.options?.touched(again.group))
            onClicked: root.options.reset(again.group)
        }
    }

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

    TaskbarPicture {
        page: root
        shownState: root.shownState
    }

    Expander {
        page: root
        open: true
        title: root.tr("Taskbar items")
        sub: root.tr("Show or hide buttons that appear on the taskbar")

        OptionSwitch {
            key: "start"
            title: root.tr("Start")
        }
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
        OptionSwitch {
            visible: Boolean(root.options?.get("widgets"))
            key: "weather"
            title: root.tr("Weather beside the widgets button")
        }
        OptionSwitch {
            key: "system"
            title: root.tr("Network, volume and battery")
        }
        OptionSwitch {
            key: "bell"
            title: root.tr("Notification bell")
        }
        OptionSwitch {
            key: "corner"
            title: root.tr("Select the far corner of the taskbar to show the desktop")
        }
        OptionCombo {
            key: "startPicture"
            title: root.tr("Start picture")
            choices: [
                { text: root.tr("Windows"), value: "windows" },
                { text: root.tr("Dots"), value: "dots" },
                { text: root.tr("Grid"), value: "apps" },
                { text: root.tr("Your own file"), value: "file" }
            ]
        }
        InnerRow {
            page: root
            visible: root.options?.get("startPicture") === "file"
            title: root.tr("Picture file")

            TextBox {
                anchors.right: parent.right
                anchors.rightMargin: 16
                anchors.verticalCenter: parent.verticalCenter
                page: root
                width: 254
                hint: "/…/picture.png"
                text: root.options?.get("startFile") ?? ""
                wrong: text !== "" && !text.startsWith("/")
                onAccepted: root.options.set("startFile", text)
            }
        }
        PartOrder {
            page: root
            title: root.tr("Order of the buttons")
            sub: root.tr("Drag to change")
            names: root.partNames
            order: root.options?.get("leftOrder") ?? []
            onPicked: order => root.options.set("leftOrder", order)
        }
        PartOrder {
            page: root
            title: root.tr("Order at the right")
            sub: root.tr("Drag to change")
            names: root.partNames
            order: root.options?.get("rightOrder") ?? []
            onPicked: order => root.options.set("rightOrder", order)
        }
        ResetRow {
            group: "parts"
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
        title: root.tr("Look of the taskbar")
        sub: root.tr("Transparency, blur and color, for each situation")

        InnerTicks {
            page: root
            title: root.tr("When")
            sub: root.tr("Tick one or more: what you choose below goes to all of them")
            choices: [
                { text: root.tr("Desktop"), value: "desktop" },
                { text: root.tr("A window is open"), value: "window" },
                { text: root.tr("A window is maximized"), value: "maximised" },
                { text: root.tr("Start is open"), value: "start" },
                { text: root.tr("Task view is open"), value: "taskView" },
                { text: root.tr("Battery saver is on"), value: "saver" }
            ]
            values: root.chosen
            onPicked: values => {
                // The picture shows the one ticked last
                root.shownState = values.find(v => !root.chosen.includes(v)) ?? (values.includes(root.shownState) ? root.shownState : values[0]);
                root.chosen = values;
            }
        }
        InnerCombo {
            page: root
            title: root.tr("Look")
            value: root.same("look")
            otherText: root.tr("Different ones")
            onPicked: value => root.options.setFor("look", root.chosen, value)
            choices: [
                { text: root.tr("Same as desktop"), value: "same" },
                { text: root.tr("Normal"), value: "normal" },
                { text: root.tr("Clear"), value: "clear" },
                { text: root.tr("Transparent with color"), value: "tint" },
                { text: root.tr("Blur"), value: "blur" },
                { text: root.tr("Acrylic"), value: "acrylic" },
                { text: root.tr("Opaque"), value: "opaque" }
            ].filter(c => c.value !== "same" || !root.chosen.includes("desktop"))
        }
        InnerColor {
            page: root
            visible: ["tint", "blur", "acrylic", "opaque"].includes(root.lookNow)
            title: root.tr("Color")
            value: root.options?.get(`color.${root.shownState}`) ?? ""
            onPicked: value => root.options.setFor("color", root.chosen, value)
        }
        InnerSlider {
            page: root
            visible: ["tint", "blur", "acrylic"].includes(root.lookNow)
            value: root.options?.get(`strength.${root.shownState}`) ?? 0
            onPicked: value => root.options.setFor("strength", root.chosen, value)
            title: root.tr("Strength of the color")
            unit: " %"
        }
        OptionSwitch {
            key: "line"
            title: root.tr("Line at the edge")
        }
        ResetRow {
            group: "look"
        }
    }

    Expander {
        page: root
        title: root.tr("Shape and size")
        sub: root.tr("Floating, islands, height, icons")

        OptionCombo {
            key: "shape"
            title: root.tr("Shape")
            choices: [
                { text: root.tr("Full width"), value: "full" },
                { text: root.tr("Floating"), value: "floating" },
                { text: root.tr("Islands"), value: "islands" }
            ]
        }
        OptionCombo {
            key: "height"
            title: root.tr("Height")
            choices: [
                { text: root.tr("Small"), value: "small" },
                { text: root.tr("Normal"), value: "normal" },
                { text: root.tr("Large"), value: "large" }
            ]
        }
        OptionSlider {
            key: "iconSize"
            title: root.tr("Icon size")
            unit: " px"
        }
        OptionSlider {
            key: "spacing"
            title: root.tr("Space between icons")
            unit: " px"
        }
        OptionSlider {
            visible: root.options?.get("shape") !== "full"
            key: "radius"
            title: root.tr("Corner radius")
            unit: " px"
        }
        OptionSlider {
            visible: root.options?.get("shape") !== "full"
            key: "margin"
            title: root.tr("Distance from the edge")
            unit: " px"
        }
        ResetRow {
            group: "shape"
        }
    }

    Expander {
        page: root
        title: root.tr("Taskbar behaviors")
        sub: root.tr("Taskbar location, alignment, automatically hide, and multiple displays")

        OptionCombo {
            key: "place"
            title: root.tr("Taskbar location on screen")
            choices: [
                { text: root.tr("Bottom"), value: "bottom" },
                { text: root.tr("Top"), value: "top" }
            ]
        }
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
            visible: !root.options?.get("autoHide")
            key: "autoHideMaximised"
            title: root.tr("Hide it only when a window is maximized")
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
        Repeater {
            model: root.several ? Quickshell.screens : []

            InnerRow {
                id: screenRow

                required property var modelData
                readonly property var away: root.options?.get("hiddenScreens") ?? []
                readonly property bool on: !screenRow.away.includes(screenRow.modelData.name)

                page: root
                title: root.tr("Taskbar on %1").arg(screenRow.modelData.model ? `${screenRow.modelData.model} (${screenRow.modelData.name})` : screenRow.modelData.name)
                // One stays
                enabled: !screenRow.on || Quickshell.screens.filter(s => !screenRow.away.includes(s.name)).length > 1

                RowSwitch {
                    page: root
                    anchors.rightMargin: 16
                    opacity: enabled ? 1 : 0.4
                    on: screenRow.on
                    onMoved: on => root.options.set("hiddenScreens", on ? screenRow.away.filter(n => n !== screenRow.modelData.name) : [...screenRow.away, screenRow.modelData.name])
                }
            }
        }
        ResetRow {
            group: "place"
        }
    }

    Expander {
        page: root
        title: root.tr("Taskbar buttons")
        sub: root.tr("Squares, lines, labels, previews, mouse")

        OptionSwitch {
            key: "locked"
            title: root.tr("Lock the taskbar")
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
            key: "badges"
            title: root.tr("Show badges on taskbar apps")
        }
        OptionSwitch {
            key: "plate"
            title: root.tr("Square behind programs")
        }
        OptionSlider {
            key: "plateStrength"
            title: root.tr("Strength of the square")
            unit: " %"
        }
        OptionSwitch {
            key: "plateSystem"
            title: root.tr("Square behind Start, Search and Task view")
        }
        OptionCombo {
            key: "indicator"
            title: root.tr("Line below open programs")
            choices: [
                { text: root.tr("As in Windows"), value: "normal" },
                { text: root.tr("Wide"), value: "wide" },
                { text: root.tr("Dot"), value: "dot" },
                { text: root.tr("None"), value: "none" }
            ]
        }
        OptionColor {
            visible: root.options?.get("indicator") !== "none"
            key: "indicatorColor"
            title: root.tr("Color of the line")
            usual: true
        }
        OptionSwitch {
            key: "previews"
            title: root.tr("Window previews")
        }
        OptionSlider {
            visible: Boolean(root.options?.get("previews"))
            key: "previewDelay"
            title: root.tr("Delay of the previews")
            unit: " ms"
        }
        OptionCombo {
            key: "wheel"
            title: root.tr("Mouse wheel on the taskbar")
            choices: [
                { text: root.tr("Nothing"), value: "none" },
                { text: root.tr("Volume"), value: "volume" },
                { text: root.tr("Switch desktops"), value: "desktops" },
                { text: root.tr("Switch windows"), value: "windows" }
            ]
        }
        OptionCombo {
            key: "middleClick"
            title: root.tr("Middle click on a program")
            choices: [
                { text: root.tr("New window"), value: "new" },
                { text: root.tr("Close the window"), value: "close" },
                { text: root.tr("Nothing"), value: "none" }
            ]
        }
        ResetRow {
            group: "buttons"
        }
    }

    Expander {
        page: root
        title: root.tr("Clock")
        sub: root.tr("Seconds, date, second clock")

        OptionSwitch {
            key: "seconds"
            title: root.tr("Show seconds in system tray clock (uses more power)")
        }
        OptionSwitch {
            key: "weekday"
            title: root.tr("Day of the week")
        }
        OptionSwitch {
            key: "hours12"
            title: root.tr("12-hour clock")
        }
        OptionCombo {
            key: "clockLines"
            title: root.tr("Lines")
            choices: [
                { text: root.tr("Two"), value: "two" },
                { text: root.tr("One"), value: "one" }
            ]
        }
        OptionCombo {
            key: "dateForm"
            title: root.tr("Date")
            choices: [
                { text: root.tr("Short"), value: "short" },
                { text: root.tr("With the month's name"), value: "long" },
                { text: root.tr("Year-month-day"), value: "iso" },
                { text: root.tr("None"), value: "none" }
            ]
        }
        OptionCombo {
            key: "secondZone"
            title: root.tr("Second clock")
            otherText: String(root.options?.get("secondZone") ?? "")
            choices: [{ text: root.tr("None"), value: "" }].concat(["UTC", "America/Los_Angeles", "America/Denver", "America/Chicago", "America/New_York", "America/Mexico_City", "America/Bogota", "America/Argentina/Buenos_Aires", "America/Sao_Paulo", "Atlantic/Azores", "Europe/Lisbon", "Europe/London", "Europe/Madrid", "Europe/Berlin", "Europe/Athens", "Europe/Moscow", "Africa/Lagos", "Africa/Johannesburg", "Asia/Dubai", "Asia/Kolkata", "Asia/Bangkok", "Asia/Shanghai", "Asia/Tokyo", "Australia/Sydney", "Pacific/Auckland"].map(z => ({ text: z.split("/").pop().replace(/_/g, " "), value: z })))
        }
        ResetRow {
            group: "clock"
        }
    }
}
