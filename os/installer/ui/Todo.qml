import QtQuick

// What will happen, one sentence for each step; what is lost has a mark. says: [{ text: [sentence, values…], loses }]
Column {
    id: root

    property var says: []

    width: parent.width
    spacing: 10

    Repeater {
        model: root.says

        Row {
            id: line

            required property int index
            required property var modelData

            width: root.width
            spacing: 10

            Words {
                width: 18
                text: line.modelData.loses ? "!" : line.modelData.none ? "" : line.index + 1
                color: line.modelData.loses ? "#ffffff" : "#8f8f94"
                font.pixelSize: 14
                font.weight: line.modelData.loses ? Font.Bold : Font.Normal
            }
            Words {
                width: parent.width - 28
                text: T.tr(...line.modelData.text.map((t, i) => !i ? t : t.name ? `${T.tr(t.name)} (${t.size})` : T.tr(String(t))))
                color: line.modelData.loses ? "#ffffff" : "#c4c4c8"
                font.pixelSize: 14
            }
        }
    }
}
