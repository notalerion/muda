// SPDX-License-Identifier: GPL-3.0-or-later
pragma ComponentBehavior: Bound

import QtQuick

Page {
    id: root

    readonly property var steps: [0.02, 0.05, 0.1, 0.2]
    readonly property var names: {
        const all = [...(root.sys?.players ?? [])];
        if (root.sys?.player && !all.includes(root.sys.player))
            all.unshift(root.sys.player);
        return all;
    }

    function percent(part: real): string {
        return Math.round(part * 100) + "%";
    }

    ComboRow {
        page: root
        icon: "play_circle"
        title: root.tr("Preferred media player")
        sub: root.tr("Shown first when several are open")
        value: root.sys?.player ?? ""
        choices: root.names.map(n => ({
                    text: n,
                    value: n
                }))
        onPicked: v => root.sys.setPlayer(v)
    }
    ComboRow {
        page: root
        icon: "volume_up"
        title: root.tr("Volume keys")
        sub: root.tr("How much one press changes")
        value: root.steps.find(s => Math.abs(s - (root.sys?.volumeStep ?? 0)) < 0.001) ?? null
        otherText: root.percent(root.sys?.volumeStep ?? 0)
        choices: root.steps.map(s => ({
                    text: root.percent(s),
                    value: s
                }))
        onPicked: v => root.sys.setVolumeStep(v)
    }
    ComboRow {
        page: root
        icon: "brightness"
        title: root.tr("Brightness keys")
        sub: root.tr("How much one press changes")
        value: root.steps.find(s => Math.abs(s - (root.sys?.brightnessStep ?? 0)) < 0.001) ?? null
        otherText: root.percent(root.sys?.brightnessStep ?? 0)
        choices: root.steps.map(s => ({
                    text: root.percent(s),
                    value: s
                }))
        onPicked: v => root.sys.setBrightnessStep(v)
    }
}
