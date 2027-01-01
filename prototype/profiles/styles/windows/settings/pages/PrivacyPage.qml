// SPDX-License-Identifier: GPL-3.0-or-later
pragma ComponentBehavior: Bound

import QtQuick

Page {
    id: root

    readonly property var privacy: root.services?.privacy ?? null

    function open(kind: string): void {
        root.privacy.opened = kind;
        root.go(1093, -1);
    }

    function useOf(kind: string, other: string): string {
        const now = (root.privacy?.using ?? []).filter(u => u.kind === kind).map(u => u.app);
        return now.length > 0 ? root.tr("In use by %1").arg(now.join(", ")) : other;
    }

    Component.onCompleted: root.privacy?.look()

    Heading {
        page: root
        topPadding: 0
        text: root.tr("Security")
    }
    LinkRow {
        page: root
        visible: Boolean(root.services?.security)
        icon: "shield"
        title: root.tr("Windows Security")
        sub: root.services?.security?.sentence ?? ""
        onOpened: root.go(1095, -1)
    }
    LinkRow {
        page: root
        icon: "key"
        title: root.tr("Credential Manager")
        sub: root.tr("The passwords that your apps keep")
        onOpened: root.go(1094, -1)
    }
    LinkRow {
        page: root
        icon: "lock"
        title: root.tr("Sign-in options")
        sub: root.tr("Password, when to lock")
        onOpened: root.go(1006, -1)
    }

    Heading {
        page: root
        text: root.tr("Windows permissions")
    }
    LinkRow {
        page: root
        visible: Boolean(root.services?.diagnostics)
        icon: "error"
        title: root.tr("Diagnostics & feedback")
        sub: root.tr("Errors, performance and reports")
        onOpened: root.go(1096, -1)
    }
    LinkRow {
        page: root
        icon: "globe"
        title: root.tr("What asks the internet")
        sub: root.tr("Whom this desktop asks, when, and what it tells them")
        onOpened: root.go(1097, -1)
    }
    LinkRow {
        page: root
        icon: "history"
        title: root.tr("Activity history")
        sub: root.tr("Which files you opened, and for how long that is kept")
        onOpened: root.go(1092, -1)
    }

    Heading {
        page: root
        text: root.tr("App permissions")
    }
    LinkRow {
        page: root
        icon: "camera"
        title: root.tr("Camera")
        sub: root.useOf("camera", root.tr("Which apps may use it, and who did"))
        onOpened: root.open("camera")
    }
    LinkRow {
        page: root
        icon: "mic"
        title: root.tr("Microphone")
        sub: root.useOf("microphone", root.tr("Which apps may use it, and who did"))
        onOpened: root.open("microphone")
    }
    LinkRow {
        page: root
        icon: "monitor"
        title: root.tr("Screenshots and screen recording")
        sub: root.useOf("screen", root.tr("Which apps may see your screen, and who did"))
        onOpened: root.open("screen")
    }

    Heading {
        page: root
        text: root.tr("Lock screen")
    }
    LockRows { page: root }
}
