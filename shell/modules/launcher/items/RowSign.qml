// From: ActionItem.qml
// The sign before a row of the launcher that is no program and no file
import QtQuick
import Caelestia.Config
import Caelestia.Scheme
import qs.components

MaterialIcon {
    anchors.verticalCenter: parent.verticalCenter
    color: Colours.palette.onSurfaceVariant
    fontStyle: Tokens.font.icon.builders.large.scale(1.3).build()
}
