pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import Caelestia.Config
import Caelestia.I18n
import qs.modules.nexus
import qs.modules.nexus.common

PageBase {
    id: root

    readonly property var board: SettingsKit.services?.layouts ?? null
    readonly property var lang: SettingsKit.services?.timelang ?? null
    readonly property bool can: root.lang?.localeService !== false
    readonly property date openedAt: new Date()
    readonly property bool making: root.lang?.busy === "set-locale"

    title: Tr.tr("Language & region")
    Component.onCompleted: {
        root.board?.load();
        root.lang?.loadLanguages();
    }

    ColumnLayout {
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.top: parent.top
        width: root.cappedWidth
        spacing: Tokens.spacing.extraSmall / 2

        Group {
            first: true
            title: Tr.tr("Language")

            InfoRow {
                visible: Boolean(root.lang?.signInAgain)
                icon: "logout"
                label: Tr.tr("Sign in again")
                subtext: Tr.tr("Your programs use the new language and formats after you sign in again.")
                actions: [{ text: Tr.tr("Sign out"), run: () => SettingsKit.services.session.logout() }]
            }

            NoteText {
                bad: true
                text: root.lang?.error ?? ""
            }

            PickRow {
                visible: root.can
                page: root
                enabled: !root.making
                icon: "translate"
                label: Tr.tr("Language")
                subtext: root.lang?.chosenText ?? ""
                choices: root.lang?.readyLanguages ?? []
                value: root.lang?.locale.LANG ?? ""
                fallbackText: root.lang?.languageName(root.lang.locale.LANG ?? "C") ?? ""
                onPicked: value => root.lang.speak(value)
            }

            PickRow {
                visible: root.can && (root.lang?.moreLanguages.length ?? 0) > 0
                page: root
                enabled: !root.making
                icon: "add"
                label: Tr.tr("Add a language")
                subtext: root.making ? Tr.tr("Setting up the language. This can take a minute...") : root.lang?.addedText ?? ""
                choices: root.lang?.moreLanguages ?? []
                onPicked: value => root.lang.speak(value)
            }

            InfoRow {
                readonly property var words: root.lang?.programWords ?? null

                visible: words?.shown ?? false
                icon: "apps"
                label: words?.title ?? ""
                subtext: words?.text ?? ""
                actions: words?.loading ? [] : [{ text: words?.verb ?? "", run: () => words.load() }]
            }

            ChoiceRow {
                visible: (root.lang?.translated ?? false) || !root.can
                icon: "globe"
                label: Tr.tr("Language of the desktop")
                subtext: root.can ? Tr.tr("Where it should be another one than that of programs") : Tr.tr("That of programs needs the language service of systemd, which does not answer")
                choices: SettingsData.languages
                value: SettingsData.language
                onPicked: value => SettingsData.setLanguage(value)
            }
        }

        Group {
            title: Tr.tr("Spelling")

            PickRow {
                page: root
                icon: "spellcheck"
                label: Tr.tr("Check spelling in")
                subtext: root.lang?.spellingText ?? ""
                fallbackText: Tr.tr("Add")
                choices: root.lang?.moreSpelling ?? []
                onPicked: value => root.lang.addSpelling(value)
            }

            Repeater {
                model: root.lang?.spellingRows ?? []

                InfoRow {
                    required property var modelData

                    icon: "check"
                    label: modelData.text
                    subtext: modelData.about
                    actions: modelData.own ? [{ text: Tr.tr("Remove"), run: () => root.lang.removeSpelling(modelData.id) }] : []
                }
            }
        }

        Group {
            title: Tr.tr("Keyboards")

            NoteText {
                bad: true
                text: root.board?.error ?? ""
            }

            Repeater {
                model: root.board?.list ?? []

                InfoRow {
                    id: layout

                    required property var modelData
                    required property int index
                    readonly property bool inUse: root.board.current === layout.index

                    icon: "keyboard"
                    label: layout.modelData.name
                    subtext: layout.index === 0 ? Tr.tr("Used after sign-in") : layout.modelData.language
                    value: layout.inUse ? Tr.tr("In use") : ""
                    actions: [
                        ...(layout.inUse ? [] : [{ text: Tr.tr("Use"), run: () => root.board.use(layout.index) }]),
                        ...(root.board.canLead(layout.index) ? [{ text: Tr.tr("Use first"), run: () => root.board.first(layout.index) }] : []),
                        ...(root.board.canRemove(layout.index) ? [{ text: Tr.tr("Remove"), run: () => root.board.remove(layout.index) }] : [])
                    ]
                }
            }

            PickRow {
                visible: root.board !== null
                page: root
                enabled: !root.board?.full
                icon: "add"
                label: Tr.tr("Add a keyboard")
                subtext: root.board?.full ? Tr.tr("Four is the most that can be used at the same time") : Tr.tr("Super + Space goes from one to the next")
                choices: (root.board?.all ?? []).map(l => ({ text: l.name, value: l }))
                onPicked: value => root.board.add(value.layout, value.variant)
            }

            ToggleRow {
                visible: root.board?.canKeep ?? false
                icon.name: "keyboard"
                text: Tr.tr("Remember the layout for each window")
                subtext: Tr.tr("A new window begins with the first one")
                checked: root.board?.wantsKeep ?? false
                onToggled: root.board.keepForEach(checked)
            }

            ChoiceRow {
                visible: root.board !== null
                icon: "keyboard"
                label: Tr.tr("Write accents with a key")
                subtext: root.board?.composeText ?? ""
                choices: root.board?.composeChoices ?? []
                value: root.board?.compose ?? ""
                onPicked: value => root.board.setCompose(value)
            }

            NoteText {
                text: root.board?.composeExamples ?? ""
            }

            RowButton {
                icon: "keyboard_command_key"
                text: Tr.tr("Keyboard shortcuts")
                subtext: Tr.tr("See all of them and change them: Super + Shift + /")
                trailingIcon: "open_in_new"
                onClicked: SettingsKit.services?.shortcuts.show()
            }

            NavRow {
                icon: "apps"
                text: Tr.tr("A key for a program")
                onClicked: root.nState.openSubPage("language/ProgramKeysPage.qml")
            }
        }

        Group {
            title: Tr.tr("Region")

            PickRow {
                visible: root.can
                page: root
                enabled: !root.making
                icon: "public"
                label: Tr.tr("Country or region")
                subtext: Tr.tr("Paper size, measures, addresses and telephone numbers")
                choices: root.lang?.countries ?? []
                value: root.lang?.country ?? ""
                fallbackText: root.lang?.countryName(root.lang.country) ?? ""
                onPicked: value => root.lang.setCountry(value)
            }

            PickRow {
                visible: root.can
                page: root
                enabled: !root.making
                icon: "calendar_month"
                label: Tr.tr("Regional format")
                subtext: Tr.tr("Programs write dates, times and numbers this way")
                choices: root.lang?.everyFormat ?? []
                value: root.lang?.formats ?? ""
                fallbackText: root.lang?.languageName(root.lang.formats) ?? ""
                onPicked: value => root.lang.setFormats(value)
            }

            Repeater {
                model: root.lang?.samples(root.openedAt) ?? []

                InfoRow {
                    required property var modelData

                    label: modelData.text
                    value: modelData.value
                }
            }
        }

        Group {
            title: Tr.tr("On the desktop")

            NavRow {
                visible: SettingsKit.pageIndex("date-time") < 0
                icon: "schedule"
                text: Tr.tr("Date & time")
                subtext: Tr.tr("Time zone, setting the clock, other places")
                onClicked: root.nState.openSubPage("language/DateTimePage.qml")
            }

            TextFieldRow {
                icon: "bookmark"
                label: Tr.tr("City for the weather")
                subtext: Tr.tr("Empty: found by itself")
                value: SettingsData.city
                onEditingFinished: value => SettingsData.setCity(value)
            }

            Repeater {
                model: SettingsData.regionKeys

                ChoiceRow {
                    id: unit

                    required property string modelData
                    readonly property var entry: SettingsData.regionEntry(unit.modelData)

                    menuOnTop: true
                    label: unit.entry.title
                    subtext: unit.entry.sub
                    choices: unit.entry.choices
                    value: unit.entry.value
                    onPicked: value => SettingsData.setRegion(unit.modelData, value)
                }
            }
        }
    }
}
