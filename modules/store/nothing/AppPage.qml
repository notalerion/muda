// SPDX-License-Identifier: GPL-3.0-or-later
// The page of a program: its name in dots and the button, pictures, then words at the left and figures at the right
pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Controls.Basic
import "parts" as Parts
import "parts/parts" as Dots

FocusScope {
    id: root

    property var ui: null
    readonly property var model: ui.model
    readonly property var app: model.app
    readonly property string ident: app?.id ?? ""
    readonly property var shots: app?.pictures ?? []
    readonly property bool wide: width > 700
    property int large: -1
    property bool whole: false
    property bool others: false

    onIdentChanged: {
        large = -1;
        whole = others = false;
        flick.contentY = 0;
    }

    Keys.onPressed: event => {
        const down = ({ [Qt.Key_Down]: 80, [Qt.Key_Up]: -80, [Qt.Key_PageDown]: 400, [Qt.Key_PageUp]: -400 })[event.key];
        if (root.large >= 0 && event.key === Qt.Key_Escape)
            root.large = -1;
        else if (root.large >= 0 && (event.key === Qt.Key_Left || event.key === Qt.Key_Right))
            root.turn(event.key === Qt.Key_Left ? -1 : 1);
        else if (down)
            flick.contentY = Math.max(0, Math.min(flick.contentHeight - flick.height, flick.contentY + down));
        else
            return;
        event.accepted = true;
    }

    function turn(way: int): void {
        root.large = (root.large + way + root.shots.length) % root.shots.length;
    }

    component Label: Dots.Words {
        ui: root.ui
        size: 11
        mono: true
        color: root.ui.dim
        font.capitalization: Font.AllUppercase
        font.letterSpacing: 0.6
        Accessible.role: Accessible.Heading
    }

    component Text_: Dots.Words {
        ui: root.ui
        size: 14
        color: root.ui.soft
        lineHeight: 1.25
        wrapMode: Text.Wrap
    }

    Flickable {
        id: flick

        anchors.fill: parent
        contentHeight: page.height + 56
        boundsBehavior: Flickable.StopAtBounds
        clip: true
        ScrollBar.vertical: Dots.Bar {
            ui: root.ui
        }

        Column {
            id: page

            x: 24
            y: 12
            width: parent.width - 48
            spacing: 28

            Item {
                width: parent.width
                height: root.wide ? Math.max(96, names.height) : names.height + 60

                Picture {
                    id: icon

                    width: root.wide ? 96 : 64
                    height: width
                    ui: root.ui
                    alive: true
                    source: root.app?.icon ?? ""
                    letter: root.app?.name ?? ""
                }

                Column {
                    id: names

                    x: icon.width + 24
                    y: root.wide ? (parent.height - height) / 2 : 0
                    width: parent.width - x - (root.wide ? buttons.width + 24 : 0)
                    spacing: 8

                    Dots.Digits {
                        width: parent.width
                        ui: root.ui
                        size: root.wide ? 40 : 28
                        fontSizeMode: Text.HorizontalFit
                        minimumPixelSize: 18
                        text: root.app?.name ?? ""
                        Accessible.role: Accessible.Heading
                    }

                    Text_ {
                        width: parent.width
                        maximumLineCount: 3
                        text: root.app?.summary ?? ""
                    }

                    Label {
                        width: parent.width
                        visible: text !== ""
                        text: root.app?.developer ?? ""
                    }
                }

                Row {
                    id: buttons

                    x: root.wide ? parent.width - width : names.x
                    y: root.wide ? (parent.height - height) / 2 : names.height + 16
                    spacing: 8
                    layoutDirection: root.wide ? Qt.LeftToRight : Qt.RightToLeft

                    Parts.Key {
                        visible: ["open", "installed", "update"].includes(root.model.actionOf(root.ident).state) && !root.app?.keep
                        height: 44
                        radius: 22
                        ui: root.ui
                        text: root.model.tr("Remove")
                        onClicked: root.model.remove(root.ident)
                    }

                    Get {
                        visible: !!root.app      // nothing to install while nobody knows what it is
                        big: true
                        focus: true
                        ui: root.ui
                        ident: root.ident
                    }
                }
            }

            // Work: the sentence belongs to the dots of the button
            Label {
                visible: root.model.jobByApp[root.ident] !== undefined
                text: root.model.jobByApp[root.ident]?.text ?? ""
            }

            Row {
                visible: root.app?.source === "aur"
                spacing: 10

                Rectangle {
                    anchors.verticalCenter: parent.verticalCenter
                    width: 8
                    height: 8
                    radius: 4
                    color: root.ui.red
                }

                Dots.Words {
                    width: Math.min(implicitWidth, page.width - 20)
                    ui: root.ui
                    size: 14
                    wrapMode: Text.Wrap
                    text: root.model.aurWarning
                }
            }

            ListView {
                id: shots

                visible: root.shots.length > 0
                width: parent.width
                height: root.wide ? 280 : 180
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
                    ui: root.ui
                    icon: false
                    alive: true
                    model: root.model
                    shotOf: root.ident
                    shotIndex: modelData.index
                    instead: root.app?.icon ?? ""
                    letter: root.app?.name ?? ""
                    border.width: 1
                    border.color: activeFocus ? root.ui.text : root.ui.line
                    activeFocusOnTab: true
                    Accessible.role: Accessible.Button
                    Accessible.name: modelData.caption || root.model.tr("Picture %1 of %2").arg(index + 1).arg(root.shots.length)
                    Accessible.onPressAction: root.large = index
                    Keys.onReturnPressed: root.large = index
                    Keys.onSpacePressed: root.large = index
                    onActiveFocusChanged: if (activeFocus) shots.positionViewAtIndex(index, ListView.Contain)

                    MouseArea {
                        anchors.fill: parent
                        onClicked: root.large = shot.index
                    }
                }
            }

            Grid {
                id: both

                readonly property real part: columns === 2 ? (width - columnSpacing) / 2 : width

                width: parent.width
                columns: root.wide ? 2 : 1
                columnSpacing: 40
                rowSpacing: 28

                Column {
                    width: both.part
                    spacing: 10

                    Label {
                        visible: about.text !== ""
                        text: root.model.tr("About")
                    }

                    Text_ {
                        id: about

                        width: parent.width
                        maximumLineCount: root.whole ? 400 : 8
                        text: root.app?.about ?? ""
                    }

                    Parts.Tag {
                        visible: about.truncated || root.whole
                        ui: root.ui
                        text: root.whole ? root.model.tr("Less") : root.model.tr("Read more")
                        onClicked: root.whole = !root.whole
                    }

                    Item {
                        width: 1
                        height: 10
                    }

                    Label {
                        visible: news.text !== ""
                        text: `${root.model.tr("What is new")} ${root.app?.news?.[0]?.version ?? ""}`
                    }

                    Text_ {
                        id: news

                        width: parent.width
                        maximumLineCount: 10
                        text: root.app?.news?.[0]?.text ?? ""
                    }
                }

                Column {
                    width: both.part
                    spacing: 12

                    Parts.Facts {
                        width: parent.width
                        ui: root.ui
                        facts: [[root.model.tr("Size"), root.model.sizeText(root.app?.size ?? 0)], [root.model.tr("Download"), root.model.sizeText(root.app?.download ?? 0)], [root.model.tr("Version"), root.app?.version ?? ""], [root.model.tr("Updated"), root.model.dateText(root.app?.released ?? 0)], [root.model.tr("Licence"), root.app?.licence ?? ""], [root.model.tr("Votes"), root.app?.aur ? String(root.app.aur.votes) : ""], [root.model.tr("Comes from"), root.model.sourceName(root.app?.source ?? "")]]
                    }

                    Parts.Tag {
                        visible: (root.app?.sources?.length ?? 0) > 1
                        ui: root.ui
                        text: root.model.tr("Other sources")
                        mark: root.others ? "-" : "+"
                        onClicked: root.others = !root.others
                    }

                    Repeater {
                        model: root.others ? root.app?.sources ?? [] : []

                        Parts.Key {
                            required property var modelData

                            ui: root.ui
                            current: modelData.source === root.app?.source
                            text: [root.model.sourceName(modelData.source), modelData.version].filter(t => t).join("  ")
                            onClicked: if (!current) root.model.otherSource(modelData.source)
                        }
                    }

                    Item {
                        width: 1
                        height: 6
                    }

                    Label {
                        visible: (root.app?.permissions?.length ?? 0) > 0
                        text: root.model.tr("What it may do")
                    }

                    Repeater {
                        model: root.app?.permissions ?? []

                        Item {
                            id: right

                            required property var modelData

                            width: both.part
                            height: sentence.height + 4

                            Rectangle {
                                y: 6
                                width: 6
                                height: 6
                                radius: 3
                                color: right.modelData.level === "care" ? root.ui.red : right.modelData.level === "note" ? root.ui.text : root.ui.dim
                            }

                            Text_ {
                                id: sentence

                                x: 18
                                width: parent.width - x
                                text: root.model.tr(right.modelData.text)
                            }
                        }
                    }
                }
            }
        }
    }

    Rectangle {
        anchors.fill: parent
        visible: root.large >= 0
        color: root.ui.base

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
            ui: root.ui
            icon: false
            alive: true
            model: root.model
            shotOf: root.large >= 0 ? root.ident : ""
            shotIndex: root.shots[root.large]?.index ?? 0
            shotSize: "large"
        }

        Row {
            anchors.horizontalCenter: parent.horizontalCenter
            anchors.bottom: parent.bottom
            anchors.bottomMargin: 20
            spacing: 8

            Parts.Key {
                visible: root.shots.length > 1
                ui: root.ui
                text: "←"
                about: root.model.tr("Back")
                onClicked: root.turn(-1)
            }

            Parts.Key {
                ui: root.ui
                text: root.model.tr("Close")
                onClicked: root.large = -1
            }

            Parts.Key {
                visible: root.shots.length > 1
                ui: root.ui
                text: "→"
                about: root.model.tr("More")
                onClicked: root.turn(1)
            }
        }
    }
}
