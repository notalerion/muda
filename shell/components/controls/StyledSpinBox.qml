import QtQuick
import QtQuick.Templates
import Caelestia.Config
import Caelestia.Scheme
import qs.components

DoubleSpinBox {
    id: root

    property int repeatRate: 400
    property int repeatDecay: 50
    property int cLayer: 1

    function take(next: real): void {
        // Round to avoid floating point precision errors
        value = Math.round(next * Math.pow(10, decimals)) / Math.pow(10, decimals);
        valueModified();
    }

    function increase(): void {
        take(Math.min(to, value + stepSize));
    }

    function decrease(): void {
        take(Math.max(from, value - stepSize));
    }

    editable: true
    decimals: stepSize < 1 ? Math.max(1, Math.ceil(-Math.log10(stepSize))) : 0
    spacing: Tokens.spacing.small

    implicitWidth: contentItem.implicitWidth + leftPadding + rightPadding
    implicitHeight: Math.max(up.indicator.implicitHeight, down.indicator.implicitHeight, contentItem.implicitHeight) + topPadding + bottomPadding

    leftPadding: up.indicator.implicitWidth + Tokens.spacing.extraSmall / 2
    rightPadding: down.indicator.implicitWidth + Tokens.spacing.extraSmall / 2

    contentItem: TextFieldBase {
        text: root.textFromValue(root.value, root.locale)

        readOnly: !root.editable
        validator: root.validator
        inputMethodHints: Qt.ImhFormattedNumbersOnly

        leftPadding: Tokens.padding.medium
        rightPadding: Tokens.padding.medium

        implicitWidth: 65
        horizontalAlignment: TextField.AlignHCenter

        background: StyledRect {
            radius: Tokens.rounding.extraSmall
            color: Colours.layer(Colours.palette.surfaceContainerHighest, root.cLayer)
        }
    }

    down.indicator: StepButton {
        id: downButton

        topRightRadius: innerRadius
        bottomRightRadius: innerRadius

        icon: "remove"
        aside: 2
    }

    up.indicator: StepButton {
        id: upButton

        anchors.right: parent.right

        topLeftRadius: innerRadius
        bottomLeftRadius: innerRadius

        icon: "add"
        aside: -2
    }

    Timer {
        id: timer

        running: upButton.pressed || downButton.pressed
        onRunningChanged: {
            if (!running)
                interval = root.repeatRate;
        }

        interval: root.repeatRate
        repeat: true
        triggeredOnStart: true
        onTriggered: {
            if (upButton.pressed)
                root.increase();
            else if (downButton.pressed)
                root.decrease();
            if (interval > root.repeatDecay)
                interval -= root.repeatDecay;
        }
    }

    component StepButton: IconButton {
        property real aside
        property real innerRadius: pressed ? Tokens.rounding.small : Tokens.rounding.extraSmall

        disabledColour: Qt.alpha(Colours.palette.surfaceContainerHighest, 0.4)
        color: disabled ? disabledColour : Colours.layer(Colours.palette.surfaceContainerHighest, root.cLayer)
        type: IconButton.Text
        padding: Tokens.padding.extraSmall
        isRound: true
        label.anchors.horizontalCenterOffset: pressed ? 0 : aside
        disabled: !enabled

        Behavior on innerRadius {
            Anim {
                type: Anim.DefaultEffects
            }
        }

        Behavior on label.anchors.horizontalCenterOffset {
            Anim {
                type: Anim.DefaultEffects
            }
        }
    }
}
