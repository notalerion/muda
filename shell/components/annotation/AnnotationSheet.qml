// SPDX-License-Identifier: GPL-3.0-or-later
// From: AnnotationWindow.qml and modules/overlays/CaptureSurface.qml, where each had its own
// What the chosen tool can be set to, and the choice of a colour that takes its place, upon `plate`, the blob that carries them.
// `settle` is how the plate moves; `cutTop` and `cutBottom` are the edges behind which it comes out.
pragma ComponentBehavior: Bound

import QtQuick
import Caelestia.Blobs
import Caelestia.Components
import Caelestia.Config
import Caelestia.Scheme
import qs.components
import qs.components.controls

MouseArea {
    id: root

    required property BlobRect plate
    required property Anim settle
    required property AnnotationDocument document
    property alias look: choices.look
    property alias customColour: choices.customColour
    property alias customBackgroundColour: choices.customBackgroundColour
    property bool soft: true
    property bool inLook: false
    property bool shown: true
    property real cutTop: root.plate.y
    property real cutBottom: root.plate.y + root.plate.height
    property bool picking: choices.picking !== null

    readonly property Item content: root.picking ? ((picker.item as Item) ?? choices) : choices
    readonly property real fullHeight: root.content.implicitHeight + Tokens.padding.small * 2
    readonly property real restWidth: choices.implicitWidth + Tokens.padding.small * 2
    readonly property real restHeight: choices.implicitHeight + Tokens.padding.small * 2
    readonly property real pivotY: root.plate.y - root.y + root.plate.height / 2

    signal mixed(colour: color, background: bool)

    function leavePicker(): void {
        choices.picking = null;
    }

    x: root.plate.x
    y: root.cutTop
    clip: true
    hoverEnabled: true
    implicitWidth: root.content.implicitWidth + Tokens.padding.small * 2
    implicitHeight: root.plate.height
    height: Math.max(0, root.cutBottom - root.cutTop)

    transform: [
        Translate {
            x: -root.width / 2
            y: -root.pivotY
        },
        Matrix4x4 {
            matrix: root.plate.rawDeformMatrix
        },
        Translate {
            x: root.width / 2
            y: root.pivotY
        }
    ]

    Behavior on implicitWidth {
        Anim {}
    }

    Behavior on picking {
        SequentialAnimation {
            PropertyAction {
                target: root.settle
                property: "type"
                value: Anim.DefaultSpatial
            }
            PropertyAction {
                target: root.plate
                property: "deformScale"
                value: root.soft ? 0.00002 * root.Config.appearance.deformScale : 0
            }
            PropertyAction {}
            PauseAnimation {
                duration: Tokens.anim.durations.expressiveDefaultSpatial
            }
            PropertyAction {
                target: root.plate
                property: "deformScale"
                value: root.soft ? 0.00005 * root.Config.appearance.deformScale : 0
            }
            PropertyAction {
                target: root.settle
                property: "type"
                value: Anim.SlowEffects
            }
        }
    }

    AnnotationSubmenu {
        id: choices

        anchors.horizontalCenter: parent.horizontalCenter
        y: root.plate.y - root.y + Tokens.padding.small
        document: root.document
        opacity: root.picking || !root.shown ? 0 : 1

        Behavior on opacity {
            Anim {
                type: Anim.DefaultEffects
            }
        }
    }

    Loader {
        id: picker

        anchors.horizontalCenter: parent.horizontalCenter
        y: root.plate.y - root.y + Tokens.padding.small
        active: opacity > 0
        opacity: root.picking ? 1 : 0

        sourceComponent: ColourPicker {
            ink: root.inLook ? root.look.ink : Colours.palette.onSurface
            quietInk: root.look.quietInk
            plate: root.look.plate
            sheet: root.inLook ? root.look.plate : Colours.tPalette.surfaceContainer

            onInteraction: c => {
                const swatches = choices.picking;
                if (!swatches)
                    return;

                swatches.selected(c);
                root.mixed(c, swatches.background);
            }

            Binding on colour {
                when: choices.picking !== null
                value: choices.picking?.selectedColour
                restoreMode: Binding.RestoreNone
            }
        }

        Behavior on opacity {
            Anim {
                type: Anim.DefaultEffects
            }
        }
    }
}
