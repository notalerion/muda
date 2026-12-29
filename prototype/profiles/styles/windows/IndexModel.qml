// SPDX-License-Identifier: GPL-3.0-only
// Adapted from end-4/dots-hyprland (GPL-3.0)
import Quickshell

ScriptModel {
    id: root

    required property int count
    values: Array.from({ length: Math.max(0, root.count) }, (_, i) => i)
}
