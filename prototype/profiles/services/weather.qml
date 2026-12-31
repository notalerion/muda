import QtQuick

QtObject {
    id: root

    property string city: ""
    property string temp: ""
    property string icon: ""
    property string description: ""
    property string feelsLike: ""
    property int humidity: 0
    property real windSpeed: 0
    property string sunrise: ""
    property string sunset: ""
    property var forecast: []
    property var hours: []

    function isStale(): bool { return false; }
    function reload() {}
}
