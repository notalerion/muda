// SPDX-License-Identifier: GPL-3.0-or-later
// The page of a program: what it is and its button first, then pictures, words and figures
pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Controls.Basic
import "parts" as Parts

FocusScope {
    id: root

    property var model: null
    property var look: null
    readonly property var app: model.app
    readonly property string ident: app?.id ?? ""
    readonly property bool wide: width > 620
    readonly property string warning: app?.source === "aur" ? model.aurWarning : ""
    readonly property var shots: app?.pictures ?? []
    property int large: -1              // the picture that fills the window
    property bool whole: false          // all of the description
    property bool others: false         // the other sources

    onIdentChanged: {
        large = -1;
        whole = others = false;
        flick.contentY = 0;
    }

    Keys.onPressed: event => {
        if (root.large >= 0 && event.key === Qt.Key_Escape)
            root.large = -1;
        else if (root.large >= 0 && (event.key === Qt.Key_Left || event.key === Qt.Key_Right))
            root.large = (root.large + (event.key === Qt.Key_Left ? root.shots.length - 1 : 1)) % root.shots.length;
        else if (event.key === Qt.Key_Down || event.key === Qt.Key_Up)
            flick.contentY = Math.max(0, Math.min(flick.contentHeight - flick.height, flick.contentY + (event.key === Qt.Key_Down ? 80 : -80)));
        else
            return;
        event.accepted = true;
    }

    component Heading: Parts.Words {
        look: root.look
        strong: true
        font.pixelSize: 20
        Accessible.role: Accessible.Heading
    }

    component Card: Rectangle {
        default property alias content: inside.data

        width: parent?.width ?? 0
        height: inside.height + 36
        radius: 24
        color: root.look.tone("surfaceContainer", "#1c2024", "#ecedf6")

        Column {
            id: inside

            x: 20
            y: 18
            width: parent.width - 40
            spacing: 10
        }
    }

    Flickable {
        id: flick

        anchors.fill: parent
        contentHeight: page.height + 48
        boundsBehavior: Flickable.StopAtBounds
        clip: true
        ScrollBar.vertical: Parts.Scroller {
            look: root.look
        }

        Column {
            id: page

            x: root.wide ? 24 : 12
            y: 12
            width: parent.width - 2 * x
            spacing: 24

            // --- What it is ---
            Item {
                width: parent.width
                height: Math.max(112, names.height)

                Picture {
                    id: icon

                    width: root.wide ? 112 : 72
                    height: width
                    look: root.look
                    source: root.app?.icon ?? ""
                    letter: root.app?.name ?? ""
                }

                Column {
                    id: names

                    x: icon.width + 20
                    anchors.verticalCenter: parent.verticalCenter
                    width: parent.width - x - (root.wide ? buttons.width + 20 : 0)
                    spacing: 4

                    Parts.Words {
                        width: parent.width
                        look: root.look
                        strong: true
                        font.pixelSize: root.wide ? 32 : 24
                        text: root.app?.name ?? ""
                        Accessible.role: Accessible.Heading
                    }

                    Parts.Words {
                        width: parent.width
                        visible: text !== ""
                        look: root.look
                        color: root.look.accentColor
                        strong: true
                        text: root.app?.developer ?? ""
                    }

                    Parts.Words {
                        width: parent.width
                        look: root.look
                        color: root.look.dim
                        font.pixelSize: 15
                        wrapMode: Text.Wrap
                        maximumLineCount: 3
                        text: root.app?.summary ?? ""
                    }
                }

                Row {
                    id: buttons

                    parent: root.wide ? names.parent : below
                    anchors.right: root.wide ? parent.right : undefined
                    anchors.verticalCenter: root.wide ? parent.verticalCenter : undefined
                    spacing: 8

                    Parts.Press {
                        visible: ["open", "installed", "update"].includes(root.model.actionOf(root.ident)?.state) && !root.app?.keep
                        implicitHeight: 48
                        look: root.look
                        icon: "delete"
                        says: root.model.tr("Remove")
                        onClicked: root.model.remove(root.ident)
                    }

                    Get {
                        visible: !!root.app      // nothing to install while nobody knows what it is
                        big: true
                        focus: true
                        model: root.model
                        look: root.look
                        ident: root.ident
                    }
                }
            }

            Item {
                id: below

                visible: !root.wide
                width: parent.width
                height: 48
            }

            // --- Made by other users: said before anything else ---
            Rectangle {
                visible: (root.warning) !== ""
                width: parent.width
                height: warning.height + 32
                radius: 20
                color: root.look.tone("errorContainer", "#93000a", "#ffdad6")

                Parts.Symbol {
                    x: 18
                    anchors.verticalCenter: parent.verticalCenter
                    size: 24
                    fill: 1
                    color: warning.color
                    text: "warning"
                }

                Parts.Words {
                    id: warning

                    x: 56
                    anchors.verticalCenter: parent.verticalCenter
                    width: parent.width - x - 20
                    look: root.look
                    color: root.look.tone("onErrorContainer", "#ffdad6", "#410002")
                    wrapMode: Text.Wrap
                    text: root.warning
                }
            }

            // --- Pictures ---
            ListView {
                id: shots

                visible: root.shots.length > 0
                width: parent.width
                height: root.wide ? 260 : 190
                orientation: ListView.Horizontal
                spacing: 12
                clip: true
                boundsBehavior: Flickable.StopAtBounds
                model: root.shots

                delegate: Picture {
                    id: shot

                    required property var modelData
                    required property int index

                    height: shots.height
                    width: Math.min(shots.width, Math.round(height * (modelData.width / modelData.height || 16 / 9)))
                    look: root.look
                    icon: false
                    instead: root.app?.icon ?? ""
                    model: root.model
                    shotOf: root.ident
                    shotIndex: modelData.index
                    border.width: activeFocus ? 2 : 0
                    border.color: root.look.accentColor
                    activeFocusOnTab: true
                    Accessible.role: Accessible.Button
                    Accessible.name: root.model.tr("Picture %1 of %2").arg(index + 1).arg(root.shots.length)
                    Accessible.onPressAction: root.large = index
                    Keys.onReturnPressed: root.large = index
                    Keys.onSpacePressed: root.large = index
                    onActiveFocusChanged: if (activeFocus) shots.positionViewAtIndex(index, ListView.Contain)

                    MouseArea {
                        anchors.fill: parent
                        cursorShape: Qt.PointingHandCursor
                        onClicked: root.large = shot.index
                    }
                }
            }

            // Beside each other when there is room: words left, figures and rights right
            Grid {
                id: both

                readonly property real side: root.wide ? 380 : width

                width: parent.width
                columns: root.wide ? 2 : 1
                columnSpacing: 24
                rowSpacing: 24

                Column {
                    width: root.wide ? both.width - both.side - both.columnSpacing : both.width
                    spacing: 24

                    // --- Words ---
                    Column {
                        visible: (root.app?.about ?? "") !== ""
                        width: parent.width
                        spacing: 8

                        Heading {
                            text: root.model.tr("About")
                        }

                        Parts.Words {
                            id: about

                            width: Math.min(parent.width, 760)
                            look: root.look
                            color: root.look.dim
                            font.pixelSize: 15
                            lineHeight: 1.2
                            wrapMode: Text.Wrap
                            maximumLineCount: root.whole ? 400 : 6
                            text: root.app?.about ?? ""
                        }

                        Parts.Press {
                            x: -16
                            visible: about.truncated || root.whole
                            look: root.look
                            ink: root.look.accentColor
                            text: root.whole ? root.model.tr("Less") : root.model.tr("Read more")
                            onClicked: root.whole = !root.whole
                        }
                    }

                    Column {
                        visible: (root.app?.news?.[0]?.text ?? "").trim() !== ""
                        width: parent.width
                        spacing: 8

                        Heading {
                            text: root.app?.news?.[0]?.version ? `${root.model.tr("What is new")}, ${root.app.news[0].version}` : root.model.tr("What is new")
                        }

                        Parts.Words {
                            width: Math.min(parent.width, 760)
                            look: root.look
                            color: root.look.dim
                            font.pixelSize: 15
                            wrapMode: Text.Wrap
                            maximumLineCount: 12
                            text: root.app?.news?.[0]?.text ?? ""
                        }
                    }
                }

                Column {
                    width: both.side
                    spacing: 12

                    // --- Figures ---
                    Card {
                        Parts.Facts {
                            width: parent.width
                            look: root.look
                            facts: [[root.model.tr("Size"), root.model.sizeText(root.app?.size ?? 0)], [root.model.tr("Download"), root.model.sizeText(root.app?.download ?? 0)], [root.model.tr("Version"), root.app?.version ?? ""], [root.model.tr("Licence"), root.app?.licence ?? ""], [root.model.tr("Updated"), root.model.dateText(root.app?.released ?? 0)], [root.model.tr("Votes"), root.app?.aur ? String(root.app.aur.votes) : ""], [root.model.tr("Comes from"), root.model.sourceName(root.app?.source ?? "")]].filter(f => f[1])
                        }

                        Parts.Press {
                            x: -16
                            visible: (root.app?.sources?.length ?? 0) > 1
                            look: root.look
                            ink: root.look.accentColor
                            text: root.model.tr("Other sources")
                            onClicked: root.others = !root.others
                        }

                        Repeater {
                            model: root.others ? root.app?.sources ?? [] : []

                            Parts.Press {
                                required property var modelData
                                readonly property string source: modelData.source

                                width: parent?.width ?? 0
                                look: root.look
                                chosen: source === root.app?.source
                                icon: chosen ? "radio_button_checked" : "radio_button_unchecked"
                                text: [root.model.sourceName(source), modelData.version, modelData.size ? root.model.sizeText(modelData.size) : ""].filter(t => t).join("  ·  ")
                                onClicked: root.model.otherSource(source)
                            }
                        }
                    }

                    // --- What it may do ---
                    Card {
                        visible: (root.app?.permissions?.length ?? 0) > 0

                        Heading {
                            text: root.model.tr("What it may do")
                        }

                        Repeater {
                            model: root.app?.permissions ?? []

                            Row {
                                id: right

                                required property var modelData

                                width: parent?.width ?? 0
                                spacing: 12

                                Parts.Symbol {
                                    color: right.modelData.level === "care" ? root.look.bad : root.look.dim
                                    text: ({ folder: "folder", network: "language", camera: "photo_camera", sound: "volume_up", devices: "usb", screen: "desktop_windows", system: "settings", safe: "verified_user" })[right.modelData.icon] ?? "key"
                                }

                                Parts.Words {
                                    width: right.width - 32
                                    look: root.look
                                    wrapMode: Text.Wrap
                                    text: root.model.tr(right.modelData.text)
                                }
                            }
                        }
                    }
                }
            }
        }
    }

    // --- One picture, large ---
    Rectangle {
        anchors.fill: parent
        visible: opacity > 0
        opacity: root.large >= 0 ? 1 : 0
        radius: 24
        color: Qt.alpha(root.look.base, 0.96)

        Behavior on opacity {
            NumberAnimation {
                duration: 150
            }
        }

        MouseArea {
            anchors.fill: parent
            hoverEnabled: true
            onClicked: root.large = -1
            onWheel: wheel => wheel.accepted = true
        }

        Picture {
            anchors.fill: parent
            anchors.margins: 24
            anchors.bottomMargin: 72
            color: "transparent"
            look: root.look
            icon: false
            model: root.model
            shotOf: root.large >= 0 ? root.ident : ""
            shotIndex: root.shots[root.large]?.index ?? 0
            shotSize: "large"
        }

        Row {
            anchors.horizontalCenter: parent.horizontalCenter
            anchors.bottom: parent.bottom
            anchors.bottomMargin: 16
            spacing: 8

            Parts.Press {
                visible: root.shots.length > 1
                look: root.look
                tonal: true
                icon: "chevron_left"
                says: root.model.tr("Back")
                onClicked: root.large = (root.large + root.shots.length - 1) % root.shots.length
            }

            Parts.Press {
                look: root.look
                tonal: true
                text: root.model.tr("Close")
                onClicked: root.large = -1
            }

            Parts.Press {
                visible: root.shots.length > 1
                look: root.look
                tonal: true
                icon: "chevron_right"
                says: root.model.tr("More")
                onClicked: root.large = (root.large + 1) % root.shots.length
            }
        }
    }
}
