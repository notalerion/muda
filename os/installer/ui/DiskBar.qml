import QtQuick

// A disk as a picture: each part as wide as it is big. parts: [{ name, size, tone, mine }]
Column {
    id: root

    property var parts: []
    // Without the names below, when a table says them
    property bool named: true
    // The chosen one has a frame
    property int at: -1
    signal picked(int index)

    readonly property real total: root.parts.reduce((sum, p) => sum + p.size, 0)

    width: parent.width
    topPadding: 8
    spacing: 9

    Row {
        id: bar

        width: parent.width
        height: 26
        spacing: 3

        Repeater {
            model: root.parts

            Rectangle {
                required property int index
                required property var modelData

                width: Math.max(4, (bar.width - 7 * (root.parts.length - 1)) * modelData.size / root.total)
                height: bar.height
                radius: 5
                color: modelData.tone
                gradient: modelData.mine ? silver : null
                border.color: "#ffffff"
                border.width: index === root.at ? 2 : 0

                MouseArea {
                    anchors.fill: parent
                    enabled: !root.named
                    onClicked: root.picked(parent.index)
                }
            }
        }
    }
    Row {
        visible: root.named
        spacing: 22

        Repeater {
            model: root.parts

            Row {
                id: legend

                required property var modelData

                spacing: 7

                Rectangle {
                    width: 9
                    height: 9
                    radius: 2
                    anchors.verticalCenter: parent.verticalCenter
                    color: legend.modelData.mine ? "#ffffff" : legend.modelData.tone
                }
                Words {
                    text: `${legend.modelData.name}  ${T.human(legend.modelData.size * 1e9)}`
                    color: "#c4c4c8"
                    font.pixelSize: 13
                }
            }
        }
    }
    Gradient {
        id: silver

        orientation: Gradient.Horizontal

        GradientStop {
            position: 0
            color: "#ffffff"
        }
        GradientStop {
            position: 1
            color: "#a9a9ae"
        }
    }
}
