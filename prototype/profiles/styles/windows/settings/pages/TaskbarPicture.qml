// SPDX-License-Identifier: GPL-3.0-or-later
pragma ComponentBehavior: Bound

import QtQuick

// A small picture of the screen with the taskbar as it is set now
Rectangle {
    id: root

    property var page: null
    property string shownState: "desktop"
    readonly property var options: root.page?.services?.taskbar ?? null
    readonly property var look: root.options?.lookOf(root.shownState) ?? null
    readonly property string shape: root.options?.get("shape") ?? "full"
    readonly property bool atTop: root.options?.get("place") === "top"
    readonly property real tall: ({ small: 24, large: 40 })[root.options?.get("height")] ?? 32
    readonly property real gap: root.shape === "full" ? 0 : root.options.get("margin") * 0.66
    readonly property color base: root.page?.kit?.dark === false ? "#f3f3f3" : "#202020"
    readonly property color tint: root.look?.color ?? "#000000"
    readonly property real strength: root.look?.strength ?? 0
    readonly property color ground: {
        switch (root.look?.look) {
        case "clear":
            return "transparent";
        case "opaque":
            return root.tint;
        case "tint":
            return Qt.rgba(root.tint.r, root.tint.g, root.tint.b, root.strength);
        case "blur":
            return Qt.tint("#5a6f8c", Qt.rgba(root.tint.r, root.tint.g, root.tint.b, root.strength));
        case "acrylic":
            return Qt.tint(root.base, Qt.rgba(root.tint.r, root.tint.g, root.tint.b, root.strength));
        }
        return Qt.rgba(root.base.r, root.base.g, root.base.b, 0.88);
    }
    readonly property bool darkBar: root.options?.darkOn(root.options.mainScreen, root.look, root.page?.kit?.dark !== false) ?? true
    readonly property color ink: root.darkBar ? "#ffffff" : "#000000"
    readonly property string wall: String(root.page?.services?.wallpaper?.currentStill ?? "").replace(/^file:\/\//, "")

    width: root.page?.width ?? 0
    height: 190
    radius: root.page?.kit?.cardRadius ?? 4
    color: "#30435c"
    clip: true

    component Plate: Rectangle {
        height: root.tall
        color: root.ground
        radius: root.shape === "full" ? 0 : Math.min(height / 2, root.options.get("radius") * 0.66)
        border.width: root.shape !== "full" && root.options.get("line") ? 1 : 0
        border.color: "#66757575"
    }

    component Mark: Rectangle {
        anchors.verticalCenter: parent?.verticalCenter
        width: 14
        height: 10
        radius: 2
        color: root.ink
        opacity: 0.8
    }

    Image {
        anchors.fill: parent
        source: root.wall !== "" ? "file://" + root.wall : ""
        sourceSize.width: 900
        fillMode: Image.PreserveAspectCrop
        verticalAlignment: root.atTop ? Image.AlignTop : Image.AlignBottom
        asynchronous: true
    }

    Item {
        id: bar

        x: root.gap
        y: root.atTop ? root.gap : root.height - height - root.gap
        width: root.width - root.gap * 2
        height: root.tall

        Plate {
            visible: root.shape !== "islands"
            width: bar.width
        }
        Plate {
            visible: root.shape === "islands"
            x: apps.x - 6
            width: apps.width + 12
        }
        Plate {
            visible: root.shape === "islands"
            x: ending.x - 8
            width: bar.width - x
        }
        Rectangle {
            visible: root.shape === "full" && Boolean(root.options?.get("line"))
            y: root.atTop ? bar.height - 1 : 0
            width: bar.width
            height: 1
            color: "#66757575"
        }

        Row {
            id: apps

            x: root.options?.get("alignment") === "left" ? 8 : Math.round((bar.width - width) / 2)
            height: bar.height
            spacing: 8 + (root.options?.get("spacing") ?? 0) * 0.66

            Repeater {
                model: ["org.kde.dolphin", "firefox", "kitty", "systemsettings"]

                Item {
                    id: app

                    required property string modelData
                    required property int index
                    readonly property string line: root.options?.get("indicator") ?? "normal"

                    width: Math.min(bar.height - 8, (root.options?.get("iconSize") ?? 24) * 0.66)
                    height: bar.height

                    Image {
                        anchors.centerIn: parent
                        width: app.width
                        height: app.width
                        sourceSize: Qt.size(48, 48)
                        source: root.page?.services?.apps?.iconFor?.(app.modelData) ?? ""
                    }
                    Rectangle {
                        visible: app.index < 2 && app.line !== "none"
                        anchors.horizontalCenter: parent.horizontalCenter
                        y: bar.height - 4
                        width: app.line === "dot" ? 3 : app.line === "wide" ? app.width + 4 : app.index === 0 ? 10 : 4
                        height: app.line === "dot" ? 3 : 2
                        radius: height / 2
                        color: app.index === 0 ? root.options.get("indicatorColor") || (root.page?.kit?.accent ?? "#4cc2ff") : root.ink
                        opacity: app.index === 0 ? 1 : 0.55
                    }
                }
            }
        }

        Row {
            id: ending

            anchors.right: parent.right
            anchors.rightMargin: 10
            height: bar.height
            spacing: 6

            Mark {
                visible: Boolean(root.options?.get("system"))
            }
            Label {
                anchors.verticalCenter: parent.verticalCenter
                page: root.page
                horizontalAlignment: Text.AlignRight
                font.pixelSize: 9
                color: root.ink
                text: {
                    const now = root.page?.services?.clock?.date;
                    if (!now || !root.options)
                        return "";
                    return [root.options.timeText(now, root.options.get("seconds")), root.options.dateText(now, Qt.locale(root.page.services.i18n?.locale ?? ""))]
                        .filter(t => t !== "").join(root.options.get("clockLines") === "one" || bar.height < 26 ? "  " : "\n");
                }
            }
        }
    }
}
