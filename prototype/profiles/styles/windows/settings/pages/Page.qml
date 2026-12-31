// SPDX-License-Identifier: GPL-3.0-or-later
import QtQuick

// What every page of this style gets: its look, the data and the way to other pages
Column {
    id: root

    property var kit: null
    property var nState: null
    property var sys: null
    property var services: null

    property var holds: null
    property var holding: null

    readonly property bool narrow: root.width < 620

    spacing: 4

    onHoldsChanged: {
        root.holding?.hold(false);
        root.holding = root.holds;
        root.holding?.hold(true);
    }
    Component.onDestruction: root.holding?.hold(false)

    function tr(text: string): string {
        return root.kit ? root.kit.tr(text) : text;
    }

    function go(idx: int, sub: int): void {
        root.nState.go(idx, sub);
    }

    // The picture of a device, from what its name or type says: the private Windows one,
    // else the one of the icon theme. "" when there is none.
    function devicePicture(text: string, other: string): string {
        const known = [
            [/headset|hands-free/, "headset", "audio-headset"],
            [/headphone|earphone/, "headphones", "audio-headphones"],
            [/buds|airpods/, "earbuds", "audio-headphones"],
            [/webcam|camera/, "webcam", "camera-web"],
            [/microphone/, "microphone", "audio-input-microphone"],
            [/gaming|gamepad|controller/, "gamepad", "input-gaming"],
            [/keyboard/, "keyboard", "input-keyboard"],
            [/mouse/, "mouse", "input-mouse"],
            [/tablet/, "pen-tablet", "input-tablet"],
            [/phone/, "phone", "phone"],
            [/printer/, "printer", "printer"],
            [/hdmi|displayport|monitor|video-display/, "monitor", "video-display"],
            [/ethernet/, "computer", "network-wired"],
            [/computer|laptop/, "computer", "computer"],
            [/bluez.*speaker|audio-card/, "speaker-bluetooth", "audio-speakers"],
            [/usb.*speaker/, "speaker-usb", "audio-speakers"],
            [/speaker/, "speaker", "audio-speakers"]
        ];
        const find = t => known.find(k => k[0].test(t.toLowerCase()));
        const kind = find(text) ?? find(other);
        return kind ? root.kit.devicePicture(kind[1]) || (root.sys?.icon(kind[2]) ?? "") : "";
    }
}
