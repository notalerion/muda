// SPDX-License-Identifier: GPL-3.0-or-later
//
// The sign-in of the style nothing: Gauge.qml is that of its lock (prototype/profiles/slots/lock/nothing), with what SDDM knows.
pragma ComponentBehavior: Bound

import QtQuick

Login {
    id: root

    readonly property bool showSeconds: root.cfgBool("showSeconds", false)
    readonly property var gaugeWords: ({
        es: {
            "back": "volver",
            "checking...": "comprobando...",
            "clear": "borrar",
            "enter password": "escribe la contraseña",
            "enter to sign in": "intro para entrar",
            "enter user name": "escribe el nombre de usuario",
            "power": "energía",
            "ready": "listo",
            "session": "sesión",
            "user": "usuario"
        },
        pt: {
            "back": "voltar",
            "checking...": "a verificar...",
            "clear": "apagar",
            "enter password": "escreva a palavra-passe",
            "enter to sign in": "enter para entrar",
            "enter user name": "escreva o nome de utilizador",
            "power": "energia",
            "ready": "pronto",
            "session": "sessão",
            "user": "utilizador"
        },
        de: {
            "back": "zurück",
            "checking...": "wird geprüft...",
            "clear": "löschen",
            "enter password": "Passwort eingeben",
            "enter to sign in": "Enter zum Anmelden",
            "enter user name": "Benutzernamen eingeben",
            "power": "Ein/Aus",
            "ready": "bereit",
            "session": "Sitzung",
            "user": "Benutzer"
        }
    })

    function say(text: string): string {
        return root.gaugeWords[root.activeLocale.name.slice(0, 2)]?.[text] ?? root.tr(text);
    }

    function turnAccount(by: int): void {
        const places = root.accounts.length + 1;
        const now = view.asksName ? root.accounts.length : Math.max(0, root.accounts.findIndex(one => one.id === root.currentUser));
        const next = (now + by + places) % places;
        root.errorText = "";
        view.asksName = next === root.accounts.length;
        if (!view.asksName) {
            root.userIdx = next;
            root.currentUser = root.accounts[next].id;
        }
        view.forget();
    }

    color: greys.bg

    Component.onCompleted: {
        root.chooseFirstUser();
        view.asksName = root.currentUser === "";
        view.takeFocus();
    }
    onLoginRefused: view.forget()

    FontLoader {
        id: dotsFile

        source: Qt.resolvedUrl("fonts/Doto[ROND,wght].ttf")
    }
    FontLoader {
        id: groteskFile

        source: Qt.resolvedUrl("fonts/SpaceGrotesk-Medium.otf")
    }
    FontLoader {
        id: monoFile

        source: Qt.resolvedUrl("fonts/SpaceMono-Regular.ttf")
    }

    Timer {
        interval: 1000
        repeat: true
        running: root.visible && root.showSeconds
        onTriggered: root.now = new Date()
    }

    QtObject {
        id: greys

        readonly property bool light: root.cfgBool("light", false)
        readonly property color bg: light ? "#e9e9e9" : "#000000"
        readonly property color s2: light ? "#f1f1f1" : "#1a1a1a"
        readonly property color s3: light ? "#d9d9d9" : "#2a2a2a"
        readonly property color mute: light ? "#b8b8b8" : "#4a4a4a"
        readonly property color grey: light ? "#666666" : "#8c8c8c"
        readonly property color fg: light ? "#0b0b0b" : "#f2f2f2"
        readonly property color accent: "#d71921"
        readonly property color red: "#d71921"

        readonly property string mono: monoFile.status === FontLoader.Ready ? monoFile.name : "Space Mono"
        readonly property string dot: dotsFile.status === FontLoader.Ready ? dotsFile.name : greys.mono
        readonly property string ui: groteskFile.status === FontLoader.Ready ? groteskFile.name : "Space Grotesk"
        readonly property bool moving: root.cfgBool("animateStartup", true)
    }

    Gauge {
        id: view

        anchors.fill: parent
        focus: true
        look: greys
        grid: root.cfgBool("grid", true)
        tr: root.say
        title: root.tr("Sign in")
        verb: root.tr("Sign in")
        prompt: root.say("enter to sign in")
        emptyAllowed: true
        choosesName: true

        time: root.timeText
        sixtieth: root.showSeconds ? root.now.getSeconds() : root.now.getMinutes()
        date: root.activeLocale.toString(root.now, "ddd · d MMM")
        name: root.currentUser
        busy: root.busy || root.loggedIn
        error: root.errorText
        keyboard: root.kbShortName
        keyboardTurns: (root.keyboardRef?.layouts?.length ?? 0) > 1
        facts: [root.sddmRef?.hostName ?? "", `${root.tr("Sign in")} · ${root.say(root.busy ? "checking..." : "ready")}`].filter(fact => fact !== "")
        dial: Array.from({ length: root.sessions.count }, (_, i) => root.sessionNameAt(i))
        dialIndex: root.sessionIdx
        lamps: [["caps", root.keyboardRef?.capsLock === true], ["num", root.keyboardRef?.numLock === true]]
        power: [
            { can: root.sddmRef?.canSuspend, text: root.tr("Sleep"), run: () => root.sddmRef.suspend() },
            { can: root.sddmRef?.canReboot, text: root.tr("Restart"), run: () => root.sddmRef.reboot() },
            { can: root.sddmRef?.canPowerOff, text: root.tr("Shut down"), run: () => root.sddmRef.powerOff() }
        ].filter(entry => entry.can)

        onEntered: password => {
            if (view.asksName)
                root.currentUser = view.typedName;
            root.signIn(password);
        }
        onNameTurned: by => root.turnAccount(by)
        onDialTurned: index => root.sessionIdx = index
        onKeyboardTurned: root.cycleKeyboardLayout()
    }
}
