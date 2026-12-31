// SPDX-License-Identifier: GPL-3.0-or-later
// Task Manager of Windows 11. Sizes at 100 %, measured on captures of 24H2 (see ../README.md).
pragma ComponentBehavior: Bound

import QtQuick
import Quickshell

FocusScope {
    id: main

    property var monitor: null
    readonly property string programIcon: Qt.resolvedUrl("icons/program.svg")
    property var win: null
    property bool dark: true
    property string accent: ""
    property real clear: 0 // of the window's own colour, when the style blurs behind windows

    // Windows shows a lighter shade of the accent on dark and a darker one on light
    readonly property color accentColor: {
        if (main.accent === "" || Qt.colorEqual(main.accent, "#0078d4") || Qt.colorEqual(main.accent, "#4cc2ff"))
            return main.dark ? "#4cc2ff" : "#0067c0";
        const c = Qt.color(main.accent);
        return Qt.hsla(c.hslHue, c.hslSaturation, main.dark ? Math.max(c.hslLightness, 0.65) : Math.min(c.hslLightness, 0.38), 1);
    }
    readonly property color base: main.dark ? "#202020" : "#f1f5f8"
    readonly property color content: main.dark ? "#191919" : "#ffffff"
    readonly property color strip: main.dark ? "#272727" : "#ffffff"
    readonly property color line: main.dark ? "#303030" : "#e9e9e9"
    readonly property color text: main.dark ? "#ffffff" : "#1a1a1a"
    readonly property color dim: main.dark ? "#c5c5c5" : "#6b6b6b"
    readonly property color off: main.dark ? "#787878" : "#a0a0a0"
    readonly property color hover: main.dark ? "#0fffffff" : "#0a000000"
    readonly property color pressed: main.dark ? "#0affffff" : "#06000000"
    readonly property color menu: main.dark ? "#2c2c2c" : "#f9f9f9"
    readonly property color stroke: main.dark ? "#454545" : "#d0d0d0"
    readonly property string font: Qt.fontFamilies().includes("Selawik") ? "Selawik" : "Noto Sans"
    // Heat behind the numbers: the accent on the background
    readonly property var heat: (main.dark ? [0.16, 0.34, 0.5, 0.66, 0.82] : [0.09, 0.22, 0.36, 0.5, 0.66]).map(a => {
        const c = Qt.color(main.dark ? "#0078d4" : "#4a5fc0"), b = main.content;
        return Qt.rgba(b.r + (c.r - b.r) * a, b.g + (c.g - b.g) * a, b.b + (c.b - b.b) * a, 1);
    })
    readonly property var kinds: main.dark ? ({
            cpu: ["#41b8d5", "#2b8da3"], memory: ["#8b97f0", "#6171ba"], disk: ["#3fb0a2", "#257d73"], net: ["#f28bcb", "#a85a8c"], gpu: ["#b79be0", "#7d67a3"]
        }) : ({
            cpu: ["#117dbb", "#c0eaf8"], memory: ["#3a6fc4", "#c9e2ff"], disk: ["#4da60c", "#dcefcb"], net: ["#b83260", "#f6ccd9"], gpu: ["#8a3ffc", "#e2d3fb"]
        })

    property bool wide: false
    // Hyprland calls every window maximized; the size tells the truth
    readonly property bool filled: win?.screen ? win.width >= win.screen.width - 24 : false
    readonly property bool searchShown: main.monitor?.page === "processes" || main.monitor?.page === "services" || main.monitor?.page === "startup"

    function fill(): void {
        Quickshell.execDetached(["hyprctl", "eval", "hl.dispatch(hl.dsp.window.fullscreen({ mode = 'maximized' }))"]);
    }

    // A focus scope hands the keys back to its field, so the field has to let go first
    function takeKeys(): void {
        search.release();
        main.forceActiveFocus();
    }

    focus: true
    Keys.onPressed: event => {
        const m = main.monitor;
        if (event.modifiers & Qt.ControlModifier && event.key === Qt.Key_F)
            search.focusInput();
        else if (m.page === "processes" && event.key === Qt.Key_Delete)
            m.endSelected();
        else if (m.page === "processes" && event.key === Qt.Key_Down)
            m.move(1);
        else if (m.page === "processes" && event.key === Qt.Key_Up)
            m.move(-1);
        else
            return;
        event.accepted = true;
    }

    Rectangle {
        anchors.fill: parent
        color: Qt.alpha(main.base, 1 - main.clear)
    }

    // --- Title bar, 48 px ---
    Item {
        id: titleBar

        width: parent.width
        height: 48

        MouseArea {
            anchors.fill: parent
            onDoubleClicked: main.fill()

            DragHandler {
                target: null
                dragThreshold: 4
                onActiveChanged: {
                    if (active)
                        main.win.startSystemMove();
                }
            }
        }

        Image {
            x: 16
            anchors.verticalCenter: parent.verticalCenter
            width: 16
            height: 16
            sourceSize: Qt.size(48, 48)
            mipmap: true
            source: main.monitor?.ownIcon ?? ""
        }

        Words {
            x: 58
            anchors.verticalCenter: parent.verticalCenter
            ui: main
            text: main.monitor?.ownName ?? ""
        }

        Field {
            id: search

            visible: main.searchShown
            ui: main
            anchors.verticalCenter: parent.verticalCenter
            width: Math.min(308, parent.width - 440)
            x: Math.max(150, Math.round((parent.width - width) / 2) - 24)
            icon: "search"
            placeholder: main.monitor?.page === "processes" ? main.monitor.tr("Type a name or PID to search") : main.monitor?.tr("Type a name to search") ?? ""
            onEdited: value => main.monitor.filter = value

            // Typing would break a binding on the text, and another page starts with an empty search
            Connections {
                target: main.monitor

                function onFilterChanged(): void {
                    if (search.text !== main.monitor.filter)
                        search.text = main.monitor.filter;
                }

                function onPageChanged(): void {
                    main.takeKeys();
                }
            }
        }

        Row {
            anchors.right: parent.right

            Repeater {
                model: ["minimize", "maximize", "close"]

                Rectangle {
                    id: caption

                    required property string modelData
                    readonly property bool closes: modelData === "close"

                    width: 46
                    height: 32
                    color: captionMouse.containsMouse ? (closes ? (captionMouse.pressed ? "#b62d1f" : "#c42b1c") : captionMouse.pressed ? main.pressed : main.hover) : "transparent"

                    Icon {
                        anchors.centerIn: parent
                        size: 10
                        name: `caption-${caption.modelData === "maximize" && main.filled ? "restore" : caption.modelData}`
                        color: caption.closes && captionMouse.containsMouse ? "#ffffff" : main.text
                    }

                    MouseArea {
                        id: captionMouse

                        anchors.fill: parent
                        hoverEnabled: true
                        onClicked: {
                            if (caption.closes)
                                Qt.quit();
                            else if (caption.modelData === "maximize")
                                main.fill();
                            else // Hyprland itself has no minimize; ours keeps the window in the taskbar
                                Quickshell.execDetached(["hyprctl", "eval", "require('hyprland.minimize').minimize()"]);
                        }
                    }
                }
            }
        }
    }

    // --- Navigation: 48 px, or 240 with names ---
    Item {
        id: nav

        y: titleBar.height
        width: main.wide ? 240 : 48
        height: parent.height - y
        clip: true

        Behavior on width {
            NumberAnimation {
                duration: 160
                easing.type: Easing.OutCubic
            }
        }

        component NavButton: Rectangle {
            id: button

            property string name: ""
            property string iconName: name
            property string label: ""
            readonly property bool current: main.monitor?.page === name
            signal clicked

            x: 4
            width: nav.width - 8
            height: 36
            radius: 4
            color: current || navMouse.containsMouse && !navMouse.pressed ? main.hover : navMouse.pressed ? main.pressed : "transparent"

            Rectangle {
                visible: button.current
                y: navMouse.pressed ? 13 : 10
                width: 3
                height: parent.height - 2 * y
                radius: 1.5
                color: main.accentColor
            }

            Icon {
                x: 12
                anchors.verticalCenter: parent.verticalCenter
                size: 16
                name: button.iconName
                color: main.text
            }

            Words {
                x: 44
                anchors.verticalCenter: parent.verticalCenter
                visible: nav.width > 100
                ui: main
                size: 14
                text: button.label
            }

            MouseArea {
                id: navMouse

                anchors.fill: parent
                hoverEnabled: true
                onClicked: button.clicked()
            }

            Loader {
                active: navMouse.containsMouse && !main.wide && button.label !== ""
                sourceComponent: Hint {
                    ui: main
                    text: button.label
                    shown: true
                    side: true
                }
            }
        }

        NavButton {
            y: 4
            width: 40
            iconName: "menu"
            label: main.wide ? main.monitor?.tr("Close navigation") ?? "" : main.monitor?.tr("Open navigation") ?? ""
            onClicked: main.wide = !main.wide
        }

        Repeater {
            model: main.monitor?.pages ?? []

            NavButton {
                required property string modelData
                required property int index

                y: 44 + 40 * index
                name: modelData
                label: main.monitor.pageTitle(modelData)
                onClicked: main.monitor.page = modelData
            }
        }

        NavButton {
            y: nav.height - 42
            name: "settings"
            label: main.monitor?.pageTitle("settings") ?? ""
            onClicked: main.monitor.page = "settings"
        }
    }

    // --- Content with one round corner ---
    Rectangle {
        id: sheet

        anchors.left: nav.right
        anchors.top: titleBar.bottom
        anchors.right: parent.right
        anchors.bottom: parent.bottom
        topLeftRadius: 8
        color: Qt.alpha(main.content, main.clear > 0 ? 0.35 : 1)
        border.width: 0

        Rectangle {
            id: commands

            width: parent.width
            height: 48
            topLeftRadius: 8
            color: main.strip

            Words {
                x: 16
                anchors.verticalCenter: parent.verticalCenter
                ui: main
                size: 14
                strong: true
                text: main.monitor?.pageTitle(main.monitor.page) ?? ""
            }

            Row {
                anchors.right: parent.right
                anchors.rightMargin: 8
                anchors.verticalCenter: parent.verticalCenter

                Command {
                    ui: main
                    iconName: "new-task"
                    text: main.monitor?.tr("Run new task") ?? ""
                    visible: main.monitor?.page !== "settings"
                    onClicked: main.askingRun = true
                }

                Rectangle {
                    visible: main.monitor?.page !== "settings" && main.monitor?.page !== "performance"
                    width: 1
                    height: 32
                    color: main.line
                }

                Command {
                    ui: main
                    visible: main.monitor?.page === "processes"
                    enabled: main.monitor?.canEnd ?? false
                    iconName: "prohibited"
                    text: main.monitor?.tr("End task") ?? ""
                    onClicked: main.monitor.endSelected()
                }

                Command {
                    readonly property var entry: main.monitor?.startup.find(s => s.id === main.monitor.selectedStartup) ?? null

                    ui: main
                    visible: main.monitor?.page === "startup"
                    enabled: entry !== null && !entry.on
                    iconName: "check"
                    text: main.monitor?.tr("Enable") ?? ""
                    onClicked: main.monitor.setStartup(entry.id, true)
                }

                Command {
                    readonly property var entry: main.monitor?.startup.find(s => s.id === main.monitor.selectedStartup) ?? null

                    ui: main
                    visible: main.monitor?.page === "startup"
                    enabled: entry !== null && entry.on
                    iconName: "prohibited"
                    text: main.monitor?.tr("Disable") ?? ""
                    onClicked: main.monitor.setStartup(entry.id, false)
                }

                Command {
                    ui: main
                    visible: main.monitor?.page === "processes"
                    width: 40
                    iconName: "more"
                    onClicked: moreMenu.open()
                }

                Command {
                    ui: main
                    visible: main.monitor?.page === "services"
                    iconName: "services"
                    text: main.monitor?.tr("Open Services") ?? ""
                    onClicked: main.monitor.openServices()
                }

                Repeater {
                    model: main.monitor?.page === "services" ? [["start", "play", main.monitor.tr("Start")], ["stop", "stop", main.monitor.tr("Stop")], ["restart", "restart", main.monitor.tr("Restart")]] : []

                    Command {
                        required property var modelData
                        readonly property var unit: main.monitor.services.find(s => `${s.user ? "user" : "system"}|${s.name}` === main.monitor.selectedService) ?? null

                        ui: main
                        enabled: unit !== null && (modelData[0] === "start") !== (unit.state === "active")
                        iconName: modelData[1]
                        text: modelData[2]
                        onClicked: main.monitor.service(modelData[0])
                    }
                }
            }

            TaskMenu {
                id: moreMenu

                ui: main
                y: 44
                x: parent.width - width - 8
                entries: main.monitor ? [[main.monitor.byType ? main.monitor.tr("Do not group by type") : main.monitor.tr("Group by type"), () => main.monitor.byType = !main.monitor.byType], null, [main.monitor.tr("Expand all"), () => main.monitor.expandAll(true)], [main.monitor.tr("Collapse all"), () => main.monitor.expandAll(false)]] : []
            }

            Rectangle {
                anchors.bottom: parent.bottom
                width: parent.width
                height: 1
                color: main.line
            }
        }

        Loader {
            anchors.top: commands.bottom
            anchors.bottom: parent.bottom
            width: parent.width
            source: main.monitor ? ({ processes: "Processes.qml", performance: "Performance.qml", startup: "Startup.qml", services: "Services.qml", settings: "Settings.qml" })[main.monitor.page] ?? "Processes.qml" : ""
            onLoaded: item.ui = main
        }

        // Dialogs and refusals
        Loader {
            active: (main.monitor?.notice ?? "") !== ""
            anchors.horizontalCenter: parent.horizontalCenter
            anchors.bottom: parent.bottom
            anchors.bottomMargin: 16
            sourceComponent: Notice {
                ui: main
            }
        }
    }

    property bool askingRun: false

    Loader {
        anchors.fill: parent
        active: (main.monitor?.asking ?? null) !== null
        sourceComponent: Question {
            readonly property var asked: main.monitor?.asking ?? null

            ui: main
            shown: asked !== null
            title: main.monitor?.tr("Do you want to end %1?").arg(asked?.name ?? "") ?? ""
            body: asked?.system ? main.monitor.tr("It belongs to the system. Ending it can make the computer unstable or shut it down.") : main.monitor?.tr("Your session needs it. Ending it can close the desktop, and you lose what is not saved.") ?? ""
            accept: asked?.accept ?? ""
            onAccepted: main.monitor.end(asked)
            onCancelled: main.monitor.asking = null
        }
    }

    Loader {
        anchors.fill: parent
        active: main.askingRun
        onLoaded: item.show()
        sourceComponent: Question {
            function show(): void {
                shown = true;
                input = "";
            }

            ui: main
            title: main.monitor?.tr("Create new task") ?? ""
            body: main.monitor?.tr("Type the name of a program or a command, and it opens for you.") ?? ""
            prompt: main.monitor?.tr("Open:") ?? ""
            accept: main.monitor?.tr("OK") ?? ""
            onAccepted: {
                main.monitor.runNew(input);
                shown = false;
                main.askingRun = false;
            }
            onCancelled: {
                shown = false;
                main.askingRun = false;
            }
        }
    }
}
