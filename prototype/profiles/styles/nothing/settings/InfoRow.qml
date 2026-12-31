// SPDX-License-Identifier: GPL-3.0-or-later
import QtQuick
import "pages"

Line {
    id: root

    property var control: null
    property var tokens: ({})

    readonly property string plainIcon: String(root.control?.icon ?? "")

    leading: root.control?.hasCustomLeading ? root.control.leadingComponent : null
    icon: root.plainIcon === "" ? "" : String(root.kit?.icon(root.plainIcon) ?? root.plainIcon)
    title: String(root.control?.label ?? "")
    sub: String(root.control?.subtext ?? "")
    value: String(root.control?.value ?? "")
    actions: root.control?.actions ?? []
}
