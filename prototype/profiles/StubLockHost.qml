import QtQuick
import Quickshell

// Engine-owned stub lock host for the prototype (never activates real WlSessionLock).
// In the real shell, this host owns WlSessionLock + PAM and mounts the profile's lock content
// inside the lock surface, falling back to built-in content if the part is missing or broken.
Scope {
    id: root

    required property var services
    required property var bus

    property bool ready: false
    property bool usingBuiltinFallback: true
    property string activeImpl: "builtin"
    property string lastError: ""
    property var contentObj: null

    Item {
        id: contentHost
    }

    Component {
        id: builtinLockContent

        Item {
            required property var tokens
            required property var services
            required property var bus
            property bool committed: true

            readonly property bool surfaceReady: true

            Text {
                text: "Built-in fallback lock content"
            }
        }
    }

    function clearContent() {
        if (contentObj) {
            contentObj.destroy();
            contentObj = null;
        }
    }

    function mountBuiltin(reason) {
        clearContent();
        contentObj = builtinLockContent.createObject(contentHost, {
            tokens: ({}),
            services: root.services,
            bus: root.bus,
            committed: true
        });
        ready = Boolean(contentObj && contentObj.surfaceReady === true);
        usingBuiltinFallback = true;
        activeImpl = "builtin";
        lastError = String(reason ?? "");
    }

    function applyPart(comp, implName, tokens, loadError) {
        if (!comp || (loadError && loadError !== "")) {
            mountBuiltin(loadError || "lock part missing; using built-in fallback");
            return;
        }

        const candidate = comp.createObject(contentHost, {
            screen: null,
            tokens: tokens || ({}),
            services: root.services,
            bus: root.bus,
            committed: true
        });

        if (!candidate || !(candidate instanceof Item) || candidate.surfaceReady !== true) {
            if (candidate) {
                try {
                    if (candidate.visible !== undefined)
                        candidate.visible = false;
                } catch (e) {}
                candidate.destroy();
            }
            mountBuiltin(`lock/${implName} is not a ready Item; using built-in fallback`);
            return;
        }

        clearContent();
        contentObj = candidate;
        ready = true;
        usingBuiltinFallback = false;
        activeImpl = String(implName || "");
        lastError = "";
    }

    Component.onCompleted: mountBuiltin("")
}
