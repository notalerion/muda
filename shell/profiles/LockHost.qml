pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Services.Pam
import Quickshell.Wayland
import Caelestia.I18n
import Caelestia.Services
import qs.components
import qs.components.misc
import qs.modules.lock
import qs.modules.look
import qs.services

// Engine-owned lock host used when a profile is active.
// Always owns WlSessionLock, Pam, and an out-of-part escape shortcut (Ctrl+Shift+Escape / Ctrl+Alt+F12)
// inside the lock surface root Item that immediately switches to built-in password unlock.
Scope {
    id: root

    required property var services
    required property var bus

    property bool ready: true
    property bool usingBuiltinFallback: true
    property bool forceBuiltin: false
    property string activeImpl: "builtin"
    property string lastError: ""

    property var partComponent: null
    property var partTokens: ({})

    property bool authBusy: false
    property string authError: ""

    readonly property bool pamBusy: authBusy || pam.passwd.active
    readonly property string pamError: authError
    readonly property bool keyAsks: pam.keyAsks

    FileView {
        id: lockStateFile

        path: {
            const rt = String(Quickshell.env("XDG_RUNTIME_DIR") || "").trim();
            return rt !== "" ? `${rt.replace(/\/+$/, "")}/muda-session-locked` : "";
        }
        atomicWrites: true
        printErrors: false
    }

    function syncLockStateFile() {
        if (lockStateFile.path !== "")
            lockStateFile.setText(sessionLock.locked ? "1\n" : "0\n");
    }

    // Single publication point so error and busy=false always arrive together.
    function finishAuth(errorText) {
        authError = String(errorText ?? "");
        authBusy = false;
    }

    function authenticate(password) {
        if (authBusy || pam.passwd.active)
            return;
        authError = "";
        authBusy = true;
        if (!sessionLock.locked) {
            finishAuth(Tr.tr("Session is not locked"));
            return;
        }
        if (pam.state === Pam.MaxTries) {
            finishAuth(Tr.tr("Too many attempts"));
            return;
        }
        pam.lockMessage = "";
        pam.passwordErrorMessage = "";
        pam.buffer = String(password ?? "");
        if (!pam.passwd.start()) {
            pam.buffer = "";
            finishAuth(Tr.tr("Failed to start authentication"));
        }
    }

    function triggerBuiltinFallback(reason) {
        if (forceBuiltin)
            return;
        forceBuiltin = true;
        usingBuiltinFallback = true;
        if (authBusy && !pam.passwd.active)
            finishAuth("");
        if (reason)
            lastError = String(reason);
    }

    function discard(part) {
        try {
            if (part?.visible !== undefined)
                part.visible = false;
        } catch (e) {}
        part?.destroy();
    }

    function useBuiltin(reason) {
        usingBuiltinFallback = true;
        activeImpl = "builtin";
        lastError = String(reason);
    }

    function applyPart(comp, implName, tokens, loadError) {
        partComponent = null;
        partTokens = tokens || ({});

        if (!comp || (loadError && loadError !== "")) {
            useBuiltin(loadError || "lock part missing; using built-in fallback");
            return;
        }

        // Probe once off-screen to reject non-Item or not-ready lock parts before locking.
        const probe = comp.createObject(probeHost, {
            screen: null,
            tokens: partTokens,
            services: root.services,
            bus: root.bus,
            committed: false
        });
        const valid = Boolean(probe && (probe instanceof Item) && probe.surfaceReady === true);
        discard(probe);
        if (!valid) {
            useBuiltin(`lock/${implName} is not a ready Item; using built-in fallback`);
            return;
        }

        partComponent = comp;
        forceBuiltin = false;
        usingBuiltinFallback = false;
        activeImpl = String(implName || "");
        lastError = "";
    }

    Item {
        id: probeHost

        visible: false
    }

    Component.onCompleted: {
        if (SessionManager.locked)
            sessionLock.locked = true;
        Hypr.extras.batchRequest(["j/getoption misc:allow_session_lock_restore", "j/locked"], (allowRestore, locked) => {
            if (allowRestore.bool && locked.locked)
                SessionManager.lockRequested();
        });
    }

    WlSessionLock {
        id: sessionLock

        signal unlock

        // Keys go to the main screen, where the password is asked. Again when all surfaces are there
        function toMain(): void {
            const main = root.services?.displays?.main ?? "";
            if (sessionLock.locked && main !== "" && Quickshell.screens.length > 1)
                Hypr.dispatch(`hl.dsp.focus({ monitor = ${Hypr.luaString(main)} })`);
        }

        onLockedChanged: {
            toMain();
            root.syncLockStateFile();
        }
        onSecureChanged: {
            toMain();
            SessionManager.locked = secure;
            SessionManager.secure = secure;
        }

        WlSessionLockSurface {
            id: surface

            color: "#0b0c12"

            // Root Item inside the lock surface so WindowShortcut resolves against the backing QQuickWindow.
            Item {
                id: surfaceRoot

                anchors.fill: parent
                anchors.bottomMargin: ScreenKeys.heightOn(surface.screen?.name ?? "")

                Shortcut {
                    sequences: ["Ctrl+Shift+Escape", "Ctrl+Alt+F12"]
                    context: Qt.WindowShortcut
                    enabled: sessionLock.locked
                    onActivated: root.triggerBuiltinFallback("Switched to built-in lock via escape key")
                }

                // Custom profile lock content (mounted only when valid and not forced to built-in).
                Item {
                    id: partMount

                    anchors.fill: parent
                    visible: !root.usingBuiltinFallback && !root.forceBuiltin && root.partComponent !== null

                    property var partObj: null

                    function rebuild() {
                        if (partObj) {
                            partObj.destroy();
                            partObj = null;
                        }
                        if (!visible || !root.partComponent)
                            return;
                        const created = root.partComponent.createObject(partMount, {
                            screen: surface.screen,
                            tokens: root.partTokens,
                            services: root.services,
                            bus: root.bus,
                            committed: true
                        });
                        if (!created || !(created instanceof Item) || created.surfaceReady !== true) {
                            root.discard(created);
                            root.triggerBuiltinFallback(`lock/${root.activeImpl} failed on lock surface; using built-in fallback`);
                            return;
                        }
                        created.anchors.fill = partMount;
                        // The surface learns its screen only after it was made
                        created.screen = Qt.binding(() => surface.screen);
                        partObj = created;
                    }

                    Component.onCompleted: rebuild()
                    Component.onDestruction: {
                        if (partObj) {
                            partObj.destroy();
                            partObj = null;
                        }
                    }
                    onVisibleChanged: rebuild()

                    Connections {
                        target: root

                        function onPartComponentChanged(): void {
                            partMount.rebuild();
                        }
                    }
                }

                // Built-in engine fallback unlock UI wired directly to PAM.
                Rectangle {
                    id: builtinView

                    anchors.fill: parent
                    visible: !partMount.visible
                    color: "#11131c"
                    focus: visible
                    onVisibleChanged: {
                        if (visible) {
                            forceActiveFocus();
                            Qt.callLater(() => {
                                if (builtinView.visible)
                                    builtinView.forceActiveFocus();
                            });
                        }
                    }

                    Keys.onPressed: event => {
                        pam.handleKey(event);
                        event.accepted = true;
                    }

                    Column {
                        anchors.centerIn: parent
                        width: Math.min(360, Math.max(220, parent.width - 48))
                        spacing: 14

                        Text {
                            anchors.horizontalCenter: parent.horizontalCenter
                            text: root.services?.clock?.time(Time.date) ?? Time.format("HH:mm")
                            color: "#cad3f5"
                            font {
                                pixelSize: 44
                                bold: true
                            }
                        }

                        Text {
                            anchors.horizontalCenter: parent.horizontalCenter
                            text: Tr.tr("Session locked (built-in fallback)")
                            color: "#939ab7"
                            font.pixelSize: 12
                        }

                        Rectangle {
                            width: parent.width
                            height: 40
                            radius: 8
                            color: "#1e2030"
                            border {
                                width: 1
                                color: root.pamError ? "#ed8796" : "#494d64"
                            }

                            Text {
                                anchors.centerIn: parent
                                text: pam.passwd.active
                                    ? Tr.tr("Checking...")
                                    : (pam.buffer.length > 0 ? "•".repeat(pam.buffer.length) : Tr.tr("Type password and press Enter"))
                                color: pam.buffer.length > 0 ? "#cad3f5" : "#6e738d"
                                font.pixelSize: 13
                            }
                        }

                        Text {
                            anchors.horizontalCenter: parent.horizontalCenter
                            visible: root.keyAsks
                            text: Tr.tr("Touch your security key")
                            color: "#cad3f5"
                            font.pixelSize: 12
                        }

                        Text {
                            width: parent.width
                            visible: text !== ""
                            horizontalAlignment: Text.AlignHCenter
                            wrapMode: Text.Wrap
                            text: LaptopKeys.wayBack
                            color: "#cad3f5"
                            font.pixelSize: 12
                        }

                        Text {
                            visible: root.pamError.length > 0
                            width: parent.width
                            horizontalAlignment: Text.AlignHCenter
                            wrapMode: Text.WordWrap
                            text: root.pamError
                            color: "#ed8796"
                            font.pixelSize: 12
                        }
                    }
                }

                Loader {
                    anchors.horizontalCenter: parent.horizontalCenter
                    anchors.bottom: parent.bottom
                    anchors.bottomMargin: 24
                    active: Leaving.asksFirst
                    sourceComponent: LeaveCard {
                        takesKeys: false
                    }
                }

                FlashSheet {
                    anchors.fill: parent
                }
            }
        }
    }

    Pam {
        id: pam

        lock: sessionLock
    }

    Connections {
        target: pam.passwd

        function onCompleted(res: int): void {
            if (res === PamResult.Success) {
                root.finishAuth("");
                return;
            }
            let msg = pam.lockMessage || (pam.passwordErrorMessage ? Tr.tr("The password could not be checked") : "");
            if (!msg) {
                if (res === PamResult.MaxTries)
                    msg = Tr.tr("Too many attempts");
                else if (res === PamResult.Error)
                    msg = Tr.tr("Authentication error");
                else
                    msg = Tr.tr("Incorrect password");
            }
            root.finishAuth(msg);
        }

        function onError(err: int): void {
            if (!pam.passwd.active && root.authBusy)
                root.finishAuth(Tr.tr("The password could not be checked"));
        }
    }

    // Compositor-level escape key (bound in hypr/hyprland/keybinds.lua with locked=true, non_consuming=true)
    // so a greedy lock part that accepts Keys.onShortcutOverride cannot block the built-in fallback.
    // qmllint disable unresolved-type
    CustomShortcut {
        // qmllint enable unresolved-type
        name: "lockFallback"
        description: "Switch lock screen to built-in password fallback"
        onPressed: {
            if (sessionLock.locked)
                root.triggerBuiltinFallback("Switched to built-in lock via compositor escape key");
        }
    }

    Connections {
        target: SessionManager

        function onLockRequested(): void {
            const cover = () => {
                sessionLock.locked = true;
                Qt.callLater(() => SessionManager.locked = sessionLock.locked);
            };
            try {
                Recording.afterCapture(cover);
            } catch (error) {
                console.warn(`lock: ${error}`);
                cover();
            }
        }

        function onUnlockRequested(): void {
            if (sessionLock.locked) {
                sessionLock.unlock();
                sessionLock.locked = false;
                root.finishAuth("");
                root.forceBuiltin = false;
                if (root.partComponent)
                    root.usingBuiltinFallback = false;
            }
        }
    }
}
