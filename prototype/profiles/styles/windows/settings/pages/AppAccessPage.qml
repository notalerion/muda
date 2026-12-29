// SPDX-License-Identifier: GPL-3.0-or-later
pragma ComponentBehavior: Bound

import QtQuick

// Camera, microphone or screen: who may use it, who does, who did
Page {
    id: root

    readonly property var privacy: root.services?.privacy ?? null
    readonly property string kind: root.privacy?.opened ?? "camera"
    readonly property var words: Qt.locale(root.services?.i18n?.locale ?? "")
    readonly property string icon: ({ camera: "camera", microphone: "mic", screen: "monitor" })[root.kind]
    readonly property var asked: root.privacy?.access[root.kind] ?? []
    readonly property var users: root.privacy?.users(root.kind) ?? []

    function picture(app: string, binary: string): string {
        return root.services?.apps?.iconForAny([app, binary, app.toLowerCase()]) ?? "";
    }

    function appName(app: string): string {
        return app === "" ? root.tr("Apps without a name") : root.services?.apps?.identity?.(app)?.name || app;
    }

    Component.onCompleted: root.privacy?.loadAccess()

    Label {
        page: root
        width: root.width
        bottomPadding: 12
        font.pixelSize: 20
        font.weight: Font.DemiBold
        text: ({ camera: root.tr("Camera"), microphone: root.tr("Microphone"), screen: root.tr("Screenshots and screen recording") })[root.kind]
    }
    SwitchRow {
        page: root
        visible: root.kind !== "screen"
        icon: root.icon
        title: root.kind === "camera" ? root.tr("Camera access") : root.tr("Microphone access")
        sub: root.tr("For apps that ask the system for it, such as those from Flatpak")
        on: !root.privacy?.access.off[root.kind]
        onMoved: v => root.privacy.setOff(root.kind, !v)
    }

    Heading {
        page: root
        text: root.kind === "screen" ? root.tr("These apps may share your screen without asking") : root.tr("Let apps access it")
    }
    Label {
        page: root
        width: root.width
        visible: root.asked.length === 0
        soft: true
        wrapMode: Text.Wrap
        text: root.privacy?.access.portal ? root.tr("No app has asked yet") : root.tr("The permission service (xdg-desktop-portal) is not running.")
    }
    Repeater {
        model: root.asked

        AppRow {
            id: app

            required property var modelData

            page: root
            picture: root.picture(app.modelData.app, "")
            title: root.appName(app.modelData.app)

            Item {
                visible: root.kind !== "screen"
                width: toggle.width
                height: 40

                RowSwitch {
                    id: toggle

                    anchors.rightMargin: 0
                    page: root
                    on: Boolean(app.modelData.allow)
                    onMoved: v => root.privacy.setAllowed(root.kind, app.modelData.app, v)
                }
            }
            PushButton {
                visible: root.kind === "screen"
                page: root
                text: root.tr("Ask again")
                onClicked: root.privacy.forgetScreen(app.modelData.app)
            }
        }
    }
    ErrorLabel {
        page: root
        width: root.width
        text: root.privacy?.error ?? ""
    }

    Heading {
        page: root
        text: root.tr("Recent activity")
    }
    Label {
        page: root
        width: root.width
        visible: root.users.length === 0
        soft: true
        text: root.tr("No app has used it")
    }
    Repeater {
        model: root.users

        AppRow {
            id: user

            required property var modelData

            page: root
            picture: root.picture(user.modelData.app, user.modelData.binary)
            title: root.appName(user.modelData.app)
            sub: user.modelData.now ? root.tr("In use now") : root.tr("Last used: %1").arg(new Date(user.modelData.last).toLocaleString(root.words, Locale.ShortFormat))
        }
    }
    Label {
        page: root
        width: root.width
        topPadding: 8
        soft: true
        font.pixelSize: 12
        wrapMode: Text.Wrap
        text: root.kind === "camera" ? root.tr("Apps installed in the usual way do not ask. Those that open the camera directly are seen only while this page is open.") : root.tr("Apps installed in the usual way do not ask; they are listed here when they record.")
    }
    PushButton {
        page: root
        visible: root.users.some(u => !u.now)
        text: root.tr("Clear history")
        onClicked: root.privacy.clearHistory()
    }
}
