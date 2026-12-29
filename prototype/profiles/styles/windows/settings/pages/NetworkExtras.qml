// SPDX-License-Identifier: GPL-3.0-or-later
pragma ComponentBehavior: Bound

import QtQuick

// What a saved network has besides its address: sign-in, address of the card, proxy, share, and
// the compatibility with old equipment. All of it counts from the next connection on.
Column {
    id: root

    property var page: null
    property string uuid: ""
    // Of a cable: may sign in too
    property string card: ""
    readonly property var net: root.page?.services?.network ?? null
    property var profile: null
    property var qr: []
    property string qrError: ""

    width: root.page?.width ?? 0
    spacing: root.page?.spacing ?? 4
    visible: root.profile !== null

    function load(): void {
        root.profile = null;
        root.qr = [];
        root.qrError = "";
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

    LinkRow {
        page: root.page
        visible: Boolean(root.profile?.signIn) || root.card !== ""
        icon: "person"
        title: root.page.tr("Sign-in")
        sub: !root.profile?.signIn ? root.page.tr("For networks that want a user name on the cable too") : root.profile.user + (root.profile.unchecked ? `\n${root.page.tr("The certificate of this network is not checked: somebody else could pretend to be it.")}` : "")
        arrow: false

        PushButton {
            anchors.right: parent.right
            anchors.rightMargin: 16
            anchors.verticalCenter: parent.verticalCenter
            page: root.page
            text: root.profile?.signIn ? root.page.tr("Change") : root.page.tr("Sign in")
            onClicked: root.card !== "" ? root.net.signInCable(root.card) : root.net.signIn(root.net.known.find(k => k.uuid === root.uuid)?.ssid ?? "")
        }
    }
    Expander {
        page: root.page
        icon: "tune"
        title: root.page.tr("Compatibility")
        sub: root.page.tr("For this network only, when it does not work otherwise")
        value: root.profile?.compatibility === "old" ? root.page.tr("Old equipment") : root.profile?.compatibility === "custom" || custom.wanted ? root.page.tr("Custom") : root.page.tr("Automatic")

        InnerCombo {
            page: root.page
            title: root.page.tr("Compatibility")
            choices: [["automatic", root.page.tr("Automatic")], ["old", root.page.tr("Old equipment")], ["custom", root.page.tr("Custom")]].map(c => ({ text: c[1], value: c[0] }))
            value: custom.wanted ? "custom" : root.profile?.compatibility ?? "automatic"
            onPicked: v => {
                custom.wanted = v === "custom";
                if (v !== "custom")
                    root.set({ compatibility: v });
            }
        }
        Column {
            id: custom

            property bool wanted: false

            width: parent.width
            visible: custom.wanted || root.profile?.compatibility === "custom"

            InnerRow {
                page: root.page
                visible: Boolean(root.profile?.signIn)
                title: root.page.tr("Older encryption for the sign-in")
                sub: "TLS 1.0, TLS 1.1"

                RowSwitch {
                    anchors.rightMargin: 16
                    page: root.page
                    on: Boolean(root.profile?.tls)
                    onMoved: v => root.set({ tls: v })
                }
            }
            InnerRow {
                page: root.page
                visible: Boolean(root.profile?.wifi)
                title: root.page.tr("Protected management frames optional")

                RowSwitch {
                    anchors.rightMargin: 16
                    page: root.page
                    on: Boolean(root.profile?.frames)
                    onMoved: v => root.set({ frames: v })
                }
            }
            InnerRow {
                page: root.page
                visible: Boolean(root.profile?.personal)
                title: root.page.tr("WPA2 only")
                sub: root.page.tr("Where WPA2 and WPA3 together fail")

                RowSwitch {
                    anchors.rightMargin: 16
                    page: root.page
                    on: Boolean(root.profile?.wpa2)
                    onMoved: v => root.set({ wpa2: v })
                }
            }
            InnerRow {
                page: root.page
                title: root.page.tr("Patient with the address")
                sub: root.page.tr("For slow or strict routers, and a cable without a router")

                RowSwitch {
                    anchors.rightMargin: 16
                    page: root.page
                    on: Boolean(root.profile?.dhcp)
                    onMoved: v => root.set({ dhcp: v })
                }
            }
            InnerRow {
                page: root.page
                visible: Boolean(root.profile?.wifi)
                title: root.page.tr("Keep the card awake")
                sub: root.page.tr("For weak signal and old access points; uses more battery")

                RowSwitch {
                    anchors.rightMargin: 16
                    page: root.page
                    on: Boolean(root.profile?.power)
                    onMoved: v => root.set({ power: v })
                }
            }
            InnerRow {
                page: root.page
                title: root.page.tr("IPv6")
                sub: root.page.tr("Off for routers where it is broken")

                RowSwitch {
                    anchors.rightMargin: 16
                    page: root.page
                    on: Boolean(root.profile?.ipv6)
                    onMoved: v => root.set({ ipv6: v })
                }
            }
            InnerCombo {
                page: root.page
                visible: Boolean(root.profile?.wifi)
                title: root.page.tr("Band")
                sub: root.page.tr("Where one name is on several")
                choices: [["", root.page.tr("Automatic")], ["2.4", "2.4 GHz"], ["5", "5 GHz"], ["6", "6 GHz"]].map(c => ({ text: c[1], value: c[0] }))
                value: root.profile?.band ?? ""
                onPicked: v => root.set({ band: v })
            }
        }
    }
    SwitchRow {
        page: root.page
        icon: "priority_high"
        title: root.page.tr("Use this network first")
        sub: root.page.tr("When this computer is on two networks at once, or two known ones are near")
        on: Boolean(root.profile?.first)
        onMoved: v => root.set({ first: v })
    }
    ComboRow {
        page: root.page
        icon: "shield"
        title: root.page.tr("Hardware address of the card")
        sub: root.page.tr("A random one makes it harder to follow you; some networks only accept the real one")
        choices: [["", root.page.tr("Default")], ["fixed", root.page.tr("The real one")], ["stable", root.page.tr("Random, same for this network")], ["random", root.page.tr("Random each time")]].map(c => ({ text: c[1], value: c[0] }))
        value: root.profile?.mac ?? ""
        otherText: root.page.tr("Custom")
        onPicked: v => root.set({ mac: v })
    }
    SwitchRow {
        page: root.page
        visible: Boolean(root.profile?.wifi)
        icon: "eye"
        title: root.page.tr("Connect even if the network does not show its name")
        on: Boolean(root.profile?.hidden)
        onMoved: v => root.set({ hidden: v })
    }
    Expander {
        page: root.page
        icon: "router"
        title: root.page.tr("Proxy")
        value: root.profile?.proxy === "auto" ? root.page.tr("Automatic") : root.page.tr("None")

        InnerRow {
            page: root.page
            title: root.page.tr("Automatic, by the address of a script")
            sub: root.page.tr("Without an address the network says it")

            RowSwitch {
                anchors.rightMargin: 16
                page: root.page
                on: root.profile?.proxy === "auto"
                onMoved: v => root.set({ proxy: v ? "auto" : "none", proxyUrl: script.text.trim() })
            }
        }
        InnerRow {
            page: root.page
            height: 84
            visible: root.profile?.proxy === "auto"

            Field {
                id: script

                x: 58
                y: 12
                width: 340
                page: root.page
                label: root.page.tr("Address of the script")
                hint: "http://proxy.school.edu/proxy.pac"
                text: root.profile?.proxyUrl ?? ""
                onAccepted: root.set({ proxy: "auto", proxyUrl: text.trim() })
            }
            PushButton {
                x: 410
                y: 39
                page: root.page
                text: root.page.tr("Save")
                onClicked: root.set({ proxy: "auto", proxyUrl: script.text.trim() })
            }
        }
    }
    Expander {
        id: sharing

        page: root.page
        visible: Boolean(root.profile?.shares)
        icon: "more"
        title: root.page.tr("Share this network")
        sub: root.page.tr("Shows a code that contains the password; scan it with a phone")
        onOpenChanged: {
            root.qr = [];
            root.qrError = "";
            if (sharing.open)
                root.net.shareProfile(root.uuid, r => {
                    if (!sharing.open)
                        return;
                    root.qr = r.rows;
                    root.qrError = r.error;
                });
        }

        InnerRow {
            page: root.page
            height: root.qr.length > 0 ? code.height + 32 : 50
            title: root.qrError

            Rectangle {
                id: code

                readonly property int dot: 5

                x: 58
                y: 16
                visible: root.qr.length > 0
                width: root.qr.length * dot + 20
                height: width
                radius: 4
                color: "#ffffff"

                Repeater {
                    model: root.qr

                    Row {
                        id: line

                        required property string modelData
                        required property int index

                        x: 10
                        y: 10 + line.index * code.dot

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
}
