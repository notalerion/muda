// SPDX-License-Identifier: GPL-3.0-or-later
import QtQuick
import "pages"

Line {
    id: root

    property var control: null
    property var tokens: ({})

    clickable: true
    title: String(root.control?.text ?? "")
    sub: String(root.control?.subtext ?? "")
    value: String(root.control?.value ?? "")
    actions: root.control?.actions ?? []
    onClicked: root.control?.clicked()
}
