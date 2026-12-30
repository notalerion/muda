// SPDX-License-Identifier: GPL-3.0-or-later
pragma ComponentBehavior: Bound

import QtQuick

Page {
    id: root

    readonly property var board: root.services?.layouts ?? null

    readonly property var lang: root.services?.timelang ?? null
    readonly property bool making: root.lang?.busy === "set-locale"
    // How the chosen regional format writes things
    readonly property var form: Qt.locale((root.lang?.formats ?? "C").split(/[.@]/)[0])
    readonly property date now: root.services?.clock?.date ?? new Date()

    Component.onCompleted: {
        root.board?.load();
        root.lang?.loadLanguages();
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
            // Ours: the same one, else the same language of another country, else as the system says
            const ours = (root.sys?.languages ?? []).map(l => l.value).filter(Boolean);
            const bare = id.split(/[.@]/)[0];
            root.sys?.setLanguage(ours.find(l => l === bare) ?? ours.find(l => l.split("_")[0] === bare.split("_")[0]) ?? "");
        });
    }

    Label {
        page: root
        width: root.width
        visible: root.lang?.localeService === false
        wrapMode: Text.Wrap
        bottomPadding: 12
        text: root.tr("Languages of programs can be changed here only with the language service of systemd, which does not answer.")
    }
    Card {
        page: root
        visible: Boolean(root.lang?.signInAgain)

        Label {
            page: root
            width: parent.width - again.width - 16
            wrapMode: Text.Wrap
            text: root.tr("Your programs use the new language and formats after you sign in again.")
        }
        PushButton {
            id: again

            anchors.right: parent.right
            page: root
            text: root.tr("Sign out")
            onClicked: root.services.session.logout()
        }
    }
    Heading {
        page: root
        topPadding: 0
        text: root.tr("Language")
    }
    PickRow {
        page: root
        visible: root.lang?.localeService !== false
        enabled: !root.making
        icon: "globe"
        title: root.tr("Windows display language")
        sub: root.tr("The desktop changes at once, programs after signing in again")
        choices: root.named(root.lang?.installed ?? [])
        value: root.lang?.locale.LANG ?? ""
        otherText: root.lang?.languageName(root.lang.locale.LANG ?? "C") ?? ""
        onPicked: v => root.speak(v)
    }
    // Without the service: the desktop alone
    ComboRow {
        page: root
        visible: root.lang?.localeService === false
        icon: "globe"
        title: root.tr("Windows display language")
        sub: root.tr("Settings and the desktop appear in this language")
        value: root.sys?.language ?? ""
        choices: root.sys?.languages ?? []
        onPicked: v => root.sys.setLanguage(v)
    }
    PickRow {
        page: root
        visible: (root.lang?.available.length ?? 0) > 0 && root.lang?.localeService !== false
        enabled: !root.making
        icon: "add"
        title: root.tr("Add a language")
        sub: root.making ? root.tr("Setting up the language. This can take a minute...") : root.tr("It is set up for programs and becomes the display language")
        verb: true
        otherText: root.tr("Add a language")
        choices: root.named(root.lang?.available.filter(l => !root.lang.installed.includes(l)) ?? [])
        onPicked: v => root.speak(v)
    }
    ErrorLabel {
        page: root
        width: root.width
        text: root.lang?.error ?? ""
    }

    Heading {
        page: root
        text: root.tr("Keyboards")
    }
    Repeater {
        model: root.board?.list ?? []

        LinkRow {
            id: layout

            required property var modelData
            required property int index

            page: root
            arrow: false
            icon: "keyboard"
            title: layout.modelData.name
            sub: layout.index === 0 ? root.tr("Used after sign-in") : layout.modelData.language
            onOpened: root.board.use(layout.index)

            Row {
                anchors.right: parent.right
                anchors.rightMargin: 16
                anchors.verticalCenter: parent.verticalCenter
                spacing: 8

                PushButton {
                    page: root
                    visible: layout.index > 0
                    text: root.tr("Use first")
                    onClicked: root.board.first(layout.index)
                }
                PushButton {
                    page: root
                    visible: (root.board?.list.length ?? 0) > 1
                    text: root.tr("Remove")
                    onClicked: root.board.remove(layout.index)
                }
            }
        }
    }
    LinkRow {
        page: root
        arrow: false
        icon: "add"
        enabled: !root.board?.full
        title: root.tr("Add a keyboard")
        sub: root.board?.full ? root.tr("Four is the most that can be used at the same time") : root.tr("Win + Space goes from one to the next")
        onOpened: adding.open()

        PushButton {
            page: root
            anchors.right: parent.right
            anchors.rightMargin: 16
            anchors.verticalCenter: parent.verticalCenter
            enabled: !root.board?.full
            text: root.tr("Add")
            onClicked: {
                if (enabled)
                    adding.open();
            }
        }
    }
    Label {
        page: root
        visible: Boolean(root.board?.error)
        text: root.board?.error ?? ""
    }

    Dialog {
        id: adding

        property var chosen: null

        page: root
        title: root.tr("Add a keyboard")
        accept: root.tr("Add")
        ready: adding.chosen !== null
        onOpened: {
            adding.chosen = null;
            wanted.text = "";
            wanted.input.forceActiveFocus();
        }
        onAccepted: root.board.add(adding.chosen.layout, adding.chosen.variant)

        SearchBox {
            id: wanted

            page: root
            width: parent.width
            hint: root.tr("Search a language or keyboard")
        }
        ListView {
            id: every

            width: parent.width
            height: 280
            clip: true
            boundsBehavior: Flickable.StopAtBounds
            model: adding.opened ? (root.board?.all ?? []).filter(l => `${l.name} ${l.layout}`.toLowerCase().includes(wanted.text.trim().toLowerCase())) : []

            delegate: Rectangle {
                id: row

                required property var modelData

                width: every.width
                height: 36
                radius: 4
                color: adding.chosen === row.modelData ? (root.kit?.cardPressed ?? "#18ffffff") : area.containsMouse ? (root.kit?.rowHover ?? "#0fffffff") : "transparent"

                Rectangle {
                    visible: adding.chosen === row.modelData
                    anchors.verticalCenter: parent.verticalCenter
                    width: 3
                    height: 16
                    radius: 1.5
                    color: root.kit?.accent ?? "#4cc2ff"
                }
                Label {
                    page: root
                    x: 12
                    width: parent.width - 24
                    anchors.verticalCenter: parent.verticalCenter
                    elide: Text.ElideRight
                    text: row.modelData.name
                }
                MouseArea {
                    id: area

                    anchors.fill: parent
                    hoverEnabled: true
                    onClicked: adding.chosen = row.modelData
                }
            }
        }
    }

    Heading {
        page: root
        text: root.tr("Region")
    }
    PickRow {
        page: root
        visible: root.lang?.localeService !== false
        enabled: !root.making
        icon: "globe"
        title: root.tr("Country or region")
        sub: root.tr("Paper size, measures, addresses and telephone numbers")
        choices: root.countries()
        value: root.lang?.country ?? ""
        otherText: root.lang?.countryName(root.lang.country) ?? ""
        onPicked: v => root.lang.setCountry(v)
    }
    PickRow {
        page: root
        visible: root.lang?.localeService !== false
        enabled: !root.making
        icon: "schedule"
        title: root.tr("Regional format")
        sub: root.tr("Programs write dates, times and numbers this way")
        choices: root.named([...new Set([...(root.lang?.installed ?? []), ...(root.lang?.available ?? [])])])
        value: root.lang?.formats ?? ""
        otherText: root.lang?.languageName(root.lang.formats) ?? ""
        onPicked: v => root.lang.setFormats(v)
    }
    Card {
        page: root

        Grid {
            width: parent.width
            columns: root.narrow ? 2 : 4
            rowSpacing: 12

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

                    width: parent.width / parent.columns
                    spacing: 2

                    Label {
                        page: root
                        width: parent.width - 8
                        soft: true
                        font.pixelSize: 12
                        text: sample.modelData[0]
                    }
                    Label {
                        page: root
                        width: parent.width - 8
                        wrapMode: Text.Wrap
                        text: sample.modelData[1]
                    }
                }
            }
        }
    }
    LinkRow {
        page: root
        arrow: false
        icon: "globe"
        title: root.tr("City")
        sub: root.tr("For the weather. Empty: found by itself")
        onOpened: city.input.forceActiveFocus()

        Field {
            id: city

            anchors.right: parent.right
            anchors.rightMargin: 16
            anchors.verticalCenter: parent.verticalCenter
            width: 240
            page: root
            text: root.sys?.city ?? ""
            input.onEditingFinished: root.sys?.setCity(text)
        }
    }
    Repeater {
        // Each: { key, icon, title, sub, value, choices }
        model: root.sys?.regionKeys ?? []

        ComboRow {
            id: unit

            required property string modelData
            readonly property var entry: root.sys.regionEntry(unit.modelData)

            page: root
            icon: unit.entry.icon
            title: unit.entry.title
            sub: unit.entry.sub
            value: unit.entry.value
            choices: unit.entry.choices
            onPicked: v => root.sys.setRegion(unit.modelData, v)
        }
    }
}
