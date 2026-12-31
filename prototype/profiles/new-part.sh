#!/usr/bin/env bash
set -euo pipefail

if [[ $# -ne 2 ]]; then
    echo "Usage: $0 SLOT NAME" >&2
    exit 2
fi

SLOT="$1"
NAME="$2"

if [[ ! "$SLOT" =~ ^[a-zA-Z0-9_-]+$ ]] || [[ ! "$NAME" =~ ^[a-z0-9_-]+$ ]]; then
    echo "ERROR: SLOT is one of the names in docs/SLOTS.md, NAME has small letters, digits, - and _" >&2
    exit 2
fi

SCRIPT_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
TARGET_DIR="$SCRIPT_DIR/slots/$SLOT/$NAME"
TARGET_FILE="$TARGET_DIR/Surface.qml"
META_FILE="$SCRIPT_DIR/slots/$SLOT/slot.json"

if [[ -e "$TARGET_FILE" ]]; then
    echo "ERROR: already exists: $TARGET_FILE" >&2
    exit 1
fi

ENGINE_HOSTED="false"
MUST_MAP="false"
if [[ -f "$META_FILE" ]]; then
    if command -v jq >/dev/null 2>&1; then
        ENGINE_HOSTED="$(jq -r '.engineHosted // false' "$META_FILE")"
        MUST_MAP="$(jq -r '.mustMap // false' "$META_FILE")"
    elif command -v python3 >/dev/null 2>&1; then
        read -r ENGINE_HOSTED MUST_MAP < <(python3 -c 'import json,sys; d=json.load(open(sys.argv[1])); print(str(bool(d.get("engineHosted",False))).lower(), str(bool(d.get("mustMap",False))).lower())' "$META_FILE")
    fi
fi

mkdir -p "$TARGET_DIR"

if [[ "$ENGINE_HOSTED" == "true" ]]; then
    cat >"$TARGET_FILE" <<EOF
import QtQuick
import Quickshell

Item {
    id: root

    property ShellScreen screen: null
    required property var tokens
    required property var services
    required property var bus
    property bool committed: false

    readonly property bool surfaceReady: true
    readonly property bool mustMap: false

    Text {
        anchors.centerIn: parent
        text: "${SLOT}/${NAME} · " + root.services.profile.name
        color: root.tokens?.fg ?? "#cad3f5"
    }
}
EOF
elif [[ "$MUST_MAP" == "true" ]]; then
    cat >"$TARGET_FILE" <<EOF
import QtQuick
import Quickshell
import Quickshell.Wayland

// qmllint disable uncreatable-type
PanelWindow {
    // qmllint enable uncreatable-type
    id: root

    required property var tokens
    required property var services
    required property var bus
    property bool committed: false

    readonly property bool surfaceReady: true
    readonly property bool mustMap: true
    readonly property string surfaceNamespace: WlrLayershell.namespace
    readonly property int thickness: Number(root.tokens?.thickness ?? 32)
    readonly property int reportedExclusiveZone: root.committed ? root.thickness : 0

    visible: root.committed
    color: "transparent"
    implicitHeight: root.thickness
    anchors { top: true; left: true; right: true }

    WlrLayershell.namespace: "muda-proto-${SLOT}-${NAME}"
    WlrLayershell.layer: WlrLayer.Top
    WlrLayershell.exclusionMode: ExclusionMode.Normal
    WlrLayershell.exclusiveZone: root.committed ? root.thickness : 0

    Rectangle {
        anchors.fill: parent
        color: root.tokens?.bg ?? "#181926"
        Text {
            anchors.centerIn: parent
            text: "${SLOT}/${NAME} · " + root.services.profile.name
            color: root.tokens?.fg ?? "#cad3f5"
        }
    }
}
EOF
else
    cat >"$TARGET_FILE" <<EOF
import QtQuick
import Quickshell
import Quickshell.Wayland

// qmllint disable uncreatable-type
PanelWindow {
    // qmllint enable uncreatable-type
    id: root

    required property var tokens
    required property var services
    required property var bus
    property bool committed: false

    property bool open: false
    readonly property bool surfaceReady: true
    readonly property bool mustMap: false
    readonly property string surfaceNamespace: WlrLayershell.namespace
    readonly property int reportedExclusiveZone: 0

    visible: root.committed && root.open
    color: "transparent"
    anchors { top: true; bottom: true; left: true; right: true }

    WlrLayershell.namespace: "muda-proto-${SLOT}-${NAME}"
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.exclusionMode: ExclusionMode.Ignore
    WlrLayershell.keyboardFocus: root.visible ? WlrKeyboardFocus.OnDemand : WlrKeyboardFocus.None

    Connections {
        target: root.bus
        function onSlotOpenChanged(slot: string, screenName: string, isOpen: bool): void {
            const myScreen = root.screen ? root.screen.name : "";
            if (slot === "${SLOT}" && (screenName === "" || screenName === myScreen))
                root.open = isOpen;
        }
    }

    Item {
        anchors.fill: parent
        focus: root.visible
        Keys.onEscapePressed: root.bus.close("${SLOT}", root.screen ? root.screen.name : "")
        MouseArea { anchors.fill: parent; onClicked: root.bus.close("${SLOT}", root.screen ? root.screen.name : "") }

        Rectangle {
            anchors.centerIn: parent
            width: Math.min(320, root.width - 32)
            height: 120
            radius: Number(root.tokens?.radius ?? 10)
            color: root.tokens?.bg ?? "#181926"
            border { width: 1; color: root.tokens?.border ?? "#363a4f" }
            Text {
                anchors.centerIn: parent
                text: "${SLOT}/${NAME} · " + root.services.profile.name
                color: root.tokens?.fg ?? "#cad3f5"
            }
        }
    }
}
EOF
fi

echo "Created $TARGET_FILE ($(wc -l <"$TARGET_FILE") lines)"
