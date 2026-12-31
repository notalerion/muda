// SPDX-License-Identifier: GPL-3.0-or-later
pragma ComponentBehavior: Bound

import QtQuick

Label {
    id: root

    property int gap: 0

    bottomPadding: root.gap + (setUp.active ? setUp.height + 8 : 0)
    wrapMode: Text.Wrap
    visible: text !== ""
    color: page?.kit?.dark ? "#ff99a4" : "#c42b1c" // WinUI SystemFillColorCritical

    Loader {
        id: setUp

        y: root.height - root.gap - height
        active: root.page?.services?.session?.needsRootCopy(root.text) ?? false
        sourceComponent: PushButton {
            page: root.page
            text: root.page.tr("Set up")
            onClicked: root.page.services.session.rootCopy()
        }
    }
}
