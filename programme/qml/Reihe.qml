import QtQuick

// Auswahl nebeneinander: l = [[wert, text], …]
Column {
    id: r
    property string name
    property var l: []
    property var wert
    signal gewaehlt(var w)
    spacing: 6
    Wort { visible: !!r.name; text: r.name; font.pixelSize: 13; color: Stil.matt }
    Flow { width: r.width; spacing: 6; Repeater { model: r.l; Knopf { text: modelData[1]; an: r.wert === modelData[0]; onKlick: { r.wert = modelData[0]; r.gewaehlt(modelData[0]); } } } }
}
