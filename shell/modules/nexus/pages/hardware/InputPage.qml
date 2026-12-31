// SPDX-License-Identifier: GPL-3.0-or-later
pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import Caelestia.Config
import Caelestia.I18n
import qs.components
import qs.modules.nexus
import qs.modules.nexus.common
import Caelestia.Scheme

PageBase {
    id: root

    readonly property var inputs: SettingsKit.services?.inputs ?? null
    readonly property var v: root.inputs?.values ?? ({})
    readonly property var swipes: [{ text: Tr.tr("Switch programs"), value: "programs" }, { text: Tr.tr("Switch workspaces"), value: "desktops" }, { text: Tr.tr("Nothing"), value: "nothing" }]
    readonly property var ways: [{ text: Tr.tr("Normal"), value: false }, { text: Tr.tr("Reversed"), value: true }]

    title: Tr.tr("Mouse, touchpad, keyboard and pen")
    isSubPage: true

    Component.onCompleted: {
        root.inputs?.look();
        SettingsKit.services?.access?.load();
    }

    component Speed: SliderRow {
        required property string key
        property real low: -1
        property real high: 1

        value: ((root.v[key] ?? 0) - low) / (high - low)
        valueLabel: `${Math.round(value * 100)}%`
        onMoved: value => root.inputs.set(key, Math.round((low + value * (high - low)) * 20) / 20)
    }

    component Switch: ToggleRow {
        required property string key

        checked: Boolean(root.v[key])
        onToggled: root.inputs.set(key, checked)
    }

    component Choice: ChoiceRow {
        required property string key

        value: root.v[key]
        onPicked: value => root.inputs.set(key, value)
    }

    ColumnLayout {
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.top: parent.top
        width: root.cappedWidth
        spacing: Tokens.spacing.extraSmall / 2

        SectionHeader {
            first: true
            text: Tr.tr("Mouse")
        }
        Speed {
            key: "speed"
            first: true
            icon: "mouse"
            label: Tr.tr("Pointer speed")
        }
        Switch {
            key: "precision"
            text: Tr.tr("Pointer acceleration")
            subtext: Tr.tr("The pointer goes further when the mouse moves fast")
        }
        Choice {
            key: "leftHanded"
            label: Tr.tr("Primary button")
            choices: [{ text: Tr.tr("Left"), value: false }, { text: Tr.tr("Right"), value: true }]
        }
        Speed {
            key: "scrollSpeed"
            low: 0.2
            high: 3
            icon: "tune"
            label: Tr.tr("Scrolling speed")
        }
        Choice {
            key: "naturalScroll"
            label: Tr.tr("Scrolling direction")
            choices: root.ways
        }
        Choice {
            key: "doubleClick"
            last: true
            label: Tr.tr("Double-click speed")
            subtext: Tr.tr("Programs that are open take it when they start again")
            fallbackText: `${root.v.doubleClick} ms`
            choices: [{ text: Tr.tr("Slow"), value: 700 }, { text: Tr.tr("Medium"), value: 500 }, { text: Tr.tr("Normal"), value: 400 }, { text: Tr.tr("Fast"), value: 250 }]
        }

        SectionHeader {
            text: Tr.tr("Mouse pointer")
        }
        Loader {
            Layout.fillWidth: true
            source: SettingsKit.services?.access?.pointerPicker ?? ""
            onLoaded: {
                item.access = SettingsKit.services.access;
                item.tr = text => Tr.tr(text);
                item.radius = 16;
                item.fg = Qt.binding(() => Colours.palette.onSurface);
                item.sub = Qt.binding(() => Colours.palette.onSurfaceVariant);
                item.tile = Qt.binding(() => Colours.tPalette.surfaceContainer);
                item.line = Qt.binding(() => Colours.palette.outlineVariant);
                item.accent = Qt.binding(() => Colours.palette.primary);
                item.face = Qt.binding(() => Tokens.font.body.small.family);
            }
        }

        SectionHeader {
            text: (root.inputs?.touchpads.length ?? 0) > 0 ? Tr.tr("Touchpad") : Tr.tr("Touchpad (none connected now)")
        }
        Switch {
            key: "touchpad"
            first: true
            enabled: (root.inputs?.touchpads.length ?? 0) > 0
            text: Tr.tr("Touchpad")
        }
        Speed {
            key: "touchpadSpeed"
            enabled: (root.inputs?.touchpads.length ?? 0) > 0
            icon: "mouse"
            label: Tr.tr("Pointer speed")
        }
        Switch {
            key: "tapClick"
            text: Tr.tr("Tap to click")
        }
        Switch {
            key: "tapDrag"
            text: Tr.tr("Tap twice and drag")
        }
        Choice {
            key: "twoFingerRight"
            label: Tr.tr("Right-click")
            choices: [{ text: Tr.tr("Two fingers"), value: true }, { text: Tr.tr("Lower right corner"), value: false }]
        }
        Switch {
            key: "typingOff"
            text: Tr.tr("Ignore it while typing")
        }
        Speed {
            key: "touchpadScroll"
            low: 0.1
            high: 1.5
            icon: "tune"
            label: Tr.tr("Scrolling speed")
        }
        Choice {
            key: "touchpadNatural"
            label: Tr.tr("Scrolling direction")
            choices: root.ways
        }
        Choice {
            key: "threeFingers"
            label: Tr.tr("Three fingers to the side")
            choices: root.swipes
        }
        Choice {
            key: "fourFingers"
            last: true
            label: Tr.tr("Four fingers to the side")
            choices: root.swipes
        }

        SectionHeader {
            text: Tr.tr("Keyboard")
        }
        Choice {
            key: "repeatDelay"
            first: true
            label: Tr.tr("Repeat delay")
            fallbackText: `${root.v.repeatDelay} ms`
            choices: [{ text: Tr.tr("Short"), value: 250 }, { text: Tr.tr("Medium"), value: 400 }, { text: Tr.tr("Long"), value: 600 }, { text: Tr.tr("Very long"), value: 1000 }]
        }
        StepperRow {
            label: Tr.tr("Repeat rate")
            subtext: Tr.tr("Characters per second")
            value: root.v.repeatRate ?? 35
            from: 5
            to: 80
            stepSize: 5
            onMoved: v => root.inputs.set("repeatRate", v)
        }
        Switch {
            key: "numLock"
            last: true
            text: Tr.tr("Num Lock on after signing in")
        }

        SectionHeader {
            text: Tr.tr("Pen")
        }
        Choice {
            key: "penLeft"
            first: true
            label: Tr.tr("Writing hand")
            choices: [{ text: Tr.tr("Right"), value: false }, { text: Tr.tr("Left"), value: true }]
        }
        Choice {
            key: "penScreen"
            label: Tr.tr("Screen for the pen")
            choices: [{ text: Tr.tr("All screens"), value: "" }, ...(SettingsKit.services?.displays?.list ?? []).map(s => ({ text: s.model || s.name, value: s.name }))]
        }
        Switch {
            key: "penRelative"
            last: true
            text: Tr.tr("Use the pen like a mouse")
        }
    }
}
