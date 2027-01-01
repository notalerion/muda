// SPDX-License-Identifier: GPL-3.0-or-later
// From: the sound panels of windows, nothing and default, where it stood three times
// What a sound panel shows of the output in use, looked after while the panel is there. What has nothing to show is null
import QtQuick
import Quickshell

Scope {
    id: root

    required property var services

    readonly property var unheard: root.services?.unheard ?? null
    readonly property var together: root.services?.together ?? null
    readonly property var headset: root.services?.headset.worn ? root.services.headset : null
    readonly property string headsetText: root.headset ? root.headset.error || root.headset.state(root.headset.worn) : ""
    readonly property var eq: root.services?.equaliser.available ? root.services.equaliser : null
    readonly property string preset: root.eq?.on ? root.eq.preset(root.eq.current) : ""

    Component.onCompleted: root.services?.headset.look()

    Reads {
        of: [root.services?.equaliser, root.services?.unheard]
    }
}
