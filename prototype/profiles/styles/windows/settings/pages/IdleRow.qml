// SPDX-License-Identifier: GPL-3.0-or-later
pragma ComponentBehavior: Bound

import QtQuick

// How long until something happens by itself
ComboRow {
    id: root

    required property string action
    readonly property var steps: [60, 120, 180, 300, 600, 900, 1200, 1800, 2700, 3600, 7200, 18000, 0]
    readonly property int current: root.page.sys?.idleTime(root.action) ?? 0

    function label(seconds: int): string {
        if (seconds === 0)
            return root.page.tr("Never");
        if (seconds === 60)
            return root.page.tr("1 minute");
        if (seconds < 3600)
            return root.page.tr("%1 minutes").arg(Math.round(seconds / 60));
        return seconds === 3600 ? root.page.tr("1 hour") : root.page.tr("%1 hours").arg(Math.round(seconds / 360) / 10);
    }

    enabled: Boolean(root.page.sys?.idleEntry(root.action))
    visible: enabled
    choices: root.steps.map(s => ({
                text: root.label(s),
                value: s
            }))
    value: root.current
    otherText: root.label(root.current)
    onPicked: v => root.page.sys.setIdleTime(root.action, v)
}
