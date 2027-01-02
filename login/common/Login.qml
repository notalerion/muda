// SPDX-License-Identifier: GPL-3.0-or-later
//
// What every login theme of muda needs from SDDM: users, sessions, clock, keyboard, signing in, its words.
// Nothing here is drawn. Each theme has a link to this file; copy a theme with "cp -rL".
pragma ComponentBehavior: Bound

import QtQuick

Rectangle {
    id: root

    width: 1920
    height: 1080

    readonly property alias users: userProxy
    readonly property alias sessions: sessionProxy
    property string uiFont: "Inter"
    // The wallpaper of the session that just ended, given by login/muda/Main.qml
    property string sessionPicture: ""
    property string sessionHours: ""
    property string sessionAccent: ""
    readonly property string picture: root.cfgStr("background", "") || root.sessionPicture

    // The password was wrong: empty the field and take the keys again
    signal loginRefused
    signal accountChosen

    function wipe(field: TextInput): void {
        field.clear();
        field.text = " ";
        field.text = "";
    }

    property bool boardOpen: false
    property bool boardAtTheTop: false
    property bool boardSign: true
    property var boardLook: ({ ground: "#161618", key: "#2c2c30", ink: "#ffffff", corner: 8 })
    readonly property real boardHeight: root.boardOpen && board.status === Loader.Ready ? board.height : 0
    readonly property TextInput field: root.Window.activeFocusItem as TextInput

    signal fieldNeeded

    function cfgBool(key: string, fallback: bool): bool {
        // qmllint disable unqualified
        if (typeof config === "undefined" || config === null)
            return fallback;
        if (typeof config.boolValue === "function")
            return Boolean(config.boolValue(key));
        const val = config[key];
        // qmllint enable unqualified
        if (val === undefined || val === null || val === "")
            return fallback;
        return val === true || String(val).toLowerCase() === "true" || String(val) === "1";
    }

    function cfgStr(key: string, fallback: string): string {
        // qmllint disable unqualified
        if (typeof config === "undefined" || config === null)
            return fallback;
        if (typeof config.stringValue === "function") {
            const s = String(config.stringValue(key));
            return s !== "" ? s : fallback;
        }
        const val = config[key];
        // qmllint enable unqualified
        return (val !== undefined && val !== null && String(val) !== "") ? String(val) : fallback;
    }

    readonly property bool clock24: {
        const fixed = root.cfgStr("clock24", "");
        if (fixed !== "")
            return !/^(false|0)$/i.test(fixed);
        return root.sessionHours !== "" ? root.sessionHours === "24" : !root.activeLocale.timeFormat(Locale.ShortFormat).toLowerCase().includes("a");
    }
    readonly property string avatarOverride: root.cfgStr("avatar", "")
    readonly property string displayNameOverride: root.cfgStr("displayName", "")
    readonly property string localeName: root.cfgStr("locale", "")
    readonly property var activeLocale: root.localeName !== "" ? Qt.locale(root.localeName) : Qt.locale()

    // The greeter runs before any account: the few words are here, in the languages of the installer
    readonly property var words: ({
        es: {
            "%1 is still signed in and may lose work.": "%1 todavía tiene la sesión abierta y puede perder trabajo.",
            "Somebody is still signed in and may lose work.": "Alguien todavía tiene la sesión abierta y puede perder trabajo.",
            "Press Shut down again to do it anyway.": "Pulsa Apagar otra vez para apagar igualmente.",
            "Press Restart again to do it anyway.": "Pulsa Reiniciar otra vez para reiniciar igualmente.",
            "Accessibility": "Accesibilidad",
            "High contrast": "Contraste alto",
            "Magnifier": "Lupa",
            "OK": "Aceptar",
            "Power": "Inicio/Apagado",
            "Show password": "Mostrar contraseña",
            "Caps Lock is on": "Bloq Mayús está activado",
            "Password": "Contraseña",
            "Restart": "Reiniciar",
            "Session": "Sesión",
            "Shut down": "Apagar",
            "Sign in": "Iniciar sesión",
            "Signing in...": "Entrando...",
            "Sleep": "Suspender",
            "The password is incorrect. Try again.": "Esa contraseña no es correcta. Prueba otra vez.",
            "Wrong three times: for 10 minutes the right password is refused too.": "Mal tres veces: durante 10 minutos tampoco se acepta la contraseña correcta.",
            "Keyboard": "Teclado",
            "Keyboard on the screen": "Teclado en pantalla",
            "User name": "Nombre de usuario",
            "Someone else": "Otra persona"
        },
        pt: {
            "%1 is still signed in and may lose work.": "%1 ainda tem a sessão aberta e pode perder trabalho.",
            "Somebody is still signed in and may lose work.": "Alguém ainda tem a sessão aberta e pode perder trabalho.",
            "Press Shut down again to do it anyway.": "Prima Desligar outra vez para desligar mesmo assim.",
            "Press Restart again to do it anyway.": "Prima Reiniciar outra vez para reiniciar mesmo assim.",
            "Accessibility": "Acessibilidade",
            "High contrast": "Alto contraste",
            "Magnifier": "Lupa",
            "OK": "OK",
            "Power": "Energia",
            "Show password": "Mostrar palavra-passe",
            "Caps Lock is on": "Caps Lock está ligado",
            "Password": "Palavra-passe",
            "Restart": "Reiniciar",
            "Session": "Sessão",
            "Shut down": "Desligar",
            "Sign in": "Iniciar sessão",
            "Signing in...": "A entrar...",
            "Sleep": "Suspender",
            "The password is incorrect. Try again.": "Essa palavra-passe não está certa. Tente outra vez.",
            "Wrong three times: for 10 minutes the right password is refused too.": "Errada três vezes: durante 10 minutos nem a palavra-passe certa é aceite.",
            "Keyboard": "Teclado",
            "Keyboard on the screen": "Teclado no ecrã",
            "User name": "Nome de utilizador",
            "Someone else": "Outra pessoa"
        },
        de: {
            "%1 is still signed in and may lose work.": "%1 ist noch angemeldet und kann Arbeit verlieren.",
            "Somebody is still signed in and may lose work.": "Jemand ist noch angemeldet und kann Arbeit verlieren.",
            "Press Shut down again to do it anyway.": "Noch einmal Ausschalten drücken, um trotzdem auszuschalten.",
            "Press Restart again to do it anyway.": "Noch einmal Neu starten drücken, um trotzdem neu zu starten.",
            "Accessibility": "Barrierefreiheit",
            "High contrast": "Hoher Kontrast",
            "Magnifier": "Lupe",
            "OK": "OK",
            "Power": "Ein/Aus",
            "Show password": "Passwort anzeigen",
            "Caps Lock is on": "Die Feststelltaste ist an",
            "Password": "Passwort",
            "Restart": "Neu starten",
            "Session": "Sitzung",
            "Shut down": "Ausschalten",
            "Sign in": "Anmelden",
            "Signing in...": "Anmeldung...",
            "Sleep": "Energie sparen",
            "The password is incorrect. Try again.": "Das Passwort stimmt nicht. Versuch es noch einmal.",
            "Wrong three times: for 10 minutes the right password is refused too.": "Dreimal falsch: 10 Minuten lang wird auch das richtige Passwort abgelehnt.",
            "Keyboard": "Tastatur",
            "Keyboard on the screen": "Bildschirmtastatur",
            "User name": "Benutzername",
            "Someone else": "Jemand anderes"
        }
    })

    function tr(text: string): string {
        return root.words[root.activeLocale.name.slice(0, 2)]?.[text] ?? text;
    }

    // qmllint disable unqualified
    readonly property var sddmRef: typeof sddm !== "undefined" ? sddm : null
    readonly property var sessionModelRef: typeof sessionModel !== "undefined" ? sessionModel : null
    readonly property var userModelRef: typeof userModel !== "undefined" ? userModel : null
    readonly property var keyboardRef: typeof keyboard !== "undefined" ? keyboard : null
    // qmllint enable unqualified

    property bool busy: false
    property bool loggedIn: false
    readonly property bool working: root.busy || root.loggedIn
    property bool typingName: false
    property string errorText: ""
    property var wrongs: ({}) // by user
    property int sessionIdx: root.sessionModelRef ? Math.max(0, Number(root.sessionModelRef.lastIndex ?? 0)) : 0
    property int userIdx: root.userModelRef ? Math.max(0, Number(root.userModelRef.lastIndex ?? 0)) : 0
    property string currentUser: root.userModelRef && root.userModelRef.lastUser ? String(root.userModelRef.lastUser) : ""

    // Minute-aligned idle clock (1 wakeup/min)
    property date now: new Date()

    function msUntilNextMinute(): int {
        const d = new Date();
        return Math.max(250, (60 - d.getSeconds()) * 1000 - d.getMilliseconds() + 20);
    }

    Timer {
        id: clockTimer
        running: root.visible
        repeat: false
        interval: root.msUntilNextMinute()
        onTriggered: {
            root.now = new Date();
            clockTimer.interval = root.msUntilNextMinute();
            clockTimer.restart();
        }
    }

    readonly property string timeText: root.clock24
        ? Qt.formatTime(root.now, "HH:mm")
        : `${root.now.getHours() % 12 || 12}:${Qt.formatTime(root.now, "mm")}`
    readonly property string dateText: {
        const day = "dddd, d 'de' MMMM";
        return root.activeLocale.toString(root.now, ({ es: day, pt: day, de: "dddd, d. MMMM" })[root.activeLocale.name.slice(0, 2)] ?? "dddd, MMMM d");
    }

    readonly property UserEntry selectedUserEntry: {
        for (let i = 0; i < userProxy.count; ++i) {
            const entry = userProxy.itemAt(i) as UserEntry;
            if (entry && entry.userName === root.currentUser)
                return entry;
        }
        return null;
    }

    readonly property bool allowThemeUserOverrides: {
        if (userProxy.count !== 1)
            return false;
        const only = userProxy.itemAt(0) as UserEntry;
        return only !== null && root.currentUser === only.userName;
    }

    readonly property string resolvedDisplayName: {
        if (root.allowThemeUserOverrides && root.displayNameOverride !== "")
            return root.displayNameOverride;
        const rn = root.selectedUserEntry ? root.selectedUserEntry.displayName.trim() : "";
        if (rn !== "")
            return rn;
        return root.currentUser !== "" ? root.currentUser : root.tr("Sign in");
    }

    readonly property string resolvedAvatar: {
        if (root.allowThemeUserOverrides && root.avatarOverride !== "")
            return root.avatarOverride;
        return root.typingName ? "" : root.pictureOf(root.currentUser);
    }

    readonly property string currentSessionName: sessionProxy.count > 0
        ? root.sessionNameAt(Math.max(0, Math.min(root.sessionIdx, sessionProxy.count - 1))) : root.tr("Session")

    function sessionNameAt(index: int): string {
        return (sessionProxy.itemAt(index) as SessionEntry)?.sessionName || root.tr("Session");
    }

    readonly property var keyboardLayout: root.keyboardRef?.layouts?.[Number(root.keyboardRef.currentLayout ?? 0)] ?? null
    readonly property string kbShortName: String(root.keyboardLayout?.shortName ?? "").toUpperCase()
    readonly property string kbLongName: root.keyboardLayout?.longName || root.kbShortName
    readonly property bool severalKeyboards: (root.keyboardRef?.layouts?.length ?? 0) > 1

    readonly property var accounts: Array.from({ length: userProxy.count }, (_, i) => {
        const entry = userProxy.itemAt(i) as UserEntry;
        return { id: entry?.userName ?? "", name: entry?.displayName || entry?.userName || "", picture: root.pictureOf(entry?.userName ?? "") };
    })
    readonly property bool hidesAccounts: root.accounts.length > 0 && root.userModelRef?.containsAllUsers === false

    // The short name of an account of the list
    function userNameAt(index: int): string {
        return (userProxy.itemAt(index) as UserEntry)?.userName ?? "";
    }

    function pictureOf(account: string): string {
        return account !== "" ? `file:///run/muda-sign-in/face-${encodeURIComponent(account)}` : "";
    }

    function take(index: int): void {
        root.typingName = index < 0 || index >= userProxy.count;
        if (!root.typingName)
            root.userIdx = index;
        root.currentUser = root.userNameAt(index);
    }

    function begin(): void {
        const known = Array.from({ length: userProxy.count }, (_, i) => root.userNameAt(i)).indexOf(root.currentUser);
        if (known >= 0)
            root.userIdx = known;
        else if (userProxy.count === 0)
            root.typingName = true;
        else if (root.currentUser === "")
            root.take(Math.min(root.userIdx, userProxy.count - 1));
        root.accountChosen();
    }

    function choose(index: int): void {
        if (root.working)
            return;
        root.errorText = "";
        root.take(index);
        root.accountChosen();
    }

    function stepUser(step: int): void {
        const next = root.userIdx + step;
        if (!root.typingName && next >= 0 && next < userProxy.count)
            root.choose(next);
    }

    function askName(): void {
        root.choose(root.typingName ? root.userIdx : userProxy.count);
    }

    readonly property var stillSignedIn: (signedIn.item?.users ?? []).filter(one => one.uid >= 1000 && ["active", "online"].includes(one.state)).map(one => String(one.user))

    Loader {
        id: signedIn

        source: "file:///run/muda-sign-in/SignedIn.qml"
    }

    function stillSignedInText(): string {
        const names = root.stillSignedIn.map(user => root.accounts.find(one => one.id === user)?.name ?? "");
        return names.length === 1 && names[0] !== "" ? root.tr("%1 is still signed in and may lose work.").replace("%1", () => names[0])
            : root.tr("Somebody is still signed in and may lose work.");
    }

    function endForAll(again: string, end: var): void {
        const warning = `${root.stillSignedInText()} ${again}`;
        if (root.stillSignedIn.length === 0) {
            end();
        } else if (root.errorText !== warning) {
            root.errorText = warning;
            readingTime.restart();
        } else if (!readingTime.running) {
            end();
        }
    }

    Timer {
        id: readingTime

        interval: 1000
    }

    function powers(order: var): var {
        const all = {
            sleep: { can: root.sddmRef?.canSuspend, text: root.tr("Sleep"), run: () => root.sddmRef.suspend() },
            restart: { can: root.sddmRef?.canReboot, text: root.tr("Restart"), run: () => root.endForAll(root.tr("Press Restart again to do it anyway."), () => root.sddmRef.reboot()) },
            off: { can: root.sddmRef?.canPowerOff, text: root.tr("Shut down"), run: () => root.endForAll(root.tr("Press Shut down again to do it anyway."), () => root.sddmRef.powerOff()) }
        };
        return order.map(id => Object.assign({ id }, all[id])).filter(one => one.can);
    }

    function signIn(password: string): void {
        if (root.working || root.currentUser === "")
            return;
        root.busy = true;
        root.errorText = "";
        if (root.sddmRef)
            root.sddmRef.login(root.currentUser, password, root.sessionIdx);
    }

    function writableField(): TextInput {
        if (!root.field)
            root.fieldNeeded();
        return root.field && root.field.enabled && !root.field.readOnly ? root.field : null;
    }

    function eraseChosen(field: TextInput): bool {
        const chosen = field.selectionStart !== field.selectionEnd;
        if (chosen)
            field.remove(field.selectionStart, field.selectionEnd);
        return chosen;
    }

    function writeInField(text: string): void {
        const field = root.writableField();
        if (!field)
            return;
        root.eraseChosen(field);
        field.insert(field.cursorPosition, text);
        field.textEdited();
    }

    function eraseInField(): void {
        const field = root.writableField();
        if (!field)
            return;
        if (!root.eraseChosen(field) && field.cursorPosition > 0)
            field.remove(field.cursorPosition - 1, field.cursorPosition);
        field.textEdited();
    }

    function enterField(): void {
        root.writableField()?.accepted();
    }

    function cycleKeyboardLayout(): void {
        if (root.severalKeyboards)
            root.keyboardRef.currentLayout = (Number(root.keyboardRef.currentLayout) + 1) % root.keyboardRef.layouts.length;
    }

    Connections {
        target: root.sddmRef
        enabled: root.sddmRef !== null

        function onLoginFailed(): void {
            root.busy = false;
            root.wrongs[root.currentUser] = (root.wrongs[root.currentUser] ?? 0) + 1;
            // pam_faillock then refuses the right one too, and SDDM keeps its message to itself
            root.errorText = root.wrongs[root.currentUser] < 3 ? root.tr("The password is incorrect. Try again.")
                : root.tr("Wrong three times: for 10 minutes the right password is refused too.");
            root.loginRefused();
        }

        function onLoginSucceeded(): void {
            root.busy = false;
            root.loggedIn = true;
        }

        // Such as a password that has to be changed. "Authentication failure" is replaced when the refusal comes
        function onInformationMessage(message: string): void {
            if (root.busy)
                root.errorText = message;
        }
    }

    component UserEntry: Item {
        required property string name
        required property string realName
        required property string icon
        readonly property string userName: name
        readonly property string displayName: realName
        readonly property string userIcon: icon
    }

    component SessionEntry: Item {
        required property string name
        readonly property string sessionName: name
    }

    // Hidden model proxies for userModel and sessionModel
    Repeater {
        id: userProxy
        model: root.userModelRef
        UserEntry {}
    }
    Repeater {
        id: sessionProxy
        model: root.sessionModelRef
        SessionEntry {}
    }

    Item {
        z: 90
        anchors.fill: parent

        PointHandler {
            acceptedDevices: PointerDevice.TouchScreen
            onActiveChanged: {
                if (!active && root.field)
                    root.boardOpen = true;
            }
        }
    }
    Loader {
        z: 91
        anchors.left: parent.left
        anchors.bottom: parent.bottom
        anchors.margins: 16
        active: root.boardSign && !root.boardOpen
        Component.onCompleted: setSource("keys/Corner.qml", { login: root })
    }
    Loader {
        id: board

        z: 92
        width: root.width
        height: Math.round(root.height * 0.36)
        y: root.boardAtTheTop ? 0 : root.height - height
        active: root.boardOpen
        Component.onCompleted: setSource("keys/Board.qml", { login: root })
    }
}
