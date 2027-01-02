// SPDX-License-Identifier: GPL-3.0-or-later
//
// The sign-in of the style windows: SignIn.qml is that of its lock (prototype/profiles/slots/lock/windows), with what SDDM knows.
pragma ComponentBehavior: Bound

import QtQuick

Login {
    id: root

    readonly property var powerSigns: ({ sleep: "sleep", off: "power", restart: "arrow-counterclockwise" })

    color: "#0B172A"
    uiFont: root.cfgStr("fontFamily", "Selawik")

    Component.onCompleted: root.begin()
    onAccountChosen: view.forget()
    onFieldNeeded: view.typeIn("")
    boardSign: false
    boardLook: ({ ground: "#202020", key: "#3a3a3a", ink: "#ffffff", corner: 6 })

    SignIn {
        id: view

        anchors.fill: parent
        focus: true
        passwordView: !root.cfgBool("startOnCurtain", false)
        picture: root.picture !== "" ? Qt.resolvedUrl(root.picture) : ""
        family: Qt.fontFamilies().includes(root.uiFont) ? root.uiFont : "Noto Sans"
        accent: root.cfgStr("accent", "") || root.sessionAccent || "#4cc2ff"
        tr: root.tr

        time: root.timeText
        date: root.dateText
        name: root.typingName ? root.tr("Someone else") : root.resolvedDisplayName
        avatar: root.resolvedAvatar !== "" ? Qt.resolvedUrl(root.resolvedAvatar) : ""
        busy: root.working
        error: root.errorText
        emptyAllowed: true
        asksName: root.typingName
        capsLight: root.keyboardRef?.capsLock

        others: [
            ...(root.accounts.length > 1 || root.hidesAccounts ? root.accounts : []),
            ...(root.hidesAccounts ? [{ id: "", name: root.tr("Someone else") }] : [])
        ].map(one => Object.assign({ chosen: root.typingName ? one.id === "" : one.id === root.currentUser }, one))
        buttons: [
            { hint: root.tr("Keyboard on the screen"), sign: "keyboard", text: () => "", run: () => root.boardOpen = !root.boardOpen },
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
        power: root.powers(["sleep", "off", "restart"]).map(one => Object.assign({ sign: root.powerSigns[one.id] }, one))

        onEntered: password => {
            if (root.typingName)
                root.currentUser = view.typedName;
            root.signIn(password);
        }
        onOtherChosen: index => root.choose(index)
    }
}
