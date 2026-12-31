// SPDX-License-Identifier: GPL-3.0-or-later
// New: the words were in care.qml, as a function for each; looked at store/StoreWords, which knows other states
// What modules/care/*.py report, in words: a step of a search, a repair, a problem. %1 is the detail they gave
import QtQuick
import Caelestia.I18n

QtObject {
    id: root

    // { area: { step: [title, when good, when not, without a detail] } }
    readonly property var steps: ({
        sound: {
            card: [Tr.tr("Sound card"), Tr.tr("Found"), Tr.tr("The system sees none. Often the package sof-firmware is missing, or it is switched off in the BIOS")],
            server: [Tr.tr("Sound service"), Tr.tr("Runs"), Tr.tr("Does not run: %1")],
            output: [Tr.tr("Speakers or headphones"), Tr.tr("Found"), Tr.tr("No device to play on. Check the cable, or the profile of the card in Sound")],
            plugged: [Tr.tr("Chosen output"), "%1", Tr.tr("Nothing is plugged into it. %1 is there"), Tr.tr("Nothing is plugged into it")],
            muted: [Tr.tr("Mute"), Tr.tr("Off"), Tr.tr("%1 is muted")],
            quiet: [Tr.tr("Volume"), "%1", Tr.tr("Almost zero: %1")],
            programs: [Tr.tr("Volume of each program"), Tr.tr("None is muted"), Tr.tr("Muted: %1")],
            microphone: [Tr.tr("Microphone"), "%1", Tr.tr("%1 is muted")]
        },
        network: {
            service: [Tr.tr("Network service"), Tr.tr("Runs"), Tr.tr("NetworkManager does not run")],
            card: [Tr.tr("Network card"), Tr.tr("Found"), Tr.tr("The system sees none. Its driver or firmware may be missing")],
            switched: [Tr.tr("Network"), Tr.tr("On"), Tr.tr("Switched off as a whole")],
            "switch": [Tr.tr("Switch on the computer"), Tr.tr("On"), Tr.tr("Wi-Fi is off by a switch or a key of the computer")],
            wifi: [Tr.tr("Wi-Fi"), Tr.tr("On"), Tr.tr("Switched off")],
            connected: [Tr.tr("Connection"), "%1", Tr.tr("Not connected. If it does not come back, choose the network and check its password")],
            address: [Tr.tr("Address"), Tr.tr("Got one from the router"), Tr.tr("The router gave no address")],
            portal: [Tr.tr("Sign-in page"), "", Tr.tr("This network wants you to sign in: open any page in the browser")],
            router: [Tr.tr("Router"), Tr.tr("Answers"), Tr.tr("%1 does not answer. Switch it off and on")],
            internet: [Tr.tr("Internet"), Tr.tr("Works"), Tr.tr("The network works up to the router, not beyond. Look at the router or ask your provider")],
            names: [Tr.tr("Names of pages (DNS)"), Tr.tr("Are found"), Tr.tr("Are not found, so pages do not open")],
            clock: [Tr.tr("Clock"), Tr.tr("Right"), Tr.tr("Does not set itself. With a wrong time secure pages fail")]
        },
        bluetooth: {
            card: [Tr.tr("Bluetooth adapter"), Tr.tr("Found"), Tr.tr("The system sees none")],
            "switch": [Tr.tr("Switch on the computer"), Tr.tr("On"), Tr.tr("Bluetooth is off by a switch or a key of the computer")],
            service: [Tr.tr("Bluetooth service"), Tr.tr("Runs"), Tr.tr("Does not run")],
            power: [Tr.tr("Bluetooth"), Tr.tr("On"), Tr.tr("Switched off")],
            paired: [Tr.tr("Known devices"), Tr.tr("Found"), Tr.tr("None yet. Put the device in pairing mode and add it")],
            connected: [Tr.tr("Connection"), "%1", Tr.tr("Not connected: %1. Switch the device on and keep it near")]
        },
        printer: {
            service: [Tr.tr("Print service"), Tr.tr("Runs"), Tr.tr("Does not run")],
            printer: [Tr.tr("Printer"), Tr.tr("Set up"), Tr.tr("None is set up. Add it first")],
            paused: [Tr.tr("Paused"), Tr.tr("No"), Tr.tr("The system stopped it after an error: %1")],
            refuses: [Tr.tr("New documents"), Tr.tr("Are taken"), Tr.tr("Are refused: %1")],
            away: [Tr.tr("Switched on and reachable"), Tr.tr("Yes"), Tr.tr("%1 does not answer. Look at power, paper and cable or Wi-Fi")],
            jobs: [Tr.tr("Waiting documents"), Tr.tr("None"), Tr.tr("%1 wait. If the first is stuck, remove it from the queue")]
        },
        screen: {
            unused: [Tr.tr("Connected screens"), Tr.tr("All in use"), Tr.tr("Plugged in but not used: %1. Switch it on in Display")],
            rate: [Tr.tr("Refresh rate"), Tr.tr("The best it can"), Tr.tr("It can be smoother: %1")],
            dark: [Tr.tr("Brightness"), Tr.tr("Fine"), Tr.tr("Almost zero")],
            driver: [Tr.tr("Driver of the graphics chip"), "%1", Tr.tr("None: the processor draws everything, which is slow")]
        },
        updates: {
            lock: [Tr.tr("Lock"), Tr.tr("Free"), Tr.tr("An update was cut off and left its lock behind")],
            running: [Tr.tr("Lock"), "", Tr.tr("Another program is updating or installing now. Wait for it")],
            room: [Tr.tr("Room on the disk"), "%1", Tr.tr("Only %1 free. Clean up first")],
            boot: [Tr.tr("Room for the kernel (/boot)"), "%1", Tr.tr("Only %1 free. Remove a kernel you do not use")],
            mirrors: [Tr.tr("List of servers"), Tr.tr("Found"), Tr.tr("/etc/pacman.d/mirrorlist names no server")],
            mirror: [Tr.tr("First server"), Tr.tr("%1 answers"), Tr.tr("%1 does not answer. Another one may")],
            keys: [Tr.tr("Keys of the packages"), Tr.tr("Found"), Tr.tr("Missing, so every package is refused")],
            restart: [Tr.tr("Restart"), Tr.tr("Not needed"), Tr.tr("The kernel was updated: restart, or new devices do not work")]
        },
        slow: {
            processor: [Tr.tr("Processor"), "%1", Tr.tr("%1 takes much of it"), Tr.tr("Rests")],
            memory: [Tr.tr("Memory"), Tr.tr("%1 free"), Tr.tr("Almost full. Most is used by %1")],
            swap: [Tr.tr("Swap"), Tr.tr("There or not needed"), Tr.tr("None: when the memory is full, programs are closed")],
            disk: [Tr.tr("Room on the disk"), Tr.tr("%1 free"), Tr.tr("Only %1 free. Clean up")],
            saving: [Tr.tr("Power mode"), Tr.tr("Not limited"), Tr.tr("Power saver holds the computer back")],
            heat: [Tr.tr("Heat"), "%1", Tr.tr("%1: it slows itself down. Clean the fans and let air in")],
            health: [Tr.tr("Health of the disks"), Tr.tr("Good"), Tr.tr("%1 reports faults. Make a backup now")],
            trim: [Tr.tr("Care of the SSD (TRIM)"), Tr.tr("Once a week"), Tr.tr("Off: the disk gets slower with time")],
            failed: [Tr.tr("Services"), Tr.tr("All run"), Tr.tr("Stopped with an error: %1")]
        }
    })
    readonly property var repairs: ({
        "sound.server": Tr.tr("Started the sound service again."),
        "sound.plugged": Tr.tr("Now plays on %1."),
        "sound.muted": Tr.tr("Switched mute off."),
        "sound.quiet": Tr.tr("Set the volume to 40 %."),
        "sound.programs": Tr.tr("Made the muted programs loud again."),
        "sound.microphone": Tr.tr("Switched the microphone on."),
        "network.service": Tr.tr("Started the network service again."),
        "network.switched": Tr.tr("Switched the network on."),
        "network.wifi": Tr.tr("Switched Wi-Fi on."),
        "network.connected": Tr.tr("Connected again."),
        "network.again": Tr.tr("Closed the connection and made it again."),
        "network.names": Tr.tr("Emptied the list of names and asked again."),
        "network.clock": Tr.tr("The clock sets itself now."),
        "bluetooth.service": Tr.tr("Started the Bluetooth service."),
        "bluetooth.power": Tr.tr("Switched Bluetooth on."),
        "bluetooth.connected": Tr.tr("Connected %1."),
        "printer.service": Tr.tr("Started the print service."),
        "printer.paused": Tr.tr("The printer goes on printing."),
        "printer.refuses": Tr.tr("The printer takes documents again."),
        "screen.dark": Tr.tr("Set the brightness to 50 %."),
        "updates.lock": Tr.tr("Removed the lock that was left behind."),
        "updates.keys": Tr.tr("Set the keys of the packages up again."),
        "slow.saving": Tr.tr("Switched the power mode to balanced."),
        "slow.trim": Tr.tr("The SSD is looked after once a week now.")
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

    function filled(text: string, detail: string): string {
        return text.replace("%1", () => detail);
    }

    function step(area: string, said: var): var {
        const [title, good, bad, bare] = said.id === "tool" ? [Tr.tr("The program for it"), "", Tr.tr("Needs the package %1, which is not installed")] : root.steps[area]?.[said.id] ?? [said.id, "%1", "%1"];
        return { title, sub: root.filled(said.detail === "" && bare ? bare : said.state === "good" ? good : bad, said.detail) };
    }

    function repair(area: string, said: var, title: string): string {
        return said.ok ? root.filled(root.repairs[`${area}.${said.did}`] ?? said.did, said.detail) : Tr.tr("%1: could not be repaired.").arg(title);
    }

    // A word of theirs, or the text of a program
    function problem(word: string): string {
        return root.problems[word] ?? word;
    }
}
