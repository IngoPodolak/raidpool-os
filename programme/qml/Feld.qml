import QtQuick

// Eingabefeld mit Beschriftung
Column {
    id: f
    property string name
    property string leer
    property alias text: e.text
    property alias geheim: auge.visible
    property alias eingabe: e
    spacing: 6
    Wort { visible: !!f.name; text: f.name; font.pixelSize: 13; color: Stil.matt }
    Rectangle {
        width: f.width; height: 44; radius: 22; color: Stil.knopf; border.width: 2; border.color: e.activeFocus ? Stil.akzent : "transparent"
        TextInput { id: e; anchors { fill: parent; leftMargin: 18; rightMargin: auge.visible ? 50 : 18 } color: Stil.ink; font.pixelSize: 15; verticalAlignment: TextInput.AlignVCenter; clip: true; selectByMouse: true; selectionColor: Stil.akzent; echoMode: auge.visible && !auge.an ? TextInput.Password : TextInput.Normal }
        Wort { visible: !e.text && !!f.leer; x: 18; height: 44; text: f.leer; color: Stil.matt }
        Knopf { id: auge; visible: false; leer: !an; hoch: 32; n: an ? "eye-off" : "eye"; anchors { right: parent.right; rightMargin: 6; verticalCenter: parent.verticalCenter } onKlick: an = !an }
    }
}
