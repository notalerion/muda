// SPDX-License-Identifier: GPL-3.0-or-later
// New: looked at Privacy > Diagnostics of Windows and the privacy page of Firefox, which list what is sent beside its switch
// Everything of Muda that asks the internet. tools/internet fails when an address stands in the code and not in `hosts` here.
pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Caelestia.I18n
import qs.services

Scope {
    id: root

    required property UpdatesService updates
    required property DiagnosticsService diagnostics
    required property TimeLanguageService timelang

    readonly property bool quiet: Internet.quiet
    property bool checkKnown: false
    property bool checkOn: false

    readonly property string title: Tr.tr("What asks the internet")
    readonly property string quietTitle: Tr.tr("Nothing by itself")
    readonly property string quietText: Tr.tr("Muda then asks only when you press something. Repairs for security do not come by themselves either: look in the updates now and then. The clock keeps its own switch below, turning it off asks for your password.")
    readonly property string restText: Tr.tr("Everybody who is asked sees your internet address. Your browser, the programs you install and the system below Muda ask for themselves, and are not in this list. Phones and computers near you are reached in your own network only.")

    // Asked at a moment nobody chose. `sends`: beside the internet address, which everybody sees who is asked
    readonly property var alone: [
        {
            id: "weather",
            name: Tr.tr("Weather and its place"),
            hosts: ["api.open-meteo.com", "geocoding-api.open-meteo.com", "ipwho.is", "nominatim.openstreetmap.org"],
            when: Tr.tr("Each hour, once something has shown the weather"),
            sends: Tr.tr("The place you typed. Without one, ipwho.is guesses the city from your internet address"),
            without: Tr.tr("No weather until you press for it")
        },
        {
            id: "updates",
            name: Tr.tr("Updates"),
            hosts: ["github.com", "archlinux.org", "aur.archlinux.org", "dl.flathub.org", "cdn.fwupd.org", "geo.mirror.pkgbuild.com", "fastly.mirror.pkgbuild.com", "mirror.rackspace.com", "registry.npmjs.org"],
            when: Tr.tr("Once a day, or as often as chosen in the updates"),
            sends: Tr.tr("The names of the programs you have from the AUR. The others get only the question for their lists"),
            without: Tr.tr("Repairs for security wait until you look for them")
        },
        {
            id: "reports",
            name: root.diagnostics.aloneTitle,
            hosts: ["ntfy.sh"],
            when: Tr.tr("When a part of Muda fails, and at most once a day after that"),
            sends: Tr.tr("What failed, the version, and the model of this computer. Every report can be read in the diagnostics"),
            without: Tr.tr("Nobody learns of the fault unless you report it")
        },
        {
            id: "zone",
            name: Tr.tr("Time zone by the place"),
            hosts: ["ipwho.is"],
            when: Tr.tr("When you join another network"),
            sends: Tr.tr("Nothing more"),
            without: Tr.tr("You choose the time zone yourself")
        },
        {
            id: "words",
            name: Tr.tr("Word lists for the spelling"),
            hosts: ["raw.githubusercontent.com"],
            when: Tr.tr("Once for each language you chose"),
            sends: Tr.tr("Which language it is"),
            without: Tr.tr("A new language has no spelling until you add it by hand")
        },
        {
            id: "covers",
            name: Tr.tr("Covers of music and films"),
            hosts: ["img.youtube.com"],
            when: Tr.tr("When something plays that names a picture in the internet"),
            sends: Tr.tr("The address of the picture, which the player gives. For YouTube, the number of the film"),
            without: Tr.tr("Music from the internet has no picture")
        },
        {
            id: "widgets",
            name: Tr.tr("Widgets with news, football, calendars and GitHub"),
            hosts: ["api.openligadb.de", "api.github.com"],
            when: Tr.tr("While such a widget is in sight. None is there unless you add it"),
            sends: Tr.tr("The league, the address or the name you gave the widget"),
            without: Tr.tr("These widgets stay as they were")
        },
        {
            id: "check",
            name: Tr.tr("Is there internet, or a page to sign in"),
            hosts: ["ping.archlinux.org"],
            when: Tr.tr("When you join a network, every few minutes, and every few seconds while it has no internet"),
            sends: Tr.tr("Nothing more"),
            without: Tr.tr("The sign-in page of a hotel or a train does not come by itself")
        },
        {
            id: "clock",
            name: Tr.tr("The right time"),
            hosts: ["2.arch.pool.ntp.org"],
            when: Tr.tr("Every few minutes to every half hour"),
            sends: Tr.tr("Nothing more"),
            without: Tr.tr("The clock drifts, and with a wrong one safe pages do not open")
        }
    ]

    // Only after a press
    readonly property var pressed: [
        {
            name: Tr.tr("Store"),
            hosts: ["dl.flathub.org", "aur.archlinux.org"],
            when: Tr.tr("When you open it, search or install"),
            sends: Tr.tr("What you search for in the AUR, and which program you look at")
        },
        {
            name: Tr.tr("Wallpapers and pointers"),
            hosts: ["github.com"],
            when: Tr.tr("When you open the wallpapers, or choose one or a pointer that is not here yet"),
            sends: Tr.tr("Which one you chose")
        },
        {
            name: Tr.tr("Rates of money"),
            hosts: ["www.ecb.europa.eu"],
            when: Tr.tr("When you open the currencies of the calculator. The sum is reckoned here"),
            sends: Tr.tr("Nothing more")
        },
        {
            name: Tr.tr("Words of songs"),
            hosts: ["lrclib.net", "music.163.com"],
            when: Tr.tr("When the page of the music is open while something plays"),
            sends: Tr.tr("Title, artist, album and length of the song")
        },
        {
            name: Tr.tr("Test of a tunnel, sign-in page of a network"),
            hosts: ["am.i.mullvad.net", "whoami.akamai.net", "neverssl.com", "ping.archlinux.org"],
            when: Tr.tr("When you press the test or the sign-in"),
            sends: Tr.tr("Nothing more")
        },
        {
            name: Tr.tr("Measure the line"),
            hosts: ["speed.cloudflare.com"],
            when: Tr.tr("When you press it in the repair of the network. It loads up to 25 MB"),
            sends: Tr.tr("Nothing more")
        },
        {
            name: Tr.tr("Report a problem"),
            hosts: ["ntfy.sh"],
            when: Tr.tr("When you press Send"),
            sends: Tr.tr("What you wrote, exactly as it is shown to you before")
        }
    ]

    readonly property var on: ({
            weather: Internet.chosen.weather,
            updates: root.updates.settings.autoMuda === true || root.updates.settings.every > 0,
            reports: root.diagnostics.sendsAlone,
            zone: root.timelang.autoZone,
            words: Internet.chosen.words,
            covers: Internet.chosen.covers,
            widgets: Internet.chosen.widgets,
            check: root.checkOn,
            clock: root.timelang.clock.auto === true
        })
    readonly property var there: ({
            updates: root.updates.ready,
            reports: root.diagnostics.available && root.diagnostics.aloneKnown,
            check: root.checkKnown,
            clock: root.timelang.clock.canAuto === true
        })

    function may(id: string): bool {
        return Internet.may(id);
    }

    function canChoose(id: string): bool {
        return root.there[id] !== false && (!root.quiet || id === "clock");
    }

    function about(entry: var): string {
        return [entry.when, Tr.tr("Sent: %1").arg(entry.sends), entry.without ? Tr.tr("Without it: %1").arg(entry.without) : "", Tr.tr("Asks: %1").arg(entry.hosts.join(", "))].filter(Boolean).join("\n");
    }

    function load(): void {
        root.updates.load();
        root.diagnostics.loadAlone();
        root.timelang.load();
        root.readCheck();
    }

    function setUpdates(on: bool): void {
        root.updates.set("autoMuda", on);
        if (!on)
            root.updates.set("every", 0);
    }

    function choose(id: string, on: bool): void {
        const own = {
            updates: root.setUpdates,
            reports: root.diagnostics.setSendsAlone,
            zone: root.timelang.setAutoZone,
            check: root.setCheck,
            clock: root.timelang.setAuto
        };
        const way = own[id];
        if (way)
            way(on);
        else
            Internet.choose(id, on);
    }

    function setQuiet(on: bool): void {
        if (on)
            Internet.choose("checkWas", root.checkOn);
        Internet.choose("quiet", on);
        if (root.checkKnown && (on ? root.checkOn : Internet.chosen.checkWas))
            root.setCheck(!on);
    }

    // https://networkmanager.dev/docs/api/latest/gdbus-org.freedesktop.NetworkManager.html, ConnectivityCheckEnabled
    readonly property var checkProperty: ["org.freedesktop.NetworkManager", "/org/freedesktop/NetworkManager", "org.freedesktop.NetworkManager", "ConnectivityCheckEnabled"]

    function setCheck(on: bool): void {
        bus.call(["--system", "set-property", ...root.checkProperty, "b", String(on)], root.readCheck);
    }

    function readCheck(): void {
        bus.call(["--system", "get-property", ...root.checkProperty], said => {
            root.checkKnown = /^b (true|false)/.test(said.text);
            root.checkOn = said.text.startsWith("b true");
        });
    }

    HelperProcess {
        id: bus

        script: "busctl"
        text: true
    }
}
