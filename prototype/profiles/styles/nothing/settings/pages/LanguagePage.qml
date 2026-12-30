// SPDX-License-Identifier: GPL-3.0-or-later
pragma ComponentBehavior: Bound

import QtQuick

// Languages, keyboards, country, how dates and numbers are written
Column {
    id: root

    property var kit: null
    property var nState: null
    property var sys: null
    property var services: null

    readonly property var lang: root.services?.timelang ?? null
    readonly property var board: root.services?.layouts ?? null
    readonly property bool can: root.lang?.localeService !== false
    readonly property bool making: root.lang?.busy === "set-locale"
    // How the chosen format writes things
    readonly property var form: Qt.locale((root.lang?.formats ?? "C").split(/[.@]/)[0])
    readonly property date now: root.services?.clock?.date ?? new Date()

    spacing: 18

    function tr(text: string): string {
        return root.kit ? root.kit.tr(text) : text;
    }

    function named(ids: var): var {
        return ids.map(l => ({ text: root.lang.languageName(l), value: l })).sort((a, b) => a.text.localeCompare(b.text));
    }

    // One entry for each country, in the language of the user where the country has it
    function countries(): var {
        const best = {};
        const mine = String(root.lang?.locale.LANG ?? "").split("_")[0];
        for (const l of [...(root.lang?.installed ?? []), ...(root.lang?.available ?? [])]) {
            const land = l.slice(l.indexOf("_") + 1, l.indexOf("_") + 3);
            if (!best[land] || (l.split("_")[0] === mine && best[land].split("_")[0] !== mine))
                best[land] = l;
        }
        return Object.values(best).map(l => ({ text: root.lang.countryName(l), value: l })).sort((a, b) => a.text.localeCompare(b.text));
    }

    function speak(id: string): void {
        root.lang.setLanguage(id, ok => {
            if (!ok)
                return;
            // The desktop: the same one, else the same language of another country, else as the system says
            const ours = (root.sys?.languages ?? []).map(l => l.value).filter(Boolean);
            const bare = id.split(/[.@]/)[0];
            root.sys?.setLanguage(ours.find(l => l === bare) ?? ours.find(l => l.split("_")[0] === bare.split("_")[0]) ?? "");
        });
    }

    Component.onCompleted: {
        root.board?.load();
        root.lang?.loadLanguages();
    }

    Group {
        kit: root.kit
        title: root.tr("Language")

        Line {
            kit: root.kit
            visible: Boolean(root.lang?.signInAgain)
            title: root.tr("Sign in again")
            sub: root.tr("Your programs use the new language and formats after you sign in again.")
            actions: [{ text: root.tr("Sign out"), run: () => root.services.session.logout() }]
        }
        Line {
            kit: root.kit
            visible: Boolean(root.lang?.error)
            bad: true
            title: root.tr("That did not work")
            sub: root.lang?.error ?? ""
        }
        Finder {
            kit: root.kit
            visible: root.can
            enabled: !root.making
            icon: "globe"
            title: root.tr("Language")
            sub: root.tr("The desktop changes at once, programs after signing in again")
            choices: root.named(root.lang?.installed ?? [])
            value: root.lang?.locale.LANG ?? ""
            otherText: root.lang?.languageName(root.lang.locale.LANG ?? "C") ?? ""
            onPicked: v => root.speak(v)
        }
        Finder {
            kit: root.kit
            visible: root.can && (root.lang?.available.length ?? 0) > 0
            enabled: !root.making
            icon: "add_circle"
            title: root.tr("Add a language")
            otherText: root.making ? root.tr("Setting up the language. This can take a minute...") : root.tr("It is set up for programs and becomes the language of the desktop")
            verb: root.tr("Add")
            choices: root.named(root.lang?.available.filter(l => !root.lang.installed.includes(l)) ?? [])
            onPicked: v => root.speak(v)
        }
        // Without the service of the system: the desktop alone
        Choice {
            kit: root.kit
            visible: !root.can
            title: root.tr("Language of the desktop")
            sub: root.tr("That of programs needs the language service of systemd, which does not answer")
            value: root.sys?.language ?? ""
            choices: root.sys?.languages ?? []
            onPicked: v => root.sys.setLanguage(v)
        }
    }

    Group {
        kit: root.kit
        title: root.tr("Keyboards")

        Line {
            kit: root.kit
            visible: Boolean(root.board?.error)
            bad: true
            title: root.tr("That did not work")
            sub: root.board?.error ?? ""
        }
        Repeater {
            model: root.board?.list ?? []

            Line {
                id: layout

                required property var modelData
                required property int index

                kit: root.kit
                icon: "keyboard"
                title: layout.modelData.name
                sub: layout.index === 0 ? root.tr("Used after sign-in") : layout.modelData.language
                value: root.board.current === layout.index ? root.tr("In use") : ""
                clickable: true
                onClicked: root.board.use(layout.index)
                actions: [
                    ...(layout.index > 0 ? [{ text: root.tr("Use first"), run: () => root.board.first(layout.index) }] : []),
                    ...(root.board.list.length > 1 ? [{ text: root.tr("Remove"), run: () => root.board.remove(layout.index) }] : [])
                ]
            }
        }
        Finder {
            kit: root.kit
            visible: root.board !== null
            enabled: !root.board?.full
            icon: "add_circle"
            title: root.tr("Add a keyboard")
            otherText: root.board?.full ? root.tr("Four is the most that can be used at the same time") : root.tr("Win + Space goes from one to the next")
            verb: root.tr("Add")
            choices: (root.board?.all ?? []).map(l => ({ text: l.name, value: l }))
            onPicked: v => root.board.add(v.layout, v.variant)
        }
    }

    Group {
        kit: root.kit
        title: root.tr("Region")

        Finder {
            kit: root.kit
            visible: root.can
            enabled: !root.making
            icon: "bookmark"
            title: root.tr("Country or region")
            sub: root.tr("Paper size, measures, addresses and telephone numbers")
            choices: root.countries()
            value: root.lang?.country ?? ""
            otherText: root.lang?.countryName(root.lang.country) ?? ""
            onPicked: v => root.lang.setCountry(v)
        }
        Finder {
            kit: root.kit
            visible: root.can
            enabled: !root.making
            icon: "schedule"
            title: root.tr("Regional format")
            sub: root.tr("Programs write dates, times and numbers this way")
            choices: root.named([...new Set([...(root.lang?.installed ?? []), ...(root.lang?.available ?? [])])])
            value: root.lang?.formats ?? ""
            otherText: root.lang?.languageName(root.lang.formats) ?? ""
            onPicked: v => root.lang.setFormats(v)
        }
        Grid {
            x: 18
            width: parent.width - 36
            columns: 3
            rowSpacing: 14
            topPadding: 10
            bottomPadding: 12

            Repeater {
                model: [
                    [root.tr("Short date"), root.now.toLocaleDateString(root.form, Locale.ShortFormat)],
                    [root.tr("Long date"), root.now.toLocaleDateString(root.form, Locale.LongFormat)],
                    [root.tr("Time"), root.now.toLocaleTimeString(root.form, Locale.ShortFormat)],
                    [root.tr("First day of week"), root.form.standaloneDayName(root.form.firstDayOfWeek % 7)],
                    [root.tr("Number"), (1234567.89).toLocaleString(root.form, "f", 2)],
                    [root.tr("Currency"), (1234.5).toLocaleCurrencyString(root.form)]
                ]

                Column {
                    id: sample

                    required property var modelData

                    width: parent.width / 3
                    spacing: 3

                    Text {
                        width: parent.width - 10
                        text: sample.modelData[0]
                        elide: Text.ElideRight
                        color: root.kit?.subfg ?? "#8c8c8c"
                        font.family: root.kit?.fontFamily ?? "Space Grotesk"
                        font.pixelSize: 12
                    }
                    Text {
                        width: parent.width - 10
                        text: sample.modelData[1]
                        wrapMode: Text.Wrap
                        color: root.kit?.fg ?? "#f2f2f2"
                        font.family: root.kit?.monoFont ?? "Space Mono"
                        font.pixelSize: 13
                    }
                }
            }
        }
    }

    Group {
        kit: root.kit
        title: root.tr("On the desktop")

        Entry {
            kit: root.kit
            title: root.tr("City for the weather")
            hint: root.tr("Found by itself")
            text: root.sys?.city ?? ""
            input.onEditingFinished: root.sys?.setCity(text)
        }

        Repeater {
            // Each: { icon, title, sub, value, choices }
            model: root.sys?.regionKeys ?? []

            Choice {
                id: unit

                required property string modelData
                readonly property var entry: root.sys.regionEntry(unit.modelData)

                kit: root.kit
                title: unit.entry.title
                sub: unit.entry.sub
                value: unit.entry.value
                choices: unit.entry.choices
                onPicked: v => root.sys.setRegion(unit.modelData, v)
            }
        }
    }
}
