// SPDX-License-Identifier: GPL-3.0-or-later
// From: prototype/profiles/slots/polkit, where each style had its own
// What is asked and what is typed, without a look. `field` holds the only copy of the password: it is emptied before the answer
// is sent, at an error, at a new question, when it is cancelled and when it goes. Nothing is kept or written.
import QtQuick
import "Secret.js" as Secret

Item {
    id: root

    required property var services
    required property TextInput field
    property bool shown: false
    property bool detailsShown: false

    readonly property var polkit: root.services?.polkit ?? null
    readonly property var ask: root.polkit?.active ? root.polkit : root.polkit?.asked ?? null
    readonly property string iconName: String(root.ask?.iconName ?? "").trim()
    readonly property string rawMessage: String(root.ask?.message ?? "").trim()
    readonly property string rawPrompt: String(root.ask?.prompt ?? "").trim()
    readonly property string says: String(root.ask?.says ?? "")
    readonly property string ownName: root.says !== "" ? String(root.ask?.ours?.name ?? "") : ""
    readonly property string command: String(root.ask?.command ?? "")
    readonly property string wish: root.says || root.rawMessage || root.tr("Administrator privileges are required to perform this action.")
    readonly property string errorText: String(root.polkit?.error ?? "").trim()
    readonly property bool responseVisible: Boolean(root.polkit?.responseVisible)
    readonly property string keysNote: root.responseVisible ? "" : root.services?.layouts?.passwordNote ?? ""
    readonly property bool canSubmit: (root.polkit?.settled ?? false) && (root.rawPrompt === "" || root.field.text.length > 0)

    signal dismissRequested()
    signal refused()

    function tr(text: string): string {
        return root.services?.i18n?.tr(text) ?? text;
    }

    function askAgain(): void {
        Secret.wipe(root.field);
        root.field.forceActiveFocus();
    }

    function cancel(): void {
        Secret.wipe(root.field);
        root.dismissRequested();
    }

    function submit(): void {
        if (!root.canSubmit)
            return;
        const typed = root.field.text;
        Secret.wipe(root.field);
        root.polkit.submit(typed);
        if (!root.polkit.active)
            root.dismissRequested();
    }

    focus: true
    Keys.onEscapePressed: root.cancel()

    Component.onCompleted: root.field.forceActiveFocus()
    Component.onDestruction: {
        if (root.field)
            Secret.wipe(root.field);
    }

    onRawMessageChanged: root.detailsShown = false
    onErrorTextChanged: {
        if (root.errorText === "")
            return;
        root.askAgain();
        root.refused();
    }

    Connections {
        target: root.polkit

        function onFlowChanged(): void {
            Secret.wipe(root.field);
            root.detailsShown = false;
        }

        function onActiveChanged(): void {
            if (root.polkit.active)
                root.askAgain();
            else
                Secret.wipe(root.field);
        }
    }
}
