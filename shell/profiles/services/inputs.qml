// SPDX-License-Identifier: GPL-3.0-or-later
// Mouse, touchpad, touch screen, typing and pen. Kept in STATE/muda/input.json and set live in Hyprland;
// hypr/hyprland/input_kept.lua does both, here and at login. Only what the user changed is kept.
pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Io
import Caelestia
import Caelestia.Config
import Caelestia.I18n
import Caelestia.Services
import qs.services
import qs.utils
import "known.js" as Tables

Scope {
    id: root

    readonly property var usual: ({
            speed: 0, precision: true, leftHanded: false, naturalScroll: false, scrollSpeed: 1, holdScroll: 0, doubleClick: 400, middlePaste: false,
            hideTyping: true, hideResting: 0,
            touchpad: true, touchpadSpeed: 0, touchpadNatural: true, touchpadScroll: 0.3, tapClick: true, tapDrag: true,
            twoFingerRight: true, typingOff: true, threeFingers: "nothing", fourFingers: "desktops",
            touchScreen: true,
            laptopKeysRest: false,
            repeatDelay: 250, repeatRate: 35, numLock: false,
            penLeft: false, penRelative: false, penScreen: ""
        })
    // What the user changed, and the names of the touchpads for the login: they may not be there yet then
    readonly property alias kept: file.stored
    readonly property var values: Object.assign({}, root.usual, root.sideways, root.kept)
    // The swipes that hold, from touch.qml
    property var swipes: ({})
    readonly property var sideways: {
        const said = name => root.swipes[name] === "none" ? "nothing" : root.swipes[name];
        return { threeFingers: said("3side") ?? root.usual.threeFingers, fourFingers: said("4side") ?? root.usual.fourFingers };
    }

    // What is plugged in, known after look(): touchpads and pens by name, mice as [{ name, title, names }]
    property var mice: []
    // The mice to choose values for: with a single one those for all are enough
    readonly property var apart: root.mice.length > 1 || root.mice.some(m => root.ownOf(m) !== null) ? root.mice : []
    property var touchpads: []
    property var pens: []
    // hypr/hyprland/touch_screen.lua: { there, needed, bluetooth }; needed: nothing else is here to press with, so it stays on
    property var touch: ({})
    readonly property bool touchThere: root.touch.there === true
    readonly property bool touchNeeded: root.touch.needed === true
    // { address: "mouse", "keyboard" or "both" } when these are all there is to press with, else empty
    readonly property var onlyBluetooth: root.touch.bluetooth ?? {}
    readonly property bool touchWanted: root.values.touchScreen && root.touchLeft === 0
    readonly property bool touchOn: root.touchNeeded || root.touchWanted
    // Seconds left to say "Keep", on the screen where it was switched off; hypr/hyprland/touch_screen.lua ends it after 18 if the shell is gone
    property alias touchLeft: touchCheck.left
    property string touchAsks: ""
    property bool folded: false

    function setTouch(on: bool): void {
        if (root.touchLeft > 0) {
            if (on)
                root.dropTouch();
        } else if (on)
            root.set("touchScreen", true);
        else if (!root.touchNeeded && root.values.touchScreen) {
            root.touchAsks = Hypr.focusedMonitor?.name ?? "";
            root.touchLeft = 15;
            root.send("touchScreen");
        }
    }

    function keepTouchOff(): void {
        if (root.touchLeft === 0)
            return;
        root.set("touchScreen", false);
        root.touchLeft = 0;
    }

    function dropTouch(): void {
        if (root.touchLeft === 0)
            return;
        root.touchLeft = 0;
        root.send("touchScreen");
    }

    onTouchNeededChanged: {
        if (root.touchNeeded)
            root.dropTouch();
    }

    Connections {
        target: Hypr

        function onConfigReloaded(): void {
            root.dropTouch();
        }
    }

    ScreenCheck {
        id: touchCheck

        where: root.touchLeft > 0 ? root.touchAsks : ""
        question: Tr.tr("Keep the touch screen off?")
        words: `${Tr.tr("Answer with the mouse, the touchpad or the keyboard.")} ${Tr.trN("On again in %n second", "On again in %n seconds", root.touchLeft)}`
        onKept: root.keepTouchOff()
        onDropped: root.dropTouch()
    }

    function send(key: string): void {
        soon.changed = [...soon.changed, key];
        soon.restart();
    }

    onFoldedChanged: {
        if (!root.touchWanted)
            root.send("folded");
    }

    FileView {
        path: `${Quickshell.env("XDG_RUNTIME_DIR")}/hypr/${Quickshell.env("HYPRLAND_INSTANCE_SIGNATURE")}/muda-touch-screen.json`
        watchChanges: true
        printErrors: false
        onFileChanged: reload()
        onLoaded: root.touch = JSON.parse(text())
        onLoadFailed: root.touch = {}
    }

    readonly property bool laptopKeysThere: LaptopKeys.there
    readonly property string laptopKeysWayBack: LaptopKeys.wayBack
    readonly property string laptopKeysSays: LaptopKeys.rests ? Tr.tr("Off now. Hold Escape on it for three seconds to use it. Volume and brightness go on") : Tr.tr("From the first press of Space on the other one. It is on again when that one is gone")

    // Caps Lock or Num Lock changed on a keyboard that was here already: "caps" or "num". Default has a toast of its own for it
    signal lockKey(key: string, on: bool)

    readonly property var fullScreens: Notifs.fullScreens
    readonly property bool lockKeysShown: GlobalConfig.utilities.toasts.capsLockChanged || GlobalConfig.utilities.toasts.numLockChanged

    function showLockKeys(on: bool): void {
        GlobalConfig.utilities.toasts.capsLockChanged = on;
        GlobalConfig.utilities.toasts.numLockChanged = on;
    }

    Instantiator {
        model: Hypr.devices.keyboards

        Connections {
            required property var modelData

            target: modelData

            function onCapsLockChanged(): void {
                if (modelData.main && GlobalConfig.utilities.toasts.capsLockChanged)
                    root.lockKey("caps", modelData.capsLock);
            }

            function onNumLockChanged(): void {
                if (modelData.main && GlobalConfig.utilities.toasts.numLockChanged)
                    root.lockKey("num", modelData.numLock);
            }
        }
    }

    // A key of the touchpad was pressed; back: how it comes on again, "" when it is on
    signal touchpadSaid(on: bool, back: string)

    function sayTouchpad(on: bool, back: string): void {
        root.touchpadSaid(on, on ? "" : back);
        Toaster.toast(on ? Tr.tr("Touchpad on") : Tr.tr("Touchpad off"), on ? "" : back, "touchpad_mouse");
    }

    // what: "" the other way round, "On", "Off"; "SaysOn", "SaysOff": the laptop did it itself and only tells
    function touchpadKey(what: string): void {
        if (what.startsWith("Says")) {
            const on = what === "SaysOn";
            if (on && !root.values.touchpad)
                root.set("touchpad", true);
            return root.sayTouchpad(on, Tr.tr("The same key turns it on"));
        }
        Hypr.extras.batchRequest(["j/devices"], all => {
            root.touchpads = root.touchpadsOf(all);
            if (root.touchpads.length === 0)
                return;
            const on = what === "" ? !root.values.touchpad : what === "On";
            root.set("touchpad", on);
            root.sayTouchpad(on, what === "" ? Tr.tr("The same key turns it on") : Tr.tr("On again in Settings, Touchpad"));
        });
    }

    function touchpadsOf(all: var): var {
        return (all.mice ?? []).map(m => m.name).filter(n => /touchpad|trackpad/i.test(n));
    }

    function look(): void {
        Hypr.extras.batchRequest(["j/devices"], all => {
            root.touchpads = root.touchpadsOf(all);
            root.mice = Tables.miceOf(all);
            root.pens = (all.tablets ?? []).map(t => t.name).filter(Boolean);
            devicesFile.reload();
        });
    }

    function set(key: string, value: var): void {
        if (!(key in root.usual) || typeof value !== typeof root.usual[key])
            return;
        if (key === "holdScroll")
            root.reloadOnceSaved = value === 0 && (root.values.holdScroll !== 0 || root.reloadOnceSaved);
        file.change(Object.assign({ [key]: value }, root.touchpads.length > 0 ? { touchpads: root.touchpads } : {}));
        root.send(key);
    }

    // --- Scroll while a button is held: 0 off, else the button as Linux counts it

    readonly property string holdScrollSays: Tr.tr("Hold it and move the mouse. A short press still clicks")
    readonly property string holdScrollNote: root.values.holdScroll === 0 ? "" : Tr.tr("It scrolls only while you hold the button, and no mark shows on the page. Pasting and opening links with a short press go on. In programs where you drag with this button, it scrolls instead. Some browsers also have a scrolling of their own.")
    property string devicesText: ""
    property bool reloadOnceSaved: false

    FileView {
        id: devicesFile

        path: "/proc/bus/input/devices"
        preload: false
        printErrors: false
        onLoaded: root.devicesText = text()
    }

    // mouse: one of mice, or null for all
    function holdScrollChoices(mouse: var): var {
        const names = mouse ? mouse.names : [].concat(...root.mice.map(m => m.names));
        const chosen = (mouse ? root.ownOf(mouse) : null)?.holdScroll ?? root.values.holdScroll;
        const words = {
            274: Tr.tr("The wheel (middle button)"),
            275: Tr.tr("Side button, back"),
            276: Tr.tr("Side button, forward")
        };
        const buttons = Tables.holdButtonsOf(root.devicesText, names, chosen);
        return [{ text: Tr.tr("Off"), value: 0 }, ...buttons.map(b => ({ text: words[b] ?? Tr.tr("Button %1").arg(b - 271), value: b }))];
    }

    // --- One mouse beside all: { name: { speed, precision, leftHanded, scrollSpeed, naturalScroll, holdScroll } }

    function valuesForAll(): var {
        const { speed, precision, leftHanded, scrollSpeed, naturalScroll, holdScroll } = root.values;
        return { speed, precision, leftHanded, scrollSpeed, naturalScroll, holdScroll };
    }

    // null: as all
    function ownOf(mouse: var): var {
        const own = root.kept.ownMice ?? {};
        const name = mouse.names.find(n => n in own);
        return name === undefined ? null : Object.assign(root.valuesForAll(), own[name]);
    }

    function keepOwn(all: var): void {
        file.change({ ownMice: all });
        root.send("ownMice");
    }

    function others(mouse: var): var {
        return Tables.gather(Object.entries(root.kept.ownMice ?? {}).filter(([name]) => !mouse.names.includes(name)));
    }

    function setOwn(mouse: var, part: var): void {
        root.keepOwn(Object.assign(root.others(mouse), { [mouse.name]: Object.assign(root.ownOf(mouse) ?? root.valuesForAll(), part) }));
    }

    function setApart(mouse: var, on: bool): void {
        if (on)
            root.setOwn(mouse, {});
        else
            root.keepOwn(root.others(mouse));
    }

    // From known.json, where the speed of one mouse was kept before
    function takeOver(mice: var): void {
        file.take(before => Object.assign({}, before, { ownMice: Object.assign({}, mice, before.ownMice) }));
        root.send("ownMice");
    }

    // A page that shows the devices holds this while it is open; with the touch screen or the keyboard of the laptop off it goes on again when nothing else is left
    property int holders: 0
    property bool overBluetooth: false

    function hold(on: bool): void {
        root.holders = Math.max(0, root.holders + (on ? 1 : -1));
        if (on)
            root.look();
    }

    PlugWatch {
        kinds: ["input"]
        running: root.holders > 0 || !root.touchWanted || root.values.laptopKeysRest || root.overBluetooth
        onRunningChanged: {
            if (running)
                root.send("devices");
        }
        onChanged: {
            root.look();
            root.send("devices");
        }
    }

    // A slider sends many values
    Timer {
        id: soon

        property var changed: []

        interval: 120
        onTriggered: {
            // Programs, not the compositor, count a double click: tell Qt and GTK
            const changed = soon.changed;
            soon.changed = [];
            if (changed.includes("doubleClick")) {
                const ms = String(root.values.doubleClick);
                Quickshell.execDetached(["sh", "-c", "command -v kwriteconfig6 >/dev/null && kwriteconfig6 --file kdeglobals --group KDE --key DoubleClickInterval \"$1\"; command -v gsettings >/dev/null && gsettings set org.gnome.desktop.peripherals.mouse double-click \"$1\"", "sh", ms]);
            }
            // GTK asks its own key too, false as shipped: https://gitlab.gnome.org/GNOME/gsettings-desktop-schemas/-/blob/master/schemas/org.gnome.desktop.interface.gschema.xml.in
            if (changed.includes("middlePaste"))
                Quickshell.execDetached(["sh", "-c", "command -v gsettings >/dev/null && gsettings set org.gnome.desktop.interface gtk-enable-primary-paste \"$1\"; [ \"$1\" = true ] || wl-copy --primary --clear", "sh", String(root.values.middlePaste)]);
            if (changed.every(k => k === "doubleClick"))
                return;
            const now = root.touchLeft > 0 ? Object.assign({}, root.kept, { touchScreen: false, touchTrial: true }) : root.kept;
            Hypr.extras.message(`eval require("hyprland.input_kept").apply(${Hypr.luaString(JSON.stringify(now))})`);
        }
    }

    Kept {
        id: file

        name: "input"
        onSaved: {
            if (!root.reloadOnceSaved || file.unwritten.length > 0)
                return;
            root.reloadOnceSaved = false;
            Hypr.extras.message("reload");
        }
    }
}
