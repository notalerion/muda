pragma ComponentBehavior: Bound

import QtQuick
import qs.components

Mask {
    id: root

    required property Flickable view
    property real amount: 0.2

    property real topOpacity: root.fades(true) ? 0 : 1
    property real bottomOpacity: root.fades(false) ? 0 : 1

    function fades(isStart: bool): bool {
        // When content is smaller than flickable size, hide fade when rebound starts
        if (view.contentHeight + view.topMargin + view.bottomMargin < view.height && view.rebound.running && ((isStart ? view.verticalOvershoot > 0 : view.verticalOvershoot < 0)))
            return false;

        if (isStart)
            return view.visibleArea.yPosition > 0;
        return view.visibleArea.yPosition + view.visibleArea.heightRatio < 1;
    }

    maskSource: mask

    Rectangle {
        id: mask

        anchors.fill: parent
        visible: false
        layer.enabled: true
        layer.textureSize: Qt.size(1, Math.max(1, Math.ceil(height)))

        gradient: Gradient {
            orientation: Gradient.Vertical

            GradientStop {
                position: 0
                color: Qt.rgba(0, 0, 0, root.topOpacity)
            }
            GradientStop {
                position: root.amount
                color: Qt.rgba(0, 0, 0, 1)
            }
            GradientStop {
                position: 1 - root.amount
                color: Qt.rgba(0, 0, 0, 1)
            }
            GradientStop {
                position: 1
                color: Qt.rgba(0, 0, 0, root.bottomOpacity)
            }
        }
    }

    Behavior on topOpacity {
        Anim {
            type: Anim.SlowEffects
        }
    }

    Behavior on bottomOpacity {
        Anim {
            type: Anim.SlowEffects
        }
    }
}
