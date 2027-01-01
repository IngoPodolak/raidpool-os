import QtQuick

// Suchfeld im Kopf eines Programms. los kommt beim Tippen mit kurzer Ruhe, mit Enter sofort
Rectangle {
    id: f
    property alias text: e.text
    property string leer: "Suchen"
    property int ruhe: 350
    signal los(string text)
    signal fertig
    function auf() { e.forceActiveFocus(); e.selectAll(); }
    function weg() { e.text = ""; takt.stop(); }
    width: 230; height: 38; radius: 19
    color: Stil.flaeche
    border.color: e.activeFocus ? Stil.akzent : "transparent"
    Timer { id: takt; interval: f.ruhe; onTriggered: f.los(e.text.trim()) }
    MouseArea { anchors.fill: parent; cursorShape: Qt.IBeamCursor; onClicked: f.auf() }
    Bild { x: 12; anchors.verticalCenter: parent.verticalCenter; n: "magnify"; gr: 18; farbe: Stil.matt }
    Wort { visible: !e.text; x: 38; height: 38; text: f.leer; color: Stil.matt }
    TextInput {
        id: e
        anchors { fill: parent; leftMargin: 38; rightMargin: 34 }
        color: Stil.ink; font.pixelSize: 15; verticalAlignment: TextInput.AlignVCenter; clip: true; selectByMouse: true; selectionColor: Stil.akzent
        onTextEdited: takt.restart()
        Keys.onPressed: k => { if (k.key === Qt.Key_Escape) { f.weg(); f.los(""); f.fertig(); } else if (k.key === Qt.Key_Return || k.key === Qt.Key_Enter) { takt.stop(); f.los(text.trim()); f.fertig(); } else return; k.accepted = true; }
    }
    Knopf { visible: !!e.text; anchors { right: parent.right; rightMargin: 4; verticalCenter: parent.verticalCenter } n: "close"; hoch: 28; leer: true; onKlick: { f.weg(); f.los(""); f.fertig(); } }
}
