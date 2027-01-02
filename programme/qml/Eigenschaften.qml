import QtQuick

// Rechte Spalte: was ausgewählt ist, mit Vorschau und den Reitern Allgemein, Details, Speicherort und Versionen
Rectangle {
    id: t
    property var haupt
    property var d: null
    property var mehr: null
    property var fassungen: null
    property string reiter: "allgemein"
    readonly property var o: haupt.feld ? haupt.feld.o : null
    readonly property bool pool: !!d && !!d.root && d.root.startsWith("pool:")
    readonly property var reiterListe: !d || !d.root ? [] : [["allgemein", "Allgemein"]].concat(!d.ordner && ["image", "video", "audio"].includes(d.art) ? [["details", "Details"]] : [], [["ort", "Speicherort"]], pool && !d.ordner ? [["fassungen", "Versionen"]] : [])
    readonly property string zeigt: reiterListe.some(x => x[0] === reiter) ? reiter : "allgemein"
    radius: 22
    color: Stil.tief
    clip: true
    Timer { id: spaeter; interval: 120; onTriggered: t.lade() }
    Connections { target: t.o; function onWahlNeu() { spaeter.restart(); } function onOrtNeu() { spaeter.restart(); } }
    Connections { target: t.haupt; function onFeldChanged() { spaeter.restart(); } }
    Connections { target: dienst; function onDateienNeu() { if (t.visible) spaeter.restart(); } }
    onVisibleChanged: if (visible) lade()
    onZeigtChanged: holeFassungen()
    function lade() {
        if (!visible || !haupt.feld) return;
        const f = haupt.feld, l = f.o.auswahl();
        const neu = l.length === 1 ? l[0] : l.length ? {name: l.length + " Elemente", art: "file", viele: f.o.summe || "–", ordnerzahl: l.filter(x => x.ordner).length} : f.korb || f.o.root === "start" ? null : {root: f.o.root, path: f.o.pfad, name: f.name, art: "folder", ordner: true, echt: f.o.echt};
        if (!d || !neu || d.path !== neu.path || d.root !== neu.root) { mehr = null; fassungen = null; rolle.geh(0, true); }
        d = neu;
        if (d && d.root && !f.korb) { const x = d; dienst.frage("x/angaben", {root: d.root, path: d.path}, (r, e) => { if (d === x) mehr = e ? {} : r; }); holeFassungen(); }
    }
    function holeFassungen() { if (zeigt !== "fassungen" || fassungen || !d) return; const x = d; dienst.frage("api/versions/list", {pool: d.root.slice(5), path: d.path}, (r, e) => { if (d === x) fassungen = e ? [] : r.versions || []; }); }
    function zurueck(v) { const los = mode => dienst.tu("api/versions/restore", {pool: d.root.slice(5), path: d.path, snap: v.snap, mode}, haupt.ergebnis("Zurückgeholt")); frage.frage({t: "Diesen Stand zurückholen?", s: "Vom " + o.wann(v.t) + ". Als Kopie legt er sich neben die jetzige Datei, beim Ersetzen bleibt der jetzige Stand als Version erhalten.", ja: "Als Kopie", f: () => los("copy"), mehr: [{t: "Ersetzen", f: () => los("replace")}]}); }
    readonly property var zeilen: {
        if (!d) return [];
        const m = mehr || {}, w = x => o && x ? o.wann(x) : "", g = x => o ? o.menge(x) : "", l = [];
        if (d.viele) return [["Größe der Dateien", d.viele], ["Davon Ordner", String(d.ordnerzahl)]];
        if (zeigt === "allgemein") {
            l.push(["Typ", d.ordner ? "Ordner" : ({image: "Bild", video: "Video", audio: "Musik", pdf: "PDF", doc: "Dokument", archive: "Archiv", code: "Code"})[d.art] || "Datei"]);
            l.push(["Größe", m.size !== undefined && m.size !== null ? g(m.size) + (m.partial ? " oder mehr" : "") : d.groesse > 0 ? g(d.groesse) : d.ordner && !mehr ? "wird gezählt …" : ""]);
            if (d.ordner && m.files !== undefined && m.files !== null) l.push(["Inhalt", m.files + " Dateien, " + m.dirs + " Ordner"]);
            l.push(["Geändert", w(m.mtime || d.zeit)], ["Erstellt", w(m.ctime)], ["Letzter Zugriff", w(m.atime)], ["Dazu gehört", o && d.path ? o.begleiter(d.path).map(x => x.name).join("\n") : ""], ["Gehört zu", d.zu ? d.zu.split("/").pop() : ""]);
            if (m.writable === false) l.push(["Zugriff", "nur lesen"]);
            if (d.dev) l.push(["Unterwegs", "auf diesem Laptop verfügbar"]);
            const i = m.immich;
            if (i) l.push(["Personen", (i.people || []).map(x => x.name || x).filter(Boolean).join(", ")], ["Aufgenommen in", [i.city, i.country].filter(Boolean).join(", ")], ["Alben", (i.albums || []).map(x => x.name || x).join(", ")]);
            const b = m.libinfo;
            if (b) l.push(["Titel", b.title || ""], ["Inhalt", b.summary || b.text || ""]);
        } else if (zeigt === "details") {
            l.push(["Aufgenommen", w(m.taken)], ["Abmessungen", m.w ? m.w + " × " + m.h + (m.w * m.h > 1e5 ? "  (" + (m.w * m.h / 1e6).toFixed(1).replace(".", ",") + " MP)" : "") : ""], ["Dauer", m.duration ? zeit(m.duration) : ""], ["Kamera", m.camera || ""], ["Objektiv", m.lens || ""], ["Blende", m.fnum ? "f/" + String(m.fnum).replace(".", ",") : ""], ["Belichtung", m.exposure || ""], ["ISO", m.iso ? String(m.iso) : ""], ["Brennweite", m.focal || ""], ["Aufbau", m.codec || ""], ["Bilder je Sekunde", m.fps ? String(m.fps).replace(".", ",") : ""], ["Datenrate", m.bitrate ? (m.bitrate / 1e6).toFixed(1).replace(".", ",") + " MBit/s" : ""], ["Format", m.mime || ""]);
            if (mehr && !l.some(x => x[1])) l.push(["", "Die Datei enthält keine weiteren Angaben"]);
        } else if (zeigt === "ort") {
            l.push(["Ordner", [haupt.ortName(d.root)].concat(d.path ? d.path.split("/").slice(0, -1) : []).join(" › ")], ["Pfad", d.echt || ""], ["Liegt auf", (m.disks || []).join("\n")], ["Freigabe", (m.shares || []).join(", ")], ["Geteilte Links", (m.links || []).map(x => x.name).join(", ")]);
            if (m.dup) l.push(["Kopien", "jede Datei " + ((m.dup.own || m.dup.inh || 1) === 1 ? "einmal" : (m.dup.own || m.dup.inh) + "-mal") + (m.dup.own ? "" : ", wie der Ordner darüber")]);
            if (m.versions_on !== undefined) l.push(["Versionen", m.versions_on ? "eingeschaltet" : "aus"]);
        }
        return l.filter(x => x[1]);
    }
    function zeit(s) { s = Math.round(s); const h = Math.floor(s / 3600), m = Math.floor(s / 60) % 60, z = n => (n < 10 ? "0" : "") + n; return (h ? h + ":" + z(m) : m) + ":" + z(s % 60); }
    Flickable {
        id: fl
        visible: !!t.d
        anchors { fill: parent; margins: 14; bottomMargin: kn.visible ? 62 : 14 }
        contentHeight: s.height
        interactive: false; clip: true
        Column {
            id: s
            width: fl.width
            spacing: 10
            Rectangle {
                width: parent.width; height: Math.min(230, width * .68); radius: 18; color: Stil.flaeche; clip: true
                Bild { visible: tb.status !== Image.Ready; anchors.centerIn: parent; n: !t.d ? "" : t.d.ordner && t.d.path ? t.haupt.ordnerZeichen(t.d.root, t.d.path, t.d.name) : t.d.ordner ? t.haupt.symbol(t.d.root) : t.d.viele ? "file-multiple" : Stil.zeichen(t.d.art, t.d.name); gr: 76; farbe: t.d ? Stil.farbe[t.d.art] || Stil.farbe.file : "white" }
                Image { id: tb; anchors { fill: parent; margins: 6 } asynchronous: true; fillMode: Image.PreserveAspectFit; opacity: status === Image.Ready ? 1 : 0; Behavior on opacity { NumberAnimation { duration: Stil.lang } } source: t.d && t.d.root && !t.haupt.feld.korb ? t.haupt.vorschau(t.d, 640) : "" }
                MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; enabled: !!t.d && !!t.d.root && !t.d.ordner; onClicked: t.haupt.feld.auf(t.o.zeiger) }
            }
            Wort { width: parent.width; text: t.d ? t.d.name : ""; font.pixelSize: 17; font.weight: 700; wrapMode: Text.WrapAnywhere; maximumLineCount: 4 }
            Flow {
                visible: t.reiterListe.length > 1
                width: parent.width; spacing: 4
                Repeater { model: t.reiterListe; Knopf { hoch: 30; text: modelData[1]; an: t.zeigt === modelData[0]; onKlick: t.reiter = modelData[0] } }
            }
            Repeater { model: t.zeilen; Column { width: s.width; Wort { visible: !!modelData[0]; text: modelData[0]; font.pixelSize: 12; color: Stil.matt } TextEdit { width: parent.width; text: modelData[1]; color: Stil.ink; font.pixelSize: 14; wrapMode: TextEdit.Wrap; readOnly: true; selectByMouse: true; selectionColor: Stil.akzent; activeFocusOnPress: true } } }
            Wort { visible: t.zeigt === "fassungen" && t.fassungen !== null && !t.fassungen.length; width: parent.width; wrapMode: Text.Wrap; color: Stil.matt; font.pixelSize: 14; text: t.mehr && t.mehr.versions_on === false ? "Für diesen Ordner sind Versionen ausgeschaltet. Das stellst du in RAIDPool unter Schutz ein." : "Noch keine älteren Stände" }
            Repeater { model: t.zeigt === "fassungen" && t.fassungen || []; Item { width: s.width; height: 44; Wort { width: parent.width - 60; text: t.o.wann(modelData.t); font.pixelSize: 14 } Wort { y: 20; text: t.o.menge(modelData.size); font.pixelSize: 12; color: Stil.matt } Knopf { anchors { right: parent.right; verticalCenter: parent.verticalCenter } n: "restore"; hoch: 34; onKlick: t.zurueck(modelData) } } }
        }
    }
    Rolle { id: rolle; anchors.fill: fl; anchors.rightMargin: -8; ziel: fl }
    Row {
        id: kn
        visible: !!t.d && !!t.d.root && !(t.haupt.feld && t.haupt.feld.korb)
        anchors { horizontalCenter: parent.horizontalCenter; bottom: parent.bottom; bottomMargin: 12 }
        spacing: 6
        Knopf { visible: !!t.d && !t.d.ordner; n: "open-in-new"; onKlick: t.haupt.extern(t.d) }
        Knopf { visible: !!t.d && !t.d.ordner && Stil.schrift(t.d.name); n: "pencil"; onKlick: t.haupt.extern(t.d) }
        Knopf { visible: !!t.d && !!t.d.root && !t.d.root.startsWith("local:") && !!t.d.path; n: t.d && t.d.dev ? "cloud-check" : "cloud-download"; an: !!t.d && !!t.d.dev; onKlick: t.haupt.offline([t.d], !t.d.dev) }
        Knopf { visible: t.pool; n: "share-variant-outline"; enabled: dienst.online; onKlick: t.haupt.teile(t.d) }
        Knopf { visible: !!t.d && !!t.d.path && t.o && t.o.gewaehlt === 1; n: "rename"; enabled: !!t.o && (t.o.schreibbar || t.o.verstreut); onKlick: t.haupt.umbenennen() }
        Knopf { visible: !!t.d && !!t.d.path && t.o && t.o.gewaehlt === 1; n: "trash-can-outline"; zeichen: "#ff7d76"; enabled: !!t.o && (t.o.schreibbar || t.o.verstreut); onKlick: t.haupt.loeschen() }
    }
    Frage { id: frage; parent: t.haupt.contentItem; onZu: t.haupt.tasten() }
}
