// SPDX-License-Identifier: GPL-3.0-or-later
// From: https://doc.qt.io/qt-6/qml-qtmultimedia-camera.html
// The live picture of services.camera, as in a mirror. Loaded by its address, so that QtMultimedia comes only with a press
import QtQuick
import QtMultimedia

Item {
    id: root

    required property var service
    readonly property bool drawn: output.sourceRect.width > 0
    readonly property var device: devices.videoInputs.find(d => String(d.id) === root.service.watching) ?? null

    readonly property string wanted: root.service.watching

    onWantedChanged: Qt.callLater(root.look)

    function look(): void {
        if (root.wanted !== "" && !root.device)
            root.service.missed();
    }

    MediaDevices {
        id: devices
    }

    CaptureSession {
        videoOutput: output
        camera: Camera {
            cameraDevice: root.device ?? devices.defaultVideoInput
            active: root.device !== null
            onErrorOccurred: (error, said) => Qt.callLater(root.service.failed, said)
        }
    }

    VideoOutput {
        id: output

        anchors.fill: parent
        mirrored: true
        fillMode: VideoOutput.PreserveAspectFit
    }
}
