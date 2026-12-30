// SPDX-License-Identifier: GPL-3.0-or-later
// A picture of kit/blocks, or a part of it, with hard edges
import QtQuick

Image {
    property string name: ""

    source: name !== "" ? Qt.resolvedUrl(`blocks/${name}.png`) : ""
    smooth: false
    mipmap: false
}
