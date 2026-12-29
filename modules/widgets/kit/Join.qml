// SPDX-License-Identifier: GPL-3.0-or-later
// Gives the look to this copy of the kit: the widgets of the user reach it through a link
import QtQuick

QtObject {
    property var look: null

    onLookChanged: Kit.look = look
}
