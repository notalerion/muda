import QtQuick
import QtQuick.Layouts
import Quickshell
import Caelestia.Config
import Caelestia.I18n
import Caelestia.Scheme
import qs.components
import qs.components.controls
import qs.services
import qs.modules.nexus
import qs.modules.nexus.common

PageBase {
    id: root

    // Temperature units (there must be one for each value of the TemperatureUnit enum)
    readonly property list<MenuItem> tempItems: [
        MenuItem {
            text: Tr.tr("Auto")
            value: TemperatureUnit.Auto
        },
        MenuItem {
            text: Tr.tr("°C")
            value: TemperatureUnit.Celsius
        },
        MenuItem {
            text: Tr.tr("°F")
            value: TemperatureUnit.Fahrenheit
        },
        MenuItem {
            text: Tr.tr("K")
            value: TemperatureUnit.Kelvin
        }
    ]

    // Data size units (there must be one for each value of the DataUnit enum)
    readonly property list<MenuItem> dataItems: [
        MenuItem {
            text: Tr.tr("Binary (KiB, MiB)")
            value: DataUnit.Binary
        },
        MenuItem {
            text: Tr.tr("Decimal (KB, MB)")
            value: DataUnit.Decimal
        }
    ]

    // Clock formats (there must be one for each value of the ClockFormat enum)
    readonly property list<MenuItem> clockItems: [
        MenuItem {
            text: Tr.tr("Auto")
            value: ClockFormat.Auto
        },
        MenuItem {
            text: Tr.tr("12-hour")
            value: ClockFormat.TwelveHour
        },
        MenuItem {
            text: Tr.tr("24-hour")
            value: ClockFormat.TwentyFourHour
        }
    ]

    readonly property var board: SettingsKit.services?.layouts ?? null
    property string wantedLayout: ""
    readonly property var foundLayouts: root.wantedLayout.length < 2 || root.board?.full ? [] : (root.board?.all ?? []).filter(l => `${l.name} ${l.layout}`.toLowerCase().includes(root.wantedLayout)).slice(0, 6)

    // Languages and formats of the programs; the shell has its own language
    readonly property var lang: SettingsKit.services?.timelang ?? null
    readonly property bool canSpeak: Boolean(root.lang?.localeService) && root.lang?.busy !== "set-locale"
    readonly property var form: Qt.locale((root.lang?.formats ?? "C").split(/[.@]/)[0])
    readonly property var everyLocale: [...new Set([...(root.lang?.installed ?? []), ...(root.lang?.available ?? [])])]
    readonly property var countries: {
        // One entry for each, in the language of the user where the country has it
        const best = {};
        const mine = String(root.lang?.locale.LANG ?? "").split("_")[0];
        for (const l of root.everyLocale) {
            const land = l.slice(l.indexOf("_") + 1, l.indexOf("_") + 3);
            if (!best[land] || (l.split("_")[0] === mine && best[land].split("_")[0] !== mine))
                best[land] = l;
        }
        return Object.values(best).map(l => ({ text: root.lang.countryName(l), value: l })).sort((a, b) => a.text.localeCompare(b.text));
    }

    function named(ids: var): var {
        return ids.map(l => ({ text: root.lang.languageName(l), value: l })).sort((a, b) => a.text.localeCompare(b.text));
    }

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

        // Language
        SectionHeader {
            first: true
            text: Tr.tr("Language")
        }

        SelectRow {
            first: true
            label: Tr.tr("UI language")
            subtext: Tr.tr("The language used in the shell UI")
            active: menuItems.find(i => i.modelData === Tr.language) ?? autoLang
            onSelected: item => {
                Tr.language = item.modelData ?? ""; // qmllint disable missing-property
            }

            menuItems: [autoLang, ...langItems.instances]

            MenuItem {
                id: autoLang

                text: Tr.tr("Auto")
            }

            Variants {
                id: langItems

                model: Tr.supportedLanguages

                MenuItem {
                    required property string modelData

                    text: {
                        const locale = Qt.locale(modelData);
                        return locale.name === "C" ? modelData : locale.nativeLanguageName || locale.name;
                    }
                }
            }
        }

        PickRow {
            page: root
            enabled: root.canSpeak
            icon: "translate"
            label: Tr.tr("Language of programs")
            choices: root.named(root.lang?.installed ?? [])
            value: root.lang?.locale.LANG ?? ""
            fallbackText: root.lang?.languageName(root.lang.locale.LANG ?? "C") ?? ""
            onPicked: value => root.lang.setLanguage(value, null)
        }

        PickRow {
            last: true
            page: root
            enabled: root.canSpeak && root.lang.available.length > 0
            icon: "add"
            label: Tr.tr("Add a language")
            fallbackText: root.lang?.busy === "set-locale" ? Tr.tr("Setting up the language. This can take a minute...") : Tr.tr("It is set up and becomes the language of programs")
            choices: root.named((root.lang?.available ?? []).filter(l => !root.lang.installed.includes(l)))
            onPicked: value => root.lang.setLanguage(value, null)
        }

        NoteText {
            text: root.lang?.localeService === false ? Tr.tr("The language of programs can be changed here only with the language service of systemd, which does not answer.") : root.lang?.signInAgain ? Tr.tr("Your programs use the new language and formats after you sign in again.") : ""
        }

        NoteText {
            bad: true
            text: root.lang?.error ?? ""
        }

        // Region
        SectionHeader {
            text: Tr.tr("Region")
        }

        PickRow {
            first: true
            page: root
            enabled: root.canSpeak
            icon: "public"
            label: Tr.tr("Country")
            choices: root.countries
            value: root.lang?.country ?? ""
            fallbackText: root.lang?.countryName(root.lang.country) ?? ""
            onPicked: value => root.lang.setCountry(value)
        }

        PickRow {
            page: root
            enabled: root.canSpeak
            icon: "calendar_month"
            label: Tr.tr("Format of dates and numbers")
            choices: root.named(root.everyLocale)
            value: root.lang?.formats ?? ""
            fallbackText: root.lang?.languageName(root.lang.formats) ?? ""
            onPicked: value => root.lang.setFormats(value)
        }

        InfoRow {
            label: Tr.tr("Date and time")
            value: Time.date.toLocaleString(root.form, Locale.ShortFormat)
        }

        InfoRow {
            last: true
            label: Tr.tr("Number and currency")
            value: `${(1234567.89).toLocaleString(root.form, "f", 2)}   ${(1234.5).toLocaleCurrencyString(root.form)}`
        }

        // Keyboards: a click on one takes it away, typing finds others
        SectionHeader {
            text: Tr.tr("Keyboards")
        }

        Repeater {
            model: root.board?.list ?? []

            RowButton {
                id: layout

                required property var modelData
                required property int index

                first: layout.index === 0
                icon: "keyboard"
                text: `${layout.modelData.mark}  ${layout.modelData.name}`
                subtext: layout.index === 0 ? Tr.tr("Used after sign-in. Super + Space goes to the next one") : Tr.tr("Click to remove")
                trailingIcon: layout.index === 0 ? "" : "delete"
                onClicked: {
                    if (layout.index > 0)
                        root.board.remove(layout.index);
                }
            }
        }

        TextFieldRow {
            first: (root.board?.list.length ?? 0) === 0
            last: root.foundLayouts.length === 0
            label: Tr.tr("Add a keyboard")
            subtext: root.board?.full ? Tr.tr("Four is the most that can be used at the same time") : Tr.tr("Type a language or country")
            onValueEdited: value => root.wantedLayout = value.trim().toLowerCase()
        }

        Repeater {
            model: root.foundLayouts

            RowButton {
                id: found

                required property var modelData
                required property int index

                last: found.index === root.foundLayouts.length - 1
                icon: "add"
                text: found.modelData.name
                trailingIcon: ""
                onClicked: root.board.add(found.modelData.layout, found.modelData.variant)
            }
        }

        SectionHeader {
            text: Tr.tr("Shortcuts")
        }

        RowButton {
            first: true
            last: true
            icon: "keyboard_command_key"
            text: Tr.tr("Keyboard shortcuts")
            subtext: Tr.tr("See all of them and change them: Super + Shift + /")
            trailingIcon: "open_in_new"
            onClicked: SettingsKit.services?.shortcuts.show()
        }

        // Weather
        SectionHeader {
            text: Tr.tr("Weather")
        }

        // Placeholder until the map-based location picker lands
        ConnectedRect {
            Layout.fillWidth: true
            first: true
            last: true
            implicitHeight: comingSoon.implicitHeight + Tokens.padding.extraLarge * 2

            ColumnLayout {
                id: comingSoon

                anchors.centerIn: parent
                width: parent.width - Tokens.padding.largeIncreased * 2
                spacing: Tokens.padding.extraSmall

                MaterialIcon {
                    Layout.alignment: Qt.AlignHCenter
                    text: "map"
                    color: Colours.palette.outlineVariant
                    fontStyle: Tokens.font.icon.extraLarge
                }

                StyledText {
                    Layout.alignment: Qt.AlignHCenter
                    text: Tr.tr("Location picker coming soon")
                    color: Colours.palette.outlineVariant
                    font: Tokens.font.title.small
                }

                StyledText {
                    Layout.fillWidth: true
                    horizontalAlignment: Text.AlignHCenter
                    wrapMode: Text.WordWrap
                    text: Tr.tr("Choose your weather location on a map in a future update")
                    color: Colours.palette.outlineVariant
                    font: Tokens.font.body.small
                }
            }
        }

        // Units
        SectionHeader {
            text: Tr.tr("Units")
        }

        SelectRow {
            first: true
            label: Tr.tr("Temperature")
            subtext: Tr.tr("Units for weather temperatures")
            menuItems: root.tempItems
            active: root.tempItems.find(i => i.value === GlobalConfig.services.weatherUnits)
            onSelected: item => GlobalConfig.services.weatherUnits = item.value
        }

        SelectRow {
            label: Tr.tr("System temperatures")
            subtext: Tr.tr("Units for CPU and GPU temperatures")
            menuItems: root.tempItems
            active: root.tempItems.find(i => i.value === GlobalConfig.services.sensorUnits)
            onSelected: item => GlobalConfig.services.sensorUnits = item.value
        }

        SelectRow {
            last: true
            label: Tr.tr("Data sizes")
            subtext: Tr.tr("Units for data sizes and network speeds")
            menuItems: root.dataItems
            active: root.dataItems.find(i => i.value === GlobalConfig.services.dataUnits)
            onSelected: item => GlobalConfig.services.dataUnits = item.value
        }

        // Time & date
        SectionHeader {
            text: Tr.tr("Time & date")
        }

        NavRow {
            first: true
            icon: "schedule"
            text: Tr.tr("Date & time")
            subtext: Tr.tr("Time zone, setting the clock, other places")
            onClicked: root.nState.openSubPage(1)
        }

        SelectRow {
            last: true
            label: Tr.tr("Clock format")
            subtext: Tr.tr("How times are shown across the shell")
            menuOnTop: true
            menuItems: root.clockItems
            active: root.clockItems.find(i => i.value === GlobalConfig.services.clockFormat)
            onSelected: item => GlobalConfig.services.clockFormat = item.value
        }
    }
}
