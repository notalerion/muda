// SPDX-License-Identifier: GPL-3.0-or-later
pragma ComponentBehavior: Bound

import QtQuick

// Opened files; camera, microphone and screen; the passwords that programs keep
Column {
    id: root

    property var kit: null
    property var nState: null
    property var sys: null
    property var services: null

    readonly property var privacy: root.services?.privacy ?? null
    readonly property var words: Qt.locale(root.services?.i18n?.locale ?? "")
    property bool sureClear: false
    // The password whose row is open, and whether it is about to go
    property string opened: ""
    property bool sureGone: false
    property int shown: 20
    readonly property var found: {
        const q = search.text.trim().toLowerCase();
        return (root.privacy?.secrets ?? []).filter(s => `${s.label} ${s.user} ${s.where}`.toLowerCase().includes(q));
    }

    spacing: 18

    function tr(text: string): string {
        return root.kit ? root.kit.tr(text) : text;
    }

    function appName(app: string): string {
        return app === "" ? root.tr("Apps without a name") : root.services?.apps?.identity?.(app)?.name || app;
    }

    function open(id: string): void {
        root.privacy.hide();
        root.privacy.error = "";
        root.sureGone = false;
        root.opened = root.opened === id ? "" : id;
    }

    onFoundChanged: root.shown = 20
    Component.onCompleted: {
        root.privacy?.loadRecent();
        root.privacy?.loadAccess();
        root.privacy?.loadSecrets();
    }
    Component.onDestruction: root.privacy?.hide()

    Line {
        kit: root.kit
        visible: sub !== "" && root.opened === ""
        bad: true
        title: root.tr("That did not work")
        sub: root.privacy?.error ?? ""
    }

    Group {
        kit: root.kit
        title: root.tr("Opened files")

        Toggle {
            kit: root.kit
            title: root.tr("Remember the files I open")
            sub: root.tr("They appear in the launcher, in the file manager and in the menus of apps")
            on: Boolean(root.privacy?.recent.on)
            onMoved: v => root.privacy.setRecent(v)
        }
        Choice {
            kit: root.kit
            enabled: Boolean(root.privacy?.recent.on)
            opacity: enabled ? 1 : 0.4
            title: root.tr("Keep it for")
            choices: [
                { text: root.tr("1 day"), value: 1 },
                { text: root.tr("7 days"), value: 7 },
                { text: root.tr("30 days"), value: 30 },
                { text: root.tr("Forever"), value: -1 }
            ]
            value: root.privacy?.recent.days
            otherText: root.tr("%1 days").arg(root.privacy?.recent.days ?? 0)
            onPicked: v => root.privacy.setRecentDays(v)
        }
        Line {
            kit: root.kit
            icon: "history"
            title: root.sureClear ? root.tr("Clear the list?") : root.tr("Clear the list")
            sub: root.privacy?.recent.count > 0 ? root.tr("%1 files are listed. The files themselves stay").arg(root.privacy.recent.count) : root.tr("Nothing is stored")
            actions: !root.sureClear ? [{ text: root.tr("Clear"), off: !(root.privacy?.recent.count > 0), run: () => root.sureClear = true }] : [
                { text: root.tr("Cancel"), run: () => root.sureClear = false },
                {
                    text: root.tr("Clear"),
                    bad: true,
                    run: () => {
                        root.sureClear = false;
                        root.privacy.clearRecent();
                    }
                }
            ]
        }
    }

    Repeater {
        model: [
            { kind: "camera", icon: "camera", title: root.tr("Camera") },
            { kind: "microphone", icon: "mic", title: root.tr("Microphone") },
            { kind: "screen", icon: "monitor", title: root.tr("Screen") }
        ]

        Group {
            id: part

            required property var modelData
            readonly property string kind: part.modelData.kind
            readonly property var asked: root.privacy?.access[part.kind] ?? []
            readonly property var users: root.privacy?.users(part.kind) ?? []

            kit: root.kit
            title: part.modelData.title

            Toggle {
                kit: root.kit
                visible: part.kind !== "screen"
                enabled: Boolean(root.privacy?.access.portal)
                title: root.tr("Apps may ask for it")
                sub: root.privacy?.access.portal ? root.tr("For apps that ask the system, such as those from Flatpak") : root.tr("The permission service (xdg-desktop-portal) is not running.")
                on: !root.privacy?.access.off[part.kind]
                onMoved: v => root.privacy.setOff(part.kind, !v)
            }
            Repeater {
                model: part.asked

                Toggle {
                    id: app

                    required property var modelData

                    kit: root.kit
                    visible: part.kind !== "screen"
                    title: root.appName(app.modelData.app)
                    on: Boolean(app.modelData.allow)
                    onMoved: v => root.privacy.setAllowed(part.kind, app.modelData.app, v)
                }
            }
            Repeater {
                model: part.kind === "screen" ? part.asked : []

                Line {
                    id: viewer

                    required property var modelData

                    kit: root.kit
                    title: root.appName(viewer.modelData.app)
                    sub: root.tr("May share the screen without asking")
                    actions: [{ text: root.tr("Ask again"), run: () => root.privacy.forgetScreen(viewer.modelData.app) }]
                }
            }
            Repeater {
                model: part.users

                Line {
                    id: user

                    required property var modelData

                    kit: root.kit
                    icon: part.modelData.icon
                    title: root.appName(user.modelData.app)
                    sub: user.modelData.now ? "" : root.tr("Last used: %1").arg(new Date(user.modelData.last).toLocaleString(root.words, Locale.ShortFormat))
                    value: user.modelData.now ? root.tr("In use now") : ""
                }
            }
            Words {
                kit: root.kit
                text: part.users.length === 0 ? root.tr("No app has used it") : ""
            }
        }
    }
    Line {
        kit: root.kit
        title: root.tr("Who used them")
        sub: root.tr("Apps installed in the usual way do not ask; they are listed here when they record. Those that open the camera directly are seen only while this page is open.")
        actions: [{ text: root.tr("Clear history"), off: Object.keys(root.privacy?.history ?? {}).length === 0, run: () => root.privacy.clearHistory() }]
    }

    Group {
        kit: root.kit
        title: root.tr("Saved passwords")

        Words {
            kit: root.kit
            text: root.privacy?.noKeyring ? root.tr("No program that keeps passwords is running. GNOME Keyring, KWallet and KeePassXC can do it.") : !root.privacy?.secrets ? root.tr("One moment...") : root.privacy.secrets.length === 0 ? root.tr("Nothing is stored") : ""
        }
        Line {
            kit: root.kit
            visible: Boolean(root.privacy?.locked)
            icon: "lock"
            title: root.tr("The keyring is locked")
            sub: root.tr("It asks for its own password")
            actions: [{ text: root.tr("Unlock"), off: Boolean(root.privacy?.busy), run: () => root.privacy.unlock() }]
        }
        Entry {
            id: search

            kit: root.kit
            visible: (root.privacy?.secrets?.length ?? 0) > 8
            title: root.tr("Search")
        }
        Repeater {
            model: root.found.slice(0, root.shown)

            Column {
                id: entry

                required property var modelData
                readonly property bool open: root.opened === entry.modelData.id
                readonly property bool readable: root.privacy.shownId === entry.modelData.id

                width: parent?.width ?? 0

                Line {
                    kit: root.kit
                    icon: "key"
                    clickable: true
                    title: entry.modelData.label || root.tr("Without a name")
                    sub: [entry.modelData.user, entry.modelData.where].filter(Boolean).join(" · ")
                    value: entry.modelData.changed > 0 ? new Date(entry.modelData.changed).toLocaleDateString(root.words, Locale.ShortFormat) : ""
                    onClicked: root.open(entry.modelData.id)
                }
                Loader {
                    width: parent.width
                    active: entry.open
                    visible: active

                    sourceComponent: Column {
                        Entry {
                            id: own

                            kit: root.kit
                            visible: !entry.readable
                            secret: true
                            title: root.tr("Your own password, then Enter")
                            Component.onCompleted: input.forceActiveFocus()
                            onAccepted: {
                                if (text === "" || root.privacy.checking)
                                    return;
                                root.privacy.reveal(entry.modelData.id, text);
                                text = "";
                            }
                        }
                        Words {
                            kit: root.kit
                            visible: !entry.readable
                            bad: root.privacy.error !== ""
                            text: root.privacy.checking ? root.tr("One moment...") : root.privacy.error || root.tr("The password you sign in with. The saved one is then shown for 15 seconds.")
                        }
                        Line {
                            kit: root.kit
                            visible: entry.readable
                            title: entry.readable ? root.privacy.shownText : ""
                            sub: root.tr("Hides after 15 seconds")
                            actions: [{ text: root.tr("Hide"), run: () => root.privacy.hide() }]
                        }
                        Line {
                            kit: root.kit
                            title: root.sureGone ? root.tr("Remove it?") : root.tr("Remove")
                            sub: root.tr("The app that saved it will ask you again")
                            actions: !root.sureGone ? [{ text: root.tr("Remove"), off: root.privacy.busy, run: () => root.sureGone = true }] : [
                                { text: root.tr("Cancel"), run: () => root.sureGone = false },
                                {
                                    text: root.tr("Remove"),
                                    bad: true,
                                    off: root.privacy.busy,
                                    run: () => {
                                        const id = entry.modelData.id;
                                        root.open(id);
                                        root.privacy.removeSecret(id);
                                    }
                                }
                            ]
                        }
                    }
                }
            }
        }
        Line {
            kit: root.kit
            visible: root.found.length > root.shown
            title: root.tr("%1 more").arg(root.found.length - root.shown)
            actions: [{ text: root.tr("Show more"), run: () => root.shown += 40 }]
        }
    }
}
