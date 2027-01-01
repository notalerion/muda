pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Widgets
import Caelestia.Models
import Caelestia.Config
import Caelestia.I18n
import Caelestia.Scheme
import qs.components
import qs.pieces
import qs.utils
import qs.modules.nexus
import qs.modules.nexus.common

RowsPage {
    id: root

    readonly property var saved: SettingsKit.services?.programData ?? null
    readonly property var rights: SettingsKit.services?.rights ?? null
    readonly property var copies: SettingsKit.services?.twice.copiesOf(root.appId) ?? []

    readonly property Program app: nState.selectedApp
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

    SettingRows {
        visible: root.copies.length > 0
        first: true
        title: Tr.tr("Here from two places")
        table: [
            {
                each: () => root.copies,
                row: one => ({ text: one.title, about: one.text, actions: [{ text: Tr.tr("Remove"), bad: true, run: () => SettingsKit.services.twice.remove(one) }] })
            },
            { note: Tr.tr("Each has its own settings and accounts. The Store asks before one goes; the other stays as it is.") }
        ]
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

    SettingRows {
        visible: Cards.two
        title: Tr.tr("Graphics")
        table: [
            {
                icon: "memory", text: Tr.tr("Graphics card"), about: () => Cards.where(root.appId),
                choices: () => Cards.choices,
                get: () => Cards.wish(root.appId), set: value => Cards.choose(root.appId, value)
            }
        ]
    }

    NavRow {
        visible: SettingsKit.pageIndex("app-defaults") >= 0 && SettingsData.fileTypes.some(t => t.apps.includes(root.appId))
        icon: "default_apps"
        text: Tr.tr("Set defaults for file types")
        subtext: Tr.tr("The files and links that this app opens")
        onClicked: root.nState.go(SettingsKit.pageIndex("app-defaults"))
    }

    SettingRows {
        visible: root.rights !== null
        title: Tr.tr("What it may reach")
        table: [
            { note: () => root.rights?.about },
            { each: () => root.rights?.files, row: one => ({ text: one.title, about: one.text, get: () => one.on, set: on => root.rights.setFiles(one.place, on) }) },
            {
                icon: "globe", text: Tr.tr("The internet"), about: Tr.tr("And the other computers in your network"),
                shown: () => Boolean(root.rights?.boxed), get: () => root.rights?.seen?.network, set: on => root.rights.setNetwork(on)
            },
            {
                icon: "create_new_folder", text: Tr.tr("Add a folder"), about: Tr.tr("It may read and change what is in it"),
                shown: () => Boolean(root.rights?.boxed), run: () => root.rights.addFolder()
            },
            { icon: "undo", text: Tr.tr("As it came"), about: Tr.tr("Takes back what was changed here"), shown: () => Boolean(root.rights?.changed), run: () => root.rights.asItCame() },
            { note: () => root.rights?.more ?? "" },
            { note: () => root.rights?.error ?? "", bad: true }
        ]
    }

    SettingRows {
        visible: root.saved !== null
        title: Tr.tr("Its settings and data")
        table: [
            { text: Tr.tr("Size"), about: () => (root.saved?.seen?.folders ?? []).join(", "), shown: () => root.saved?.seen?.why === "", value: () => root.saved?.about },
            {
                icon: "restart_alt", text: Tr.tr("Begin anew"),
                shown: () => root.saved?.seen?.why === "", off: () => !root.saved?.can, sure: Tr.tr("Press again: its settings and accounts are put aside"),
                of: () => root.appId,
                run: () => root.saved.begin(root.app?.name ?? "")
            },
            { note: () => root.saved?.seen?.why === "" ? root.saved.question : root.saved?.about },
            {
                each: () => root.saved?.aside,
                row: kept => ({
                    id: kept.key,
                    icon: "history", text: Tr.tr("Bring back: %1").arg(kept.title), about: `${kept.text}. ${root.saved.warning}`,
                    off: () => root.saved.busy, sure: Tr.tr("Press again: the program is closed"),
                    run: () => root.saved.bringBack(kept.key)
                })
            },
            { note: () => root.saved?.error, bad: true }
        ]
    }

    SettingRows {
        title: Tr.tr("Details")
        table: [
            {
                each: () => [
                    { label: Tr.tr("Package"), value: root.facts?.package || (root.facts ? Tr.tr("None: added by you") : "") },
                    { label: Tr.tr("Version"), value: root.facts?.version },
                    { label: Tr.tr("Size"), value: Size.wordsOrNone(root.facts?.size ?? 0) },
                    { label: Tr.tr("Installed on"), value: root.facts?.date > 0 ? SettingsData.dayText(root.facts.date, true) : "" },
                    { label: Tr.tr("Website"), about: root.facts?.url },
                    { label: Tr.tr("App ID"), about: root.appId },
                    { label: Tr.tr("Command"), about: Cards.withoutRun(root.app?.command ?? []).join(" ") }
                ].filter(d => d.value || d.about),
                row: one => ({ text: one.label, about: one.about, value: one.value })
            },
            {
                icon: "delete", text: Tr.tr("Uninstall this app"),
                about: () => SettingsData.canUninstall(root.appId) ? Tr.tr("Removes the app and what only this app needs") : Tr.tr("Added by you, not by the package manager"),
                shown: () => root.facts !== null, off: () => !SettingsData.canUninstall(root.appId), plain: true,
                run: () => SettingsData.uninstall(root.appId)
            }
        ]
    }
}
