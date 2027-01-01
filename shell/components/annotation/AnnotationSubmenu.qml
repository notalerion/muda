pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import QtQuick.Shapes
import M3Shapes
import Caelestia
import Caelestia.Components
import Caelestia.Config
import Caelestia.Scheme
import qs.components
import qs.components.controls

Item {
    id: root

    required property AnnotationDocument document
    property AnnotationLook look: AnnotationLook {}
    property color customColour
    property color customBackgroundColour
    property Swatches picking

    implicitWidth: loader.implicitWidth
    implicitHeight: dummySizing.implicitHeight

    // Use the toggle button as the height to keep it all uniform (the toggle is the tallest item)
    ToggleButton {
        id: dummySizing

        visible: false
    }

    AnimLoader {
        id: loader

        anchors.centerIn: parent
        onSourceCompChanged: root.picking = null
        sourceComp: {
            switch (root.document.tool) {
            case AnnotationDocument.Select:
                return null;
            case AnnotationDocument.Pencil:
            case AnnotationDocument.Highlighter:
            case AnnotationDocument.Line:
            case AnnotationDocument.Arrow:
                return penControls;
            case AnnotationDocument.Rect:
                return rectControls;
            case AnnotationDocument.Ellipse:
                return ellipseControls;
            case AnnotationDocument.Text:
                return textControls;
            case AnnotationDocument.Counter:
                return counterControls;
            case AnnotationDocument.Blur:
            case AnnotationDocument.Pixelate:
                return effectControls;
            }
        }
    }

    Component {
        id: penControls

        Options {
            Colour {}
            Weight {
                Layout.rightMargin: Tokens.padding.extraSmall
            }
        }
    }

    Component {
        id: rectControls

        Options {
            Colour {}
            Weight {}
            Fill {}
            Corners {}
        }
    }

    Component {
        id: ellipseControls

        Options {
            Colour {}
            Weight {}
            Fill {}
        }
    }

    Component {
        id: textControls

        Options {
            LettersAndGround {}
            LetterSize {}
            ToggleButton {
                checked: root.document.textBackground
                onClicked: root.document.textBackground = !root.document.textBackground
            }
            Corners {}
        }
    }

    Component {
        id: counterControls

        Options {
            LettersAndGround {}
            LetterSize {
                Layout.rightMargin: Tokens.padding.extraSmall
            }
        }
    }

    Component {
        id: effectControls

        Options {
            Labelled {
                Layout.leftMargin: Tokens.padding.extraSmall
                Layout.rightMargin: Tokens.padding.extraSmall
                icon: "wand_shine"
                to: 1
                value: root.document.effectStrength
                onInteraction: v => root.document.effectStrength = v
            }
        }
    }

    component Options: RowLayout {
        spacing: Tokens.spacing.large
    }

    component Labelled: Options {
        id: labelled

        required property string icon
        required property real value
        property real from: 0
        property real to: 10
        property real stepSize: 0

        signal interaction(v: real)

        IconLabel {
            text: labelled.icon
        }

        SliderControl {
            from: labelled.from
            to: labelled.to
            stepSize: labelled.stepSize
            value: labelled.value
            onInteraction: v => labelled.interaction(v)
        }
    }

    component Colour: Swatches {
        custom: root.customColour
        selectedColour: root.document.color
        onSelected: c => root.document.color = c
    }

    component Weight: Labelled {
        icon: "line_weight"
        from: 1
        stepSize: 1
        value: root.document.strokeWidth
        onInteraction: v => root.document.strokeWidth = v
    }

    component Fill: ToggleButton {
        checked: root.document.fill
        onClicked: root.document.fill = !root.document.fill
    }

    component Corners: Labelled {
        Layout.rightMargin: Tokens.padding.extraSmall
        icon: "rounded_corner"
        to: 20
        value: root.document.radius
        onInteraction: v => root.document.radius = v
    }

    component LetterSize: Labelled {
        icon: "format_size"
        from: 8
        to: 96
        value: root.document.font.pointSize
        onInteraction: v => root.document.font.pointSize = v
    }

    component LettersAndGround: Options {
        Layout.leftMargin: Tokens.padding.extraSmall

        IconLabel {
            text: "format_color_text"
        }

        Colour {}

        IconLabel {
            text: "format_color_fill"
        }

        Swatches {
            background: true
            custom: root.customBackgroundColour
            colours: root.look.grounds
            selectedColour: root.document.backgroundColor
            onSelected: c => root.document.backgroundColor = c
        }
    }

    component ToggleButton: IconButton {
        icon: "texture"
        isRound: root.look.soft
        isToggle: true
        defaultRadius: root.look.buttonRadius
        checkedRadius: root.look.soft ? Tokens.rounding.medium : root.look.buttonRadius
        activeColour: root.look.strong
        activeOnColour: root.look.strongInk
        inactiveColour: root.look.button
        inactiveOnColour: root.look.buttonInk
        font: Tokens.font.body.medium
        padding: Tokens.padding.extraSmall
    }

    component IconLabel: MaterialIcon {
        Layout.rightMargin: -Tokens.spacing.small
        color: root.look.ink
        fontStyle: Tokens.font.icon.medium
    }

    component SliderControl: RowLayout {
        id: slider

        property alias from: sliderControl.from
        property alias to: sliderControl.to
        property alias stepSize: sliderControl.stepSize
        property alias value: sliderControl.value

        signal interaction(v: real)

        spacing: Tokens.spacing.small

        StyledText {
            text: slider.from
            color: root.look.ink
            font: Tokens.font.label.small
        }

        StyledSlider {
            id: sliderControl

            handleHeight: dragging ? 2.8 : 2.4
            fgColour: root.look.strong
            bgColour: root.look.button
            from: 1
            to: 10
            stepSize: 1
            onInteraction: v => slider.interaction(valueAt(v))
        }

        StyledText {
            text: slider.to
            color: root.look.ink
            font: Tokens.font.label.small
        }
    }

    component Swatches: RowLayout {
        id: swatches

        required property color selectedColour
        required property color custom
        property bool background
        property alias colours: swatchRepeater.model

        signal selected(colour: color)

        spacing: Tokens.spacing.extraSmall

        Repeater {
            id: swatchRepeater

            model: root.look.pens

            Swatch {
                selected: modelData === swatches.selectedColour
                onClicked: swatches.selected(modelData)
            }
        }

        Swatch {
            id: pickerSwatch

            modelData: selected ? swatches.selectedColour : swatches.custom
            selected: !swatchRepeater.model.includes(swatches.selectedColour)
            onClicked: {
                if (!selected)
                    swatches.selected(modelData);
                root.picking = swatches;
            }

            MaterialIcon {
                anchors.centerIn: parent
                text: "more_horiz"
                color: (Colours.toOklch(pickerSwatch.modelData).x > 0.6) ^ (Colours.mode === Colours.Light) ? Colours.palette.inverseOnSurface : Colours.palette.onSurface
                font: Tokens.font.icon.small

                opacity: pickerSwatch.selected ? 0 : 1

                Behavior on opacity {
                    Anim {
                        type: Anim.DefaultEffects
                    }
                }
            }
        }
    }

    component Swatch: MouseArea {
        id: swatch

        required property color modelData
        required property bool selected

        readonly property real spacing: Tokens.spacing.extraSmall

        implicitWidth: swatchShape.implicitSize + (spacing + swatchOutline.strokeWidth) * 2
        implicitHeight: swatchShape.implicitSize + (spacing + swatchOutline.strokeWidth) * 2

        cursorShape: Qt.PointingHandCursor
        hoverEnabled: true

        MaterialShape {
            id: swatchShape

            anchors.centerIn: parent
            implicitSize: Tokens.padding.large
            shape: swatch.selected && root.look.soft ? MaterialShape.VerySunny : MaterialShape.Circle
            color: swatch.modelData

            Behavior on color {
                CAnim {}
            }
        }

        Shape {
            preferredRendererType: Shape.CurveRenderer
            opacity: swatch.selected || swatch.pressed ? 1 : swatch.containsMouse ? 0.7 : 0

            Behavior on opacity {
                Anim {
                    type: Anim.DefaultEffects
                }
            }

            ShapePath {
                id: swatchOutline

                capStyle: ShapePath.RoundCap
                fillColor: "transparent"
                strokeWidth: 2
                strokeColor: root.look.strong

                PathPolyline {
                    function pointAt(angle: real): point {
                        const dist = swatchShape.distanceAtAngle(angle) + swatchOutline.strokeWidth / 2 + swatch.spacing;
                        const rad = angle * Math.PI / 180;
                        return Qt.point(swatch.width / 2 + dist * Math.sin(rad), swatch.height / 2 - dist * Math.cos(rad));
                    }

                    path: {
                        CUtils.dependency(swatchShape.morphProgress);
                        const points = [];
                        for (let angle = 0; angle < 360; angle += 3)
                            points.push(pointAt(angle));
                        points.push(pointAt(360));
                        return points;
                    }
                }

                Behavior on strokeColor {
                    CAnim {}
                }
            }
        }
    }
}
