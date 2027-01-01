import QtQuick

Image {
    property string n
    property color farbe: Stil.ink
    property real gr: 22
    width: gr
    height: gr
    sourceSize: Qt.size(gr * Screen.devicePixelRatio, gr * Screen.devicePixelRatio)
    source: n ? "image://mdi/" + n + "/" + farbe.toString().slice(-6) : ""
}
