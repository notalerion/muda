import QtQuick

Flickable {
    id: root

    maximumFlickVelocity: 3000
    rebound: Rebound {
        view: root
    }
}
