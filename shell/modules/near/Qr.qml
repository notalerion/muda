// SPDX-License-Identifier: GPL-3.0-or-later
import QtQuick

// rows of 0 and 1, dark on white in every style: cameras need it so
Rectangle {
    id: root

    property var rows: []
    readonly property int step: root.rows.length > 0 ? Math.floor(width / root.rows.length) : 1

    width: 200
    height: width
    radius: 8
    color: "white"
    visible: root.rows.length > 0

    Canvas {
        id: paper

        anchors.centerIn: parent
        width: root.step * root.rows.length
        height: width
        onPaint: {
            const c = getContext("2d");
            c.clearRect(0, 0, width, height);
            c.fillStyle = "black";
            root.rows.forEach((row, y) => {
                for (let x = 0; x < row.length; x++)
                    if (row[x] === "1")
                        c.fillRect(x * root.step, y * root.step, root.step, root.step);
            });
        }

        Connections {
            target: root

            function onRowsChanged(): void {
                paper.requestPaint();
            }
        }
    }
}
