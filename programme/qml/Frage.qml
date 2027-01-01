import QtQuick

// Rückfrage: frage({t, s, feld, stamm, geheim, ja, f, rot, mehr: [{t, f}]}). Mit feld ist es eine Eingabe, f bekommt den Text
Rectangle {
    id: r
    property var d: null
    property string fehler
    visible: !!d
    anchors.fill: parent
    color: Qt.rgba(0, 0, 0, .45)
    radius: 24
    z: 95
    signal zu
    function frage(x) {
        fehler = "";
        d = x;
        if (x.feld !== undefined) { e.text = x.feld; e.forceActiveFocus(); x.stamm ? e.select(0, x.stamm) : e.selectAll(); } else karte.forceActiveFocus();
    }
    function weg() { d = null; zu(); }
    function ja() {
        const x = d;
        if (x.feld !== undefined) { const t = e.text.trim(); if (!t) return; if (x.pruefe && (fehler = x.pruefe(t))) return; weg(); return x.f(t); }
        weg();
        x.f && x.f();
    }
    MouseArea { anchors.fill: parent; hoverEnabled: true; onWheel: {} }
    Rectangle {
        id: karte
        anchors.centerIn: parent
        width: Math.min(Math.max(460, kn.width + 52), parent.width - 40)
        height: sp.height + 48
        radius: 30
        color: Qt.rgba(.10, .11, .14, .99)
        border.color: Stil.linie
        Keys.onPressed: k => { if (k.key === Qt.Key_Escape) r.weg(); else if (k.key === Qt.Key_Return || k.key === Qt.Key_Enter) r.ja(); k.accepted = true; }
        Column {
            id: sp
            x: 26; y: 24; width: parent.width - 52
            spacing: 14
            Wort { width: parent.width; text: r.d ? r.d.t : ""; font.pixelSize: 20; font.weight: 700; wrapMode: Text.Wrap }
            Wort { visible: !!text; width: parent.width; text: r.d && r.d.s || ""; color: Stil.matt; wrapMode: Text.Wrap; lineHeight: 1.15; maximumLineCount: 9 }
            Rectangle {
                visible: !!r.d && r.d.feld !== undefined
                width: parent.width; height: 48; radius: 24; color: Stil.knopf; border.color: e.activeFocus ? Stil.akzent : "transparent"; border.width: 2
                TextInput { id: e; echoMode: r.d && r.d.geheim ? TextInput.Password : TextInput.Normal; anchors { fill: parent; leftMargin: 18; rightMargin: 18 } color: Stil.ink; font.pixelSize: 16; verticalAlignment: TextInput.AlignVCenter; clip: true; selectByMouse: true; selectionColor: Stil.akzent; onTextEdited: r.fehler = ""; Keys.onPressed: k => { if (k.key === Qt.Key_Escape) { r.weg(); k.accepted = true; } else if (k.key === Qt.Key_Return || k.key === Qt.Key_Enter) { r.ja(); k.accepted = true; } else if (!(k.modifiers & Qt.ControlModifier)) return; } }
            }
            Wort { visible: !!r.fehler; width: parent.width; text: r.fehler; color: "#ff7d76"; font.pixelSize: 14; wrapMode: Text.Wrap }
            Row {
                id: kn
                anchors.right: parent.right
                spacing: 8
                Knopf { text: "Abbrechen"; hoch: 42; onKlick: r.weg() }
                Repeater { model: r.d && r.d.mehr || []; Knopf { text: modelData.t; hoch: 42; onKlick: { const f = modelData.f; r.weg(); f(); } } }
                Knopf { visible: !!r.d && !!r.d.ja; text: r.d && r.d.ja || ""; hoch: 42; an: true; color: r.d && r.d.rot ? "#e5484d" : Stil.akzent; zeichen: r.d && r.d.rot ? "white" : Stil.aufAkzent; onKlick: r.ja() }
            }
        }
    }
}
