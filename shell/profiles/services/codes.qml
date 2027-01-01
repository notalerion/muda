// SPDX-License-Identifier: GPL-3.0-or-later
// New: looked at scanner.qml, which fetches its program the same way
// QR codes in a picture that was just taken (codes.py). Nothing is opened, joined or copied before somebody presses it.
import QtQuick
import Quickshell
import Caelestia.I18n
import Caelestia.Services
import qs.pieces
import qs.services
import qs.utils

Scope {
    id: root

    required property var network
    required property var openLink
    readonly property bool locked: SessionManager.locked

    // [{ kind: "link" | "mail", text, host } | { kind: "text", text, cut } | { kind: "wifi", ssid, password, security, hidden, usable }]
    property var found: []
    property string screenName: ""
    property string joining: ""
    property string joinError: ""
    readonly property bool hasWifi: root.found.some(code => code.kind === "wifi" && code.usable)

    onHasWifiChanged: root.network.watch(root.hasWifi)
    onLockedChanged: root.dismiss()

    function show(codes: var, letters: string): void {
        if (root.locked)
            return;
        root.joining = root.joinError = "";
        root.screenName = Hypr.focusedMonitor?.name ?? "";
        root.found = letters === "" ? codes : [...codes, { kind: "text", text: letters, cut: false }];
    }

    function dismiss(): void {
        root.found = [];
        root.joining = root.joinError = "";
    }

    function open(code: var): void {
        if (root.openLink(code.text))
            root.dismiss();
    }

    function copy(code: var): void {
        if (code.kind !== "wifi")
            Quickshell.clipboardText = code.kind === "mail" ? code.text.replace(/^mailto:/i, "").split("?")[0] : code.text;
    }

    // Anybody can open a network of the same name: one without a password is not the one of the code
    function nearOf(code: var): var {
        return root.network.networks.find(n => n.ssid === code.ssid && n.secured === (code.security !== "none"));
    }

    function isNear(code: var): bool {
        return code.hidden || root.nearOf(code) !== undefined;
    }

    function isJoined(code: var): bool {
        return root.nearOf(code)?.active ?? false;
    }

    function isJoining(code: var): bool {
        return root.network.connectingSsid === code.ssid;
    }

    function canJoin(code: var): bool {
        return code.usable && root.network.wifiEnabled && root.isNear(code) && !root.isJoined(code) && !root.isJoining(code);
    }

    function join(code: var): void {
        if (!root.canJoin(code))
            return;
        root.joining = code.ssid;
        root.joinError = "";
        if (code.security === "none" && !code.hidden)
            root.network.connect(code.ssid, "");
        else
            root.network.addNetwork(code.ssid, code.password, root.nearOf(code)?.security === "WPA3" ? "sae" : code.security, said => root.joinError = said.error, code.hidden);
    }

    function wifiWords(code: var): string {
        if (!code.usable)
            return Tr.tr("This code cannot be used to connect");
        if (root.isJoined(code))
            return Tr.tr("Connected");
        if (root.isJoining(code))
            return Tr.tr("Connecting...");
        if (!root.network.wifiEnabled)
            return root.network.wifiProblemText;
        if (root.joining === code.ssid && (root.joinError || root.network.connectErrorSsid === code.ssid))
            return root.joinError || root.network.connectError;
        if (!root.isNear(code))
            return Tr.tr("This network is not in range");
        return code.security === "none" ? Tr.tr("Wi-Fi without a password: others can read along") : Tr.tr("Wi-Fi, the password is in the code");
    }

    // ---- The program that reads them is fetched when somebody first wants it ----

    function today(): string {
        return Qt.formatDate(new Date(), "yyyy-MM-dd");
    }

    // nothing: no letters were found either, so it may well have been a code
    function offer(nothing: bool): void {
        if (helper.busy || notices.lies("offer") || kept.values.offeredOn === root.today() || kept.values.offeredOn !== "" && !nothing)
            return;
        kept.change({ offeredOn: root.today() });
        helper.call(["look"], said => {
            if (said.ok && !said.ready)
                root.offerFor(said.download);
        }, null);
    }

    function offerFor(download: real): void {
        notices.tell(Tr.tr("Was there a QR code?"), download > 0 ? Tr.tr("To read them Muda needs the program ZBar: %1 to download, from the Store").arg(Size.words(download)) : Tr.tr("To read them Muda needs the program ZBar, from the Store"), "camera-photo", {
            about: "offer",
            buttons: [["install", Tr.tr("Install")]],
            pressed: () => root.install()
        });
    }

    function install(): void {
        helper.call(["install", `${Paths.modules}/../build/plugins/muda-store`], said => {
            if (said.ok)
                notices.tell(Tr.tr("QR codes can be read now"), Tr.tr("Mark the code once more with Copy text"), "camera-photo");
            else
                notices.tell(Tr.tr("ZBar could not be installed"), Tr.tr(said.error), "camera-photo");
        }, null);
    }

    HelperProcess {
        id: helper

        script: "codes.py"
    }

    Kept {
        id: kept

        name: "codes"
        standards: ({ offeredOn: "" })
    }

    Notices {
        id: notices

        app: "Snipping Tool"
    }
}
