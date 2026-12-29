// SPDX-License-Identifier: GPL-3.0-or-later
pragma ComponentBehavior: Bound

import QtQuick
import ".."

// Bluetooth: own devices, and the ones around while the page is open
Column {
    id: root

    property var kit: null
    property var nState: null
    property var sys: null
    property var services: null

    readonly property var bt: root.services?.bluetooth ?? null
    readonly property var pairing: root.bt?.pairing ?? null
    property string renaming: ""

    spacing: 18

    function tr(text: string): string {
        return root.kit ? root.kit.tr(text) : text;
    }

    function picture(kind: string): string {
        const known = [["head", "speaker"], ["audio", "speaker"], ["phone", "phone"], ["keyboard", "keyboard"], ["mouse", "mouse"], ["gaming", "games"]];
        return known.find(k => kind.includes(k[0]))?.[1] ?? (kind === "" ? "bluetooth" : "devices_other");
    }

    Component.onCompleted: {
        root.bt?.clearError();
        root.bt?.watch(true);
    }
    Component.onDestruction: root.bt?.watch(false)

    Group {
        kit: root.kit
        title: root.tr("Bluetooth")

        Toggle {
            kit: root.kit
            enabled: Boolean(root.bt?.available) && !root.bt.busy
            title: root.tr("Bluetooth")
            sub: root.bt?.problemText || `${root.tr("Others see this computer as")} ${root.bt?.ownName ?? ""}`
            on: Boolean(root.bt?.enabled)
            onMoved: v => root.bt.setEnabled(v)
        }
        Line {
            kit: root.kit
            visible: sub !== ""
            bad: true
            title: root.tr("That did not work")
            sub: root.bt?.error ?? ""
        }
    }

    Group {
        kit: root.kit
        visible: root.pairing !== null
        title: root.tr("Pairing")

        Line {
            kit: root.kit
            title: root.pairing?.name ?? ""
            sub: ({
                    confirm: root.pairing?.code ? root.tr("Does the device show the same code?") : root.tr("Allow this device to connect?"),
                    type: root.tr("Type this code on the device, then press Enter there."),
                    enter: root.tr("Enter the code that the device shows.")
                })[root.pairing?.step ?? ""] ?? root.tr("Connecting...")
            actions: [
                ...(root.pairing?.step === "confirm" ? [{ text: root.tr("Yes"), run: () => root.bt.answerPairing(true) }] : []),
                { text: root.pairing?.step === "confirm" ? root.tr("No") : root.tr("Cancel"), run: () => root.bt.answerPairing(false) }
            ]
        }
        Text {
            x: 18
            visible: text !== ""
            text: root.pairing?.code ?? ""
            color: root.kit?.fg ?? "#f2f2f2"
            font {
                family: root.kit?.dotFont ?? "Doto"
                pixelSize: 44
                weight: Font.Black
                variableAxes: ({ "ROND": 100, "wght": 900 })
            }
        }
        Entry {
            id: code

            kit: root.kit
            visible: root.pairing?.step === "enter"
            title: root.tr("Code, then Enter")
            onAccepted: {
                root.bt.answerPairing(code.text);
                code.text = "";
            }
        }
    }

    Repeater {
        model: root.bt?.enabled ? [true, false] : []

        Group {
            id: group

            required property bool modelData
            readonly property var list: (root.bt?.devices ?? []).filter(d => (d.paired || d.connected) === group.modelData && (group.modelData || d.name))

            kit: root.kit
            title: group.modelData ? root.tr("Your devices") : root.tr("Around you")

            Repeater {
                model: group.list.length

                Column {
                    id: entry

                    required property int index
                    readonly property var d: group.list[entry.index] ?? ({})

                    width: parent.width

                    Line {
                        kit: root.kit
                        icon: root.picture(entry.d.icon ?? "")
                        title: entry.d.name || root.tr("Unknown device")
                        sub: entry.d.connecting ? root.tr("Connecting...") : entry.d.connected ? root.tr("Connected") : ""
                        value: entry.d.battery >= 0 ? `${Math.round(entry.d.battery * 100)} %` : ""
                        actions: !group.modelData ? [{ text: root.tr("Pair"), off: root.pairing !== null, run: () => root.bt.pair(entry.d.id) }] : [
                            { text: root.tr("Rename"), run: () => root.renaming = root.renaming === entry.d.id ? "" : entry.d.id },
                            { text: root.tr("Remove"), run: () => root.bt.forget(entry.d.id) },
                            { text: entry.d.connected ? root.tr("Disconnect") : root.tr("Connect"), off: Boolean(entry.d.connecting), run: () => root.bt.toggleDevice(entry.d.id) }
                        ]
                    }
                    Entry {
                        id: field

                        kit: root.kit
                        visible: group.modelData && root.renaming !== "" && root.renaming === entry.d.id
                        title: root.tr("New name, then Enter")
                        onVisibleChanged: {
                            if (visible) {
                                field.text = entry.d.name;
                                field.input.forceActiveFocus();
                                field.input.selectAll();
                            }
                        }
                        onAccepted: {
                            if (field.text.trim() !== "")
                                root.bt.rename(entry.d.id, field.text);
                            root.renaming = "";
                        }
                    }
                }
            }

            Line {
                kit: root.kit
                visible: group.list.length === 0
                title: group.modelData ? root.tr("No devices yet") : root.bt?.discovering ? root.tr("Looking for devices...") : root.tr("No devices found")
            }
        }
    }
}
