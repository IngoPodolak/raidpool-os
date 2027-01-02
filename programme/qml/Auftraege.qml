import QtQuick

// Übertragungen: alle zusammen oben, darunter jeder Auftrag mit Woher, Wohin, Tempo, Restzeit und auf Wunsch jeder einzelnen Datei
Rectangle {
    id: a
    property var haupt
    property bool klein: !!dienst.einstellung("auftraegeKlein", false)
    property bool zu: true                          // weggeklickt, bis etwas Neues läuft
    property var auf: ({})                          // Aufträge, deren Dateien zu sehen sind
    property var dateien: ({})
    property var schreibt: null
    readonly property var laufend: dienst.auftraege.filter(x => ["läuft", "wartet", "pausiert", "fehler"].includes(x.state))
    readonly property var l: laufend.concat(dienst.verlauf.filter(x => !laufend.some(y => y.id === x.id)))
    readonly property var offen: laufend.filter(x => x.state !== "fehler")
    readonly property bool pause: offen.some(x => x.state === "pausiert") && !offen.some(x => x.state === "läuft")
    readonly property real da: offen.reduce((s, x) => s + (x.bytes || 0), 0)
    readonly property real ganz: offen.reduce((s, x) => s + (x.total || 0), 0)
    readonly property real tempo: offen.reduce((s, x) => s + (x.speed || 0), 0)
    readonly property int laeufer: offen.length
    readonly property string ids: offen.map(x => x.id).join()
    property string gesehen
    visible: !zu
    radius: 22
    color: Stil.tief
    border.width: 1; border.color: laeufer ? Qt.rgba(.42, .75, .94, .35) : "transparent"
    readonly property real hoch: klein ? 92 : Math.max(150, Math.min(560, 146 + (ws.visible ? 30 : 0) + (gl.visible ? 40 : 0) + Math.max(44, ls.contentHeight)))
    onKleinChanged: dienst.stelle("auftraegeKlein", klein)
    // Dauert ein neuer Auftrag länger als einen Augenblick, geht das Fenster von selbst auf
    onIdsChanged: { const neu = offen.some(x => !gesehen.includes(x.id)); gesehen = ids; if (neu) auftritt.restart(); }
    Timer { id: auftritt; interval: 700; onTriggered: if (a.laeufer) a.zu = false }
    Timer { interval: 900; repeat: true; running: !a.zu && !a.klein && Object.keys(a.auf).length > 0 && a.visible; triggeredOnStart: true; onTriggered: { for (const id of Object.keys(a.auf)) { const j = a.l.find(x => x.id === id); if (!j || a.dateien[id] && !["läuft", "wartet", "pausiert"].includes(j.state) && a.dateien[id].ende) continue; dienst.frage("x/jobdateien", {id}, (r, e) => { if (e) return; const x = Object.assign({}, a.dateien); x[id] = Object.assign({ende: !["läuft", "wartet", "pausiert"].includes(j.state)}, r); a.dateien = x; }); } } }
    readonly property string serverziel: { const j = offen.find(x => x.wo === "server" && /^(pool|share):/.test(x.ort || "")); return j ? j.ort : ""; }
    onServerzielChanged: if (!serverziel) schreibt = null
    Timer { interval: 5000; repeat: true; running: !!a.serverziel && a.visible; triggeredOnStart: true; onTriggered: dienst.frage("x/schreibt", {root: a.serverziel}, (r, e) => a.schreibt = e ? null : r) }
    function umkehr(id) { const x = Object.assign({}, auf); if (x[id]) delete x[id]; else x[id] = true; auf = x; }
    function zeile(j) {
        const m = haupt.menge, n = j.total_files ? j.files + " von " + j.total_files + " Dateien" : "";
        if (j.state === "fehler") return j.error || "Fehler";
        if (j.state === "abgebrochen") return "abgebrochen";
        if (j.state === "fertig") return ["fertig", j.bytes ? m(j.bytes) : "", j.total_files > 1 ? j.total_files + " Dateien" : "", j.note || ""].filter(Boolean).join("  ·  ");
        if (j.state === "wartet") return "wartet" + (j.grund ? ": " + j.grund : "");
        return [j.state === "pausiert" ? "angehalten" : "", j.total ? m(j.bytes) + " von " + m(j.total) : j.bytes ? m(j.bytes) : "wird gezählt …", j.speed ? m(j.speed) + "/s" : "", j.speed && j.total > j.bytes ? haupt.rest((j.total - j.bytes) / j.speed) : "", n].filter(Boolean).join("  ·  ");
    }
    function wohin() {
        const w = schreibt;
        if (!w || !w.pool) return "";
        if (w.cache) return w.direct ? "Zwischenspeicher voll, es geht gleich auf die Platten" : "SSD-Zwischenspeicher " + w.pct + " % belegt" + (w.moving ? ", räumt gerade auf die Platten" : "");
        return w.disk_pct != null ? "Schreibt direkt auf die Platten, " + w.disk_pct + " % belegt" : "";
    }
    MouseArea { anchors.fill: parent; hoverEnabled: true; acceptedButtons: Qt.AllButtons; onWheel: {} onClicked: a.haupt.tasten() }
    // ---------- Alle zusammen
    Item {
        id: kopf
        width: parent.width; height: 84
        MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: a.klein = !a.klein }
        Rectangle { x: 14; y: 14; width: 38; height: 38; radius: 19; color: a.laeufer ? Qt.rgba(.42, .75, .94, .25) : Stil.knopf; Bild { anchors.centerIn: parent; n: a.laeufer ? "swap-horizontal" : "check"; gr: 22; farbe: a.laeufer ? Stil.akzent : "#5fd08a" } }
        Wort { x: 62; y: 11; width: parent.width - 140; text: "Übertragungen"; font.weight: 700 }
        Wort { x: 62; y: 32; width: parent.width - 76; font.pixelSize: 13; color: Stil.matt; text: !a.laeufer ? "alles erledigt" : [a.ganz ? Math.floor(100 * a.da / a.ganz) + " %" : "", a.pause ? "angehalten" : a.tempo && a.ganz > a.da ? a.haupt.rest((a.ganz - a.da) / a.tempo) : "", a.tempo ? a.haupt.menge(a.tempo) + "/s" : ""].filter(Boolean).join("  ·  ") || "wird berechnet …" }
        Rectangle { x: 14; y: 64; width: parent.width - 28; height: 7; radius: 4; color: Stil.knopf; Rectangle { height: 7; radius: 4; color: a.pause ? Stil.matt : Stil.akzent; width: !a.laeufer ? 0 : a.ganz ? Math.max(7, parent.width * Math.min(1, a.da / a.ganz)) : 0; Behavior on width { NumberAnimation { duration: 700 } } } }
        Row { anchors { right: parent.right; rightMargin: 8; top: parent.top; topMargin: 8 } Knopf { hoch: 32; leer: true; n: a.klein ? "chevron-up" : "chevron-down"; onKlick: a.klein = !a.klein } Knopf { hoch: 32; leer: true; n: "close"; onKlick: a.zu = true } }
    }
    Column {
        id: mitte
        visible: !a.klein
        anchors { left: parent.left; right: parent.right; top: kopf.bottom; leftMargin: 14; rightMargin: 14 }
        Wort { id: ws; visible: !!text; width: parent.width; height: 30; text: a.wohin(); font.pixelSize: 12; color: a.schreibt && a.schreibt.direct && a.schreibt.cache ? "#ffb13d" : Stil.matt }
        Item {
            id: gl
            visible: dienst.online && a.laufend.some(x => x.wo === "server")
            width: parent.width; height: 40
            Wort { height: 40; width: parent.width - 50; text: "Gleichzeitig, wenn möglich"; font.pixelSize: 13 }
            Rectangle { anchors { right: parent.right; verticalCenter: parent.verticalCenter } width: 42; height: 24; radius: 12; color: dienst.zugleich ? Stil.akzent : Qt.rgba(1, 1, 1, .2); Rectangle { x: dienst.zugleich ? 21 : 3; y: 3; width: 18; height: 18; radius: 9; color: "white"; Behavior on x { NumberAnimation { duration: Stil.kurz } } } MouseArea { anchors.fill: parent; onClicked: dienst.tu("x/zugleich", {an: !dienst.zugleich}, a.haupt.ergebnis()) } }
        }
    }
    ListView {
        id: ls
        visible: !a.klein
        anchors { left: parent.left; right: parent.right; top: mitte.bottom; bottom: fuss.top; leftMargin: 8; rightMargin: 8 }
        interactive: false
        clip: true
        spacing: 4
        model: a.l.length
        delegate: Rectangle {
            id: z
            required property int index
            readonly property var j: a.l[index] || ({})
            readonly property bool laeuft: ["läuft", "wartet", "pausiert"].includes(j.state)
            readonly property bool breit: !!a.auf[j.id]
            readonly property var fl: breit && a.dateien[j.id] || null
            readonly property var namen: j.namen && j.namen.length ? j.namen : [j.name || ""]
            width: ls.width; radius: 16
            height: 74 + (laeuft ? 10 : 0) + (breit ? Math.min(220, fl && fl.files.length ? fl.files.length * 30 + 8 : 34) : 0)
            color: zm.containsMouse || breit ? Qt.rgba(1, 1, 1, .06) : "transparent"
            clip: true
            Behavior on height { NumberAnimation { duration: Stil.kurz; easing.type: Easing.OutCubic } }
            MouseArea { id: zm; width: parent.width; height: 74; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: a.umkehr(z.j.id) }
            Bild { x: 4; y: 14; n: "chevron-right"; gr: 18; farbe: Stil.matt; rotation: z.breit ? 90 : 0; Behavior on rotation { NumberAnimation { duration: Stil.kurz } } }
            Bild { x: 24; y: 12; n: z.j.state === "fehler" ? "alert-circle-outline" : z.laeuft ? a.haupt.auftragZeichen(z.j.kind) : z.j.state === "abgebrochen" ? "close" : "check"; gr: 22; farbe: z.j.state === "fehler" ? "#ff7d76" : z.laeuft ? Stil.akzent : z.j.state === "abgebrochen" ? Stil.matt : "#5fd08a" }
            Wort { x: 54; y: 7; width: parent.width - 54 - kn.width - 8; text: z.namen.slice(0, 2).join(", ") + ((z.j.anzahl || z.namen.length) > 2 ? " und " + ((z.j.anzahl || z.namen.length) - 2) + " weitere" : ""); font.pixelSize: 14; font.weight: 600; elide: Text.ElideMiddle }
            Wort { x: 54; y: 27; width: parent.width - 54 - kn.width - 8; text: (z.j.von ? z.j.von + "  →  " : "→  ") + (z.j.ziel || z.j.dest || ""); font.pixelSize: 12; color: Stil.matt; elide: Text.ElideMiddle }
            Wort { x: 54; y: 46; width: parent.width - 62; text: a.zeile(z.j); font.pixelSize: 12; color: z.j.state === "fehler" ? "#ff7d76" : Stil.matt }
            Rectangle { visible: z.laeuft; x: 54; y: 70; width: parent.width - 64; height: 5; radius: 3; color: Stil.knopf; Rectangle { height: 5; radius: 3; color: z.j.state === "pausiert" ? "#ffb13d" : z.j.state === "wartet" ? Stil.matt : Stil.akzent; width: z.j.total ? parent.width * Math.min(1, z.j.bytes / z.j.total) : 0; Behavior on width { NumberAnimation { duration: 700 } } } }
            Row {
                id: kn
                anchors { right: parent.right; rightMargin: 4 }
                y: 6
                Knopf { visible: z.j.state === "wartet" && z.j.platz > 1; hoch: 32; leer: true; n: "arrow-up"; onKlick: dienst.tu("x/vorrang", {id: z.j.id}, a.haupt.ergebnis("Kommt als Nächstes dran")) }
                Knopf { visible: ["läuft", "pausiert"].includes(z.j.state); hoch: 32; leer: true; n: z.j.state === "pausiert" ? "play" : "pause"; onKlick: dienst.tu("x/anhalten", {id: z.j.id, an: z.j.state !== "pausiert"}, a.haupt.ergebnis()) }
                Knopf { visible: z.laeuft; hoch: 32; leer: true; n: "close"; onKlick: dienst.tu("x/abbrechen", {id: z.j.id}, a.haupt.ergebnis()) }
                Knopf { visible: !!z.j.zurueck; hoch: 32; leer: true; n: "undo"; onKlick: dienst.tu("x/zuruecknehmen", {id: z.j.id}, a.haupt.ergebnis("Zurückgenommen")) }
            }
            Wort { visible: z.breit && !(z.fl && z.fl.files.length); x: 54; y: z.laeuft ? 80 : 70; height: 30; text: z.fl ? "Keine einzelnen Dateien" : "Wird gelesen …"; font.pixelSize: 12; color: Stil.matt }
            ListView {
                id: dl
                visible: z.breit && !!z.fl
                x: 24; y: z.laeuft ? 82 : 72; width: parent.width - 32; height: parent.height - y - 4
                interactive: false; clip: true; reuseItems: true
                model: z.fl ? z.fl.files : []
                delegate: Item {
                    width: dl.width - 8; height: 30
                    readonly property var d: modelData
                    Bild { y: 7; n: d.state === "done" ? "check-circle" : d.state === "err" ? "alert-circle" : d.state === "run" ? "swap-horizontal" : d.state === "skip" ? "minus-circle-outline" : "circle-outline"; gr: 16; farbe: d.state === "done" ? "#5fd08a" : d.state === "err" ? "#ff7d76" : d.state === "run" ? Stil.akzent : Stil.matt }
                    Wort { x: 24; height: 30; width: parent.width - 24 - 96; text: d.name.split("/").pop(); font.pixelSize: 12; elide: Text.ElideMiddle; color: d.state === "wait" ? Stil.matt : Stil.ink }
                    Wort { visible: d.state !== "run"; anchors.right: parent.right; height: 30; text: d.state === "err" ? d.error || "Fehler" : d.state === "skip" ? "übersprungen" : d.size ? a.haupt.menge(d.size) : ""; width: Math.min(implicitWidth, 90); font.pixelSize: 11; color: d.state === "err" ? "#ff7d76" : Stil.matt }
                    Rectangle { visible: d.state === "run"; anchors { right: parent.right; verticalCenter: parent.verticalCenter } width: 88; height: 5; radius: 3; color: Stil.knopf; Rectangle { height: 5; radius: 3; color: Stil.akzent; width: d.size ? parent.width * Math.min(1, d.done / d.size) : 0 } }
                }
            }
            Rolle { visible: dl.visible; anchors.fill: dl; ziel: dl }
        }
    }
    Rolle { visible: ls.visible; anchors { fill: ls; rightMargin: -4 } ziel: ls }
    Wort { visible: !a.klein && !a.l.length; anchors.horizontalCenter: parent.horizontalCenter; y: 100; text: "Gerade läuft nichts"; color: Stil.matt }
    Row {
        id: fuss
        visible: !a.klein
        anchors { left: parent.left; bottom: parent.bottom; margins: 12 }
        height: visible ? 34 : 0
        spacing: 6
        Knopf { visible: a.offen.some(x => ["läuft", "pausiert"].includes(x.state)); hoch: 34; n: a.pause ? "play" : "pause"; text: a.pause ? "Alle fortsetzen" : "Alle anhalten"; onKlick: dienst.tu("x/anhalten", {alle: true, an: !a.pause}, a.haupt.ergebnis()) }
        Knopf { visible: a.l.length > a.offen.length; hoch: 34; text: "Fertige entfernen"; onKlick: { dienst.tu("x/aufraeumen", {}); if (!a.laeufer) a.zu = true; } }
    }
}
