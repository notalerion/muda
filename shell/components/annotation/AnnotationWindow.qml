pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Caelestia.Blobs
import Caelestia.Components
import Caelestia.Config
import Caelestia.I18n
import Caelestia.Scheme
import qs.components

FloatingWindow {
    id: root

    required property string file
    property AnnotationLook look: AnnotationLook {}

    property color customColour: Colours.palette.outline
    property color customBackgroundColour: Colours.palette.outlineVariant

    readonly property bool tabs: true
    property bool cropping
    property bool asking
    property bool busy
    readonly property bool drawn: !document.empty || crop.cut
    readonly property real pixelForPixel: 1 / Math.max(1, root.devicePixelRatio)

    readonly property bool picking: submenu.picking
    readonly property bool submenuOpen: !cropping && document.tool !== AnnotationDocument.Select
    readonly property real borderTop: Math.ceil((toolbar.implicitHeight + toolbar.y * 2) / pixelForPixel) * pixelForPixel

    readonly property real initialScale: fitScale(screen.width * 0.8, screen.height * 0.8)
    readonly property real minZoom: fitScale(viewport.width, viewport.height)
    readonly property real maxZoom: 8

    readonly property real zoom: Math.exp(logZoom)
    readonly property real targetZoom: Math.exp(targetLogZoom)
    readonly property point origin: clampedOrigin(Qt.point(anchorDoc.x - anchorViewX / zoom, anchorDoc.y - anchorViewY / zoom), zoom)
    readonly property point targetOrigin: clampedOrigin(Qt.point(anchorDoc.x - targetAnchorViewX / targetZoom, anchorDoc.y - targetAnchorViewY / targetZoom), targetZoom)

    property real logZoom: targetLogZoom
    property real targetLogZoom

    property real anchorViewX: targetAnchorViewX
    property real anchorViewY: targetAnchorViewY
    property real targetAnchorViewX
    property real targetAnchorViewY

    property point anchorDoc
    property bool fitted: true
    property bool instant

    signal saved(path: string)
    signal copied(path: string)
    signal failed
    signal cancelled
    signal unreadable

    function fitScale(width: real, height: real): real {
        if (loader.implicitWidth <= 0 || loader.implicitHeight <= 0 || width <= 0 || height <= 0)
            return root.pixelForPixel;
        return Math.min(root.pixelForPixel, width / loader.implicitWidth, height / loader.implicitHeight);
    }

    function clampedOrigin(value: point, zoom: real): point {
        return Qt.point(clampAxis(value.x, loader.implicitWidth, viewport.width / zoom, zoom), clampAxis(value.y, loader.implicitHeight, viewport.height / zoom, zoom));
    }

    function snapped(value: real, zoom: real): real {
        const pixels = zoom / root.pixelForPixel;
        return Math.round(value * pixels) / pixels;
    }

    function clampAxis(value: real, image: real, view: real, zoom: real): real {
        return snapped(image <= view ? (image - view) / 2 : Math.max(0, Math.min(value, image - view)), zoom);
    }

    function finishDrawing(): void {
        document.release();
        annotation.finishText();
    }

    function finish(send: var): void {
        if (busy || loader.implicitWidth <= 0)
            return;
        finishDrawing();
        busy = true;
        send(annotation.composite(crop.area));
    }

    function save(): void {
        finish(picture => exporter.save(picture));
    }

    function copy(): void {
        finish(picture => exporter.copy(picture));
    }

    function stumble(): void {
        busy = false;
        failed();
    }

    function mayClose(): bool {
        finishDrawing();
        asking = drawn;
        return !drawn;
    }

    function leave(): void {
        if (mayClose())
            visible = false;
    }

    function handleControl(key: int): bool {
        if (key === Qt.Key_0)
            refit(true);
        else if (key === Qt.Key_S)
            save();
        else if (key === Qt.Key_C && document.selected < 0 && !annotation.editingText)
            copy();
        else if (key === Qt.Key_Z && cropping && crop.cut)
            crop.drop();
        else
            return false;
        return true;
    }

    function handleEscape(): void {
        if (picking)
            submenu.leavePicker();
        else if (cropping)
            cropping = false;
        else
            leave();
    }

    function setTargetView(x: real, y: real, zoom: real): void {
        const o = clampedOrigin(Qt.point(anchorDoc.x - x / zoom, anchorDoc.y - y / zoom), zoom);
        targetAnchorViewX = (anchorDoc.x - o.x) * zoom;
        targetAnchorViewY = (anchorDoc.y - o.y) * zoom;
    }

    function anchorAt(pos: point): void {
        instant = true;
        anchorDoc = Qt.point(origin.x + pos.x / zoom, origin.y + pos.y / zoom);
        targetAnchorViewX = pos.x;
        targetAnchorViewY = pos.y;
        instant = false;
    }

    function panBy(dx: real, dy: real): void {
        setTargetView(targetAnchorViewX - dx, targetAnchorViewY - dy, targetZoom);
    }

    function setZoom(next: real, pos: point): void {
        anchorAt(pos);
        fitted = next === minZoom;
        targetLogZoom = Math.log(next);
        setTargetView(targetAnchorViewX, targetAnchorViewY, next);
    }

    function zoomAt(pos: point, factor: real): void {
        setZoom(Math.max(minZoom, Math.min(maxZoom, targetZoom * factor)), pos);
    }

    function refit(animate: bool): void {
        instant = !animate;
        setZoom(minZoom, Qt.point(viewport.width / 2, viewport.height / 2));
        instant = false;
    }

    contentItem.Config.screen: screen.name
    contentItem.Tokens.screen: screen.name

    minimumSize: {
        const w = toolbar.implicitWidth + contentItem.Tokens.padding.large * 2;
        return Qt.size(w, w / 2);
    }
    implicitWidth: Math.max(loader.implicitWidth * initialScale, toolbar.implicitWidth + contentItem.Tokens.padding.large * 2)
    implicitHeight: loader.implicitHeight * initialScale + borderTop

    color: look.ground
    surfaceFormat.opaque: false
    title: Tr.tr("Annotate")

    onVisibleChanged: {
        if (!visible)
            cancelled();
    }
    Connections {
        target: root.contentItem.Window.window

        function onClosing(close: var): void {
            close.accepted = root.mayClose();
        }
    }
    onMinZoomChanged: {
        if (fitted || targetZoom <= minZoom)
            refit(false);
    }

    contentItem.focus: true
    contentItem.Keys.onPressed: event => {
        if (asking) {
            if (event.key === Qt.Key_Escape)
                asking = false;
            return;
        }
        if (picking) {
            if (event.key === Qt.Key_Escape)
                submenu.leavePicker();
            return;
        }

        const control = event.modifiers & Qt.ControlModifier;
        if (control && handleControl(event.key))
            return;

        if (!control && event.key === Qt.Key_K)
            cropping = !cropping;
        else if (cropping && [Qt.Key_Return, Qt.Key_Enter].includes(event.key))
            cropping = false;
        else if (annotation.handleKey(event))
            cropping = cropping && Boolean(control);
        else if (event.key === Qt.Key_Escape)
            handleEscape();
    }

    readonly property Item keysAt: contentItem.Window.activeFocusItem ?? null
    onKeysAtChanged: Qt.callLater(root.takeKeys)

    function takeKeys(): void {
        if (!keysAt?.parent)
            contentItem.forceActiveFocus();
    }

    onAskingChanged: {
        if (!asking)
            contentItem.forceActiveFocus();
    }
    onCroppingChanged: {
        if (cropping) {
            annotation.finishText();
            document.deselect();
            submenu.leavePicker();
        }
    }

    Behavior on logZoom {
        enabled: !root.instant

        Anim {
            type: Anim.FastEffects
        }
    }

    Behavior on anchorViewX {
        enabled: !root.instant && !panArea.pressed

        Anim {
            type: Anim.FastEffects
        }
    }

    Behavior on anchorViewY {
        enabled: !root.instant && !panArea.pressed

        Anim {
            type: Anim.FastEffects
        }
    }

    AnnotationDocument {
        id: document

        font: root.look.letters
        color: root.look.pen
        backgroundColor: root.look.behindLetters
        textPadding: TokenConfig.appearance.padding.small
        radius: TokenConfig.appearance.rounding.small
    }

    ImageExporter {
        id: exporter

        onSaved: path => root.saved(path)
        onCopied: path => root.copied(path)
        onSaveFailed: root.stumble()
        onCopyFailed: root.stumble()
    }

    Item {
        id: viewport

        anchors.fill: parent
        anchors.topMargin: root.borderTop
        clip: true

        ImageLoader {
            id: loader

            anchors.fill: parent
            source: root.file
            sourceRect: Qt.rect(root.origin.x, root.origin.y, width / root.zoom, height / root.zoom)
            onImageChanged: {
                if (implicitWidth <= 0)
                    root.unreadable();
            }
        }

        Annotation {
            id: annotation

            anchors.fill: parent
            active: true
            frame: root.look.strong
            document: document
            base: loader.image
            baseRect: Qt.rect(0, 0, loader.implicitWidth, loader.implicitHeight)
            origin: root.targetOrigin
            zoom: root.targetZoom

            transform: [
                Scale {
                    xScale: root.zoom / root.targetZoom
                    yScale: root.zoom / root.targetZoom
                },
                Translate {
                    x: (root.targetOrigin.x - root.origin.x) * root.zoom
                    y: (root.targetOrigin.y - root.origin.y) * root.zoom
                }
            ]
        }

        CropArea {
            id: crop

            anchors.fill: parent
            enabled: root.cropping
            picture: Qt.size(loader.implicitWidth, loader.implicitHeight)
            origin: root.origin
            zoom: root.zoom
            frame: root.look.strong
        }

        MouseArea {
            id: panArea

            property point pressAnchor
            property point pressPos

            anchors.fill: parent
            acceptedButtons: Qt.MiddleButton
            cursorShape: pressed ? Qt.ClosedHandCursor : root.cropping ? Qt.CrossCursor : annotation.cursorShape

            onPressed: event => {
                pressAnchor = Qt.point(root.targetAnchorViewX, root.targetAnchorViewY);
                pressPos = Qt.point(event.x, event.y);
            }
            onPositionChanged: event => root.setTargetView(pressAnchor.x + event.x - pressPos.x, pressAnchor.y + event.y - pressPos.y, root.targetZoom)
            onWheel: event => {
                if (event.modifiers & Qt.ControlModifier) {
                    root.zoomAt(Qt.point(event.x, event.y), Math.pow(1.15, event.angleDelta.y / 120));
                    return;
                }

                if (event.modifiers & Qt.ShiftModifier)
                    root.panBy(-event.angleDelta.y, 0);
                else
                    root.panBy(-event.angleDelta.x, -event.angleDelta.y);
            }
        }

        MouseArea {
            anchors.fill: parent
            enabled: root.picking
            onClicked: submenu.leavePicker()
        }
    }

    BlobSheet {
        id: sheet

        anchors.fill: parent
        smoothing: root.look.soft ? root.contentItem.Tokens.rounding.extraLargeIncreased : 1
        color: root.look.bar
        edge.radius: root.look.soft ? Tokens.rounding.large : 0
        edge.borderTop: root.borderTop
        edge.borderBottom: -sheet.edge.radius // Don't show bottom radius

        BlobRect {
            id: submenuBg

            group: sheet.group
            anchors.horizontalCenter: parent.horizontalCenter
            y: {
                const h = submenu.fullHeight;
                if (root.picking)
                    return Math.max(root.borderTop, (root.height - h) / 2);
                return root.submenuOpen ? root.borderTop : root.borderTop - h - 10;
            }

            radius: root.picking && root.look.soft ? Tokens.rounding.extraLarge : root.look.sheetRadius
            implicitWidth: submenu.implicitWidth
            implicitHeight: submenu.fullHeight

            deformScale: root.look.soft ? 0.00005 * Config.appearance.deformScale : 0

            Behavior on y {
                Anim {
                    id: submenuAnim

                    type: Anim.SlowEffects
                }
            }

            Behavior on implicitHeight {
                Anim {}
            }

            Behavior on radius {
                Anim {
                    type: Anim.DefaultEffects
                }
            }
        }
    }

    AnnotationToolbar {
        id: toolbar

        anchors.horizontalCenter: parent.horizontalCenter
        y: Tokens.padding.medium
        enabled: !root.asking

        annotation: annotation
        look: root.look
        canCrop: true
        cropping: root.cropping
        onCropWanted: on => root.cropping = on
        onSaved: root.save()
        onCopied: root.copy()
        onCancelled: root.leave()
    }

    AnnotationSheet {
        id: submenu

        plate: submenuBg
        settle: submenuAnim
        document: document
        look: root.look
        inLook: true
        soft: root.look.soft
        shown: root.submenuOpen
        cutTop: picking ? submenuBg.y : Math.max(submenuBg.y, root.borderTop)
        customColour: root.customColour
        customBackgroundColour: root.customBackgroundColour
        enabled: root.submenuOpen && !root.asking
        opacity: root.submenuOpen ? 1 : 0
        onMixed: (colour, background) => {
            if (background)
                root.customBackgroundColour = colour;
            else
                root.customColour = colour;
        }

        Behavior on opacity {
            Anim {
                type: Anim.DefaultEffects
            }
        }
    }

    LeaveQuestion {
        anchors.fill: parent
        visible: root.asking
        look: root.look
        onKept: root.asking = false
        onDiscarded: root.visible = false
    }
}
