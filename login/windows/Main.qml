// SPDX-License-Identifier: GPL-3.0-or-later
//
// The sign-in of the style windows: SignIn.qml is that of its lock (prototype/profiles/slots/lock/windows), with what SDDM knows.
pragma ComponentBehavior: Bound

import QtQuick

Login {
    id: root

    function choose(index: int): void {
        root.errorText = "";
        view.asksName = index >= root.accounts.length;
        if (!view.asksName) {
            root.userIdx = index;
            root.currentUser = root.accounts[index].id;
        }
        view.forget();
    }

    color: "#0B172A"
    uiFont: root.cfgStr("fontFamily", "Selawik")

    Component.onCompleted: {
        root.chooseFirstUser();
        view.asksName = root.currentUser === "";
        view.takeFocus();
    }

    SignIn {
        id: view

        anchors.fill: parent
        focus: true
        passwordView: !root.cfgBool("startOnCurtain", false)
        picture: root.picture !== "" ? Qt.resolvedUrl(root.picture) : ""
        family: Qt.fontFamilies().includes(root.uiFont) ? root.uiFont : "Noto Sans"
        accent: root.cfgStr("accent", "#4cc2ff")
        tr: root.tr

        time: root.timeText
        date: root.dateText
        name: view.asksName ? root.tr("Someone else") : root.resolvedDisplayName
        avatar: root.resolvedAvatar !== "" ? Qt.resolvedUrl(root.resolvedAvatar) : ""
        busy: root.busy || root.loggedIn
        error: root.errorText
        emptyAllowed: true
        capsLight: root.keyboardRef?.capsLock

        others: [
            ...(root.accounts.length > 1 || root.hidesAccounts ? root.accounts : []),
            ...(root.hidesAccounts ? [{ id: "", name: root.tr("Someone else") }] : [])
        ].map(one => Object.assign({ chosen: view.asksName ? one.id === "" : one.id === root.currentUser }, one))
        buttons: [
            { hint: root.tr("Keyboard"), text: () => root.kbShortName, run: root.cycleKeyboardLayout },
            {
                hint: root.tr("Session"),
                text: () => root.sessions.count > 0 ? root.currentSessionName : "",
                entries: () => Array.from({ length: root.sessions.count }, (_, i) => ({
                    text: root.sessionNameAt(i),
                    checked: i === root.sessionIdx,
                    run: () => root.sessionIdx = i
                }))
            }
        ]
        power: [
            { can: root.sddmRef?.canSuspend, sign: "sleep", text: root.tr("Sleep"), run: () => root.sddmRef.suspend() },
            { can: root.sddmRef?.canPowerOff, sign: "power", text: root.tr("Shut down"), run: () => root.sddmRef.powerOff() },
            { can: root.sddmRef?.canReboot, sign: "arrow-counterclockwise", text: root.tr("Restart"), run: () => root.sddmRef.reboot() }
        ].filter(entry => entry.can)

        onEntered: password => {
            if (view.asksName)
                root.currentUser = view.typedName;
            root.signIn(password);
        }
        onOtherChosen: index => root.choose(index)
    }
}
