// SPDX-License-Identifier: GPL-3.0-or-later
// New: the words were in care.qml, as a function for each; looked at store/StoreWords, which knows other states
// What modules/care/*.py report, in words: a step of a search, a repair, a problem. %1 is the detail they gave
import QtQuick
import Caelestia.I18n

QtObject {
    id: root

    // { area: { step: [title, when good, when not, without a detail, when repaired] } }
    readonly property var steps: ({
        sound: {
            card: [Tr.tr("Sound card"), Tr.tr("Found"), Tr.tr("The system sees none. Often the package sof-firmware is missing, or it is switched off in the BIOS")],
            server: [Tr.tr("Sound service"), Tr.tr("Runs"), Tr.tr("Does not run: %1"), "", Tr.tr("Started the sound service again.")],
            output: [Tr.tr("Speakers or headphones"), Tr.tr("Found"), Tr.tr("No device to play on. Check the cable, or the profile of the card in Sound")],
            plugged: [Tr.tr("Chosen output"), "%1", Tr.tr("Nothing is plugged into it. %1 is there"), Tr.tr("Nothing is plugged into it"), Tr.tr("Now plays on %1.")],
            muted: [Tr.tr("Mute"), Tr.tr("Off"), Tr.tr("%1 is muted"), "", Tr.tr("Switched mute off.")],
            quiet: [Tr.tr("Volume"), "%1", Tr.tr("Almost zero: %1"), "", Tr.tr("Set the volume to 40 %.")],
            programs: [Tr.tr("Volume of each program"), Tr.tr("None is muted"), Tr.tr("Muted: %1"), "", Tr.tr("Made the muted programs loud again.")],
            elsewhere: [Tr.tr("Where programs play"), Tr.tr("On the chosen output"), Tr.tr("On another output: %1")],
            microphone: [Tr.tr("Microphone"), "%1", Tr.tr("%1 is muted"), "", Tr.tr("Switched the microphone on.")]
        },
        network: {
            service: [Tr.tr("Network service"), Tr.tr("Runs"), Tr.tr("NetworkManager does not run"), "", Tr.tr("Started the network service again.")],
            card: [Tr.tr("Network card"), Tr.tr("Found"), Tr.tr("The system sees none. Its driver or firmware may be missing")],
            switched: [Tr.tr("Network"), Tr.tr("On"), Tr.tr("Switched off as a whole"), "", Tr.tr("Switched the network on.")],
            "switch": [Tr.tr("Switch on the computer"), Tr.tr("On"), Tr.tr("Wi-Fi is off by a switch or a key of the computer")],
            wifi: [Tr.tr("Wi-Fi"), Tr.tr("On"), Tr.tr("Switched off"), "", Tr.tr("Switched Wi-Fi on.")],
            connected: [Tr.tr("Connection"), "%1", Tr.tr("Not connected. If it does not come back, choose the network and check its password"), "", Tr.tr("Connected again.")],
            address: [Tr.tr("Address"), Tr.tr("Got one from the router"), Tr.tr("The router gave no address")],
            portal: [Tr.tr("Sign-in page"), "", Tr.tr("This network wants you to sign in: open any page in the browser")],
            router: [Tr.tr("Router"), Tr.tr("Answers"), Tr.tr("%1 does not answer. Switch it off and on")],
            internet: [Tr.tr("Internet"), Tr.tr("Works"), Tr.tr("The network works up to the router, not beyond. Look at the router or ask your provider")],
            names: [Tr.tr("Names of pages (DNS)"), Tr.tr("Are found"), Tr.tr("Are not found, so pages do not open"), "", Tr.tr("Emptied the list of names and asked again.")],
            clock: [Tr.tr("Clock"), Tr.tr("Right"), Tr.tr("Does not set itself. With a wrong time secure pages fail"), "", Tr.tr("The clock sets itself now.")],
            signal: [Tr.tr("Strength of the Wi-Fi"), "%1", Tr.tr("Weak: %1. Go nearer to the router, or take a cable")],
            band: [Tr.tr("Band of the Wi-Fi"), "", Tr.tr("This network is here on a fast band too, but the computer is on the slow one"), "", Tr.tr("Joined the fast band of the same network.")],
            loads: [Tr.tr("What this computer loads"), Tr.tr("Hardly anything now"), Tr.tr("It is loading now, that slows everything else: %1")],
            sends: [Tr.tr("What this computer sends"), Tr.tr("Hardly anything now"), Tr.tr("It is sending now, that slows everything else: %1")],
            way: [Tr.tr("Way to the router"), Tr.tr("Quick: %1"), Tr.tr("The router answers late or not each time: %1. The Wi-Fi is disturbed, or the cable or the router has a fault")],
            vpn: [Tr.tr("VPN"), "", Tr.tr("Everything goes through %1. If pages come slowly, it is the VPN or the line: measure, switch the VPN off for a moment, and measure again")],
            line: [Tr.tr("Line of the provider"), "", Tr.tr("From here to the router all is well (%1). If pages come slowly, it is the line: ask your provider"), Tr.tr("Nothing here slows it down, but the router does not say how quick the way to it is. If pages come slowly, it is the router or the line")]
        },
        bluetooth: {
            card: [Tr.tr("Bluetooth adapter"), Tr.tr("Found"), Tr.tr("The system sees none")],
            "switch": [Tr.tr("Switch on the computer"), Tr.tr("On"), Tr.tr("Bluetooth is off by a switch or a key of the computer")],
            service: [Tr.tr("Bluetooth service"), Tr.tr("Runs"), Tr.tr("Does not run"), "", Tr.tr("Started the Bluetooth service.")],
            power: [Tr.tr("Bluetooth"), Tr.tr("On"), Tr.tr("Switched off"), "", Tr.tr("Switched Bluetooth on.")],
            paired: [Tr.tr("Known devices"), Tr.tr("Found"), Tr.tr("None yet. Put the device in pairing mode and add it")],
            connected: [Tr.tr("Connection"), "%1", Tr.tr("Not connected: %1. Switch the device on and keep it near"), "", Tr.tr("Connected %1.")]
        },
        printer: {
            service: [Tr.tr("Print service"), Tr.tr("Runs"), Tr.tr("Does not run"), "", Tr.tr("Started the print service.")],
            printer: [Tr.tr("Printer"), Tr.tr("Set up"), Tr.tr("None is set up. Add it first")],
            paused: [Tr.tr("Paused"), Tr.tr("No"), Tr.tr("The system stopped it after an error: %1"), "", Tr.tr("The printer goes on printing.")],
            refuses: [Tr.tr("New documents"), Tr.tr("Are taken"), Tr.tr("Are refused: %1"), "", Tr.tr("The printer takes documents again.")],
            away: [Tr.tr("Switched on and reachable"), Tr.tr("Yes"), Tr.tr("%1 does not answer. Look at power, paper and cable or Wi-Fi")],
            jobs: [Tr.tr("Waiting documents"), Tr.tr("None"), Tr.tr("%1 wait. If the first is stuck, remove it from the queue")]
        },
        screen: {
            unused: [Tr.tr("Connected screens"), Tr.tr("All in use"), Tr.tr("Plugged in but not used: %1. Switch it on in Display")],
            rate: [Tr.tr("Refresh rate"), Tr.tr("The best it can"), Tr.tr("It can be smoother: %1")],
            dark: [Tr.tr("Brightness"), Tr.tr("Fine"), Tr.tr("Almost zero"), "", Tr.tr("Set the brightness to 50 %.")],
            driver: [Tr.tr("Driver of the graphics chip"), "%1", Tr.tr("None: the processor draws everything, which is slow")]
        },
        updates: {
            lock: [Tr.tr("Lock"), Tr.tr("Free"), Tr.tr("An update was cut off and left its lock behind"), "", Tr.tr("Removed the lock that was left behind.")],
            running: [Tr.tr("Lock"), "", Tr.tr("Another program is updating or installing now. Wait for it")],
            room: [Tr.tr("Room on the disk"), "%1", Tr.tr("Only %1 free. Clean up first")],
            boot: [Tr.tr("Room for the kernel (/boot)"), "%1", Tr.tr("Only %1 free. Remove a kernel you do not use")],
            mirrors: [Tr.tr("List of servers"), Tr.tr("Found"), Tr.tr("/etc/pacman.d/mirrorlist names no server")],
            mirror: [Tr.tr("First server"), Tr.tr("%1 answers"), Tr.tr("%1 does not answer. Another one may")],
            keys: [Tr.tr("Keys of the packages"), Tr.tr("Found"), Tr.tr("Missing, so every package is refused"), "", Tr.tr("Set the keys of the packages up again.")],
            restart: [Tr.tr("Restart"), Tr.tr("Not needed"), Tr.tr("The kernel was updated: restart, or new devices do not work")]
        },
        slow: {
            processor: [Tr.tr("Processor"), "%1", Tr.tr("%1 takes much of it"), Tr.tr("Rests")],
            memory: [Tr.tr("Memory"), Tr.tr("%1 free"), Tr.tr("Almost full. Most is used by %1")],
            swap: [Tr.tr("Swap"), Tr.tr("There or not needed"), Tr.tr("None: when the memory is full, programs are closed")],
            disk: [Tr.tr("Room on the disk"), Tr.tr("%1 free"), Tr.tr("Only %1 free. Clean up")],
            saving: [Tr.tr("Power mode"), Tr.tr("Not limited"), Tr.tr("Power saver holds the computer back"), "", Tr.tr("Switched the power mode to balanced.")],
            heat: [Tr.tr("Heat"), "%1", Tr.tr("%1: very hot")],
            health: [Tr.tr("Health of the disks"), Tr.tr("Good"), Tr.tr("%1 reports faults. Make a backup now")],
            trim: [Tr.tr("Care of the SSD (TRIM)"), Tr.tr("Once a week"), Tr.tr("Off: the disk gets slower with time"), "", Tr.tr("The SSD is looked after once a week now.")],
            failed: [Tr.tr("Services"), Tr.tr("All run"), Tr.tr("Stopped with an error: %1")]
        }
    })
    // Repairs that no step is named after
    readonly property var repairs: ({
        "network.again": Tr.tr("Closed the connection and made it again."),
        "network.awake": Tr.tr("The Wi-Fi card stays awake in this network. To take it back: Settings, Network, this network, Compatibility, \"Keep the card awake\"."),
        "slow.waiting": Tr.tr("The sign-in screen no longer waits for the network.")
    })
    // Steps whose sentence is made of several numbers
    readonly property var measures: ({
        start: { title: Tr.tr("Start of the computer"), sub: root.start },
        held: { title: Tr.tr("Speed of the processor"), sub: root.held },
        drops: { title: Tr.tr("Wi-Fi that comes and goes"), sub: root.drops }
    })
    // A press at a step that repairs nothing
    readonly property var acts: ({
        tasks: Tr.tr("Task Manager"),
        measure: Tr.tr("Measure the line")
    })
    readonly property var problems: ({
        restic: Tr.tr("Backups need the package restic, which is not installed."),
        rclone: Tr.tr("Shared folders need the package rclone, which is not installed."),
        none: Tr.tr("Choose a place first."),
        away: Tr.tr("The backup place is not there. Plug the disk in or open the folder; it goes on by itself."),
        gone: Tr.tr("There is no backup at that place any more."),
        reach: Tr.tr("The other computer does not answer."),
        ssh: Tr.tr("The server does not know this computer. Once, in a terminal: ssh-copy-id USER@SERVER"),
        hostkey: Tr.tr("The server is not the one it was before. If that is right, remove its old key with ssh-keygen -R SERVER"),
        password: Tr.tr("That is not the password of this backup."),
        secret: Tr.tr("The password is not known here any more. Set the place up again with it."),
        short: Tr.tr("At least 8 characters."),
        address: Tr.tr("This address is not right."),
        write: Tr.tr("Nothing can be written there."),
        full: Tr.tr("The backup place is full."),
        locked: Tr.tr("Another backup is running there."),
        busy: Tr.tr("It is already running."),
        folders: Tr.tr("None of the chosen folders is there."),
        unreadable: Tr.tr("A file could not be read back."),
        different: Tr.tr("A file that was read back is not the same."),
        notthere: Tr.tr("It is not in this copy."),
        newer: Tr.tr("The settings were written by a newer version."),
        nofolder: Tr.tr("There is no such folder."),
        value: Tr.tr("That is not possible here."),
        failed: Tr.tr("It did not work, and it did not say why."),
        stopped: ""
    })

    // What the last start waited for longest: %1 is all of it, %2 this part, %3 a name
    readonly property var waits: ({
        firmware: Tr.tr("The last start took %1 s, %2 of them in the firmware of the computer (BIOS), before the system"),
        kernel: Tr.tr("The last start took %1 s, %2 of them until the disk was found and open"),
        system: Tr.tr("The last start took %1 s, %2 of them until the sign-in screen"),
        desktop: Tr.tr("The last start took %1 s, %2 of them between the sign-in and the desktop"),
        network: Tr.tr("The last start took %1 s, %2 of them waited for the network"),
        drive: Tr.tr("The last start took %1 s, %2 of them waited for the network drive %3"),
        disk: Tr.tr("The last start took %1 s, %2 of them waited for the disk %3"),
        check: Tr.tr("The last start took %1 s, %2 of them for checking a disk"),
        unit: Tr.tr("The last start took %1 s, %2 of them for %3")
    })

    function start(said: var): string {
        const parts = [said.took, said.part, said.name];
        const took = (root.waits[said.who] ?? root.waits.system).replace(/%([123])/g, (_, n) => parts[n - 1]);
        return said.before === 0 ? took : `${took}. ${Tr.tr("Usual here: %1 s").arg(said.before)}`;
    }

    // Why a Wi-Fi was lost again and again, and what one can do
    readonly property var losses: ({
        far: Tr.tr("Its signal was too weak: go nearer to the router, or take a cable"),
        sent: Tr.tr("The router sent this computer away: switch the router off and on, and look whether there is an update for it"),
        asleep: Tr.tr("The signal is good, so it is likely that the Wi-Fi card saves power at the wrong moment. Repair keeps it awake in this network and connects again; that uses a little more battery"),
        unknown: Tr.tr("The reason is not known. If other devices lose it too, it is the router")
    })

    function drops(said: var): string {
        if (said.why === "closed")
            return Tr.tr("Not known: only an administrator may read when it was lost");
        if (said.why === "jumps")
            return Tr.trN("It went to and fro between two boxes or bands %n time in the last 24 hours, and each change can interrupt a call. Go nearer to one of them", "It went to and fro between two boxes or bands %n times in the last 24 hours, and each change can interrupt a call. Go nearer to one of them", said.count);
        if (said.count === 0)
            return Tr.tr("Not lost in the last 24 hours");
        const often = Tr.trN("Lost %n time in the last 24 hours, and back by itself", "Lost %n times in the last 24 hours, and back by itself", said.count);
        return said.why === "" ? often : `${often}. ${root.losses[said.why] ?? root.losses.unknown}`;
    }

    function minutes(seconds: real): int {
        return Math.round(seconds / 60);
    }

    function held(said: var): string {
        const since = root.minutes(said.since ?? 0);
        const before = since > 0 ? ` ${Tr.trN("It did for %n minute since the computer was started.", "It did for %n minutes since the computer was started.", since)}` : "";
        if (said.state === "good")
            return `${Tr.tr("Heat does not hold it back now.")}${before}`;
        return `${Tr.tr("The processor holds back because it is hot: %1 % of the time while Muda looked.").replace("%1", said.share)}${before} ${Tr.tr("Keep the openings free, put the computer on something hard, or choose a quieter power mode.")}`;
    }

    function filled(text: string, detail: string): string {
        return text.replace("%1", () => detail);
    }

    function step(area: string, said: var): var {
        const own = root.measures[said.id];
        if (own)
            return { title: own.title, sub: own.sub(said), button: root.acts[said.act] ?? "" };
        const [title, good, bad, bare] = said.id === "tool" ? [Tr.tr("The program for it"), "", Tr.tr("Needs the package %1, which is not installed")] : root.steps[area]?.[said.id] ?? [said.id, "%1", "%1"];
        const sub = root.filled(said.detail === "" && bare ? bare : said.state === "good" ? good : bad, said.detail);
        return { title, sub: said.act === "measure" ? `${sub}. ${root.cost(said.costs)}` : sub, button: root.acts[said.act] ?? (said.state === "note" && said.fix !== "" ? Tr.tr("Repair") : "") };
    }

    function cost(counts: bool): string {
        return counts ? Tr.tr("This connection counts what it loads: measuring takes up to 25 MB of it") : Tr.tr("Measuring loads up to 25 MB from speed.cloudflare.com");
    }

    function measured(said: var): string {
        return said.ok ? Tr.tr("The line brings %1. Compare it with what your provider promises.").arg(said.detail) : Tr.tr("The line could not be measured: the server did not answer.");
    }

    function repair(area: string, said: var, title: string): string {
        return said.ok ? root.filled(root.steps[area]?.[said.did]?.[4] ?? root.repairs[`${area}.${said.did}`] ?? said.did, said.detail) : Tr.tr("%1: could not be repaired.").arg(title);
    }

    // A word of theirs, or the text of a program
    function problem(word: string): string {
        return root.problems[word] ?? word;
    }
}
