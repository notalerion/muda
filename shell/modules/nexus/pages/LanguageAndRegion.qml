pragma ComponentBehavior: Bound

import QtQuick
import Caelestia.I18n
import qs.modules.nexus
import qs.modules.nexus.common

RowsPage {
    id: root

    readonly property var board: SettingsKit.services?.layouts ?? null
    readonly property var lang: SettingsKit.services?.timelang ?? null
    readonly property var words: root.lang?.programWords ?? null
    readonly property bool can: root.lang?.localeService !== false
    readonly property date openedAt: new Date()
    readonly property bool making: root.lang?.busy === "set-locale"

    title: Tr.tr("Language & region")
    Component.onCompleted: {
        root.board?.load();
        root.lang?.loadLanguages();
    }

    SettingRows {
        first: true
        title: Tr.tr("Language")
        page: root
        table: [
            {
                icon: "logout", text: Tr.tr("Sign in again"), about: Tr.tr("Your programs use the new language and formats after you sign in again."),
                shown: () => root.lang?.signInAgain,
                actions: () => [{ text: Tr.tr("Sign out"), run: () => SettingsKit.services.session.logout() }]
            },
            { note: () => root.lang?.error, bad: true },
            {
                icon: "translate", text: Tr.tr("Language"), about: () => root.lang?.chosenText,
                shown: () => root.can, off: () => root.making, long: true, choices: () => root.lang?.readyLanguages,
                otherwise: () => root.lang?.languageName(root.lang.locale.LANG ?? "C"),
                get: () => root.lang?.locale.LANG ?? "", set: value => root.lang.speak(value)
            },
            {
                icon: "add", text: Tr.tr("Add a language"), about: () => root.making ? Tr.tr("Setting up the language. This can take a minute...") : root.lang?.addedText,
                shown: () => root.can && (root.lang?.moreLanguages.length ?? 0) > 0, off: () => root.making, long: true, choices: () => root.lang?.moreLanguages,
                otherwise: Tr.tr("Add"),
                get: () => null, set: value => root.lang.speak(value)
            },
            {
                icon: "apps", text: () => root.words?.title, about: () => root.words?.text,
                shown: () => root.words?.shown,
                actions: () => root.words?.loading ? [] : [{ text: root.words?.verb ?? "", run: () => root.words.load() }]
            },
            {
                icon: "globe", text: Tr.tr("Language of the desktop"),
                about: () => root.can ? Tr.tr("Where it should be another one than that of programs") : Tr.tr("That of programs needs the language service of systemd, which does not answer"),
                shown: () => (root.lang?.translated ?? false) || !root.can, choices: () => SettingsData.languages,
                get: () => SettingsData.language, set: value => SettingsData.setLanguage(value)
            }
        ]
    }

    SettingRows {
        title: Tr.tr("Spelling")
        page: root
        table: [
            {
                icon: "spellcheck", text: Tr.tr("Check spelling in"), about: () => root.lang?.spellingText,
                long: true, choices: () => root.lang?.moreSpelling, otherwise: Tr.tr("Add"),
                get: () => null, set: value => root.lang.addSpelling(value)
            },
            {
                each: () => root.lang?.spellingRows,
                row: one => ({ icon: "check", text: one.text, about: one.about, actions: one.own ? [{ text: Tr.tr("Remove"), run: () => root.lang.removeSpelling(one.id) }] : [] })
            }
        ]
    }

    SettingRows {
        title: Tr.tr("Keyboards")
        page: root
        table: [
            { note: () => root.board?.error, bad: true },
            {
                each: () => root.board?.list,
                row: (layout, at) => {
                    const inUse = root.board.current === at;
                    return {
                        icon: "keyboard", text: layout.name, about: at === 0 ? Tr.tr("Used after sign-in") : layout.language,
                        value: inUse ? Tr.tr("In use") : "",
                        actions: [
                            ...(inUse ? [] : [{ text: Tr.tr("Use"), run: () => root.board.use(at) }]),
                            ...(root.board.canLead(at) ? [{ text: Tr.tr("Use first"), run: () => root.board.first(at) }] : []),
                            ...(root.board.canRemove(at) ? [{ text: Tr.tr("Remove"), run: () => root.board.remove(at) }] : [])
                        ]
                    };
                }
            },
            {
                icon: "add", text: Tr.tr("Add a keyboard"),
                about: () => root.board?.full ? Tr.tr("Four is the most that can be used at the same time") : Tr.tr("Super + Space goes from one to the next"),
                shown: () => root.board !== null, off: () => root.board?.full, long: true, choices: () => (root.board?.all ?? []).map(l => ({ text: l.name, value: l })),
                otherwise: Tr.tr("Add"),
                get: () => null, set: value => root.board.add(value.layout, value.variant)
            },
            {
                icon: "keyboard", text: Tr.tr("Remember the layout for each window"), about: Tr.tr("A new window begins with the first one"),
                shown: () => root.board?.canKeep ?? false, get: () => root.board?.wantsKeep ?? false, set: on => root.board.keepForEach(on)
            },
            {
                icon: "keyboard", text: Tr.tr("Write accents with a key"), about: () => root.board?.composeText ?? "",
                shown: () => root.board !== null, choices: () => root.board?.composeChoices ?? [], get: () => root.board?.compose ?? "",
                set: value => root.board.setCompose(value)
            },
            { note: () => root.board?.composeExamples ?? "" },
            {
                icon: "keyboard_command_key", text: Tr.tr("Keyboard shortcuts"), about: Tr.tr("See all of them and change them: Super + Shift + /"),
                run: () => SettingsKit.services?.shortcuts.show(), end: "open_in_new"
            },
            { icon: "apps", text: Tr.tr("A key for a program"), page: "language/ProgramKeysPage.qml" }
        ]
    }

    SettingRows {
        title: Tr.tr("Region")
        page: root
        table: [
            {
                icon: "public", text: Tr.tr("Country or region"), about: Tr.tr("Paper size, measures, addresses and telephone numbers"),
                shown: () => root.can, off: () => root.making, long: true, choices: () => root.lang?.countries, otherwise: () => root.lang?.countryName(root.lang.country),
                get: () => root.lang?.country ?? "", set: value => root.lang.setCountry(value)
            },
            {
                icon: "calendar_month", text: Tr.tr("Regional format"), about: Tr.tr("Programs write dates, times and numbers this way"),
                shown: () => root.can, off: () => root.making, long: true, choices: () => root.lang?.everyFormat,
                otherwise: () => root.lang?.languageName(root.lang.formats),
                get: () => root.lang?.formats ?? "", set: value => root.lang.setFormats(value)
            },
            { each: () => root.lang?.samples(root.openedAt), row: one => ({ text: one.text, value: one.value }) }
        ]
    }

    SettingRows {
        title: Tr.tr("On the desktop")
        page: root
        table: [
            {
                icon: "schedule", text: Tr.tr("Date & time"), about: Tr.tr("Time zone, setting the clock, other places"),
                shown: () => SettingsKit.pageIndex("date-time") < 0,
                page: "language/DateTimePage.qml"
            },
            {
                icon: "bookmark", text: Tr.tr("City for the weather"), about: Tr.tr("Empty: found by itself"),
                hint: "",
                get: () => SettingsData.city, set: value => SettingsData.setCity(value)
            },
            {
                each: () => SettingsData.regionKeys,
                row: unit => {
                    const entry = SettingsData.regionEntry(unit);
                    return { text: entry.title, about: entry.sub, above: true, choices: entry.choices, get: () => entry.value, set: value => SettingsData.setRegion(unit, value) };
                }
            }
        ]
    }
}
