// SPDX-License-Identifier: GPL-3.0-or-later
// From: upstream/glyph-rice/config/quickshell/glyph/shot/Editor.qml (GPL-3.0)
pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Wayland
import "../../../styles/nothing/glyph"

PanelWindow {
    id: root

    required property var services
    required property string shot
    required property real ratioWidth
    required property string surfaceNamespace

    signal done

    readonly property var tools: ["pen", "arrow", "rect", "blur", "text"]
    readonly property var hotkeys: [Qt.Key_P, Qt.Key_A, Qt.Key_R, Qt.Key_B, Qt.Key_T]
    readonly property var inks: [Theme.nothingRed, "#FFFFFF", "#000000", "#8C8C8C"]
    readonly property var sizes: [3, 6, 12]

    property int tool: 0
    property int ink: 0
    property int size: 1
    property var marks: []
    property var live: null
    readonly property real dpr: Math.max(1, img.implicitWidth / Math.max(1, root.ratioWidth))
    readonly property real w: sizes[size] * dpr

    property bool shown: false
    property real t: root.shown ? 1 : 0
    property bool failed: false

    function tr(text: string): string {
        return root.services?.i18n?.tr(text) ?? text;
    }

    function close(): void {
        root.shown = false;
    }

    function commitWord() {
        if (!typing.visible) return;
        if (typing.text.trim())
            marks = marks.concat([{ k: "text", c: inks[ink], s: typing.font.pixelSize, x: typing.x, y: typing.y, t: typing.text }]);
        typing.visible = false;
        st.forceActiveFocus();
    }

    function save() {
        commitWord();
        if (root.marks.length === 0)
            return root.close();
        const file = root.shot.replace(/\.png$/, "") + ` ${Qt.formatTime(new Date(), "HHmmss")}.png`;
        canvas.grabToImage(result => {
            root.failed = !result.saveToFile(file);
            result.destroy();
            if (root.failed)
                return;
            root.services.capture.copyPicture(file);
            root.close();
        }, Qt.size(img.implicitWidth, img.implicitHeight));
    }

    anchors { left: true; right: true; top: true; bottom: true }
    color: "transparent"
    exclusionMode: ExclusionMode.Ignore
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.keyboardFocus: root.shown ? WlrKeyboardFocus.Exclusive : WlrKeyboardFocus.None
    WlrLayershell.namespace: root.surfaceNamespace

    Component.onCompleted: {
        root.shown = true;
        st.forceActiveFocus();
    }
    onTChanged: {
        if (root.t === 0 && !root.shown)
            root.done();
    }

    Behavior on t {
        NumberAnimation {
            duration: Theme.t
            easing.type: Easing.BezierSpline
            easing.bezierCurve: Theme.glide
        }
    }

    Rectangle { anchors.fill: parent; color: Theme.fade(Theme.bg, 0.96); opacity: root.t }

    Stage {
        id: st

        screen: root.screen
        focus: true
        Keys.onPressed: e => {
            const t = root.hotkeys.indexOf(e.key);
            if (e.key === Qt.Key_Escape) root.close();
            else if (e.key === Qt.Key_Return || e.key === Qt.Key_Enter || (e.key === Qt.Key_S && e.modifiers & Qt.ControlModifier)) root.save();
            else if (e.key === Qt.Key_Z && e.modifiers & Qt.ControlModifier) root.marks = root.marks.slice(0, -1);
            else if (t >= 0) root.tool = t;
            else if (e.key >= Qt.Key_1 && e.key <= Qt.Key_4) root.ink = e.key - Qt.Key_1;
            else if (e.key === Qt.Key_BracketLeft) root.size = Math.max(0, root.size - 1);
            else if (e.key === Qt.Key_BracketRight) root.size = Math.min(2, root.size + 1);
            else return;
            e.accepted = true;
        }

        Item {
            id: frame
            readonly property real fit: Math.min(1 / (root.dpr * st.s), (st.width - 240) / Math.max(1, img.implicitWidth),
                                                 (st.height - 140 - 220) / Math.max(1, img.implicitHeight))
            width: img.implicitWidth * fit
            height: img.implicitHeight * fit
            x: (st.width - width) / 2
            y: 140 + (st.height - 140 - 220 - height) / 2
            opacity: root.t
            scale: 0.96 + 0.04 * root.t

            Item {
                id: canvas
                width: img.implicitWidth
                height: img.implicitHeight
                scale: frame.fit
                transformOrigin: Item.TopLeft

                Image {
                    id: img
                    source: Theme.url(root.shot)
                    cache: false
                    smooth: true
                    mipmap: true
                }
                Repeater {
                    model: root.marks.length
                    Mark { required property int index; m: root.marks[index]; src: img }
                }
                Mark {
                    visible: !!root.live
                    m: root.live
                    src: img
                }

                TextInput {
                    id: typing
                    visible: false
                    font { family: Theme.ui; pixelSize: root.w * 6; weight: Font.DemiBold }
                    color: root.inks[root.ink]
                    selectionColor: Theme.s3
                    cursorDelegate: Rectangle { width: 2 * root.dpr; color: Theme.accent }
                    Keys.onReturnPressed: root.commitWord()
                    Keys.onEnterPressed: root.commitWord()
                    Keys.onEscapePressed: { visible = false; st.forceActiveFocus(); }
                }

                MouseArea {
                    anchors.fill: parent
                    cursorShape: root.tool === 4 ? Qt.IBeamCursor : Qt.CrossCursor
                    onPressed: e => {
                        root.commitWord();
                        const c = root.inks[root.ink];
                        if (root.tool === 0) root.live = { k: "pen", c, w: root.w, pts: [Qt.point(e.x, e.y)] };
                        else if (root.tool === 4) {
                            typing.text = "";
                            typing.x = e.x;
                            typing.y = e.y - typing.height / 2;
                            typing.visible = true;
                            typing.forceActiveFocus();
                        } else root.live = { k: root.tools[root.tool], c, w: root.w, x1: e.x, y1: e.y, x2: e.x, y2: e.y };
                    }
                    onPositionChanged: e => {
                        const l = root.live;
                        if (!l) return;
                        if (l.k === "pen") {
                            const last = l.pts[l.pts.length - 1];
                            const minStep = 2 * root.dpr;
                            if ((e.x - last.x) * (e.x - last.x) + (e.y - last.y) * (e.y - last.y) < minStep * minStep) return;
                            root.live = Object.assign({}, l, { pts: l.pts.concat([Qt.point(e.x, e.y)]) });
                        } else {
                            root.live = Object.assign({}, l, { x2: e.x, y2: e.y });
                        }
                    }
                    onReleased: {
                        const l = root.live;
                        root.live = null;
                        if (l && (l.k === "pen" ? l.pts.length > 1 : Math.hypot(l.x2 - l.x1, l.y2 - l.y1) > 4 * root.dpr))
                            root.marks = root.marks.concat([l]);
                    }
                }
            }

            Rectangle { anchors.fill: parent; anchors.margins: -1; color: "transparent"; border { width: 1; color: Theme.s3 } }
            Repeater {
                model: 4
                Rectangle {
                    required property int index
                    x: (index % 2 ? frame.width : 0) - 6
                    y: (index > 1 ? frame.height : 0) - 6
                    width: 12
                    height: 12
                    radius: 6
                    color: Theme.fg
                }
            }
            Item {
                y: -height - 18
                width: parent.width
                height: dims.height
                Lb { x: 2; anchors.bottom: parent.bottom; text: `${root.tr("edit")} · ${root.tr(root.tools[root.tool])}`; color: Theme.fg }
                Row {
                    anchors.right: parent.right
                    anchors.rightMargin: 2
                    spacing: 14
                    Lb { anchors.bottom: parent.bottom; text: `${root.marks.length} ${root.tr(root.marks.length === 1 ? "mark" : "marks")}` }
                    Num { id: dims; text: `${img.implicitWidth}×${img.implicitHeight}` }
                }
            }
        }

        Column {
            anchors { horizontalCenter: parent.horizontalCenter; bottom: parent.bottom; bottomMargin: 44 - 24 * (1 - root.t) }
            opacity: root.t
            spacing: 12
            Pill {
                anchors.horizontalCenter: parent.horizontalCenter
                spacing: 6
                Repeater {
                    model: root.tools
                    Chip {
                        required property string modelData
                        required property int index
                        text: root.tr(modelData)
                        on: index === root.tool
                        onTapped: { root.commitWord(); root.tool = index; }
                    }
                }
                Sep {}
                Repeater {
                    model: root.inks
                    Item {
                        required property color modelData
                        required property int index
                        width: 30
                        height: 36
                        Rectangle {
                            anchors.centerIn: parent
                            width: 26
                            height: 26
                            radius: 13
                            color: "transparent"
                            border { width: 1.5; color: index === root.ink ? Theme.fg : "transparent" }
                        }
                        Rectangle {
                            anchors.centerIn: parent
                            width: 16
                            height: 16
                            radius: 8
                            color: modelData
                            border { width: 1; color: Theme.s3 }
                        }
                        TapHandler { onTapped: root.ink = index }
                    }
                }
                Sep {}
                Repeater {
                    model: root.sizes
                    Item {
                        required property int modelData
                        required property int index
                        width: 26
                        height: 36
                        Rectangle {
                            anchors.centerIn: parent
                            width: modelData + 4
                            height: width
                            radius: width / 2
                            color: index === root.size ? Theme.fg : Theme.mute
                            Behavior on color { ColorAnimation { duration: Theme.t } }
                        }
                        TapHandler { onTapped: root.size = index }
                    }
                }
                Item { width: 8; height: 36 }
            }
            Pill {
                anchors.horizontalCenter: parent.horizontalCenter
                height: 36
                pad: 22
                spacing: 28
                Repeater {
                    model: root.failed ? [root.tr("The picture could not be saved. Is the disk full?")]
                        : [root.tr("p a r b t tool"), root.tr("1–4 ink"), root.tr("[ ] size"), root.tr("ctrl+z undo"), root.tr("↵ save · copy"), root.tr("esc discard")]
                    Lb { required property string modelData; text: modelData; px: 10; color: root.failed ? Theme.fg : Theme.grey }
                }
            }
        }
    }

    component Sep: Item {
        width: 18
        height: 36
        Rectangle { anchors.centerIn: parent; width: 4; height: 4; radius: 2; color: Theme.mute }
    }
}
