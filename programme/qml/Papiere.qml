import QtQuick
import QtQuick.Window
import "."

// Dokumente: Gescanntes aus Paperless mit Ordnung und Volltextsuche, dazu die zuletzt bearbeiteten Dateien dieses Laptops (Dienst: lib/papiere.py)
Programm {
    id: w
    merkname: "papiere"
    zeichen: "file-document"
    farbe: "#5aa2ff"
    kopf: "Dokumente"
    title: "Dokumente"
    unter: wort ? "Suche nach „" + wort + "“" : blick === "start" ? "Auf diesem Laptop und aus Paperless" : blick === "hier" ? "Auf diesem Laptop" : blick.split("/").pop()
    readonly property var gruppen: [["Korrespondenten", "account"], ["Dokumenttypen", "file-document-outline"], ["Tags", "label-outline"], ["Jahre", "calendar"]]
    readonly property var zustand: ({up: ["upload", "#5aa2ff", "Wird übertragen"], wait: ["clock-outline", "#ffd45c", "Wartet auf Paperless"], run: ["text-recognition", "#a98bff", "Paperless liest den Text"], ok: ["check-circle", "#5fd08a", "Fertig eingelesen"], fail: ["alert-circle-outline", "#ff7d76", "Hat nicht geklappt"]})
    property string blick: "start"                  // start, hier, Scanverlauf, „Alle Dokumente“, „Tags/Rechnung“
    property var baum: ({})
    property bool da: false                         // Paperless antwortet oder hat schon einmal geantwortet
    property string grund
    property var mehr: ({})
    property var liste: []
    property var ordner: []
    property var verlauf: []
    property var hinweise: []
    property var hier: []
    property var neue: []
    property string wort
    property bool laedt: false
    property bool off: false
    property string fehler
    property int turn: 0
    property var wahl: ({})
    readonly property var gewaehlt: liste.filter(d => wahl[d.doc])
    property var hoch: []                           // was gerade an Paperless geht
    property real zuletzt: 0
    zu: an.visible && an.gross
    ort: wort ? "" : blick
    onActiveChanged: if (active && Date.now() - zuletzt > 60000) { menueNeu(); zeig(true); }

    // ---------- Laden: sofort das Gemerkte, dann frisch
    Component.onCompleted: { if (dienst.da) los(); }
    Connections { target: dienst; function onStand() { if (dienst.da && !w.zuletzt) w.los(); } }
    function los() {
        zuletzt = Date.now();
        dienst.frage("x/papiere", {was: "wurzel", alt: 1}, (r, e) => { if (!e && !r.leer && !da) { baum = r; da = true; } });
        menueNeu();
        const a = decodeURIComponent((start || "").replace(/^rp:\/*/, ""));
        if (a.startsWith("q:")) { suche.text = a.slice(2); suchen(a.slice(2)); } else geh(a || "start");
    }
    function menueNeu() { dienst.frage("x/papiere", {was: "wurzel"}, (r, e) => { if (e) return void (da ? 0 : grund = e); baum = r; da = true; off = !!r.off; grund = ""; if (blick === "start" && !liste.length) zeig(true); }); }
    function setz(l) { const j = JSON.stringify(l); if (j === setz.j) return; setz.j = j; liste = l; }
    function geh(b) { suche.weg(); wort = ""; blick = b; wahl = {}; rolle.geh(0, true); setz([]); ordner = []; verlauf = []; zeig(); tasten(); }
    function suchen(t) { if (t === wort) return; wort = t.length > 1 ? t : ""; wahl = {}; rolle.geh(0, true); ordner = []; zeig(); }
    function zeig(still) {
        const n = ++turn, b = blick; zuletzt = Date.now(); fehler = ""; laedt = true;
        const fertig = f => (r, e) => { if (n !== turn) return; laedt = false; if (e) return void (fehler = e); off = !!r.off; f(r); };
        if (wort) return dienst.frage("x/papiere", {was: "suche", q: wort}, fertig(r => { ordner = r.l.filter(x => x.dir); setz(r.l.filter(x => !x.dir)); }));
        if (b === "start" || b === "hier") {
            dienst.frage("x/papiere", {was: "hier"}, (r, e) => { if (n !== turn || e) return; if (b === "hier") laedt = false; if (JSON.stringify(hier) !== JSON.stringify(r.l)) hier = r.l; neue = r.neu; });
            if (b === "hier") return;
        }
        if (b === "Scanverlauf") return dienst.frage("x/papiere", {was: "verlauf"}, fertig(r => { verlauf = (r.now || []).concat(r.wait || [], r.done || []).slice(0, 200); hinweise = r.warn || []; }));
        const pfad = b === "start" ? "Neu hinzugefügt" : b, nimm = r => { const l = r.l.filter(x => !x.dir).map(x => Object.assign({path: pfad + "/" + x.name}, x)); setz(b === "start" ? l.slice(0, 24) : l); };
        if (!still) dienst.frage("x/papiere", {was: "liste", path: pfad, alt: 1}, (r, e) => { if (n === turn && laedt && !e && !r.leer) nimm(r); });
        dienst.frage("x/papiere", {was: "liste", path: pfad}, (r, e) => { if (n !== turn) return; if (e && b === "start") { laedt = false; return; } if (e && /Nicht gefunden/.test(e)) return geh("start"); fertig(nimm)(r, e); });
    }
    Connections { target: dienst; function onAuftraegeNeu() { w.pruefe(); } }

    // ---------- Öffnen und Menüs
    function name(n) { return n.replace(/ #\d+(?=\.\w+$)/, "").replace(/\.[a-z0-9]{2,4}$/i, ""); }
    function art(n) { return Stil.bild(n) ? "image" : Stil.dokument(n) ? "doc" : Stil.schrift(n) ? "text" : ""; }
    function ding(d) { return {root: "paperless", path: d.path, name: d.name, groesse: 0, zeit: d.mtime || 0, art: art(d.name) === "image" ? "image" : "document", doc: d.doc}; }
    function oeffne(i) { const d = liste[i], a = art(d.name); if (!a) return extern(ding(d)); const l = liste.filter(x => art(x.name) === a); an.zeig(a, l.map(ding), l.indexOf(d)); }
    function oeffnePfad(p) { const n = p.split("/").pop(), a = art(n); if (a) an.zeig(a, [ding({path: p, name: n})], 0); }
    function oeffneHier(i) { const d = hier[i], a = art(d.name); if (!a) return bearbeite(d); const l = hier.filter(x => art(x.name) === a); an.zeig(a, l.map(x => Object.assign({art: a === "image" ? "image" : "document"}, x)), l.indexOf(d)); }
    function bearbeite(d) { extern(d); sag("Wird geöffnet"); }
    function lesen(was, l) { dienst.tu("x/papieretu", {lesen: was, docs: l.map(d => d.doc)}, (r, e) => sag(e || r.msg)); wahl = {}; }
    function behalte(l) { dienst.tu("x/uebertragen", {op: "copy", items: l.map(d => ({root: "paperless", path: d.path})), dest: {root: "local:downloads", path: ""}, conflict: "rename"}, (r, e) => sag(e || (l.length === 1 ? "Kopie liegt in Downloads" : l.length + " Kopien liegen in Downloads"), e ? "" : "Zeigen", () => dienst.starte("raidpool-dateien", [downloads]))); wahl = {}; }
    function menueDok(l, x, y) { const i = liste.indexOf(l[0]); menue.zeig(x, y, [l.length === 1 && {t: "Öffnen", n: "eye-outline", k: "Enter", f: () => oeffne(i)}, {t: "Kopie in Downloads", n: "download", aus: off, f: () => behalte(l)}, {hr: 1}, {t: "Text neu erkennen", n: "refresh", aus: off, f: () => lesen("ocr", l)}, {t: "Titel und Tags neu vergeben (KI)", n: "creation", aus: off, f: () => lesen("ai", l)}]); }
    function menueHier(d, i, x, y) { menue.zeig(x, y, [{t: "Ansehen", n: "eye-outline", f: () => oeffneHier(i)}, {t: "Bearbeiten", n: "pencil", f: () => bearbeite(d)}, {t: "Im Ordner zeigen", n: "folder-open", f: () => dienst.starte("raidpool-dateien", ["rp:" + d.root + "/" + d.path])}, {hr: 1}, {t: "An Paperless geben", n: "tray-arrow-up", aus: !da || off, f: () => gib([{root: d.root, path: d.path}])}]); }
    function kreuze(d) { const a = Object.assign({}, wahl); if (a[d.doc]) delete a[d.doc]; else a[d.doc] = true; wahl = a; }

    // ---------- An Paperless geben und verfolgen, bis es gelesen ist
    readonly property string ziel: !wort && /^(Tags|Korrespondenten|Dokumenttypen)\//.test(blick) && !/\/Ohne /.test(blick) ? blick : ""
    function gib(l) {
        if (!da) return sag("Paperless ist nicht verbunden");
        for (const x of l) {
            const n = (x.datei || x.path).split("/").pop();
            dienst.tu("x/uebertragen", {op: "copy", items: [x], dest: {root: "paperless", path: ziel}, conflict: "rename"}, (r, e) => { hoch = [{n, job: r ? r.local : "", s: e ? "fail" : "up", err: e || "", t0: Date.now()}].concat(hoch); folge.restart(); });
        }
    }
    function pruefe() {
        if (!hoch.some(u => u.s === "up")) return;
        hoch = hoch.map(u => { if (u.s !== "up") return u; const j = dienst.auftraege.find(j => j.id === u.job) || dienst.verlauf.find(j => j.id === u.job); return Object.assign({}, u, j && j.state === "fertig" || !j && Date.now() - u.t0 > 4000 ? {s: "wait"} : j && j.state !== "läuft" && j.state !== "wartet" ? {s: "fail", err: j.error || ""} : {}); });
    }
    Timer { id: folge; interval: 2500; onTriggered: {
        w.pruefe();
        if (!w.hoch.some(u => ["up", "wait", "run"].includes(u.s))) return;
        dienst.frage("x/papiere", {was: "verlauf"}, (r, e) => {
            if (!e) {
                const benutzt = {}; let neu = false;
                w.hoch = w.hoch.slice().reverse().map(u => {
                    if (u.key) benutzt[u.key] = true;
                    if (!["wait", "run"].includes(u.s)) return u;
                    const mein = x => x.app === "Paperless" && (x.file || x.name) === u.n, l = r.now.find(mein) || r.wait.find(mein), d = r.done.find(x => mein(x) && (x.t || 0) * 1000 > u.t0 - 5000 && !benutzt[x.t + x.name]);
                    if (d) { benutzt[d.t + d.name] = true; neu = true; return Object.assign({}, u, {key: d.t + d.name, s: d.state, t: d.state === "ok" ? d.name : "", path: d.path || "", err: d.text || ""}); }
                    if (l) return Object.assign({}, u, {s: l.state});
                    return Date.now() - u.t0 > 9e5 ? Object.assign({}, u, {s: "fail", err: "Paperless meldet sich nicht. Sieh im Scanverlauf nach"}) : u;
                }).reverse();
                if (neu) { w.menueNeu(); if (!w.wort) w.zeig(true); }
            }
            folge.restart();
        });
    } }

    // ---------- Menü
    punkte: [{id: "start", t: "Übersicht", n: "home"}, {id: "hier", t: "Auf diesem Laptop", n: "laptop"}]
        .concat(!da ? [] : [{kopf: "Paperless"}].concat((baum.wurzel || []).filter(x => !gruppen.some(g => g[0] === x.name) && x.name !== "Scanverlauf").map(x => ({id: x.name, t: x.name, n: x.name === "Posteingang" ? "inbox" : x.name === "Alle Dokumente" ? "file-document-multiple" : "clock-outline", zahl: x.count || ""})), [{id: "Scanverlauf", t: "Scanverlauf", n: "history"}]))
        .concat(...gruppen.map(g => { const l = baum[g[0]] || [], alle = mehr[g[0]] || l.length < 8, s = g[0] === "Jahre" ? l : l.slice().sort((a, b) => (b.count || 0) - (a.count || 0)); return !da || !l.length || klein ? [] : [{kopf: g[0]}].concat((alle ? s : s.slice(0, 6)).map(x => ({id: g[0] + "/" + x.name, t: x.name, n: g[1], zahl: x.count || ""})), l.length < 8 ? [] : [{id: "mehr:" + g[0], t: alle ? "Weniger" : "Alle " + l.length + " zeigen", n: alle ? "chevron-up" : "chevron-down"}]); }))
    onGehe: id => { if (id.startsWith("mehr:")) { const g = id.slice(5), m = Object.assign({}, mehr); m[g] = !m[g]; return void (mehr = m); } geh(id); }
    rechts: [
        Suchfeld { id: suche; visible: w.da && w.width > 640; width: w.klein ? 200 : 320; leer: "Suchen, auch im Text"; onLos: t => w.suchen(t); onFertig: w.tasten() },
        Knopf { visible: w.da; n: "plus"; text: w.klein ? "" : "Hinzufügen"; onKlick: dienst.waehle({art: "oeffnen", mehrere: true, titel: "Dokumente an Paperless geben", ja: "Hinzufügen", app: "raidpool-papiere"}, l => w.gib(l.map(p => ({datei: p})))) },
        Item { width: 4; height: 1 }
    ]
    function tasten() { halt.forceActiveFocus(); }
    mitte: [
        Item {
            id: halt
            anchors.fill: parent
            focus: true
            Keys.onPressed: k => {
                const c = k.key, strg = k.modifiers & Qt.ControlModifier;
                if (strg && c === Qt.Key_F) suche.auf(); else if (strg && c === Qt.Key_W) w.close(); else if (c === Qt.Key_F5) { w.menueNeu(); w.zeig(true); }
                else if (strg && c === Qt.Key_A && w.liste.length) { const a = {}; for (const d of w.liste) a[d.doc] = true; w.wahl = a; }
                else if (c === Qt.Key_Escape) { if (w.gewaehlt.length) w.wahl = {}; else if (w.wort || w.blick !== "start") w.geh("start"); }
                else if (c === Qt.Key_PageDown) rolle.rolle(fl.height * .85); else if (c === Qt.Key_PageUp) rolle.rolle(-fl.height * .85); else if (c === Qt.Key_Home) rolle.geh(0); else if (c === Qt.Key_End) rolle.geh(1e9);
                else return;
                k.accepted = true;
            }
            DropArea { id: dr; anchors.fill: parent; enabled: w.da; onDropped: d => { if (d.hasUrls) { w.gib(d.urls.map(u => ({datei: decodeURIComponent(("" + u).replace(/^file:\/\//, ""))}))); d.accept(); } } }
            GridView {
                id: fl
                readonly property int spalten: Math.max(2, Math.floor(width / 200))
                readonly property bool karten: w.wort || w.blick !== "hier" && w.blick !== "Scanverlauf"
                anchors { fill: parent; leftMargin: 14; rightMargin: 6; topMargin: 4 }
                clip: true; interactive: false; cacheBuffer: 900
                onOriginYChanged: if (rolle.soll < 1) contentY = originY   // oben bleibt oben, auch wenn der Kopf wächst
                cellWidth: Math.floor((width - 14) / spalten); cellHeight: cellWidth * 1.16 + 74
                model: karten ? w.liste : []
                header: Column {
                    width: fl.width - 14
                    spacing: 10
                    topPadding: 10; bottomPadding: 8
                    // Neu anfangen, mit den Programmen dieses Laptops
                    Row {
                        visible: w.blick === "start" && !w.wort && w.neue.length > 0
                        spacing: 10
                        Repeater { model: [["text", "Neuer Text", "Brief, Notiz, Bericht", "file-document", "#5aa2ff"], ["tabelle", "Neue Tabelle", "Listen und Rechnungen", "file-table", "#5fd08a"], ["folien", "Neue Präsentation", "Folien", "file-presentation-box", "#ff8a3c"]].filter(x => w.neue.includes(x[0]))
                            Rectangle { id: ne; readonly property color f: modelData[4]; width: Math.min(280, (fl.width - 44) / 3); height: 88; radius: 24; color: Qt.rgba(f.r, f.g, f.b, nm.containsMouse ? .34 : .24); scale: nm.pressed ? .97 : 1; Behavior on color { ColorAnimation { duration: Stil.kurz } } Behavior on scale { NumberAnimation { duration: Stil.kurz } } Column { x: 20; anchors.verticalCenter: parent.verticalCenter; width: parent.width - 90; spacing: 2; Wort { width: parent.width; text: modelData[1]; font.pixelSize: 17; font.weight: 700 } Wort { width: parent.width; text: modelData[2]; font.pixelSize: 13; color: Stil.matt } } Bild { anchors { right: parent.right; rightMargin: 16; verticalCenter: parent.verticalCenter } n: modelData[3]; gr: 46; farbe: ne.f } MouseArea { id: nm; anchors.fill: parent; hoverEnabled: true; onClicked: { dienst.tu("x/papieretu", {neu: modelData[0]}, (r, e) => { if (e) w.sag(e); }); w.sag("Wird geöffnet"); } } } }
                    }
                    Abschnitt { visible: w.blick === "start" && !w.wort && w.hier.length > 0; t: "Zuletzt auf diesem Laptop" }
                    Flow {
                        visible: (w.blick === "start" || w.blick === "hier") && !w.wort
                        width: parent.width; spacing: 8
                        Repeater { model: w.blick === "start" ? w.hier.slice(0, 6) : w.blick === "hier" ? w.hier : []
                            Rectangle {
                                width: (parent.width - 16) / (fl.width > 820 ? 3 : 2) - (fl.width > 820 ? 0 : -4); height: 62; radius: 20; color: hm.containsMouse ? Qt.rgba(1, 1, 1, .14) : Stil.flaeche
                                readonly property string a: /\.pdf$/i.test(modelData.name) ? "pdf" : "doc"
                                Bild { x: 14; anchors.verticalCenter: parent.verticalCenter; n: Stil.zeichen(parent.a, modelData.name); gr: 30; farbe: /\.(xlsx?|xls[mb]|ods|csv)$/i.test(modelData.name) ? "#5fd08a" : /\.(pptx?|ppsx|potx|odp)$/i.test(modelData.name) ? "#ff8a3c" : Stil.farbe[parent.a] }
                                Column { x: 56; anchors.verticalCenter: parent.verticalCenter; width: parent.width - 68; Wort { width: parent.width; text: modelData.name; font.weight: 600 } Wort { width: parent.width; font.pixelSize: 13; color: Stil.matt; text: w.vor(modelData.zeit) + ", " + (modelData.path.includes("/") ? modelData.path.split("/").slice(0, -1).pop() : ({"local:documents": "Dokumente", "local:downloads": "Downloads", "local:desktop": "Schreibtisch"})[modelData.root] || "") } }
                                MouseArea { id: hm; anchors.fill: parent; hoverEnabled: true; acceptedButtons: Qt.LeftButton | Qt.RightButton; onClicked: e => { if (e.button === Qt.RightButton) { const q = mapToItem(null, e.x, e.y); return w.menueHier(modelData, index, q.x, q.y); } w.oeffneHier(index); } onDoubleClicked: w.bearbeite(modelData) }
                            }
                        }
                    }
                    // Was gerade eingelesen wird
                    Repeater { model: w.hoch; Zeile { z_: w.zustand[modelData.s]; t: modelData.t || modelData.n; s: modelData.s === "fail" && modelData.err ? modelData.err : z_[2]; pfad: modelData.path || ""; zu: ["ok", "fail"].includes(modelData.s); onWeg: w.hoch = w.hoch.filter((_, i) => i !== index) } }
                    Wort { visible: w.hoch.length > 0 && !!w.ziel; text: "Neues bekommt hier gleich „" + w.ziel.split("/").pop() + "“."; color: Stil.matt; font.pixelSize: 13 }
                    Repeater { model: w.blick === "Scanverlauf" && !w.wort ? w.hinweise : []; Wort { width: fl.width - 20; text: modelData; color: Stil.matt; wrapMode: Text.Wrap } }
                    Repeater { model: w.blick === "Scanverlauf" && !w.wort ? w.verlauf : []; Zeile { z_: w.zustand[modelData.state] || w.zustand.wait; t: modelData.name; s: [modelData.what, modelData.app, modelData.t ? new Date(modelData.t * 1000).toLocaleString(Qt.locale("de_DE"), "d. MMM, HH:mm") : "", modelData.text].filter(Boolean).join("  ·  "); pfad: modelData.path || "" } }
                    // Treffer bei den Ordnungen
                    Flow { visible: w.ordner.length > 0; width: parent.width; spacing: 8; Repeater { model: w.ordner.slice(0, 12); Knopf { hoch: 36; n: (w.gruppen.find(g => g[0] === modelData.sub) || ["", "folder"])[1]; text: modelData.name + "  " + (modelData.count || ""); onKlick: w.geh(modelData.path) } } }
                    Item { visible: w.blick === "start" && !w.wort && w.da; width: parent.width; height: 48; Abschnitt { width: parent.width - 200; t: "Neu in Paperless" } Knopf { anchors { right: parent.right; bottom: parent.bottom } hoch: 34; text: "Alle zeigen"; onKlick: w.geh("Alle Dokumente") } }
                    Rectangle {
                        visible: !w.da && !!w.grund && w.blick === "start"
                        width: parent.width; height: pc.height + 36; radius: 24; color: Stil.flaeche
                        Column { id: pc; x: 20; y: 18; width: parent.width - 40; spacing: 6; Wort { text: dienst.gekoppelt ? "Paperless ist gerade nicht verfügbar" : "Gescanntes aus Paperless"; font.weight: 700 } Wort { width: parent.width; wrapMode: Text.Wrap; maximumLineCount: 4; color: Stil.matt; text: dienst.gekoppelt ? w.grund : "Sobald der Laptop mit deinem RAIDPool verbunden ist, stehen hier auch die Dokumente aus Paperless." } }
                    }
                }
                footer: Item { width: 1; height: 30 }
                delegate: Item {
                    id: z
                    readonly property var d: modelData
                    readonly property bool dabei: !!w.wahl[d.doc]
                    width: fl.cellWidth; height: fl.cellHeight
                    Rectangle {
                        anchors { fill: parent; rightMargin: 10; bottomMargin: 10 }
                        radius: 20; color: z.dabei ? Qt.rgba(Stil.akzent.r, Stil.akzent.g, Stil.akzent.b, .26) : zm.containsMouse ? Qt.rgba(1, 1, 1, .13) : Stil.flaeche
                        Behavior on color { ColorAnimation { duration: Stil.kurz } }
                        MouseArea { id: zm; anchors.fill: parent; hoverEnabled: true; acceptedButtons: Qt.LeftButton | Qt.RightButton; onClicked: e => { if (e.button === Qt.RightButton) { const q = mapToItem(null, e.x, e.y); return w.menueDok(z.dabei ? w.gewaehlt : [z.d], q.x, q.y); } if (e.modifiers & Qt.ControlModifier || w.gewaehlt.length) return w.kreuze(z.d); w.oeffne(index); } }
                        Rundbild { id: rb; x: 7; y: 7; width: parent.width - 14; height: parent.height - 84; radius: 14; oben: true; ersatz: "file-document"; quelle: dienst.adresse("x/bild", {art: "datei", root: "paperless", path: z.d.path, size: 480, v: z.d.thumb || ""}) }
                        Rectangle { visible: zm.containsMouse || km.containsMouse || w.gewaehlt.length > 0; x: 14; y: 14; width: 28; height: 28; radius: 14; color: z.dabei ? Stil.akzent : Qt.rgba(.07, .08, .1, .75); border.width: z.dabei ? 0 : 2; border.color: "white"; Bild { visible: z.dabei; anchors.centerIn: parent; n: "check"; gr: 18; farbe: Stil.aufAkzent } MouseArea { id: km; anchors.fill: parent; hoverEnabled: true; onClicked: w.kreuze(z.d) } }
                        Row { x: 14; anchors { bottom: tx.top; bottomMargin: 12 } spacing: 4; width: parent.width - 28; clip: true; Repeater { model: (z.d.tags || []).slice(0, 3); Rectangle { readonly property color f: /^#[0-9a-f]{6}$/i.test(modelData.c) ? modelData.c : "#8a93a3"; width: Math.min(90, tg.implicitWidth + 16); height: 20; radius: 10; color: f; Wort { id: tg; x: 8; width: parent.width - 16; height: 20; text: modelData.n; font.pixelSize: 11; font.weight: 600; color: parent.f.hslLightness > .62 ? "#10131a" : "white" } } } }
                        Column { id: tx; x: 14; anchors { bottom: parent.bottom; bottomMargin: 10 } width: parent.width - 28; height: 58; Wort { width: parent.width; text: w.name(z.d.name); font.weight: 600; font.pixelSize: 14; wrapMode: z.d.snippet ? Text.NoWrap : Text.Wrap; maximumLineCount: z.d.snippet ? 1 : 2; lineHeight: .95 } Text { visible: !!z.d.snippet; width: parent.width; textFormat: Text.StyledText; text: w.fund(z.d.snippet || ""); elide: Text.ElideRight; wrapMode: Text.Wrap; maximumLineCount: 2; color: Stil.matt; font.pixelSize: 12 } Wort { visible: !z.d.snippet; width: parent.width; text: z.d.sub || ""; font.pixelSize: 12; color: Stil.matt } }
                    }
                }
            }
            Rolle { id: rolle; anchors.fill: fl; ziel: fl }
            Column {
                visible: !w.liste.length && (w.wort ? !w.ordner.length : w.blick === "hier" ? !w.hier.length : w.blick === "Scanverlauf" ? !w.verlauf.length : w.blick !== "start")
                anchors.centerIn: parent; spacing: 10
                Bild { anchors.horizontalCenter: parent.horizontalCenter; n: w.fehler ? "alert-circle-outline" : w.wort ? "magnify" : "file-document-outline"; gr: 50; farbe: Stil.matt }
                Wort { width: Math.min(implicitWidth, halt.width - 80); wrapMode: Text.Wrap; maximumLineCount: 4; horizontalAlignment: Text.AlignHCenter; color: Stil.matt; text: w.fehler || (w.laedt ? "Wird geladen …" : w.wort ? "Nichts gefunden" : "Hier ist noch nichts") }
            }
            Rectangle {
                visible: w.gewaehlt.length > 0
                anchors { horizontalCenter: parent.horizontalCenter; bottom: parent.bottom; bottomMargin: 18 }
                width: gr.width + 24; height: 54; radius: 27; color: Qt.rgba(.10, .11, .14, .98); border.color: Stil.linie
                Row { id: gr; anchors.centerIn: parent; spacing: 6; Knopf { leer: true; n: "close"; onKlick: w.wahl = {} } Wort { height: 38; text: w.gewaehlt.length + " gewählt"; font.weight: 700; rightPadding: 8 } Knopf { n: "download"; text: "In Downloads"; onKlick: w.behalte(w.gewaehlt) } Knopf { n: "refresh"; text: "Text neu erkennen"; onKlick: w.lesen("ocr", w.gewaehlt) } Knopf { n: "creation"; text: "Neu einordnen"; onKlick: w.lesen("ai", w.gewaehlt) } }
            }
            Rectangle { visible: w.off; anchors { left: parent.left; bottom: parent.bottom; margins: 12 } width: ow.implicitWidth + 28; height: 32; radius: 16; color: Qt.rgba(.10, .11, .14, .95); Wort { id: ow; anchors.centerIn: parent; font.pixelSize: 13; color: Stil.matt; text: "Ohne Verbindung, das ist der letzte Stand" } }
            Rectangle { visible: dr.containsDrag; anchors { fill: parent; margins: 8 } radius: 20; color: Qt.rgba(.10, .11, .14, .9); border.width: 3; border.color: Stil.akzent; Column { anchors.centerIn: parent; spacing: 12; Bild { anchors.horizontalCenter: parent.horizontalCenter; n: "tray-arrow-up"; gr: 60; farbe: Stil.akzent } Wort { anchors.horizontalCenter: parent.horizontalCenter; text: "Loslassen, um an Paperless zu geben"; font.pixelSize: 19; font.weight: 700 } Wort { visible: !!w.ziel; anchors.horizontalCenter: parent.horizontalCenter; text: "Bekommt gleich „" + w.ziel.split("/").pop() + "“"; color: Stil.matt } } }
        }
    ]
    component Zeile: Rectangle {
        id: ze
        property var z_: ["", "white", ""]
        property string t
        property string s
        property string pfad
        property bool zu: false
        signal weg
        width: fl.width - 20; height: 58; radius: 20; color: Stil.flaeche
        Bild { x: 16; anchors.verticalCenter: parent.verticalCenter; n: ze.z_[0]; gr: 24; farbe: ze.z_[1] }
        Column { x: 54; anchors.verticalCenter: parent.verticalCenter; width: parent.width - 60 - zr.width - 14; Wort { width: parent.width; text: ze.t; font.weight: 600 } Wort { width: parent.width; text: ze.s; font.pixelSize: 13; color: Stil.matt } }
        Row { id: zr; anchors { right: parent.right; rightMargin: 10; verticalCenter: parent.verticalCenter } spacing: 4; Knopf { visible: !!ze.pfad; hoch: 34; text: "Öffnen"; onKlick: w.oeffnePfad(ze.pfad) } Knopf { visible: ze.zu; hoch: 34; leer: true; n: "close"; onKlick: ze.weg() } }
    }
    function fund(s) { return s.replace(/&/g, "&amp;").replace(/</g, "&lt;").replace(/\[\[/g, "<font color=\"" + Stil.akzent + "\"><b>").replace(/\]\]/g, "</b></font>"); }
    function vor(t) { const d = new Date(t * 1000), n = new Date(), g = Math.round((new Date(n.getFullYear(), n.getMonth(), n.getDate()) - new Date(d.getFullYear(), d.getMonth(), d.getDate())) / 864e5); return g === 0 ? "Heute, " + Qt.formatTime(d, "HH:mm") : g === 1 ? "Gestern" : g < 7 ? "Vor " + g + " Tagen" : d.toLocaleDateString(Qt.locale("de_DE"), d.getFullYear() === n.getFullYear() ? "d. MMMM" : "d. MMM yyyy"); }
    darueber: [
        Ansicht {
            id: an
            haupt: w
            x: gross ? 0 : 22 + w.menueBreit + 12; y: gross ? 0 : 74
            width: gross ? w.width : w.width - w.menueBreit - 56; height: gross ? w.height : w.height - 96
            vorschau: (d, g) => d.root === "paperless" ? dienst.adresse("x/bild", {art: "datei", root: d.root, path: d.path, size: g}) : dienst.adresse("thumb", {root: d.root, path: d.path, size: g})
        }
    ]
}
