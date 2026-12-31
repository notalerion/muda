pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io
import Caelestia.Config
import Caelestia.I18n
import qs.utils

Singleton {
    id: root

    property string osName
    property string osPrettyName
    property string osId
    property list<string> osIdLike
    property string osLogo: Qt.resolvedUrl(`${Quickshell.shellDir}/assets/logo.svg`)
    property bool isDefaultLogo: true

    // The system as the style calls it, the same as fastfetch shows (modules/fetch/identity.py); [name, parent]
    // comes from the profile host. The real names only when asked for, for support
    property var style: ["default"]
    property bool showReal: false
    property var identity: ({})
    readonly property string shownOs: root.showReal ? root.osPrettyName || root.osName : root.identity.edition ?? ""
    readonly property string shownVersion: root.showReal ? "" : root.identity.version ?? ""
    readonly property string shownBuild: root.showReal ? "" : root.identity.build ?? ""
    readonly property string shownKernel: root.showReal ? root.kernel : root.identity.kernel ?? ""
    readonly property string graphics: (root.identity.graphics ?? []).join(", ")

    // Set by what shows it: Settings and the lock screen
    property bool identityWanted: false

    onStyleChanged: root.readIdentity()
    onIdentityWantedChanged: root.readIdentity()
    onShowRealChanged: osRelease.reload()

    // exec stops a reader that is still busy with the style before
    function readIdentity(): void {
        if (!root.identityWanted)
            return;
        identityReader.exec(["python3", `${Quickshell.env("MUDA_MODULES_ROOT") || Quickshell.shellPath("../modules")}/fetch/identity.py`, ...root.style]);
    }

    Process {
        id: identityReader

        stdout: StdioCollector {
            onStreamFinished: {
                try {
                    root.identity = JSON.parse(text);
                } catch (e) {
                    root.identity = {};
                }
            }
        }
    }

    property string mudaVersion

    function readMudaVersion(): void {
        versionReader.running = true;
    }

    Process {
        id: versionReader

        command: [`${Quickshell.env("MUDA_MODULES_ROOT") || Quickshell.shellPath("../modules")}/../bin/muda`, "version"]
        stdout: StdioCollector {
            onStreamFinished: root.mudaVersion = text.trim()
        }
    }

    property string uptime
    // Uptime trimmed to its two largest components
    property string uptimeShort
    readonly property string user: Quickshell.env("USER")
    readonly property string wm: Quickshell.env("XDG_CURRENT_DESKTOP") || Quickshell.env("XDG_SESSION_DESKTOP")
    readonly property string shell: Quickshell.env("SHELL").split("/").pop()

    property string kernel
    property string hostname
    property string firmware

    // DMI vendor/model, combined into a single human-readable device name
    property string boardVendor
    property string boardName
    readonly property string device: {
        if (!boardName)
            return boardVendor;
        if (!boardVendor || boardName.toLowerCase().startsWith(boardVendor.toLowerCase()))
            return boardName;
        return `${boardVendor} ${boardName}`;
    }

    // Strips the placeholder strings OEMs commonly leave in DMI fields
    function sanitiseDmi(s: string): string {
        const t = s.trim();
        const junk = ["to be filled by o.e.m.", "system product name", "system manufacturer", "system version", "default string", "o.e.m.", "not specified", "not applicable", "unknown", "none", ""];
        return junk.includes(t.toLowerCase()) ? "" : t;
    }

    FileView {
        id: osRelease

        path: "/etc/os-release"
        onLoaded: {
            const lines = text().split("\n");

            const fd = key => lines.find(l => l.startsWith(`${key}=`))?.split("=")[1].replace(/"/g, "") ?? "";

            root.osName = fd("NAME");
            root.osPrettyName = fd("PRETTY_NAME");
            root.osId = fd("ID");
            root.osIdLike = fd("ID_LIKE").split(" ");

            const logo = Quickshell.iconPath(fd("LOGO"), true);
            if (GlobalConfig.general.logo === "caelestia") {
                root.osLogo = Qt.resolvedUrl(`${Quickshell.shellDir}/assets/logo.svg`);
                root.isDefaultLogo = true;
            } else if (GlobalConfig.general.logo) {
                root.osLogo = Quickshell.iconPath(GlobalConfig.general.logo, true) || "file://" + Paths.absolutePath(GlobalConfig.general.logo);
                root.isDefaultLogo = false;
            } else if (logo && root.showReal) {
                root.osLogo = logo;
                root.isDefaultLogo = false;
            } else {
                root.osLogo = Qt.resolvedUrl(`${Quickshell.shellDir}/assets/logo.svg`);
                root.isDefaultLogo = true;
            }
        }
    }

    Connections {
        function onLogoChanged(): void {
            osRelease.reload();
        }

        target: GlobalConfig.general
    }

    FileView {
        path: "/proc/sys/kernel/osrelease"
        onLoaded: root.kernel = text().trim()
    }

    FileView {
        path: "/proc/sys/kernel/hostname"
        onLoaded: root.hostname = text().trim()
    }

    FileView {
        path: "/sys/class/dmi/id/sys_vendor"
        printErrors: false
        onLoaded: root.boardVendor = root.sanitiseDmi(text())
    }

    FileView {
        path: "/sys/class/dmi/id/product_name"
        printErrors: false
        onLoaded: root.boardName = root.sanitiseDmi(text())
    }

    FileView {
        path: "/sys/class/dmi/id/bios_version"
        printErrors: false
        onLoaded: root.firmware = root.sanitiseDmi(text())
    }

    property bool uptimeVisible: false

    Timer {
        running: root.uptimeVisible
        triggeredOnStart: true
        repeat: true
        interval: 15000
        onTriggered: fileUptime.reload()
    }

    FileView {
        id: fileUptime

        path: "/proc/uptime"
        onLoaded: {
            const up = parseInt(text().split(" ")[0] ?? 0);

            const days = Math.floor(up / 86400);
            const hours = Math.floor((up % 86400) / 3600);
            const minutes = Math.floor((up % 3600) / 60);

            // TRANSLATORS: joins uptime components, e.g. "2 days, 3 hours"
            const sep = Tr.trCtx(", ", "uptime component separator");

            const parts = [];
            if (days > 0)
                parts.push(Tr.trN("%n day", "%n days", days));
            if (hours > 0)
                parts.push(Tr.trN("%n hour", "%n hours", hours));
            if (minutes > 0 || parts.length === 0)
                parts.push(Tr.trN("%n minute", "%n minutes", minutes));

            root.uptime = parts.join(sep);
            // TRANSLATORS: short for days, hours and minutes, e.g. "11h 36m"
            const short = [[days, Tr.trCtx("%1d", "short days")], [hours, Tr.trCtx("%1h", "short hours")], [minutes, Tr.trCtx("%1m", "short minutes")]].filter(p => p[0] > 0);
            root.uptimeShort = short.slice(0, 2).map(p => p[1].arg(p[0])).join(" ") || Tr.trCtx("%1m", "short minutes").arg(0);
        }
    }
}
