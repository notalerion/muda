// SPDX-License-Identifier: GPL-3.0-or-later
// Repositories with work that is not safe yet, as tags on a wall (kit/shaders/paint-tag.frag): the more files, the bigger the
// letters; the older the change, the further the paint has run; an outline of neon: commits not pushed. A click opens a terminal
pragma ComponentBehavior: Bound

import QtQuick
import "../kit"

Item {
    id: root

    property var w
    property var list: null
    property int more: 0
    property string error: ""
    property var over: null // the one under the pointer
    readonly property bool clean: root.list !== null && root.list.length === 0

    function load(): void {
        root.w.ask(["unsaved", String(root.w.settings.folder ?? "")], 60, said => {
            root.error = said.ok ? "" : said.error;
            if (said.ok && JSON.stringify(said.list) !== JSON.stringify(root.list))
                root.list = said.list;
            root.more = said.more ?? 0;
        });
    }

    function about(r: var): string {
        const words = [];
        if (r.files > 0)
            words.push((r.files === 1 ? root.w.tr("%1 file") : root.w.tr("%1 files")).arg(r.files) + (r.since > 0 ? `, ${root.w.age(r.since)}` : ""));
        if (r.ahead > 0)
            words.push(root.w.tr("%1 not pushed").arg(r.ahead));
        return words.join(" · ");
    }

    Timer {
        running: root.w.live
        repeat: true
        triggeredOnStart: true
        interval: 300000
        onTriggered: root.load()
    }
    Connections {
        function onSettingsChanged(): void {
            root.load();
        }

        target: root.w
    }
    Boil {
        id: boil

        w: root.w
    }
    FontLoader {
        id: letters

        source: Qt.resolvedUrl("../kit/fonts/SedgwickAveDisplay-Regular.ttf")
    }

    ShaderEffect {
        property real boil: boil.step
        property real shelf: 0
        property real count: 0
        property real wide: 1
        property color coat: "#130d1c"
        property color main_: "#ff2f92"
        property color scribble: "#19b2ff"
        property color chalk: "#c8ff35"
        property vector2d size: Qt.vector2d(width, height)

        anchors.fill: parent
        fragmentShader: Qt.resolvedUrl("../kit/shaders/paint-board.frag.qsb")
        layer.enabled: visible && width > 0 && height > 0
        layer.smooth: true
        layer.textureSize: Qt.size(Math.max(1, Math.ceil(width * (root.w.pixelScale || 1))), Math.max(1, Math.ceil(height * (root.w.pixelScale || 1))))
    }

    Flow {
        id: wall

        readonly property real room: root.height - 58
        readonly property int hidden: {
            let n = 0;
            for (let i = 0; i < tags.count; i++) {
                const t = tags.itemAt(i);
                if (t && t.y + t.height > wall.room)
                    n++;
            }
            return n;
        }

        x: 30
        y: 18 + Math.max(0, (wall.room - wall.height) / 2.5)
        width: root.width - 50
        spacing: 8

        Repeater {
            id: tags

            model: root.list ?? []

            Item {
                id: tag

                required property var modelData
                required property int index
                readonly property real much: Math.min(1, Math.log(1 + tag.modelData.files) / Math.log(200))
                readonly property real days: tag.modelData.since > 0 ? (Date.now() - tag.modelData.since) / 86400000 : 0
                readonly property int px: (30 + 24 * tag.much) * (root.list.length < 3 ? 1.6 : root.list.length < 5 ? 1.25 : root.list.length < 7 ? 1.06 : root.list.length < 10 ? 0.92 : 0.8)
                readonly property real run: Math.min(74, 6 + 13 * Math.sqrt(Math.max(0, tag.days) * 2))

                width: Math.min(wall.width, Math.ceil(word.implicitWidth))
                height: Math.ceil(tag.px * 1.35) + 12
                z: -tag.index
                // Only whole names: one without room below counts among "more"
                visible: tag.y + tag.height <= wall.room

                Text {
                    id: word

                    width: tag.width
                    fontSizeMode: Text.HorizontalFit
                    minimumPixelSize: 14
                    height: tag.height + 78 // room to run
                    leftPadding: 15
                    rightPadding: 16
                    topPadding: 7
                    rotation: [-2.5, 1.5, -1, 2, -1.5, 1, -2][tag.index % 7]
                    color: "white"
                    elide: Text.ElideRight
                    textFormat: Text.PlainText
                    font.family: letters.font.family
                    font.pixelSize: tag.px
                    font.letterSpacing: 2.5
                    text: root.w.settings.hide ? "~".repeat(4 + tag.modelData.name.length % 4) : tag.modelData.name
                    layer.enabled: true
                    layer.smooth: true
                    layer.textureSize: Qt.size(Math.ceil(width * 2), Math.ceil(height * 2))
                    layer.effect: ShaderEffect {
                        property real boil: boil.step
                        property real fat: 0.3 + 1.3 * tag.much
                        property real run: tag.run
                        property real neon: tag.modelData.ahead > 0 ? 1 : 0
                        property real seed: tag.index * 3.7 + 1
                        property color coat: "#130d1c"
                        property color main_: ["#ff2f92", "#19b2ff", "#c8ff35", "#ff6a2b", "#a259ff", "#ffd23f", "#12d6a0"][tag.index % 7]
                        property vector2d size: Qt.vector2d(word.width, word.height)

                        fragmentShader: Qt.resolvedUrl("../kit/shaders/paint-tag.frag.qsb")
                    }
                }
                MouseArea {
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onEntered: root.over = tag.modelData
                    onExited: root.over = root.over === tag.modelData ? null : root.over
                    onClicked: root.w.services.files?.openTerminal(tag.modelData.path)
                }
            }
        }
    }

    Scrawl {
        visible: root.clean || root.list === null
        anchors.centerIn: parent
        width: parent.width - 60
        horizontalAlignment: Text.AlignHCenter
        fontSizeMode: Text.HorizontalFit
        minimumPixelSize: 14
        px: root.clean ? 46 : 28
        rotation: -3
        boil: boil.step
        tone: root.clean ? "#c8ff35" : "#ffffff"
        text: root.clean ? root.w.tr("All saved") : root.error !== "" ? root.w.tr(root.error) : root.w.tr("Looking…")
    }
    Scrawl {
        x: 46
        y: parent.height - height - 22
        width: parent.width - 170
        fontSizeMode: Text.HorizontalFit
        minimumPixelSize: 13
        px: 23
        rotation: -1
        boil: boil.step
        tone: "#ffffff"
        text: root.over ? root.about(root.over) : root.more + wall.hidden > 0 ? root.w.tr("and %1 more").arg(root.more + wall.hidden) : ""
    }
}
