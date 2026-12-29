// SPDX-License-Identifier: GPL-3.0-or-later
pragma ComponentBehavior: Bound

import QtQuick

// Says what goes; the terminal that opens then lists it all again and asks for the password
Dialog {
    id: root

    property var app: null
    readonly property var facts: root.page?.sys?.appInfo?.[root.app?.id] ?? null

    function ask(app: var): void {
        root.app = app;
        root.open();
    }

    title: root.page?.tr("Uninstall %1?").arg(root.app?.name ?? "") ?? ""
    accept: root.page?.tr("Uninstall") ?? ""
    onAccepted: root.page.sys.uninstall(root.app.id)

    Label {
        width: parent.width
        page: root.page
        wrapMode: Text.WordWrap
        elide: Text.ElideNone
        text: root.page?.tr("This app and its related info will be uninstalled. A terminal opens, shows everything that goes and asks before it starts.") ?? ""
    }
    Label {
        width: parent.width
        page: root.page
        soft: true
        topPadding: 8
        font.pixelSize: 12
        text: root.page?.tr("Package: %1").arg(root.facts?.package ?? "") ?? ""
    }
}
