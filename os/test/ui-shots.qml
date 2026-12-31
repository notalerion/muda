import QtQuick
import QtQuick.Window
import "../installer/ui"

// Pictures of every page with made-up disks and answers: qml6 os/test/ui-shots.qml -- FOLDER, in Spanish when it is called es, also pt and de
Window {
    id: win

    property int page: 0
    property bool busy: false
    property var pages: []
    readonly property var none: ({ delete: "", format: "", resize: "" })

    function part(id: string, start: real, size: real, more: var): var {
        return Object.assign({ id, part: { id, start, size }, start, size, label: "", used: null, windows: false, fresh: false, lock: false, use: "", cannot: win.none }, more);
    }
    // What "Put Muda here" gives in the free space
    function muda(question: var): var {
        const disks = JSON.parse(JSON.stringify(main.disks)), at = 619199856640, boot = 4294967296, efi = disks[0].partitions[0].part;
        const steps = [{ do: "make", disk: "EXAMPLE-1", start: at, size: boot, as: "new1" }, { do: "format", disk: "EXAMPLE-1", part: "new1", fs: "ext4", label: "muda-boot", lock: false },
            { do: "make", disk: "EXAMPLE-1", start: at + boot, size: 376708595712, as: "new2" }, { do: "format", disk: "EXAMPLE-1", part: "new2", fs: "btrfs", label: "muda", lock: true }];
        disks[0].partitions[0].use = "/efi";
        disks[0].partitions.push(win.part("", at, boot, { part: "new1", fs: "ext4", label: "muda-boot", what: "New, ext4", used: 0, fresh: true, use: "/boot" }), win.part("", at + boot, 376708595712, { part: "new2", fs: "btrfs", label: "muda", what: "New, btrfs", used: 0, fresh: true, use: "/", lock: true }));
        disks[0].gaps = [];
        return { ok: true, steps, mounts: [{ disk: "EXAMPLE-1", part: efi, at: "/efi" }, { disk: "EXAMPLE-1", part: "new1", at: "/boot" }, { disk: "EXAMPLE-1", part: "new2", at: "/" }], disks, warnings: [], erase: [], missing: [] };
    }

    width: 1920
    height: 1080
    visible: true

    Main {
        id: main

        anchors.fill: parent
        size: 300
        name: "Alex"
        net: "list"
        networks: [{ name: "Home", text: "Secured, strong signal", secured: true }, { name: "Library", text: "Open, strong signal", secured: false }, { name: "Phone", text: "Secured, weak signal", secured: true }]
        recovery: "cbdefghi-jklnrtuv-bdfhjlru-cegiknvt-tvrnlkji-hgfedbcu-nrtbcdgk-ijuvfelh"
        percent: 64
        doing: "copy"
        jobs: [{ id: "verify", text: "Checking the USB" }, { id: "disks", text: "Preparing the disk" }, { id: "copy", text: "Copying the system" }, { id: "drivers", text: "Drivers and programs for this PC" }, { id: "account", text: "Your account" }, { id: "start", text: "Start menu" }]
        reports: true
        told: ({ id: "1e7c60fa", sent: true, body: "{}" })
        fault: ({ text: "The USB is damaged. Make it again", changed: false, changes: "Nothing was changed. All disks are as they were." })
        pc: ({ name: "ASUS ROG Strix G15 (G513)", laptop: true, known: true, swap: 16, parts: [{ name: "Graphics", what: "AMD Radeon 680M, NVIDIA GeForce RTX 3050", how: "The right driver is installed, or comes with the internet" }, { name: "Network", what: "MediaTek MT7922", how: "Works already" }, { name: "Special keys", what: "19 keys", how: "They do what is printed on them" }] })
        onVerify: verdict = { ok: true }
        onAsk: question => reply(win.muda(question))
        onGauge: measured({ min: 2e11, max: 6e11, used: 1e11, why: "" })
        Component.onCompleted: {
            T.lang = Qt.application.arguments.join().match(/\/(es|pt|de)$/)?.[1] ?? "en";
            seen([
                { name: "Samsung SSD 980", how: "Inside, on the board (NVMe)", serial: "EXAMPLE-1", table: "", size: 1000204886016, gpt: true, why: "", empty: false, windows: true, whole: "", second: "", beside: "", gaps: [{ start: 619199856640, size: 381003563008 }],
                    partitions: [win.part("a1", 1048576, 104857600, { what: "Start files", fs: "vfat", used: 33000000, cannot: { delete: "", format: "", resize: "Only NTFS, ext4 and btrfs can be resized" } }), win.part("a2", 105906176, 619093950464, { what: "Windows files", label: "Windows", fs: "ntfs", used: 412000000000, windows: true })] },
                { name: "Crucial P3", how: "Inside, on the board (NVMe)", serial: "EXAMPLE-2", table: "", size: 2000398934016, gpt: true, why: "", empty: false, windows: false, whole: "", second: "", beside: "It has no free space of 60 GB or more. Make room for Muda here, or make Windows smaller in its Disk Management", gaps: [],
                    partitions: [win.part("b1", 1048576, 1199999877120, { what: "Windows files", label: "Photos", fs: "ntfs", used: 940000000000 }), win.part("b2", 1200000925696, 800396476416, { what: "Windows files", label: "Films", fs: "ntfs", used: 610000000000 })] }
            ]);
            homeSerial = "EXAMPLE-1";
            second = true;
            win.pages = [...steps.map(s => s.id), "disks"];
        }
    }
    Timer {
        interval: 500
        running: true
        repeat: true
        onTriggered: {
            if (later.running || win.busy) return;
            // After all pages the one of "Advanced", with Muda in the free space
            if (win.page >= win.pages.length) return Qt.quit();
            if (win.pages[win.page] === "disks") {
                main.custom = true;
                main.add({ do: "usual", disk: main.disks[0].serial, start: main.disks[0].gaps[0].start }, why => why && console.warn(why));
            }
            main.at = win.pages[win.page];
            later.start();
        }
    }
    Timer {
        id: later
        interval: 250
        onTriggered: win.busy = main.grabToImage(r => { const a = Qt.application.arguments; r.saveToFile(`${a[a.length - 1]}/instalador-${String(win.page + 1).padStart(2, "0")}-${main.at}.png`); win.page++; win.busy = false; })
    }
}
