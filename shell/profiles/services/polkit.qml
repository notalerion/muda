pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Io
import Caelestia.I18n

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

    onPolkitWantedChanged: {
        if (polkitWanted && (!polkitLoader.item || !polkitLoader.item.isRegistered))
            polkitRegTimer.restart();
        else
            polkitRegTimer.stop();
    }

    // For a style without a prompt of its own: one of the system. Only one agent can be registered,
    // so ours waits until this one has ended
    property list<string> agents: ["/usr/lib/polkit-gnome/polkit-gnome-authentication-agent-1", "/usr/lib/polkit-kde-authentication-agent-1", "/usr/lib/mate-polkit/polkit-mate-authentication-agent-1", "/usr/bin/lxqt-policykit-agent"]

    Process {
        id: systemAgent

        property bool resting: false
        property int ends: 0

        running: !root.polkitWanted && !resting
        // Ended by itself: again, later each time. 3 = none is installed
        onExited: code => {
            if (root.polkitWanted || code === 3)
                return;
            ends += 1;
            resting = true;
            agentRest.restart();
        }
        command: ["sh", "-c", "for agent; do [ -x \"$agent\" ] && exec \"$agent\"; done; exit 3", "sh", ...root.agents]
    }

    Timer {
        id: agentRest

        interval: Math.min(300, 2 ** systemAgent.ends) * 1000
        onTriggered: systemAgent.resting = false
    }

    LazyLoader {
        id: polkitLoader

        active: root.polkitWanted && !systemAgent.running
        source: root.polkitHostUrl
        onLoadingChanged: {
            if (root.polkitWanted && !loading && !item) {
                polkitRegTimer.stop();
                console.warn("[profiles] PolkitHost failed to load (Quickshell.Services.Polkit unavailable); staying off.");
                root.polkitDisabled = true;
            }
        }
        onItemChanged: {
            if (item && item.isRegistered)
                polkitRegTimer.stop();
            else if (root.polkitWanted)
                polkitRegTimer.restart();
        }
    }

    Connections {
        target: root.polkitAgent
        ignoreUnknownSignals: true

        function onIsRegisteredChanged(): void {
            if (root.polkitAgent && root.polkitAgent.isRegistered)
                polkitRegTimer.stop();
        }
    }

    Timer {
        id: polkitRegTimer

        interval: 1500
        repeat: false
        onTriggered: {
            if (!root.polkitWanted)
                return;
            if (systemAgent.running) {
                polkitRegTimer.restart();
                return;
            }
            if (!polkitLoader.item) {
                console.warn("[profiles] PolkitHost failed to load (Quickshell.Services.Polkit unavailable); staying off.");
                root.polkitDisabled = true;
            } else if (!polkitLoader.item.isRegistered) {
                console.warn("[profiles] PolkitAgent did not register (another authentication agent is already active); staying off.");
                root.polkitDisabled = true;
            }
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
        programReader.running = false;
        // Set here: a bound command may still name the program before
        if (root.programPath !== "")
            programReader.exec(["python3", "-I", Qt.resolvedUrl("polkit_app.py").toString().replace(/^file:\/\//, ""), root.programPath, Qt.locale().name]);
    }

    // What one of our own programs wants, in words, and the whole command. pkexec's message leaves out the middle of it, so
    // polkit_ours.py looks at the process that asks. Anew for every question: the next one can have the same message
    property var found: ({})
    readonly property var ours: root.active ? root.found.ours ?? null : null
    readonly property string says: root.ours ? root.sentence(root.ours) : ""
    readonly property string command: root.active ? String(root.found.command ?? "") : ""
    readonly property var flow: root.polkitAgent?.flow ?? null

    onFlowChanged: {
        root.found = {};
        oursReader.ask += 1;
        oursReader.running = false;
        if (root.flow && String(root.flow.actionId) === "org.freedesktop.policykit.exec") {
            oursReader.exec(["python3", "-I", Qt.resolvedUrl("polkit_ours.py").toString().replace(/^file:\/\//, ""), String(root.flow.message), String(oursReader.ask)]);
        }
    }

    Process {
        id: oursReader

        // The answer to an earlier question must never dress up this one
        property int ask: 0

        stdout: StdioCollector {
            onStreamFinished: {
                try {
                    const said = JSON.parse(text);
                    if (root.flow && said.ask === String(oursReader.ask))
                        root.found = said;
                } catch (e) {}
            }
        }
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
        case "guest-on":
            return Tr.tr("Switch on the guest account");
        case "guest-off":
            return Tr.tr("Switch off the guest account");
        case "limits":
            return Tr.tr("Change the time limits of %1").arg(names);
        case "security-install":
            return Tr.tr("Add Muda's protection to the system");
        case "security-remove":
            return Tr.tr("Take Muda's protection out of the system");
        case "battery-install":
            return Tr.tr("Add the power saving for a low battery to the system");
        case "battery-remove":
            return Tr.tr("Take the power saving for a low battery out of the system");
        }
        return "";
    }

    Process {
        id: programReader

        stdout: StdioCollector {
            onStreamFinished: {
                try {
                    root.program = JSON.parse(text);
                } catch (e) {}
            }
        }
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
        if (!active)
            return "";
        const f = root.polkitAgent.flow;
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
        if (f && f.isResponseRequired) {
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
