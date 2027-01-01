// SPDX-License-Identifier: GPL-3.0-or-later
// New: looked at hyprsunset's own profiles (jump, no sunset) and gammastep (one more program, wants the place itself)
// Night light: when it is on, by hand or by its plan, and how warm. services/ScreenColours.qml draws it
import QtQuick
import Quickshell
import Caelestia.Config
import Caelestia.I18n
import Caelestia.Services
import qs.services
import qs.utils
import "nightLight.js" as Night

Scope {
    id: root

    required property var clock

    readonly property bool there: ScreenColours.there
    property var now: ({ on: false, level: 0, next: 0, at: Date.now() })
    readonly property bool on: root.there && root.now.on

    readonly property bool planned: root.kind !== "off"
    readonly property string kind: kept.values.kind === "sun" && !root.place ? "off" : kept.values.kind
    readonly property int from: kept.values.from
    readonly property int to: kept.values.to
    readonly property int strength: kept.values.strength
    // Whole degrees, some minutes of the sun; the last one the weather knew
    readonly property var placeNow: Night.placeOf(Weather.loc || GlobalConfig.services.weatherLocation)
    readonly property var place: root.placeNow ?? (kept.values.place.length === 2 ? kept.values.place : null)

    readonly property var kinds: [
        { text: Tr.tr("Off"), value: "off" },
        ...(root.place ? [{ text: Tr.tr("Sunset to sunrise"), value: "sun" }] : []),
        { text: Tr.tr("Set hours"), value: "hours" }
    ]
    readonly property var hourChoices: Array.from({ length: 24 }, (_, h) => ({ text: root.hourText(h * 60), value: h * 60 }))
    readonly property var fromChoices: root.hourChoices.filter(c => c.value !== root.to)
    readonly property var toChoices: root.hourChoices.filter(c => c.value !== root.from)

    readonly property string sunText: {
        if (root.kind !== "sun")
            return "";
        const today = Night.sun(new Date(root.now.at), root.place);
        return Tr.tr("%1 to %2").arg(root.clock.time(new Date(today.sets))).arg(root.clock.time(new Date(today.rises)));
    }

    readonly property bool shown: root.there && (root.now.level > 0 || strengthPreview.running)

    function hourText(minute: int): string {
        return root.clock.time(new Date(2000, 0, 1, 0, minute));
    }

    function setOn(on: bool): void {
        kept.change({ hand: Date.now() });
        pressed.put(on);
        root.look();
    }

    function setKind(kind: string): void {
        if (kind === "off")
            pressed.put(root.on);
        root.plan({ kind: kind });
    }

    function setHours(from: int, to: int): void {
        root.plan({ from: from, to: to });
    }

    function plan(part: var): void {
        kept.change(Object.assign({ hand: 0 }, part));
        root.look();
    }

    function setStrength(percent: int): void {
        kept.change({ strength: Math.max(1, Math.min(100, percent)) });
        strengthPreview.restart();
    }

    function look(): void {
        const at = Date.now();
        root.now = Night.stand({ kind: root.kind, from: root.from, to: root.to, place: root.place }, { on: pressed.stored === true, at: kept.values.hand }, at);
        if (root.now.next > 0) {
            next.interval = Math.max(1, root.now.next - at);
            next.restart();
        } else {
            next.stop();
        }
    }

    onPlaceNowChanged: {
        if (root.placeNow && String(root.placeNow) !== String(kept.values.place))
            kept.change({ place: root.placeNow });
        Qt.callLater(root.look);
    }

    Timer {
        id: next

        onTriggered: root.look()
    }

    Timer {
        id: strengthPreview

        interval: 1500
    }

    Connections {
        target: SessionManager

        function onResumed(): void {
            root.look();
        }

        function onClockChanged(): void {
            root.look();
        }
    }

    Kept {
        id: kept

        name: "night-light-plan"
        standards: ({ kind: "off", from: 21 * 60, to: 7 * 60, strength: 50, hand: 0, place: [] })
        onRead: root.look()
    }

    Kept {
        id: pressed

        name: "night-light"
        folder: Paths.state
        onRead: root.look()
    }

    Binding {
        target: ScreenColours
        property: "warmth"
        value: root.shown ? Night.kelvin(root.strength, strengthPreview.running ? 1 : root.now.level) : 0
    }
}
