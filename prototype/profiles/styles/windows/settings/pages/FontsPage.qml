// SPDX-License-Identifier: GPL-3.0-or-later
pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Shapes

Page {
    id: root

    readonly property var fonts: root.services?.fonts ?? null
    property string filter: "all"
    readonly property var found: {
        const q = search.text.trim().toLowerCase();
        return (root.fonts?.list ?? []).filter(f => (root.filter === "all" || f.own) && f.family.toLowerCase().includes(q));
    }
    readonly property int columns: root.narrow ? 1 : 3
    property int shown: 30

    onFoundChanged: root.shown = 30
    Component.onCompleted: {
        if (root.fonts) {
            root.fonts.message = "";
            root.fonts.error = "";
            root.fonts.load();
        }
    }

    Heading {
        page: root
        topPadding: 0
        text: root.tr("Add fonts")
    }
    DropArea {
        id: drop

        width: root.width
        height: 100
        keys: ["text/uri-list"]
        onDropped: event => {
            event.accept();
            root.fonts?.install(event.urls);
        }

        Rectangle {
            anchors.fill: parent
            radius: 4
            color: (drop.containsDrag ? root.kit?.cardHover : root.kit?.cardColor) ?? "#2b2b2b"
        }
        Shape {
            anchors.fill: parent
            preferredRendererType: Shape.CurveRenderer

            ShapePath {
                strokeColor: (drop.containsDrag ? root.kit?.accent : root.kit?.mutedFg) ?? "#9a9a9a"
                strokeWidth: 1
                strokeStyle: ShapePath.DashLine
                dashPattern: [4, 4]
                fillColor: "transparent"

                PathRectangle {
                    x: 0.5
                    y: 0.5
                    width: drop.width - 1
                    height: 99
                    radius: 4
                }
            }
        }
        Column {
            anchors.centerIn: parent
            spacing: 4

            Label {
                anchors.horizontalCenter: parent.horizontalCenter
                page: root
                text: root.fonts?.busy ? root.tr("One moment...") : root.tr("Drag and drop to install")
            }
            Link {
                anchors.horizontalCenter: parent.horizontalCenter
                visible: Boolean(root.fonts?.picker)
                page: root
                text: root.tr("Browse and install fonts")
                onClicked: root.fonts.choose()
            }
        }
    }
    Label {
        page: root
        width: root.width
        visible: text !== ""
        topPadding: 4
        text: root.fonts?.message ?? ""
    }
    ErrorLabel {
        page: root
        width: root.width
        text: root.fonts?.error ?? ""
    }

    Heading {
        page: root
        text: root.tr("Available fonts")
    }
    Item {
        width: root.width
        height: 40

        SearchBox {
            id: search

            page: root
            hint: root.tr("Type here to search")
        }
        MenuButton {
            anchors.right: parent.right
            page: root
            label: root.tr("Filter by:")
            value: root.filter
            choices: [
                { text: root.tr("All"), value: "all" },
                { text: root.tr("Installed by me"), value: "own" }
            ]
            onPicked: v => root.filter = v
        }
    }
    Label {
        page: root
        soft: true
        bottomPadding: 6
        text: root.fonts?.ready ? root.tr("Fonts found: %1").arg(root.found.length) : root.tr("One moment...")
    }
    Grid {
        id: grid

        width: parent.width
        columns: root.columns
        spacing: 8

        Repeater {
            model: root.found.slice(0, root.shown)

            Rectangle {
                id: card

                required property var modelData

                width: (grid.width - grid.spacing * (root.columns - 1)) / root.columns
                height: 148
                radius: root.kit?.cardRadius ?? 4
                color: (area.pressed ? root.kit?.cardPressed : area.containsMouse ? root.kit?.cardHover : root.kit?.cardColor) ?? "#2b2b2b"
                border.width: 1
                border.color: root.kit?.cardBorderColor ?? "#353535"

                FontSample {
                    x: 16
                    y: 14
                    width: parent.width - 32
                    height: 72
                    page: root
                    family: card.modelData.family
                    file: card.modelData.file
                    text: root.tr("The quick brown fox jumps over the lazy dog")
                    font.pixelSize: 20
                    maximumLineCount: 2
                }
                Label {
                    page: root
                    x: 16
                    y: 98
                    width: parent.width - 32
                    text: card.modelData.family
                }
                Label {
                    page: root
                    x: 16
                    y: 118
                    width: parent.width - 32
                    visible: card.modelData.faces > 0
                    soft: true
                    font.pixelSize: 12
                    text: card.modelData.faces === 1 ? root.tr("1 font face") : root.tr("%1 font faces").arg(card.modelData.faces)
                }
                MouseArea {
                    id: area

                    anchors.fill: parent
                    hoverEnabled: true
                    onClicked: {
                        root.fonts.show(card.modelData.family);
                        root.go(1091, -1);
                    }
                }
            }
        }
    }
    PushButton {
        page: root
        visible: root.found.length > root.shown
        text: root.tr("Show more")
        onClicked: root.shown += 60
    }
}
