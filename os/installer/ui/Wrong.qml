import QtQuick

// The sentence below the fields it is about
Words {
    property var wrong: null
    property var fields: []

    visible: fields.includes(wrong?.field)
    text: wrong?.text ?? ""
    color: "#c4c4c8"
    font.pixelSize: 14
}
