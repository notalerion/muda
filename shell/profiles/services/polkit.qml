pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Io
import Caelestia.I18n
import qs.utils

// Engine-owned polkit facade; never logs or stores passwords.
// Loads PolkitHost.qml by URL so missing Quickshell.Services.Polkit never prevents shell startup.
Scope {
    id: root

    property bool hostActive: false
    property bool hasPolkitSlot: false
    property bool polkitDisabled: false
    readonly property bool polkitWanted: root.hostActive && root.hasPolkitSlot && !root.polkitDisabled
    property url polkitHostUrl: Qt.resolvedUrl("../PolkitHost.qml")
    readonly property var polkitAgent: polkitLoader.item

    // For a style without a prompt of its own: one of the system. Only one agent can be registered,
    // so ours waits until this one has ended
    property list<string> agents: ["/usr/lib/polkit-gnome/polkit-gnome-authentication-agent-1", "/usr/lib/polkit-kde-authentication-agent-1", "/usr/lib/mate-polkit/polkit-mate-authentication-agent-1", "/usr/bin/lxqt-policykit-agent"]

    Companion {
        id: systemAgent

        wanted: !root.polkitWanted
        notInstalled: 3
        command: ["sh", "-c", "for agent; do [ -x \"$agent\" ] && exec \"$agent\"; done; exit 3", "sh", ...root.agents]
    }

    readonly property bool oursMayRegister: root.polkitWanted && !systemAgent.running

    LazyLoader {
        id: polkitLoader

        active: root.oursMayRegister
        source: root.polkitHostUrl
    }

    Timer {
        id: refusedOrMissing

        interval: 1500
        running: root.oursMayRegister && !root.polkitAgent?.isRegistered
        onTriggered: {
            console.warn(root.polkitAgent ? "[profiles] PolkitAgent did not register (another authentication agent is already active); staying off." : "[profiles] PolkitHost failed to load (Quickshell.Services.Polkit unavailable); staying off.");
            root.polkitDisabled = true;
        }
    }

    readonly property bool active: Boolean(root.polkitAgent && root.polkitAgent.isActive && root.polkitAgent.flow)
    readonly property string message: active ? String(root.polkitAgent?.flow?.message ?? "") : ""
    readonly property string prompt: active ? String(root.polkitAgent?.flow?.inputPrompt ?? "") : ""
    readonly property bool responseVisible: active ? Boolean(root.polkitAgent?.flow?.responseVisible) : false
    readonly property string iconName: active ? String(root.polkitAgent?.flow?.iconName ?? "") : ""
    readonly property string actionId: active ? String(root.polkitAgent?.flow?.actionId ?? "") : ""
    // Whose password is asked
    readonly property string identity: active ? String(root.polkitAgent?.flow?.selectedIdentity?.displayName ?? "") : ""
    // pkexec names the program between quotes. Name and picture only come from what root installed
    readonly property string programPath: /[`'"\u2018\u201c](\/[^`'"\u2019\u201d]+)['"\u2019\u201d]/.exec(root.message)?.[1] ?? ""
    property var program: ({})
    readonly property string programName: root.program.path === root.programPath ? String(root.program.name ?? "") : ""
    readonly property string programIcon: root.program.path === root.programPath ? String(root.program.icon ?? "") : ""

    onProgramPathChanged: {
        root.program = {};
        programReader.stop();
        if (root.programPath !== "")
            programReader.call([root.programPath, Qt.locale().name], said => root.program = said, null);
    }

    // What one of our own programs wants, in words, and the whole command. pkexec's message leaves out the middle of it, so
    // polkit_ours.py looks at the process that asks. Anew for every question: the next one can have the same message
    property var found: ({})
    readonly property var ours: root.active ? root.found.ours ?? null : null
    readonly property string says: root.ours ? root.sentence(root.ours) : ""
    readonly property string command: root.active ? String(root.found.command ?? "") : ""
    readonly property var flow: root.polkitAgent?.flow ?? null

    property bool settled: false

    Timer {
        id: settling

        interval: 500
        onTriggered: root.settled = true
    }

    onFlowChanged: {
        root.settled = false;
        settling.restart();
        root.told = "";
        root.found = {};
        oursReader.ask += 1;
        oursReader.stop();
        if (root.flow && String(root.flow.actionId) === "org.freedesktop.policykit.exec") {
            oursReader.call([String(root.flow.message), String(oursReader.ask)], said => {
                if (root.flow && said.ask === String(oursReader.ask))
                    root.found = said;
            }, null);
        }
    }

    HelperProcess {
        id: oursReader

        // The answer to an earlier question must never dress up this one
        property int ask: 0

        script: "polkit_ours.py"
        python: ["python3", "-I"]
    }

    function sentence(said: var): string {
        const more = Number(said.more ?? 0);
        const names = (said.names ?? []).join(", ") + (more > 0 ? " " + Tr.tr("and %1 more").arg(more) : "");
        const parts = said.parts ?? -1;
        switch (said.what) {
        case "install":
            return parts === 0 ? Tr.tr("Install %1").arg(names) : parts === 1 ? Tr.tr("Install %1 and 1 part it needs").arg(names) : parts > 1 ? Tr.tr("Install %1 and %2 parts it needs").arg(names).arg(parts) : Tr.tr("Install %1 and what it needs").arg(names);
        case "needed":
            return Tr.tr("Install parts that another program needs: %1").arg(names);
        case "programs":
            return Tr.tr("Bring the system up to date and install %1").arg(names);
        case "strangers":
            return Tr.tr("Install a program made by other users: %1").arg(names);
        case "remove":
            return Tr.tr("Remove %1").arg(names);
        case "update":
            return Tr.tr("Install updates");
        case "updateNoPoint":
            return Tr.tr("Install updates, without a restore point");
        case "renew":
            return Tr.tr("Renew Muda's part for the system");
        case "point":
            return Tr.tr("Make a restore point");
        case "back":
            return Tr.tr("Go back to restore point %1 at the next start").arg(names);
        case "undo":
            return Tr.tr("Take back the last update");
        case "pacnew-show":
            return Tr.tr("Compare a settings file with the new one: %1").arg(names);
        case "pacnew-keep":
            return Tr.tr("Keep your own settings file: %1").arg(names);
        case "pacnew-take":
            return Tr.tr("Replace a settings file with the new one: %1").arg(names);
        case "bootmenu":
            return Tr.tr("Show restore points in the start menu of the computer");
        case "prepare":
            return Tr.tr("Prepare this computer for restore points");
        case "account-add":
            return Tr.tr("Add an account to this computer");
        case "admin-add":
            return Tr.tr("Add an administrator to this computer");
        case "sign-in-on":
            return Tr.tr("Sign you in without a password when the computer starts");
        case "sign-in-off":
            return Tr.tr("Ask for a password when the computer starts");
        case "guest-on":
            return Tr.tr("Switch on the guest account");
        case "guest-off":
            return Tr.tr("Switch off the guest account");
        case "disk-password":
            return names ? Tr.tr("Change the password that opens the locked disk when the computer starts: %1").arg(names) : Tr.tr("Change the password that opens the locked disk when the computer starts");
        case "security-install":
            return Tr.tr("Add Muda's protection to the system");
        case "security-remove":
            return Tr.tr("Take Muda's protection out of the system");
        }
        return "";
    }

    HelperProcess {
        id: programReader

        script: "polkit_app.py"
        python: ["python3", "-I"]
    }

    // What the system tells besides the question, as that the account is locked and for how many minutes: that comes in two lines
    property string told: ""

    Connections {
        target: root.polkitAgent?.flow ?? null

        function onSupplementaryMessageChanged(): void {
            const f = root.polkitAgent?.flow;
            const line = String(f?.supplementaryMessage ?? "").trim();
            if (line !== "" && !f.supplementaryIsError && !root.told.includes(line))
                root.told = (root.told + " " + line).trim();
        }
    }

    onActiveChanged: root.told = ""

    readonly property string error: {
        const f = root.flow;
        if (!f)
            return "";
        if (f.supplementaryIsError && f.supplementaryMessage)
            return String(f.supplementaryMessage);
        if (root.told !== "")
            return root.told;
        if (f.failed)
            return Tr.tr("Authentication failed");
        return "";
    }

    // What was asked last: the words stay while the window fades out
    property var asked: ({})
    readonly property var asks: [root.message, root.prompt, root.iconName, root.actionId, root.identity, root.program, root.found]
    onAsksChanged: Qt.callLater(root.keep)

    function keep(): void {
        if (root.active)
            root.asked = { message: root.message, prompt: root.prompt, iconName: root.iconName, actionId: root.actionId, identity: root.identity, programPath: root.programPath, programName: root.programName, programIcon: root.programIcon, ours: root.ours, says: root.says, command: root.command };
    }

    function submit(pw) {
        const f = root.polkitAgent ? root.polkitAgent.flow : null;
        if (f && f.isResponseRequired && root.settled) {
            root.told = "";
            f.submit(String(pw ?? ""));
        }
    }

    function cancel() {
        const f = root.polkitAgent ? root.polkitAgent.flow : null;
        if (f)
            f.cancelAuthenticationRequest();
    }
}
