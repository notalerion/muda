// SPDX-License-Identifier: GPL-3.0-or-later
pragma ComponentBehavior: Bound

import QtQuick

Page {
    id: root

    readonly property var bridge: root.sys?.styles ?? null
    readonly property var themes: (root.bridge?.profiles ?? []).filter(p => p.state !== "broken")
    readonly property var broken: (root.bridge?.profiles ?? []).filter(p => p.state === "broken")
    readonly property string now: root.bridge?.activeProfile ?? ""
    readonly property int columns: root.narrow ? 2 : 4

    // The mix that is being made
    property string base: ""
    property var parts: ({})
    readonly property var baseTheme: root.themes.find(p => p.name === (root.base || root.now)) ?? null
    readonly property string mixName: mixField.text.trim()
    readonly property bool nameFree: /^[a-zA-Z0-9_-]+$/.test(root.mixName) && root.mixName.toLowerCase() !== "none" && !root.themes.concat(root.broken).some(p => p.name === root.mixName)

    function titleOf(theme: var): string {
        const name = theme.label || theme.name;
        return name.charAt(0).toUpperCase() + name.slice(1);
    }

    function save(): void {
        const b = root.baseTheme;
        if (b && root.nameFree)
            root.bridge.saveCustomStyle(root.mixName, b.name, b.mode, b.tokens, root.parts, true);
    }

    Component.onCompleted: root.sys?.holdStyles(true)
    Component.onDestruction: root.sys?.holdStyles(false)

    Heading {
        page: root
        topPadding: 0
        text: root.tr("Select a theme to personalize your device")
    }
    Card {
        page: root

        Grid {
            id: grid

            width: parent.width
            columns: root.columns
            spacing: 12

            Repeater {
                model: root.themes

                Item {
                    id: theme

                    required property var modelData
                    readonly property var tokens: theme.modelData.tokens ?? ({})
                    readonly property bool chosen: theme.modelData.name === root.now

                    width: (grid.width - grid.spacing * (root.columns - 1)) / root.columns
                    height: tile.height + 26

                    // The wallpaper with a window and a bar in the colours of the theme
                    Rectangle {
                        id: tile

                        width: parent.width
                        height: Math.round(width * 0.625)
                        radius: 6
                        color: "transparent"
                        border.width: theme.chosen || area.containsMouse ? 2 : 0
                        border.color: (theme.chosen ? root.kit?.accent : root.kit?.mutedFg) ?? "#4cc2ff"

                        Item {
                            anchors.fill: parent
                            anchors.margins: 4
                            clip: true

                            Image {
                                anchors.fill: parent
                                source: root.services?.wallpaper?.currentStill ? "file://" + root.services.wallpaper.currentStill : ""
                                sourceSize: Qt.size(320, 200)
                                cache: false
                                fillMode: Image.PreserveAspectCrop
                                asynchronous: true
                            }
                            Rectangle {
                                x: parent.width * 0.2
                                y: parent.height * 0.16
                                width: parent.width * 0.6
                                height: parent.height * 0.54
                                radius: 4
                                color: theme.tokens.bg ?? "#202020"

                                Rectangle {
                                    x: 8
                                    y: 8
                                    width: parent.width * 0.5
                                    height: 4
                                    radius: 2
                                    color: theme.tokens.fg ?? "#ffffff"
                                }
                                Rectangle {
                                    x: 8
                                    y: 18
                                    width: parent.width - 16
                                    height: parent.height - 26
                                    radius: 3
                                    color: theme.tokens.surface ?? "#2d2d2d"
                                }
                                Rectangle {
                                    anchors.right: parent.right
                                    anchors.bottom: parent.bottom
                                    anchors.margins: 12
                                    width: 22
                                    height: 8
                                    radius: 2
                                    color: theme.tokens.accent ?? "#0078d4"
                                }
                            }
                            Rectangle {
                                anchors.bottom: parent.bottom
                                width: parent.width
                                height: Math.max(8, parent.height * 0.11)
                                color: theme.tokens.surface ?? "#2d2d2d"
                            }
                        }
                    }
                    Label {
                        page: root
                        anchors.bottom: parent.bottom
                        width: parent.width
                        horizontalAlignment: Text.AlignHCenter
                        text: root.titleOf(theme.modelData)
                        font.pixelSize: 12
                    }
                    MouseArea {
                        id: area

                        anchors.fill: parent
                        hoverEnabled: true
                        onClicked: {
                            if (!theme.chosen)
                                root.bridge.switchTo(theme.modelData.name);
                        }
                    }
                }
            }
        }
    }
    Repeater {
        model: root.broken

        ValueRow {
            required property var modelData

            page: root
            icon: "info"
            title: modelData.name
            sub: modelData.error
            value: root.tr("Cannot be used")
        }
    }
    Label {
        page: root
        width: root.width
        visible: Boolean(root.bridge?.statusIsError)
        text: root.bridge?.statusMessage ?? ""
        color: "#e81123"
        wrapMode: Text.Wrap
    }

    Heading {
        page: root
        visible: setups.visible
        text: root.tr("Setups")
    }
    Loader {
        id: setups

        width: root.width
        visible: status === Loader.Ready
        source: root.services?.setups?.picker ?? ""
        onLoaded: {
            item.services = root.services;
            item.tr = text => root.tr(text);
            item.fg = Qt.binding(() => root.kit?.fg ?? "#ffffff");
            item.sub = Qt.binding(() => root.kit?.subfg ?? "#c8c8c8");
            item.tile = Qt.binding(() => root.kit?.cardColor ?? "#2b2b2b");
            item.line = Qt.binding(() => root.kit?.cardBorderColor ?? "#353535");
            item.accent = Qt.binding(() => root.kit?.accent ?? "#4cc2ff");
            item.face = Qt.binding(() => root.kit?.fontFamily ?? "");
        }
    }

    Heading {
        page: root
        text: root.tr("Your own theme")
    }
    Expander {
        page: root
        icon: "themes"
        title: root.tr("Mix a theme")
        sub: root.tr("Take single parts from other themes and save the result")

        InnerRow {
            page: root
            title: root.tr("Name")
            sub: root.mixName !== "" && !root.nameFree ? root.tr("Taken, or not only letters, digits, - and _") : ""

            TextBox {
                id: mixField

                anchors.right: parent.right
                anchors.rightMargin: 16
                anchors.verticalCenter: parent.verticalCenter
                page: root
                width: 200
                wrong: root.mixName !== "" && !root.nameFree
                onAccepted: root.save()
            }
        }
        InnerCombo {
            page: root
            title: root.tr("Start from")
            value: root.baseTheme?.name ?? ""
            choices: root.themes.map(p => ({
                        text: root.titleOf(p),
                        value: p.name
                    }))
            onPicked: v => {
                root.base = v;
                root.parts = ({});
            }
        }
        Repeater {
            model: root.bridge?.slotNames ?? []

            InnerCombo {
                id: part

                required property string modelData

                page: root
                title: root.tr(root.bridge?.formatSlotName(part.modelData) ?? "")
                value: root.parts[part.modelData] ?? root.baseTheme?.slots[part.modelData] ?? ""
                choices: (root.bridge?.slotsCatalog[part.modelData] ?? []).map(n => ({
                            text: n,
                            value: n
                        }))
                onPicked: v => root.parts = Object.assign({}, root.parts, {
                    [part.modelData]: v
                })
            }
        }
        Item {
            width: root.width
            height: 60

            PushButton {
                anchors.right: parent.right
                anchors.rightMargin: 16
                anchors.verticalCenter: parent.verticalCenter
                page: root
                primary: true
                text: root.tr("Save and use")
                enabled: root.nameFree && root.baseTheme !== null
                onClicked: root.save()
            }
        }
    }

    SwitchRow {
        page: root
        icon: "monitor"
        title: root.tr("Show This PC on the desktop")
        on: Boolean(root.services?.devices?.pcOnDesktop)
        onMoved: on => root.services.devices.setPcOnDesktop(on)
    }

    Heading {
        page: root
        text: root.tr("Related settings")
    }
    LinkRow {
        page: root
        icon: "wallpaper"
        title: root.tr("Background")
        onOpened: root.go(1050, -1)
    }
    LinkRow {
        page: root
        icon: "palette"
        title: root.tr("Colors")
        onOpened: root.go(1051, -1)
    }
}
