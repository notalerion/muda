pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Shapes
import Caelestia.Components
import Caelestia.Config
import Caelestia.I18n
import Caelestia.Scheme
import qs.components
import qs.components.controls

Item {
    id: root

    property alias origin: canvas.origin
    property alias document: canvas.document
    property alias base: canvas.base
    property alias baseRect: canvas.baseRect
    property alias zoom: canvas.zoom
    property bool active
    property color frame: Colours.palette.primary

    property point hoverPos
    property int hoverIndex: -1
    property int shownSelected: -1
    property int activeRect: 0

    readonly property bool overSelection: {
        if (document.selected < 0)
            return false;

        const b = padded(document.selectedBounds);
        return hoverPos.x >= b.x && hoverPos.x <= b.x + b.width && hoverPos.y >= b.y && hoverPos.y <= b.y + b.height;
    }

    readonly property int cursorShape: {
        if (document.tool === AnnotationDocument.Select) {
            if (overSelection)
                return Qt.SizeAllCursor;
            return hoverIndex >= 0 ? Qt.PointingHandCursor : Qt.ArrowCursor;
        }
        if (document.tool === AnnotationDocument.Text)
            return Qt.IBeamCursor;
        return Qt.CrossCursor;
    }

    readonly property alias editingText: textEditor.editing
    readonly property var tools: [
        { icon: "drag_pan", tool: AnnotationDocument.Select, name: Tr.tr("Select"), keys: "VS" },
        { icon: "edit", tool: AnnotationDocument.Pencil, name: Tr.tr("Pencil"), keys: "1PD" },
        { icon: "ink_highlighter", tool: AnnotationDocument.Highlighter, name: Tr.tr("Highlighter"), keys: "2H" },
        { icon: "diagonal_line", tool: AnnotationDocument.Line, name: Tr.tr("Line"), keys: "3L" },
        { icon: "line_end_arrow", tool: AnnotationDocument.Arrow, name: Tr.tr("Arrow"), keys: "4A" },
        { icon: "rectangle", tool: AnnotationDocument.Rect, name: Tr.tr("Rectangle"), keys: "5R" },
        { icon: "circle", tool: AnnotationDocument.Ellipse, name: Tr.tr("Ellipse"), keys: "6ECO" },
        { icon: "insert_text", tool: AnnotationDocument.Text, name: Tr.tr("Text"), keys: "7T" },
        { icon: "counter_1", tool: AnnotationDocument.Counter, name: Tr.tr("Numbers"), keys: "8N" },
        { icon: "blur_on", tool: AnnotationDocument.Blur, name: Tr.tr("Blur"), keys: "9B" },
        { icon: "grain", tool: AnnotationDocument.Pixelate, name: Tr.tr("Pixelate"), keys: "0X" }
    ]
    readonly property var withControl: ({
            "Shift+Z": () => root.document.redo(),
            Z: () => root.document.undo(),
            Y: () => root.document.redo(),
            C: () => root.document.copy(),
            V: () => root.document.paste(),
            D: () => root.document.duplicate()
        })

    function handleKey(event: KeyEvent): bool {
        if (!active)
            return false;

        if (event.key === Qt.Key_Escape && document.selected >= 0) {
            document.deselect();
            return true;
        }

        const letter = event.key < 128 ? String.fromCharCode(event.key) : "";
        if (event.modifiers & Qt.ControlModifier) {
            const run = (event.modifiers & Qt.ShiftModifier ? withControl[`Shift+${letter}`] : null) ?? withControl[letter];
            if (run)
                run();
            return Boolean(run);
        }

        if (event.key === Qt.Key_Delete || event.key === Qt.Key_Backspace) {
            document.deleteSelected();
            return true;
        }

        const entry = letter !== "" ? tools.find(t => t.keys.includes(letter)) : null;
        if (entry)
            document.tool = entry.tool;
        return Boolean(entry);
    }

    function finishText(): void {
        textEditor.commit();
    }

    function composite(pictureArea = Qt.rect(0, 0, 0, 0)): var {
        return canvas.composite(pictureArea);
    }

    function padded(b: rect): rect {
        const pad = Tokens.padding.medium;
        return Qt.rect(b.x - pad, b.y - pad, b.width + pad * 2, b.height + pad * 2);
    }

    function updateHover(): void {
        hoverIndex = active ? document.shapeAt(hoverPos) : -1;
    }

    implicitWidth: canvas.implicitWidth
    implicitHeight: canvas.implicitHeight

    AnnotationCanvas {
        id: canvas

        anchors.fill: parent
    }

    SelectionRect {
        id: rectA

        active: root.activeRect === 0
    }

    SelectionRect {
        id: rectB

        active: root.activeRect === 1
    }

    MouseArea {
        function globalPos(event: MouseEvent): point {
            return Qt.point(event.x / root.zoom + root.origin.x, event.y / root.zoom + root.origin.y);
        }

        anchors.fill: parent
        enabled: root.active && !textEditor.editing
        hoverEnabled: true

        onPressed: event => root.document.press(globalPos(event), event.modifiers & Qt.ShiftModifier)
        onPositionChanged: event => {
            root.hoverPos = globalPos(event);
            if (pressed)
                root.document.move(root.hoverPos, event.modifiers & Qt.ShiftModifier);
            else
                root.updateHover();
        }
        onReleased: {
            root.document.release();
            root.updateHover();
        }
        onDoubleClicked: event => root.document.doubleClick(globalPos(event))
        onExited: root.hoverIndex = -1
    }

    MouseArea {
        anchors.fill: parent
        enabled: textEditor.editing
        onPressed: textEditor.commit()
    }

    StyledRect {
        property real opacityMult: root.document.textBackground ? 1 : 0

        opacity: textEditor.opacity * opacityMult
        scale: textEditor.scale
        transformOrigin: Item.TopLeft

        x: textEditor.x - root.document.textPadding * root.zoom
        y: textEditor.y - root.document.textPadding * root.zoom
        implicitWidth: textEditor.width + root.document.textPadding * 2
        implicitHeight: textEditor.height + root.document.textPadding * 2

        radius: root.document.radius
        color: root.document.backgroundColor

        Behavior on opacityMult {
            Anim {
                type: Anim.DefaultEffects
            }
        }
    }

    TextAreaBase {
        id: textEditor

        property bool editing
        property bool committing
        property int editIndex: -1

        function open(index: int, pos: point, initial: string): void {
            committing = false;
            editIndex = index;
            x = pos.x;
            y = pos.y;
            text = initial;
            editing = true;
            forceActiveFocus();
        }

        function commit(): void {
            if (!editing)
                return;

            committing = true;
            editing = false;
            root.document.setText(editIndex, text);
            root.forceActiveFocus();
        }

        function cancel(): void {
            editing = false;
            root.forceActiveFocus();
        }

        function handleReturn(event: KeyEvent): void {
            if (event.modifiers & Qt.ShiftModifier)
                event.accepted = false;
            else
                commit();
        }

        enabled: editing
        opacity: editing ? 1 : 0
        scale: (editing ? 1 : 0.8) * root.zoom
        transformOrigin: Item.TopLeft
        wrapMode: TextEdit.NoWrap
        color: root.document.color
        font: root.document.font

        onEditingFinished: commit()
        Keys.onReturnPressed: event => handleReturn(event)
        Keys.onEnterPressed: event => handleReturn(event)
        Keys.onEscapePressed: cancel()

        Behavior on opacity {
            enabled: !textEditor.committing

            Anim {
                type: Anim.DefaultEffects
            }
        }

        Behavior on scale {
            enabled: !textEditor.committing

            Anim {
                type: Anim.DefaultEffects
            }
        }

        Behavior on implicitWidth {
            Anim {
                easing.type: Easing.BezierSpline
                easing.bezierCurve: textEditor.cursor.animCurve
                duration: textEditor.cursor.animDuration
            }
        }

        Behavior on implicitHeight {
            Anim {
                easing.type: Easing.BezierSpline
                easing.bezierCurve: textEditor.cursor.animCurve
                duration: textEditor.cursor.animDuration
            }
        }
    }

    Connections {
        function onChanged(): void {
            root.updateHover();
        }

        function onSelectedBoundsChanged(): void {
            const sel = root.document.selected;
            if (sel !== root.shownSelected) {
                if (sel >= 0 && root.shownSelected >= 0)
                    root.activeRect = 1 - root.activeRect;
                root.shownSelected = sel;
            }
            if (sel >= 0)
                (root.activeRect === 0 ? rectA : rectB).bounds = root.padded(root.document.selectedBounds);
        }

        function onTextEditRequested(index: int, pos: point, text: string): void {
            const local = Qt.point((pos.x - root.origin.x) * root.zoom, (pos.y - root.origin.y) * root.zoom);
            if (local.x < 0 || local.y < 0 || local.x >= root.width || local.y >= root.height)
                return;
            textEditor.open(index, local, text);
        }

        target: root.document
    }

    component SelectionRect: Shape {
        id: shape

        property rect bounds
        property bool active

        x: (bounds.x - root.origin.x) * root.zoom
        y: (bounds.y - root.origin.y) * root.zoom
        width: bounds.width * root.zoom
        height: bounds.height * root.zoom
        preferredRendererType: Shape.CurveRenderer
        opacity: active && root.document.selected >= 0 ? 1 : 0

        Behavior on opacity {
            Anim {
                type: Anim.DefaultEffects
            }
        }

        ShapePath {
            strokeColor: root.frame
            strokeWidth: 2
            strokeStyle: ShapePath.DashLine
            fillColor: "transparent"

            Behavior on strokeColor {
                CAnim {}
            }

            PathRectangle {
                radius: root.Tokens.rounding.medium
                width: shape.width
                height: shape.height
            }
        }
    }
}
