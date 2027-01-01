import QtQuick

// Alle Übertragungen: laufende mit Pause und Abbrechen, darunter was fertig ist
Rectangle {
    id: a
    property var haupt
    readonly property var laufend: dienst.auftraege.filter(x => ["läuft", "wartet", "pausiert", "fehler"].includes(x.state))
    readonly property var l: laufend.concat(dienst.verlauf.filter(x => x.state !== "fehler" || !laufend.some(y => y.id === x.id)))
    readonly property bool pause: laufend.some(x => x.state === "pausiert") && !laufend.some(x => x.state === "läuft")
    visible: false
    width: 470
    height: Math.min(74 + Math.max(60, ls.contentHeight), 440)
    radius: 26
    color: Qt.rgba(.10, .11, .14, .98)
    border.color: Stil.linie
    z: 60
    MouseArea { anchors.fill: parent; hoverEnabled: true; acceptedButtons: Qt.AllButtons; onWheel: {} }
    Wort { x: 20; y: 12; height: 38; text: "Übertragungen"; font.pixelSize: 17; font.weight: 700 }
    Row {
        anchors { right: parent.right; top: parent.top; margins: 12 }
        spacing: 6
        Knopf { visible: a.laufend.some(x => ["läuft", "pausiert"].includes(x.state)); n: a.pause ? "play" : "pause"; text: a.pause ? "Alle fortsetzen" : "Alle anhalten"; onKlick: dienst.tu("x/anhalten", {alle: true, an: !a.pause}, a.haupt.ergebnis()) }
        Knopf { visible: a.l.length > a.laufend.length; text: "Aufräumen"; onKlick: dienst.tu("x/aufraeumen", {}) }
        Knopf { n: "close"; onKlick: a.visible = false }
    }
    Wort { visible: !a.l.length; x: 20; y: 66; text: "Gerade läuft nichts"; color: Stil.matt }
    ListView {
        id: ls
        anchors { fill: parent; topMargin: 60; margins: 8 }
        interactive: false
        clip: true
        model: a.l
        delegate: Item {
            id: z
            readonly property var j: modelData
            readonly property bool offen: ["läuft", "wartet", "pausiert"].includes(j.state)
            width: ls.width; height: 62
            Bild { x: 12; y: 18; n: z.j.state === "fehler" ? "alert-circle-outline" : z.offen ? a.haupt.auftragZeichen(z.j.kind) : z.j.state === "abgebrochen" ? "close" : "check"; gr: 22; farbe: z.j.state === "fehler" ? "#ff7d76" : z.offen ? Stil.ink : "#5fd08a" }
            Wort { x: 46; y: 8; width: parent.width - 46 - kn.width - 14; text: z.j.name + (z.j.dest ? "  →  " + z.j.dest : ""); font.pixelSize: 14; font.weight: 600; elide: Text.ElideMiddle }
            Wort { x: 46; y: 29; width: parent.width - 46 - kn.width - 14; font.pixelSize: 12; color: Stil.matt
                text: z.j.state === "fehler" ? z.j.error || "Fehler" : z.j.state === "abgebrochen" ? "abgebrochen" : z.j.state === "fertig" ? "fertig" + (z.j.bytes ? ", " + a.haupt.menge(z.j.bytes) : "") : z.j.state === "wartet" ? "wartet" : (z.j.state === "pausiert" ? "angehalten, " : "") + a.haupt.menge(z.j.bytes) + (z.j.total ? " von " + a.haupt.menge(z.j.total) : "") + (z.j.speed ? ", " + a.haupt.menge(z.j.speed) + "/s" + (z.j.total > z.j.bytes ? ", " + a.haupt.rest((z.j.total - z.j.bytes) / z.j.speed) : "") : "") }
            Rectangle { visible: z.offen; x: 46; y: 52; width: parent.width - 46 - kn.width - 14; height: 4; radius: 2; color: Stil.knopf; Rectangle { height: 4; radius: 2; color: z.j.state === "pausiert" ? Stil.matt : Stil.akzent; width: z.j.total ? parent.width * Math.min(1, z.j.bytes / z.j.total) : 0; Behavior on width { NumberAnimation { duration: 500 } } } }
            Row {
                id: kn
                anchors { right: parent.right; rightMargin: 6; verticalCenter: parent.verticalCenter }
                Knopf { visible: ["läuft", "pausiert"].includes(z.j.state); leer: true; n: z.j.state === "pausiert" ? "play" : "pause"; onKlick: dienst.tu("x/anhalten", {id: z.j.id, an: z.j.state !== "pausiert"}, a.haupt.ergebnis()) }
                Knopf { visible: z.offen; leer: true; n: "close"; onKlick: dienst.tu("x/abbrechen", {id: z.j.id}, a.haupt.ergebnis()) }
                Knopf { visible: !!z.j.zurueck; leer: true; n: "undo"; text: "Rückgängig"; onKlick: dienst.tu("x/zuruecknehmen", {id: z.j.id}, a.haupt.ergebnis("Zurückgenommen")) }
            }
        }
    }
    Rolle { anchors.fill: ls; ziel: ls }
}
