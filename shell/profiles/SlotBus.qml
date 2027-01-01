import QtQuick
import Quickshell
import Caelestia.Services

Scope {
    id: root

    property var openByScreen: ({})

    signal event(topic: string, screenName: string, payload: var)
    signal slotOpenChanged(slot: string, screenName: string, open: bool)

    function emit(topic, screenName, payload) {
        root.event(String(topic ?? ""), String(screenName ?? ""), payload === undefined ? null : payload);
    }

    function isOpen(slot, screenName) {
        const key = String(screenName ?? "");
        return root.openByScreen[key] === slot;
    }

    function open(slot, screenName) {
        if (!slot)
            return;
        const key = String(screenName ?? "");
        if (SessionManager.locked) {
            root.close(slot, key);
            return;
        }
        const prev = root.openByScreen[key] ?? "";
        if (prev !== "" && prev !== slot) {
            root.openByScreen[key] = "";
            root.slotOpenChanged(prev, key, false);
            root.event("slot.close", key, { slot: prev, open: false });
        }
        root.openByScreen[key] = slot;
        root.slotOpenChanged(slot, key, true);
        root.event("slot.open", key, { slot: slot, open: true });
    }

    function close(slot, screenName) {
        if (!slot)
            return;
        const key = String(screenName ?? "");
        if (root.openByScreen[key] === slot)
            root.openByScreen[key] = "";
        root.slotOpenChanged(slot, key, false);
        root.event("slot.close", key, { slot: slot, open: false });
    }

    function toggle(slot, screenName) {
        if (!slot)
            return;
        if (isOpen(slot, screenName))
            close(slot, screenName);
        else
            open(slot, screenName);
    }

    function closeAll(screenName) {
        const all = String(screenName ?? "") === "";
        for (const key of all ? Object.keys(root.openByScreen) : [String(screenName)]) {
            if (root.openByScreen[key])
                close(root.openByScreen[key], key);
        }
        if (all)
            root.openByScreen = ({});
    }

    Connections {
        target: SessionManager

        function onLockedChanged(): void {
            if (SessionManager.locked)
                root.closeAll("");
        }
    }
}
