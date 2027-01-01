// SPDX-License-Identifier: GPL-3.0-or-later
// From: slots/bar/windows/AwakeButton.qml and slots/bar/nothing/BarSigns.qml, which each had their own
// The signs of a bar that are only there while something goes on. `picture` is a name; the style has the drawing of it
import QtQuick

QtObject {
    id: root

    required property var services
    readonly property var power: root.services.power
    readonly property var later: root.power.later
    readonly property var notes: root.services.notifications
    readonly property var access: root.services.access

    function tr(text: string): string {
        return root.services.i18n.tr(text);
    }

    function settings(page: string): void {
        root.services.session.openSettings(page);
    }

    component Sign: QtObject {
        property string kind
        property string picture: kind
        property bool on
        property bool idle: false
        property string tip
        property string label
        property string slot
        property string page
        property var press: null
    }

    component InUse: Sign {
        id: inUse

        on: inUse.tip !== ""
        tip: root.services.privacy?.inUse[inUse.kind] ?? ""
        press: () => root.services.privacy.openAccess(inUse.kind)
    }

    readonly property list<QtObject> uses: [
        InUse { kind: "camera" },
        InUse {
            readonly property string talking: root.services.talkKey?.sentence ?? ""
            readonly property string unheard: root.services.silentMicrophone?.sentence ?? ""

            kind: "microphone"
            picture: talking ? "talks" : unheard ? "unheard" : "microphone"
            tip: talking || unheard || (root.services.privacy?.inUse.microphone ?? "")
        }
    ]

    readonly property list<QtObject> goesOn: [
        Sign {
            kind: "awake"
            on: Boolean(root.power.awake)
            label: root.power.awakeLeft
            tip: root.power.awakeProgram !== "" && !root.power.awakeByHand ? root.tr("Awake while %1 runs").arg(root.power.awakeProgram) : root.power.awakeUntil > 0 ? root.tr("Awake until %1").arg(root.services.clock.time(new Date(root.power.awakeUntil))) : root.tr("Awake until you turn it off")
            page: "power"
            press: () => root.power.keepAwake(-1)
        },
        Sign {
            kind: "later"
            picture: root.later.what === "sleep" ? "sleep" : "off"
            on: Boolean(root.later.on)
            label: root.later.left
            tip: `${root.later.status} · ${root.tr("press to turn it off")}`
            page: "power"
            press: () => root.later.cancel()
        },
        Sign {
            kind: "focus"
            picture: root.notes.onBreak ? "break" : "focus"
            on: label !== ""
            label: root.notes.focusText ?? ""
            tip: root.tr(root.notes.onBreak ? "Break" : "Focus session")
            slot: "notifications"
        }
    ]

    readonly property list<QtObject> keys: [
        Sign {
            kind: "pointer"
            on: root.access.pointerKeys.on
            idle: !root.access.pointerKeys.moving
            tip: root.access.pointerKeys.sentence
            press: () => root.settings("accessibility")
        },
        Sign {
            kind: "screen"
            on: root.access.screenKeys.on
            idle: !root.access.screenKeys.open
            tip: root.tr("On-screen keyboard")
            press: () => root.access.screenKeys.toggle()
        }
    ]
}
