import QtQuick

// A list to choose one from: type to make it shorter. entries: [{ value, name, text }]
Column {
    id: root

    property var entries: []
    property string at
    property alias label: field.label
    property alias input: field.input
    signal picked(string value)

    function plain(text: string): string {
        return text.normalize("NFD").replace(/[\u0300-\u036f]/g, "").toLowerCase();
    }

    // Enter while typing takes the first one
    function take(event: var): void {
        event.accepted = field.value !== "" && list.count > 0;
        if (!event.accepted)
            return;
        const value = list.model[0].value;
        field.value = "";
        root.picked(value);
    }

    width: parent.width
    spacing: 10
    Keys.onReturnPressed: e => root.take(e)
    Keys.onEnterPressed: e => root.take(e)

    Field {
        id: field
    }
    ListView {
        id: list

        readonly property var typed: root.plain(field.value).split(/\s+/)

        width: parent.width
        height: 200
        clip: true
        activeFocusOnTab: true
        keyNavigationEnabled: true
        // Begins at the chosen one, and at the first one while something is typed
        function show(): void {
            currentIndex = field.value ? 0 : Math.max(0, model.findIndex(e => e.value === root.at));
            positionViewAtIndex(currentIndex, ListView.Center);
        }

        onModelChanged: Qt.callLater(show)
        Keys.onReturnPressed: if (currentItem) root.picked(currentItem.modelData.value)
        Keys.onEnterPressed: if (currentItem) root.picked(currentItem.modelData.value)
        Keys.onSpacePressed: if (currentItem) root.picked(currentItem.modelData.value)
        boundsBehavior: Flickable.StopAtBounds
        // Names that begin with it come first
        model: {
            const fits = root.entries.filter(e => list.typed.every(t => root.plain(`${e.name} ${e.text}`).includes(t)));
            const first = e => root.plain(e.name).startsWith(list.typed[0]);
            return [...fits.filter(first), ...fits.filter(e => !first(e))];
        }

        delegate: Rectangle {
            id: one

            required property var modelData
            readonly property bool chosen: modelData.value === root.at

            width: ListView.view.width
            height: 40
            radius: 8
            color: chosen ? "#1fffffff" : area.containsMouse ? "#12ffffff" : "transparent"

            Rectangle {
                anchors.fill: parent
                visible: one.ListView.isCurrentItem && one.ListView.view.activeFocus && T.keys
                radius: 8
                color: "transparent"
                border.color: "#ffffff"
                border.width: 2
            }
            Words {
                x: 14
                anchors.verticalCenter: parent.verticalCenter
                text: one.modelData.name
            }
            Words {
                anchors.right: parent.right
                anchors.rightMargin: 14
                anchors.verticalCenter: parent.verticalCenter
                text: one.modelData.text + (one.chosen ? "   ✓" : "")
                color: "#8f8f94"
                font.pixelSize: 13
            }
            MouseArea {
                id: area

                anchors.fill: parent
                hoverEnabled: true
                onClicked: root.picked(one.modelData.value)
            }
        }
    }
}
