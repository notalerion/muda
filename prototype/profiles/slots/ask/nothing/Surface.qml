// SPDX-License-Identifier: GPL-3.0-or-later
// Questions of programs in the nothing look
import QtQuick
import qs.pieces.desktop
import "../../../styles/nothing"

AskPart {
    id: root

    skin: DeskSkin {
        tokens: root.tokens
        services: root.services
    }
}
