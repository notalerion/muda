// SPDX-License-Identifier: GPL-3.0-or-later
// A bomb for each session of Claude Code (shaders/paint-bomb.frag). It chatters while it works, sleeps when it is done, and
// when it waits for an answer the fuse burns: ten minutes from full to stub. A click brings its terminal
pragma ComponentBehavior: Bound

import QtQuick
import "../kit"

Item {
    id: root

    property var w
    property var list: []
    property bool read: false
    property string error: ""
    property real now: Date.now()
    readonly property var shown: root.list.slice(0, 6)
    readonly property real wide: Math.min(130, (root.width - 40) / Math.max(1, root.shown.length))

    function load(): void {
        root.w.ask(["agents"], 1, said => {
            root.now = Date.now();
            root.read = true;
            root.error = said.ok ? "" : said.error;
            const next = said.ok ? said.list : [];
            if (JSON.stringify(next) !== JSON.stringify(root.list))
                root.list = next;
        });
    }

    Timer {
        running: root.w.live
        repeat: true
        triggeredOnStart: true
        interval: 8000
        onTriggered: root.load()
    }
    Boil {
        id: boil

        w: root.w
    }
    Timer {
        id: beat

        property int step: 0

        running: boil.moves && root.shown.some(a => a?.state === "works" || a?.state === "waits")
        repeat: true
        interval: 2000
        onTriggered: beat.step = (beat.step + 1) % 10
    }

    ShaderEffect {
        property real boil: boil.step
        property real shelf: 144
        property real count: Math.max(1, root.shown.length)
        property real wide: root.shown.length > 0 ? root.wide : 130
        property color coat: "#130d1c"
        property color main_: "#ff2f92"
        property color scribble: "#19b2ff"
        property color chalk: "#c8ff35"
        property vector2d size: Qt.vector2d(width, height)

        anchors.horizontalCenter: parent.horizontalCenter
        width: Math.max(340, Math.min(root.width, root.shown.length * root.wide + 90))
        height: root.height
        fragmentShader: Qt.resolvedUrl("../kit/shaders/paint-board.frag.qsb")
        layer.enabled: visible && width > 0 && height > 0
        layer.smooth: true
        layer.textureSize: Qt.size(Math.max(1, Math.ceil(width * (root.w.pixelScale || 1))), Math.max(1, Math.ceil(height * (root.w.pixelScale || 1))))
    }

    Row {
        anchors.horizontalCenter: parent.horizontalCenter

        Repeater {
            model: root.shown.length > 0 ? root.shown : [null]

            Item {
                id: one

                required property var modelData
                required property int index
                readonly property string state_: one.modelData?.state ?? "none"
                readonly property bool waits: one.state_ === "waits"

                width: one.modelData ? root.wide : 300
                height: 200

                ShaderEffect {
                    id: bomb

                    property real boil: one.waits && boil.moves ? beat.step % 5 : boil.step
                    property real jaw: one.state_ === "works" ? beat.step % 2 ? 0.14 : 0.8 : one.waits ? 0.55 : 0
                    property real lit: one.waits ? 1 : 0
                    property real fuse: one.waits ? Math.max(0, Math.min(1, 1 - (root.now - one.modelData.since) / 600000)) : 1
                    property real real_: one.modelData ? 1 : 0
                    property real seed: one.index + 1
                    property color coat: "#130d1c"
                    property color main_: ["#ff2f92", "#19b2ff", "#8a4dff", "#ff6a2b", "#12c98f", "#e0335a"][one.index % 6]
                    property vector2d size: Qt.vector2d(130, 160)

                    width: root.wide
                    height: root.wide * 160 / 130
                    x: (one.width - width) / 2
                    y: 160 - height
                    fragmentShader: Qt.resolvedUrl("shaders/paint-bomb.frag.qsb")
                    layer.enabled: width > 0 && height > 0
                    layer.smooth: true
                    layer.textureSize: Qt.size(Math.max(1, Math.ceil(width * (root.w.pixelScale || 1))), Math.max(1, Math.ceil(height * (root.w.pixelScale || 1))))
                }

                Scrawl {
                    x: 2
                    y: 152
                    height: 44
                    width: parent.width - 4
                    px: 21
                    boil: boil.step
                    horizontalAlignment: Text.AlignHCenter
                    fontSizeMode: Text.Fit
                    wrapMode: Text.Wrap
                    maximumLineCount: 3
                    minimumPixelSize: 11
                    tone: one.waits ? "#ffd23f" : "#ffffff"
                    text: one.modelData ? touch.containsMouse ? one.waits ? root.w.tr("waits %1").arg(root.w.age(one.modelData.since)) : one.state_ === "works" ? root.w.tr("works") : root.w.tr("done") : one.modelData.name : root.error !== "" ? root.w.tr(root.error) : root.read ? root.w.tr("Nobody here") : ""
                }
                MouseArea {
                    id: touch

                    anchors.fill: parent
                    enabled: one.modelData !== null
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: root.w.ask(["show", String(one.modelData.pid), one.modelData.pane], 0, said => {
                        if (!said.ok)
                            none.show(said.error);
                    })
                }
            }
        }
    }
    Scrawl {
        id: none

        function show(words: string): void {
            none.text = root.w.tr(words);
            gone.restart();
        }

        x: 20
        y: 0
        width: 300
        px: 20
        rotation: -3
        tone: "#c8ff35"
        visible: text !== ""

        Timer {
            id: gone

            interval: 4000
            onTriggered: none.text = ""
        }
    }
    Scrawl {
        visible: root.list.length > 6
        x: parent.width - 90
        y: 6
        width: 80
        px: 26
        tone: "#c8ff35"
        text: `+${root.list.length - 6}`
    }
}
