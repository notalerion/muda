// SPDX-License-Identifier: GPL-3.0-or-later
// From: IpcReceiver.qml, which had it in itself
import QtQuick
import Caelestia.Ipc
import qs.components.annotation

AnnotationWindow {
    required property AnnotateRequest request

    onSaved: path => {
        request.respond(path);
        destroy();
    }
    onCopied: path => {
        request.respondCopied(path);
        destroy();
    }
    onFailed: {
        request.reject(IpcError.Failed);
        destroy();
    }
    onCancelled: {
        request.reject();
        destroy();
    }
    Component.onCompleted: request.cancelled.connect(() => destroy())
}
