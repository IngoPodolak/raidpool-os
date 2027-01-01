import QtQuick
import QtQuick.Window

// Ein Fenster von RAIDPool OS: rund, durchsichtig, das Glas dahinter zeichnet der Schreibtisch
Window {
    id: w
    property string zeichen
    property color farbe: Stil.akzent
    property string kopf
    property string unter
    default property alias inhalt: platz.data
    property alias rechts: extra.data
    property alias darueber: oben.data
    property bool nurZu: false       // Dialog: nur schließen
    property bool nurInhalt: false   // Video oder Bild füllt das Fenster
    readonly property bool gross: visibility === Window.Maximized || visibility === Window.FullScreen || width > Screen.width * .96
    property size frei: Qt.size(0, 0)
    function grossKlein() { if (gross && visibility === Window.Windowed) w.showMaximized(); else if (gross) { w.showNormal(); if (frei.width) { w.width = frei.width; w.height = frei.height; } } else { frei = Qt.size(w.width, w.height); w.showMaximized(); } }
    visible: true
    width: 1240
    height: 800
    minimumWidth: 560
    minimumHeight: 380
    color: "transparent"
    flags: Qt.Window | Qt.FramelessWindowHint
    title: kopf
    Rectangle {
        anchors.fill: parent
        radius: w.visibility === Window.FullScreen ? 0 : 24
        color: Stil.fenster
        border.color: Stil.linie
    }
    MouseArea {   // am Kopf verschieben, Doppelklick macht groß
        width: parent.width
        height: 74
        visible: !w.nurInhalt
        onPressed: w.startSystemMove()
        onDoubleClicked: w.grossKlein()
    }
    Rectangle {
        x: 28; y: 18; width: 42; height: 42; radius: 21
        gradient: Gradient { GradientStop { position: 0; color: w.farbe } GradientStop { position: 1; color: Qt.darker(w.farbe, 1.5) } }
        Bild { anchors.centerIn: parent; n: w.zeichen; gr: 24 }
    }
    Wort { x: 84; y: 16; width: parent.width - 320; text: w.kopf; font.pixelSize: 21; font.weight: 700 }
    Wort { x: 84; y: 42; width: parent.width - 320; text: w.unter; font.pixelSize: 14; color: Stil.matt }
    Row {
        visible: !w.nurInhalt
        anchors { right: parent.right; rightMargin: 22; top: parent.top; topMargin: 22 }
        spacing: 8
        Row { id: extra; spacing: 8 }
        Knopf { visible: !w.nurZu; n: "minus"; hoch: 32; onKlick: w.showMinimized() }
        Knopf { visible: !w.nurZu; n: w.gross ? "window-restore" : "window-maximize"; hoch: 32; onKlick: w.grossKlein() }
        Knopf { n: "close"; hoch: 32; onKlick: w.close() }
    }
    Item { id: platz; anchors { fill: parent; topMargin: 74; margins: 22 } }
    Item { id: oben; anchors.fill: parent }
    Repeater {   // Ränder zum Ziehen
        model: [Qt.LeftEdge, Qt.RightEdge, Qt.BottomEdge, Qt.BottomEdge | Qt.RightEdge, Qt.BottomEdge | Qt.LeftEdge]
        MouseArea {
            readonly property int e: modelData
            readonly property bool ecke: index > 2
            x: e & Qt.RightEdge ? w.width - width : 0
            y: e & Qt.BottomEdge ? w.height - height : 0
            width: ecke ? 18 : e & Qt.BottomEdge ? w.width : 7
            height: ecke ? 18 : e & Qt.BottomEdge ? 7 : w.height
            cursorShape: index === 3 ? Qt.SizeFDiagCursor : index === 4 ? Qt.SizeBDiagCursor : index === 2 ? Qt.SizeVerCursor : Qt.SizeHorCursor
            enabled: w.visibility !== Window.FullScreen
            onPressed: w.startSystemResize(e)
        }
    }
}
