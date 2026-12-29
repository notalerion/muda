// SPDX-License-Identifier: GPL-3.0-or-later
pragma ComponentBehavior: Bound

import QtQuick
import ".."

Page {
    id: root

    readonly property var service: root.services?.displays ?? null
    readonly property var screens: root.service?.list ?? []
    readonly property var screen: root.screens.find(s => s.name === root.chosen) ?? root.screens[0] ?? null
    readonly property var light: (root.sys?.screens ?? []).find(s => s.name === root.screen?.name)?.brightness ?? null
    readonly property var system: root.services?.system ?? null
    readonly property string main: root.service?.main ?? ""
    property string chosen: ""
    // Screens as they were dragged, not applied yet
    property var draft: null
    readonly property var shown: root.draft ?? root.screens.map(s => Object.assign({}, s, root.service.size(s)))

    onScreensChanged: root.draft = null

    function drop(name: string, x: real, y: real): void {
        root.draft = root.service.settle(root.shown.map(s => s.name === name ? Object.assign({}, s, { x, y }) : s), root.screens.length > 1 && name === root.main ? root.screens.find(s => s.name !== name).name : root.main);
    }

    function place(): void {
        const parts = {};
        for (const s of root.draft)
            parts[s.name] = { x: s.x, y: s.y };
        root.service.change(parts, root.main);
    }

    Label {
        page: root
        width: root.width
        visible: root.screens.length > 1
        text: root.tr("Select a display to change its settings. Drag displays to arrange them.")
        soft: true
        wrapMode: Text.Wrap
        bottomPadding: 6
    }
    Rectangle {
        width: root.width
        height: map.height + (root.screens.length > 0 ? 48 : 0)
        radius: root.kit?.cardRadius ?? 4
        color: root.kit?.cardColor ?? "#2b2b2b"
        border.width: 1
        border.color: root.kit?.cardBorderColor ?? "#353535"

        ScreenMap {
            id: map

            width: parent.width
            page: root
        }
        Row {
            id: apply

            anchors.right: parent.right
            anchors.bottom: parent.bottom
            anchors.margins: 16
            spacing: 8
            visible: root.screens.length > 0

            PushButton {
                page: root
                visible: root.draft === null
                text: root.tr("Identify")
                onClicked: root.service.identify()
            }
            PushButton {
                visible: root.draft !== null
                page: root
                primary: true
                text: root.tr("Apply")
                onClicked: root.place()
            }
            PushButton {
                page: root
                visible: root.draft !== null
                text: root.tr("Cancel")
                onClicked: root.draft = null
            }
        }
    }
    Label {
        page: root
        width: root.width
        topPadding: 10
        text: root.screen ? [root.screens.indexOf(root.screen) + 1 + ": " + (root.screen.model || root.screen.name), root.screen.model ? root.screen.name : ""].filter(Boolean).join(" · ") : root.tr("No display found")
        font.weight: Font.DemiBold
    }
    Expander {
        page: root
        visible: root.screens.length > 1
        open: true
        icon: "monitor"
        title: root.tr("Multiple displays")
        sub: root.tr("Choose the main display and how windows use the others")

        InnerRow {
            page: root
            title: root.tr("Make this my main display")
            enabled: root.screen?.name !== root.main

            RowSwitch {
                page: root
                anchors.rightMargin: 16
                on: root.screen?.name === root.main
                onMoved: root.service.setMain(root.screen.name)
            }
        }
        InnerRow {
            page: root
            title: root.tr("Remember window locations based on monitor connection")

            RowSwitch {
                page: root
                anchors.rightMargin: 16
                on: Boolean(root.service?.get("remember"))
                onMoved: v => root.service.set("remember", v)
            }
        }
        InnerRow {
            page: root
            title: root.tr("Hold dragged windows at the edge between displays")

            RowSwitch {
                page: root
                anchors.rightMargin: 16
                on: Boolean(root.service?.get("hold"))
                onMoved: v => root.service.set("hold", v)
            }
        }
        InnerCombo {
            page: root
            title: root.tr("Show notifications and volume on")
            choices: [
                { text: root.tr("Main display"), value: "main" },
                { text: root.tr("Where I am working"), value: "focus" },
                { text: root.tr("All displays"), value: "all" }
            ]
            value: root.service?.get("popups") ?? null
            onPicked: v => root.service.set("popups", v)
        }
    }

    Heading {
        page: root
        text: root.tr("Brightness & color")
        visible: bright.visible || night.visible
    }
    LevelRow {
        id: bright

        page: root
        visible: root.light?.brightness > 0
        icon: "brightness"
        title: root.tr("Brightness")
        level: root.light?.brightness || 0
        onMoved: v => root.light.setBrightness(Math.max(0.01, v))
    }
    SwitchRow {
        id: night

        page: root
        visible: Boolean(root.system?.hasNightLight)
        icon: "sleep"
        title: root.tr("Night light")
        sub: root.tr("Use warmer colors to help block blue light")
        on: Boolean(root.system?.nightLight)
        onMoved: v => root.system.setNightLight(v)
    }

    Heading {
        page: root
        text: root.tr("Scale & layout")
    }
    Label {
        page: root
        width: root.width
        visible: root.service !== null && !root.service.free
        text: root.tr("Extend the displays (Windows key + P) to change these")
        soft: true
        bottomPadding: 6
    }
    ComboRow {
        page: root
        icon: "scale"
        title: root.tr("Scale")
        sub: root.tr("Change the size of text, apps, and other items")
        enabled: Boolean(root.service?.free)
        choices: root.service?.scales(root.screen) ?? []
        value: root.service?.current(root.screen, "scale") ?? null
        onPicked: v => root.service.pick(root.screen, "scale", v, root.main)
    }
    ComboRow {
        page: root
        icon: "resolution"
        title: root.tr("Display resolution")
        sub: root.tr("Adjust the resolution to fit your connected display")
        enabled: Boolean(root.service?.free)
        choices: root.service?.resolutions(root.screen) ?? []
        value: root.service?.current(root.screen, "resolution") ?? null
        onPicked: v => root.service.pick(root.screen, "resolution", v, root.main)
    }
    ComboRow {
        page: root
        icon: "refresh_rate"
        title: root.tr("Refresh rate")
        sub: root.tr("A higher rate gives smoother motion")
        enabled: Boolean(root.service?.free)
        choices: root.service?.rates(root.screen) ?? []
        value: root.service?.current(root.screen, "rate") ?? null
        onPicked: v => root.service.pick(root.screen, "rate", v, root.main)
    }
    ComboRow {
        page: root
        icon: "orientation"
        title: root.tr("Display orientation")
        enabled: Boolean(root.service?.free)
        choices: root.service?.turns ?? []
        value: root.service?.current(root.screen, "orientation") ?? null
        onPicked: v => root.service.pick(root.screen, "orientation", v, root.main)
    }

    Dialog {
        id: question

        page: root
        title: root.tr("Keep these display settings?")
        accept: root.tr("Keep changes")
        refuse: root.tr("Revert")
        readonly property bool asked: Boolean(root.service?.asking)

        onAskedChanged: question.asked ? question.open() : question.close()
        onAccepted: root.service.keep()
        onRefused: {
            if (root.service.asking)
                root.service.revert();
        }

        Label {
            page: root
            width: parent.width
            text: root.tr("Reverting to previous display settings in %1 seconds.").arg(root.service?.left ?? 0)
            wrapMode: Text.Wrap
        }
    }
}
