// SPDX-License-Identifier: GPL-3.0-or-later
pragma ComponentBehavior: Bound

import QtQuick

// What a saved network has besides its address, as rows for a Group. It counts from the next connection on
Column {
    id: root

    property var kit: null
    property var net: null
    property string uuid: ""
    property string card: ""
    property var profile: null
    property bool custom: false
    property var qr: []
    property string qrError: ""

    width: parent?.width ?? 0
    visible: root.profile !== null

    function tr(text: string): string {
        return root.kit ? root.kit.tr(text) : text;
    }

    function load(): void {
        root.profile = null;
        root.qr = [];
        root.qrError = "";
        root.custom = false;
        const asked = root.uuid;
        if (asked !== "")
            root.net.readProfile(asked, p => {
                if (asked === root.uuid)
                    root.profile = p;
            });
    }

    function set(changes: var): void {
        root.net.changeProfile(root.uuid, changes, p => {
            if (p)
                root.profile = p;
        });
    }

    onUuidChanged: root.load()
    Component.onCompleted: root.load()

    Line {
        kit: root.kit
        visible: Boolean(root.profile?.signIn) || root.card !== ""
        title: root.tr("Sign-in")
        sub: !root.profile?.signIn ? root.tr("If the cable wants a user name") : root.profile.user + (root.profile.unchecked ? `\n${root.tr("The certificate of this network is not checked: somebody else could pretend to be it.")}` : "")
        bad: Boolean(root.profile?.unchecked)
        actions: [{ text: root.profile?.signIn ? root.tr("Change") : root.tr("Sign in"), run: () => root.card !== "" ? root.net.signInCable(root.card) : root.net.signIn(root.net.known.find(k => k.uuid === root.uuid)?.ssid ?? "") }]
    }
    Choice {
        kit: root.kit
        title: root.tr("Compatibility")
        sub: root.tr("For this network only")
        choices: [["automatic", root.tr("Automatic")], ["old", root.tr("Old equipment")], ["custom", root.tr("Custom")]].map(c => ({ text: c[1], value: c[0] }))
        value: root.custom ? "custom" : root.profile?.compatibility ?? "automatic"
        onPicked: v => {
            root.custom = v === "custom";
            if (v !== "custom")
                root.set({ compatibility: v });
        }
    }
    Column {
        width: parent.width
        visible: root.custom || root.profile?.compatibility === "custom"

        Toggle {
            kit: root.kit
            visible: Boolean(root.profile?.signIn)
            title: root.tr("Older encryption for the sign-in")
            sub: "TLS 1.0, TLS 1.1"
            on: Boolean(root.profile?.tls)
            onMoved: v => root.set({ tls: v })
        }
        Toggle {
            kit: root.kit
            visible: Boolean(root.profile?.wifi)
            title: root.tr("Protected management frames optional")
            on: Boolean(root.profile?.frames)
            onMoved: v => root.set({ frames: v })
        }
        Toggle {
            kit: root.kit
            visible: Boolean(root.profile?.personal)
            title: root.tr("WPA2 only")
            on: Boolean(root.profile?.wpa2)
            onMoved: v => root.set({ wpa2: v })
        }
        Toggle {
            kit: root.kit
            title: root.tr("Patient with the address")
            sub: root.tr("Slow or strict router, cable without one")
            on: Boolean(root.profile?.dhcp)
            onMoved: v => root.set({ dhcp: v })
        }
        Toggle {
            kit: root.kit
            visible: Boolean(root.profile?.wifi)
            title: root.tr("Keep the card awake")
            sub: root.tr("Weak signal; uses more battery")
            on: Boolean(root.profile?.power)
            onMoved: v => root.set({ power: v })
        }
        Toggle {
            kit: root.kit
            title: root.tr("IPv6")
            sub: root.tr("Off where it is broken")
            on: Boolean(root.profile?.ipv6)
            onMoved: v => root.set({ ipv6: v })
        }
        Choice {
            kit: root.kit
            visible: Boolean(root.profile?.wifi)
            title: root.tr("Band")
            choices: [["", root.tr("Automatic")], ["2.4", "2.4 GHz"], ["5", "5 GHz"], ["6", "6 GHz"]].map(c => ({ text: c[1], value: c[0] }))
            value: root.profile?.band ?? ""
            onPicked: v => root.set({ band: v })
        }
    }
    Toggle {
        kit: root.kit
        title: root.tr("Use this network first")
        sub: root.tr("When there are two at once")
        on: Boolean(root.profile?.first)
        onMoved: v => root.set({ first: v })
    }
    Choice {
        kit: root.kit
        title: root.tr("Address of the card")
        choices: [["", root.tr("Default")], ["fixed", root.tr("The real one")], ["stable", root.tr("Random, same here")], ["random", root.tr("Random each time")]].map(c => ({ text: c[1], value: c[0] }))
        value: root.profile?.mac ?? ""
        otherText: root.tr("Custom")
        onPicked: v => root.set({ mac: v })
    }
    Toggle {
        kit: root.kit
        visible: Boolean(root.profile?.wifi)
        title: root.tr("Hidden network")
        sub: root.tr("It does not show its name")
        on: Boolean(root.profile?.hidden)
        onMoved: v => root.set({ hidden: v })
    }
    Toggle {
        kit: root.kit
        title: root.tr("Automatic proxy")
        on: root.profile?.proxy === "auto"
        onMoved: v => root.set({ proxy: v ? "auto" : "none", proxyUrl: script.text.trim() })
    }
    Entry {
        id: script

        kit: root.kit
        visible: root.profile?.proxy === "auto"
        title: root.tr("Its script, then Enter")
        hint: "http://proxy/proxy.pac"
        text: root.profile?.proxyUrl ?? ""
        onAccepted: root.set({ proxy: "auto", proxyUrl: text.trim() })
    }
    Line {
        kit: root.kit
        visible: Boolean(root.profile?.shares)
        title: root.tr("Share")
        sub: root.qrError || root.tr("A code for the phone; the password is in it")
        bad: root.qrError !== ""
        actions: [
            {
                text: root.qr.length > 0 ? root.tr("Hide") : root.tr("Show"),
                run: () => {
                    root.qrError = "";
                    if (root.qr.length > 0)
                        root.qr = [];
                    else
                        root.net.shareProfile(root.uuid, r => {
                            root.qr = r.rows;
                            root.qrError = r.error;
                        });
                }
            }
        ]
    }
    Item {
        width: parent.width
        height: code.height + 24
        visible: root.qr.length > 0

        Rectangle {
            id: code

            readonly property int dot: 5

            x: 18
            y: 12
            width: root.qr.length * dot + 24
            height: width
            radius: 12
            color: "#ffffff"

            Repeater {
                model: root.qr

                Row {
                    id: line

                    required property string modelData
                    required property int index

                    x: 12
                    y: 12 + line.index * code.dot

                    Repeater {
                        model: line.modelData.length

                        Rectangle {
                            required property int index

                            width: code.dot
                            height: code.dot
                            color: line.modelData[index] === "1" ? "#000000" : "transparent"
                        }
                    }
                }
            }
        }
    }
}
