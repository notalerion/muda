// SPDX-License-Identifier: GPL-3.0-or-later
// From: LightsPage.qml of windows and of default, which had this once each
// One light of services.hardware on a page: what it shows, and which part of it gets the colour that is picked
import QtQuick

QtObject {
    id: root

    required property var hardware
    required property int index

    readonly property var light: root.hardware?.lightsShown[root.index] ?? null
    readonly property var look: root.light ? root.hardware.look(root.light.id) : ({})
    readonly property var effect: root.light?.effects.find(e => e.id === root.look.effect) ?? null
    readonly property var zones: root.light?.places ?? []
    readonly property bool ownColours: (root.effect?.colors ?? 0) > 0 && !root.look.accent && !root.look.palette
    readonly property bool byZone: root.zones.length > 1 && root.ownColours && Boolean(root.effect?.zones || root.light?.draws)
    readonly property bool blends: root.byZone && root.look.effect === "static"
    readonly property var picked: root.byZone ? root.zones[root.zone] ?? null : null
    readonly property string color: root.picked ? root.colorOf(root.zone) : root.look.color ?? "#ffffff"
    property int zone: -1

    function colorOf(index: int): string {
        return root.look.zones?.[root.zones[index]?.id] ?? root.look.color ?? "#ffffff";
    }

    function set(what: var): void {
        root.hardware.setLook(root.light.id, what);
    }

    function setColor(color: string): void {
        if (root.picked)
            root.hardware.setZone(root.light.id, root.picked.id, color);
        else
            root.set({ color, zones: ({}), on: true });
    }

    function blend(): void {
        root.hardware.setGradient(root.light.id, root.colorOf(0), root.colorOf(root.zones.length - 1));
    }
}
