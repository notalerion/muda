pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Widgets
import Caelestia.Config
import Caelestia.I18n
import Caelestia.Scheme
import qs.components
import qs.pieces
import qs.utils
import qs.modules.nexus
import qs.modules.nexus.common

PageBase {
    id: root

    readonly property var saved: SettingsKit.services?.programData ?? null
    readonly property var rights: SettingsKit.services?.rights ?? null
    readonly property var copies: SettingsKit.services?.twice.copiesOf(root.appId) ?? []

    readonly property DesktopEntry app: nState.selectedApp
    readonly property string appId: root.app?.id ?? ""
    readonly property string picture: Icons.apps.icon(root.app?.icon ?? "") || Icons.appPicture(root.appId)
    readonly property string about: (root.app?.comment || root.app?.genericName) ?? ""
    readonly property var facts: SettingsData.appInfo[root.appId] ?? null
    readonly property var launcherWords: SettingsKit.kit?.launcherWords ?? ({
            title: Tr.tr("Launcher"),
            pin: Tr.tr("Favourite"),
            pinAbout: Tr.tr("Pin to the top of the launcher"),
            hide: Tr.tr("Hidden"),
            hideAbout: Tr.tr("Hide from the launcher")
        })

    Component.onCompleted: {
        SettingsData.readApps();
        root.look();
    }

    function look(): void {
        Cards.look();
        Cards.lookWhere(root.appId);
        root.saved?.look(root.appId);
        root.rights?.look(root.appId);
    }

    onAppIdChanged: if (root.appId) root.look()
    onAppChanged: {
        if (app)
            return;
        if (root.isSubPage)
            nState.closeSubPage();
        else
            nState.show(SettingsKit.pageIndex("installed-apps"), []);
    }

    title: Tr.tr("App info")
    isSubPage: true

    ColumnLayout {
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.top: parent.top
        width: root.cappedWidth
        spacing: Tokens.spacing.extraSmall / 2

        InfoRow {
            visible: SettingsKit.active
            head: true
            picture: root.picture
            label: root.app?.name ?? ""
            subtext: root.about
        }

        RowLayout {
            visible: !SettingsKit.active
            Layout.fillWidth: true
            Layout.leftMargin: Tokens.padding.small
            Layout.bottomMargin: Tokens.spacing.large
            spacing: Tokens.spacing.large

            IconImage {
                asynchronous: String(source).startsWith("file:") // image://icon/ only in the main thread: QIcon
                implicitSize: Math.round(Tokens.font.icon.large.pointSize * 3)
                source: root.picture
            }

            ColumnLayout {
                Layout.fillWidth: true
                spacing: Tokens.spacing.extraSmall / 2

                StyledText {
                    Layout.fillWidth: true
                    text: root.app?.name ?? ""
                    font: Tokens.font.title.medium
                    wrapMode: Text.WordWrap
                }

                StyledText {
                    Layout.fillWidth: true
                    visible: text
                    text: root.about
                    color: Colours.palette.onSurfaceVariant
                    font: Tokens.font.body.small
                    wrapMode: Text.WordWrap
                }
            }
        }

        Group {
            visible: root.copies.length > 0
            first: true
            title: Tr.tr("Here from two places")

            Repeater {
                model: root.copies

                InfoRow {
                    required property var modelData

                    label: modelData.title
                    subtext: modelData.text
                    actions: [{ text: Tr.tr("Remove"), bad: true, run: () => SettingsKit.services.twice.remove(modelData) }]
                }
            }

            NoteText {
                text: Tr.tr("Each has its own settings and accounts. The Store asks before one goes; the other stays as it is.")
            }
        }

        SectionHeader {
            first: root.copies.length === 0
            text: root.launcherWords.title
        }

        ToggleRow {
            first: true
            icon.name: "bookmark"
            text: root.launcherWords.pin
            subtext: enabled ? root.launcherWords.pinAbout : Tr.tr("Matched by a regex in favouriteApps — edit the config file to change")
            enabled: SettingsData.canSwitchApp("favouriteApps", root.appId)
            checked: root.app && Strings.testRegexList(GlobalConfig.launcher.favouriteApps, root.appId)
            onToggled: SettingsData.setAppPinned(root.appId, checked)
        }

        ToggleRow {
            last: true
            icon.name: "eye"
            text: root.launcherWords.hide
            subtext: enabled ? root.launcherWords.hideAbout : Tr.tr("Matched by a regex in hiddenApps — edit the config file to change")
            enabled: SettingsData.canSwitchApp("hiddenApps", root.appId)
            checked: root.app && Strings.testRegexList(GlobalConfig.launcher.hiddenApps, root.appId)
            onToggled: SettingsData.setAppHidden(root.appId, checked)
        }

        Group {
            visible: Cards.two
            title: Tr.tr("Graphics")

            ChoiceRow {
                icon: "memory"
                label: Tr.tr("Graphics card")
                subtext: Cards.where(root.appId)
                choices: Cards.choices
                value: Cards.wish(root.appId)
                onPicked: value => Cards.choose(root.appId, value)
            }
        }

        NavRow {
            visible: SettingsKit.pageIndex("app-defaults") >= 0 && SettingsData.fileTypes.some(t => t.apps.includes(root.appId))
            icon: "default_apps"
            text: Tr.tr("Set defaults for file types")
            subtext: Tr.tr("The files and links that this app opens")
            onClicked: root.nState.go(SettingsKit.pageIndex("app-defaults"))
        }

        Group {
            visible: root.rights !== null
            title: Tr.tr("What it may reach")

            NoteText {
                text: root.rights?.about ?? ""
            }

            Repeater {
                model: root.rights?.files ?? []

                ToggleRow {
                    required property var modelData

                    text: modelData.title
                    subtext: modelData.text
                    checked: modelData.on
                    onToggled: root.rights.setFiles(modelData.place, checked)
                }
            }

            ToggleRow {
                visible: Boolean(root.rights?.boxed)
                icon.name: "globe"
                text: Tr.tr("The internet")
                subtext: Tr.tr("And the other computers in your network")
                checked: Boolean(root.rights?.seen?.network)
                onToggled: root.rights.setNetwork(checked)
            }

            RowButton {
                visible: Boolean(root.rights?.boxed)
                icon: "create_new_folder"
                text: Tr.tr("Add a folder")
                subtext: Tr.tr("It may read and change what is in it")
                onClicked: root.rights.addFolder()
            }

            RowButton {
                visible: Boolean(root.rights?.changed)
                icon: "undo"
                text: Tr.tr("As it came")
                subtext: Tr.tr("Takes back what was changed here")
                onClicked: root.rights.asItCame()
            }

            NoteText {
                text: root.rights?.more ?? ""
            }

            NoteText {
                bad: true
                text: root.rights?.error ?? ""
            }
        }

        Group {
            visible: root.saved !== null
            title: Tr.tr("Its settings and data")

            InfoRow {
                visible: root.saved?.seen?.why === ""
                label: Tr.tr("Size")
                subtext: (root.saved?.seen?.folders ?? []).join(", ")
                value: root.saved?.about ?? ""
            }

            ConfirmRow {
                visible: root.saved?.seen?.why === ""
                disabled: !root.saved?.can
                icon: "restart_alt"
                action: Tr.tr("Begin anew")
                question: Tr.tr("Press again: its settings and accounts are put aside")
                onConfirmed: root.saved.begin(root.app?.name ?? "")
            }

            NoteText {
                text: root.saved?.seen?.why === "" ? root.saved.question : root.saved?.about ?? ""
            }

            Repeater {
                model: root.saved?.aside ?? []

                ConfirmRow {
                    id: kept

                    required property var modelData

                    disabled: root.saved.busy
                    icon: "history"
                    action: Tr.tr("Bring back: %1").arg(kept.modelData.title)
                    question: Tr.tr("Press again: the program is closed")
                    subtext: `${kept.modelData.text}. ${root.saved.warning}`
                    onConfirmed: root.saved.bringBack(kept.modelData.key)
                }
            }

            NoteText {
                bad: true
                text: root.saved?.error ?? ""
            }
        }

        Group {
            title: Tr.tr("Details")

            Repeater {
                model: [
                    { label: Tr.tr("Package"), value: root.facts?.package || (root.facts ? Tr.tr("None: added by you") : "") },
                    { label: Tr.tr("Version"), value: root.facts?.version },
                    { label: Tr.tr("Size"), value: Size.wordsOrNone(root.facts?.size ?? 0) },
                    { label: Tr.tr("Installed on"), value: root.facts?.date > 0 ? SettingsData.dayText(root.facts.date, true) : "" },
                    { label: Tr.tr("Website"), about: root.facts?.url },
                    { label: Tr.tr("App ID"), about: root.appId },
                    { label: Tr.tr("Command"), about: Cards.withoutRun(root.app?.command ?? []).join(" ") }
                ].filter(d => d.value || d.about)

                InfoRow {
                    required property var modelData

                    label: modelData.label
                    value: modelData.value ?? ""
                    subtext: modelData.about ?? ""
                }
            }

            RowButton {
                visible: root.facts !== null
                disabled: !SettingsData.canUninstall(root.appId)
                icon: "delete"
                text: Tr.tr("Uninstall this app")
                subtext: disabled ? Tr.tr("Added by you, not by the package manager") : Tr.tr("Removes the app and what only this app needs")
                plainEnd: true
                onClicked: SettingsData.uninstall(root.appId)
            }
        }
    }
}
