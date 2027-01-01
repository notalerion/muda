// SPDX-License-Identifier: GPL-3.0-or-later
// New: looked at QQuickTextInput of Qt 6.12, where text = "" gives the old text to the voice and clear() keeps it for Ctrl+Z
.pragma library

function wipe(field) {
    field.clear();
    field.text = " ";
    field.text = "";
}
