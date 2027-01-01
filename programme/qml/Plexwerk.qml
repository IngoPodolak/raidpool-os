import QtQuick
import "."

// Medien bearbeiten: Angaben, Schlagwörter, Bilder, Zuordnung, Sammlungen, Wiedergabelisten, Seitenleiste und Benutzer.
// Ein Ding ist {rk, kind, sec, t}, wie es die Kacheln haben. Was erlaubt ist, entscheidet der Server
Item {
    id: p
    property var haupt
    anchors.fill: parent
    readonly property bool offen: an.visible
    function bild(k, g) { return haupt.bild(k, g); }
    function frag(was, q, f, blatt) { dienst.frage("x/plex", Object.assign({was}, q), (r, e) => { if (!e) return f(r); blatt ? blatt.fehler = e : haupt.sag(e); }); }
    function tu(b, f, blatt) { if (blatt) blatt.fehler = ""; dienst.tu("x/plextu", b, (r, e) => { if (!e) return f && f(r); blatt ? blatt.fehler = e : haupt.sag(e); }); }
    function fertig(blatt, text, warte) { blatt.halt = null; blatt.weg(); haupt.sag(text); warte ? spaeter.restart() : haupt.frischAuf(); }
    Timer { id: spaeter; interval: 2500; onTriggered: p.haupt.frischAuf() }
    function titel(n) { return n === 1 ? "1 Titel" : n + " Titel"; }

    // für Tests
    function schliesse() { ed.halt = null; for (const b of [hin, aus, sb, zo, ed, lt]) if (b.visible) b.weg(); }
    function leiste_zu() { an.nimm(); }
    function nimmErstes() { hin.nimmEs(hin.zeigt[1]); }
    function zeig(t) { ed.zeig(t); }
    function zeile(i) { return al.mapToItem(null, 120, i * 50 + 22); }
    function eigenes(o) { ed.eigenes(o); }
    function probe(a, k, v) { ed.setze(a, k, v, null); }
    function sichern() { ed.nimm(); }

    component Umleger: Rectangle { property bool an: false; signal klick; width: 50; height: 30; radius: 15; color: an ? Stil.akzent : Stil.knopf; Behavior on color { ColorAnimation { duration: Stil.kurz } } Rectangle { x: parent.an ? 23 : 3; y: 3; width: 24; height: 24; radius: 12; color: "white"; Behavior on x { NumberAnimation { duration: Stil.kurz } } } MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: parent.klick() } }
    component Eingabe: Rectangle {
        id: ef
        property alias text: et.text
        property alias feld: et
        property string leer
        property string n
        signal tippt(string t)
        signal nimmt
        height: 42; radius: 21; color: Stil.knopf; border.width: 2; border.color: et.activeFocus ? Stil.akzent : "transparent"
        MouseArea { anchors.fill: parent; cursorShape: Qt.IBeamCursor; onClicked: et.forceActiveFocus() }
        Bild { visible: !!ef.n; x: 14; anchors.verticalCenter: parent.verticalCenter; n: ef.n; gr: 18; farbe: Stil.matt }
        Wort { visible: !et.text; x: ef.n ? 42 : 18; height: 42; text: ef.leer; color: Stil.matt }
        TextInput { id: et; anchors { fill: parent; leftMargin: ef.n ? 42 : 18; rightMargin: 16 } color: Stil.ink; font.pixelSize: 15; verticalAlignment: TextInput.AlignVCenter; clip: true; selectByMouse: true; selectionColor: Stil.akzent; onTextEdited: ef.tippt(text); Keys.onPressed: k => { if (k.key === Qt.Key_Return || k.key === Qt.Key_Enter) { ef.nimmt(); k.accepted = true; } } }
    }
    component Eintrag: Rectangle {   // Zeile mit kleinem Bild
        id: ei
        property string cover
        property string ersatz: "movie-open"
        property string t
        property string s
        property string zahl
        property string rechts
        property color rechtsFarbe: "#5fd08a"
        signal klick
        property bool flach: false
        height: 58; radius: 18; color: em.containsMouse ? Qt.rgba(1, 1, 1, .1) : "transparent"
        Rundbild { x: 8; anchors.verticalCenter: parent.verticalCenter; width: ei.flach ? 42 : 30; height: 42; radius: 9; quelle: ei.cover; ersatz: ei.ersatz }
        Column { x: 62; anchors.verticalCenter: parent.verticalCenter; width: parent.width - 62 - 90; Wort { width: parent.width; text: ei.t; font.weight: 600 } Wort { visible: !!text; width: parent.width; text: ei.s; font.pixelSize: 12; color: Stil.matt } }
        Row { anchors { right: parent.right; rightMargin: 16; verticalCenter: parent.verticalCenter } spacing: 10; Wort { text: ei.zahl; color: Stil.matt; font.pixelSize: 13; anchors.verticalCenter: parent.verticalCenter } Bild { visible: !!ei.rechts; n: ei.rechts; gr: 21; farbe: ei.rechtsFarbe } }
        MouseArea { id: em; anchors.fill: parent; hoverEnabled: true; onClicked: ei.klick() }
    }

    // ---------- Hinzufügen zu Sammlung oder Wiedergabeliste
    function hinzu(liste, sec, eins) {
        hin.l = liste; hin.sec = sec; hin.d = null; hin.art = "set"; hin.q = ""; hf.text = ""; hin.auf(); hf.feld.forceActiveFocus();
        frag("where", {sec, rk: eins ? liste[0].rk : ""}, r => hin.d = r, hin);
    }
    Blatt {
        id: hin
        property var l: []
        property string sec
        property var d: null
        property string art: "set"
        property string q
        readonly property var alle: !d ? [] : art === "set" ? d.sets : d.lists
        readonly property var zeigt: { const v = q.trim().toLowerCase(), f = alle.filter(x => x.t.toLowerCase().includes(v)); return (v && !alle.some(x => x.t.toLowerCase() === v) ? [{neu: true, t: q.trim()}] : []).concat(f); }
        titel: "Hinzufügen zu"
        ja: ""; nein: "Schließen"
        onZu: p.haupt.tasten()
        function nimmEs(x) { const raus = !!x.in; p.tu({do: raus ? "take" : "add", to: art, rk: x.neu ? "" : x.rk, rks: l.map(y => y.rk), sec, t: x.t}, () => { p.haupt.abwaehlen(); p.fertig(hin, raus ? "Aus „" + x.t + "“ entfernt" : "Zu „" + x.t + "“ hinzugefügt"); }, hin); }
        Wort { width: parent.width; color: Stil.matt; text: hin.l.length === 1 ? hin.l[0].t : p.titel(hin.l.length) }
        Row { spacing: 8; Repeater { model: [["set", "Sammlung", "layers-triple"], ["list", "Wiedergabeliste", "playlist-play"]]; Knopf { n: modelData[2]; text: modelData[1]; an: hin.art === modelData[0]; onKlick: hin.art = modelData[0] } } }
        Eingabe { id: hf; width: parent.width; n: "magnify"; leer: "Suchen oder neuen Namen eingeben"; onTippt: t => hin.q = t; onNimmt: if (hin.zeigt.length) hin.nimmEs(hin.zeigt[0]) }
        Item {
            width: parent.width; height: Math.min(360, p.height - 380)
            ListView { id: hl; anchors.fill: parent; clip: true; interactive: false; model: hin.zeigt; delegate: Eintrag { width: hl.width - 14; t: modelData.neu ? "„" + modelData.t + "“ neu anlegen" : modelData.t; cover: modelData.th ? p.bild(modelData.th, 320) : ""; ersatz: modelData.neu ? "plus" : hin.art === "set" ? "layers-triple" : "playlist-play"; flach: hin.art === "list"; zahl: modelData.neu ? "" : modelData.n; rechts: modelData.in ? "check-circle" : ""; onKlick: hin.nimmEs(modelData) } }
            Rolle { anchors.fill: hl; ziel: hl }
            Wort { visible: !hin.zeigt.length && !hin.fehler; anchors.centerIn: parent; width: parent.width - 40; horizontalAlignment: Text.AlignHCenter; wrapMode: Text.Wrap; color: Stil.matt; text: !hin.d ? "Wird geladen …" : (hin.art === "set" ? "Noch keine Sammlung." : "Noch keine Wiedergabeliste.") + "\nGib oben einen Namen ein, um eine anzulegen." }
        }
    }

    // ---------- Titel für eine Sammlung oder Wiedergabeliste aussuchen
    function aussuchen(c) {
        aus.c = c; aus.da = {}; aus.will = {}; aus.rev++; aus.items = []; aus.erst = true; aus.da_ = false; aus.sec = c.sec || (haupt.theken[0] || {}).k || "";
        af.text = c.t.replace(/\s*(collection|sammlung|reihe|filmreihe)$/i, ""); aus.auf(); af.feld.forceActiveFocus();
        frag("children", {rk: c.rk, kind: c.kind}, r => { const d = {}; for (const x of r.items) d[x.rk] = true; aus.da = d; aus.rev++; aus.suche(); }, aus);
    }
    Blatt {
        id: aus
        property var c: ({t: ""})
        property var da: ({})
        property var will: ({})
        property int rev: 0
        property var items: []
        property int mehr: 0
        property string sec
        property int lauf: 0
        property bool erst: true                    // passt der Name der Sammlung auf nichts, kommt gleich alles
        property bool da_: false
        readonly property int dazu: (rev, Object.values(will).filter(x => x).length)
        readonly property int weniger: (rev, Object.values(will).filter(x => !x).length)
        titel: "Titel für „" + c.t + "“"
        breit: 920
        ja: "Übernehmen"
        geht: dazu + weniger > 0
        onZu: p.haupt.tasten()
        function suche() { const m = ++lauf; p.frag("browse", {sec, q: af.text.trim(), sort: "titleSort"}, r => { if (m !== lauf) return; items = r.items; mehr = r.total - r.items.length; ag.contentY = 0; if (!items.length && erst && af.text) { erst = false; af.text = ""; suche(); } erst = false; da_ = true; }, aus); }
        function drin(rk) { rev; return rk in will ? will[rk] : !!da[rk]; }
        function um(rk) { const an = !drin(rk); if (an === !!da[rk]) delete will[rk]; else will[rk] = an; rev++; }
        onFertig: { const a = Object.keys(will).filter(k => will[k]), r = Object.keys(will).filter(k => !will[k]), to = c.kind === "playlist" ? "list" : "set", ende = () => p.fertig(aus, "„" + c.t + "“ ist aktualisiert"), weg = () => r.length ? p.tu({do: "take", to, rk: c.rk, rks: r}, ende, aus) : ende(); a.length ? p.tu({do: "add", to, rk: c.rk, rks: a}, weg, aus) : weg(); }
        links: Wort { height: 42; color: Stil.matt; text: [aus.dazu && aus.dazu + " dazu", aus.weniger && aus.weniger + " weg"].filter(Boolean).join(", ") }
        Row {
            width: parent.width; spacing: 8
            Eingabe { id: af; width: parent.width - (ab.visible ? ab.width + 8 : 0); n: "magnify"; leer: "Suchen"; onTippt: at.restart(); onNimmt: aus.suche() }
            Knopf { id: ab; visible: aus.c.kind === "playlist" && p.haupt.theken.length > 1; hoch: 42; n: "chevron-down"; text: (p.haupt.theken.find(s => s.k === aus.sec) || {}).t || ""; onKlick: { const q = ab.mapToItem(null, 0, 46); p.haupt.menue.zeig(q.x, q.y, p.haupt.theken.filter(s => s.kind !== "artist").map(s => ({t: s.t, an: s.k === aus.sec, f: () => { aus.sec = s.k; aus.suche(); }}))); } }
        }
        Timer { id: at; interval: 300; onTriggered: aus.suche() }
        Item {
            width: parent.width; height: Math.max(220, Math.min(520, p.height - 300))
            GridView {
                id: ag
                anchors.fill: parent; clip: true; interactive: false
                cellWidth: Math.floor((width - 14) / Math.max(3, Math.round(width / 134))); cellHeight: (cellWidth - 12) * 1.5 + 46
                model: aus.items
                delegate: Item {
                    width: ag.cellWidth; height: ag.cellHeight
                    readonly property bool an: aus.drin(modelData.rk)
                    Rundbild { id: ab2; width: parent.width - 12; height: width * 1.5; radius: 14; quelle: p.bild(modelData.th, 320); ersatz: "movie-open"; opacity: parent.an ? 1 : .55 }
                    Rectangle { anchors.fill: ab2; radius: 14; color: "transparent"; border.width: 3; border.color: parent.an ? Stil.akzent : "transparent" }
                    Rectangle { visible: parent.an; x: ab2.width - 34; y: 8; width: 26; height: 26; radius: 13; color: Stil.akzent; Bild { anchors.centerIn: parent; n: "check"; gr: 18; farbe: Stil.aufAkzent } }
                    Wort { y: ab2.height + 5; width: ab2.width; text: modelData.t; font.pixelSize: 13; font.weight: 600 }
                    Wort { y: ab2.height + 23; width: ab2.width; text: modelData.y || ""; font.pixelSize: 12; color: Stil.matt }
                    MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: aus.um(modelData.rk) }
                }
            }
            Rolle { anchors.fill: ag; ziel: ag }
            Wort { visible: !aus.items.length && !aus.fehler; anchors.centerIn: parent; color: Stil.matt; text: aus.da_ ? "Nichts gefunden. Ändere die Suche." : "Wird geladen …" }
        }
        Wort { visible: aus.mehr > 0; color: Stil.matt; font.pixelSize: 13; text: "Noch " + aus.mehr + " weitere. Such genauer, um sie zu sehen." }
    }

    // ---------- Wo eine Sammlung in Plex erscheint
    function sichtbar(c) { frag("visible", {rk: c.rk}, r => { sb.c = c; sb.d = {recommended: !!r.recommended, home: !!r.home, shared: !!r.shared}; sb.auf(); }); }
    Blatt {
        id: sb
        property var c: ({t: ""})
        property var d: ({})
        titel: "Sichtbar auf"; ja: "Speichern"
        onZu: p.haupt.tasten()
        onFertig: p.tu(Object.assign({do: "visible", rk: c.rk}, d), () => p.fertig(sb, "Gespeichert"), sb)
        Wort { width: parent.width; text: sb.c.t; color: Stil.matt }
        Repeater { model: [["recommended", "Empfohlen in der Mediathek", "Eigene Reihe auf der Seite der Mediathek"], ["home", "Meine Startseite", "Reihe auf deiner Plex-Startseite"], ["shared", "Startseite von Freunden", "Für alle, mit denen du die Mediathek teilst"]]
            Item { width: 468; height: 48; Column { anchors.verticalCenter: parent.verticalCenter; Wort { text: modelData[1]; font.weight: 600 } Wort { text: modelData[2]; font.pixelSize: 13; color: Stil.matt } } Umleger { anchors { right: parent.right; verticalCenter: parent.verticalCenter } an: !!sb.d[modelData[0]]; onKlick: { const x = Object.assign({}, sb.d); x[modelData[0]] = !x[modelData[0]]; sb.d = x; } } } }
    }

    // ---------- Falsch erkannt: richtigen Eintrag wählen
    /** Titel und Jahr aus Datei oder Ordner: Bei einem falsch erkannten Film stimmt davon meistens eins. Kürzel ohne Jahr helfen nicht. */
    function rate(f, t) { const l = (f || "").split(/[\\/]/).slice(-2).reverse().map((x, i) => (i ? x : x.replace(/\.\w{2,4}$/, "")).replace(/[._]+/g, " ").trim()); for (const n of l) { const m = n.match(/^(.+?)[ (\[{-]+((?:19|20)\d\d)(?!\d)/); if (m) return [m[1].trim(), m[2]]; } const n = (l[0] || "").replace(/\b(2160p|1080p|720p|4k|uhd|bluray|web|dvd|german|remux|x26[45]|h ?26[45]|hevc)\b.*$/i, "").replace(/[ -]+$/, ""); return [n && !/^[a-z0-9]+-/.test(n) ? n : t, ""]; }
    function zuordnen(c) {
        frag("edit", {rk: c.rk}, r => {
            const f = (r.files[0] || {}).f || "", g = c.kind === "movie" && f ? rate(f, c.t) : [c.t, ""];
            zo.c = c; zo.datei = f.split(/[\\/]/).pop(); zo.items = null; zt.text = g[0] || c.t; zj.text = g[1]; zo.auf(); zt.feld.forceActiveFocus(); zo.suche();
        });
    }
    Blatt {
        id: zo
        property var c: ({t: ""})
        property string datei
        property var items: null
        property int lauf: 0
        titel: c.kind === "show" ? "Erkannte Serie ändern" : "Erkannten Film ändern"
        breit: 680; ja: ""
        onZu: p.haupt.tasten()
        function suche() { const m = ++lauf; items = null; p.frag("matches", {rk: c.rk, q: zt.text.trim(), year: zj.text.trim()}, r => { if (m === lauf) items = r.items; }, zo); }
        links: Knopf { hoch: 42; text: "Zuordnung lösen"; onKlick: p.tu({do: "match", rk: zo.c.rk}, () => p.fertig(zo, "Zuordnung gelöst", true), zo) }
        Wort { width: parent.width; wrapMode: Text.Wrap; maximumLineCount: 4; color: Stil.matt; text: "Zurzeit erkannt als „" + zo.c.t + "“. Wähle den richtigen Eintrag, dann holt Plex Plakat und Angaben neu." + (zo.datei ? "\nDatei: " + zo.datei : "") }
        Row { width: parent.width; spacing: 8; Eingabe { id: zt; width: parent.width - 128; n: "magnify"; leer: "Titel"; onTippt: zw.restart(); onNimmt: zo.suche() } Eingabe { id: zj; width: 120; leer: "Jahr"; onTippt: zw.restart(); onNimmt: zo.suche() } }
        Timer { id: zw; interval: 500; onTriggered: zo.suche() }
        Item {
            width: parent.width; height: Math.max(180, Math.min(400, p.height - 400))
            ListView { id: zl; anchors.fill: parent; clip: true; interactive: false; model: zo.items || []; delegate: Eintrag { width: zl.width - 14; height: 68; t: modelData.t + (modelData.y ? " (" + modelData.y + ")" : ""); s: modelData.text; cover: modelData.th ? p.bild(modelData.th, 320) : ""; onKlick: p.tu({do: "match", rk: zo.c.rk, id: modelData.id, t: modelData.t}, () => p.fertig(zo, "Zugeordnet, Plex holt die Angaben", true), zo) } }
            Rolle { anchors.fill: zl; ziel: zl }
            Wort { visible: !zo.items || !zo.items.length; anchors.centerIn: parent; color: Stil.matt; text: !zo.items ? zo.fehler ? "" : "Wird gesucht …" : "Kein Treffer. Ändere Titel oder Jahr." }
        }
    }

    // ---------- Bearbeiten
    readonly property var reiter: [["main", "Allgemein", "text"], ["tags", "Schlagwörter", "tag-multiple"], ["poster", "Plakat", "image"], ["art", "Hintergrund", "panorama"], ["logo", "Logo", "format-title"], ["square", "Quadrat", "crop-square"], ["info", "Info", "information"], ["prefs", "Erweitert", "tune-variant"]]
    function bearbeite(c, tab) {
        frag("edit", {rk: c.rk}, r => {
            ed.c = c; ed.j = r; ed.ch = {fields: {}, tags: {}, locks: {}, prefs: {}, art: {}}; ed.pics = {}; ed.vor = {}; ed.neu = ed.sicher = false; ed.rev++;
            ed.tabs = reiter.filter(t => t[0] === "tags" ? r.tags.length : t[0] === "prefs" ? r.prefs.length : t[0] === "main" || t[0] === "info" || r.art.some(a => a[0] === t[0]));
            ed.tab = ""; ed.halt = ed.offen; ed.auf(); ed.zeig(ed.tabs.some(t => t[0] === tab) ? tab : "main");
        });
    }
    Blatt {
        id: ed
        property var c: ({kind: ""})
        property var j: ({t: "", fields: [], tags: [], prefs: [], info: [], files: [], art: []})
        property var ch: ({fields: {}, tags: {}, locks: {}, prefs: {}, art: {}})
        property var pics: ({})
        property var vor: ({})                      // Vorschläge für Schlagwörter
        property var tabs: []
        property string tab
        property int rev: 0
        property bool neu: false                    // schon ein Bild hochgeladen
        property bool sicher: false
        property bool warten: false
        readonly property bool etwas: (rev, Object.values(ch).some(o => Object.keys(o).length > 0))
        titel: j.t
        breit: 1060
        ja: "Speichern"
        geht: etwas && !warten
        onZu: { if (neu) p.haupt.frischAuf(); p.haupt.tasten(); }
        function offen() { if (!etwas || sicher) return false; sicher = true; fehler = "Noch nicht gespeichert. Noch einmal „Abbrechen“ verwirft die Änderungen."; return true; }
        function zeig(t) { tab = t; if (["poster", "art", "logo", "square"].includes(t) && !pics[t]) ladeBilder(t); if (t === "tags" && !Object.keys(vor).length) p.frag("filters", {sec: j.sec}, r => { const v = {}; for (const x of r.filters) v[x.k] = x.vals.map(y => y[1]); vor = v; }); }
        function ladeBilder(t) { p.frag("art", {rk: c.rk, what: t}, r => { pics[t] = r.items; rev++; }, ed); }
        function setze(art, k, v, alt) { if (v === alt) delete ch[art][k]; else ch[art][k] = v; sicher = false; fehler = ""; rev++; }
        function zu_(o) { rev; return o.k in ch.locks ? ch.locks[o.k] : o.k in ch.fields || o.k in ch.tags || !!o.lock; }
        function marken(o) { rev; return ch.tags[o.k] || o.v; }
        function marke(o, t) { const v = t.trim().replace(/,$/, ""), l = marken(o); if (v && !l.some(x => x.toLowerCase() === v.toLowerCase())) setzeMarken(o, l.concat([v])); }
        function setzeMarken(o, l) { if (l.join("\n") === o.v.join("\n")) delete ch.tags[o.k]; else ch.tags[o.k] = l; rev++; }
        function eigenes(o) { const t = tab; warten = true; fehler = ""; dienst.tu("x/plextu", Object.assign({do: "art", rk: c.rk, what: t}, o), (r, e) => { warten = false; if (e) return void (fehler = e); delete ch.art[t]; neu = true; ladeBilder(t); }); }
        function geaendert(t) { rev; return t === "main" ? Object.keys(ch.fields).length > 0 : t === "tags" ? Object.keys(ch.tags).length > 0 : t === "prefs" ? Object.keys(ch.prefs).length > 0 : t in ch.art; }
        onFertig: {
            warten = true;
            const ende = e => { warten = false; if (e) return void (fehler = e); p.fertig(ed, "Gespeichert"); };
            const bilder = l => l.length ? dienst.tu("x/plextu", {do: "art", rk: c.rk, what: l[0], id: ch.art[l[0]]}, (r, e) => { if (e) return ende(e); delete ch.art[l[0]]; rev++; bilder(l.slice(1)); }) : ende("");
            const rest = ["fields", "tags", "locks", "prefs"].some(k => Object.keys(ch[k]).length);
            if (!rest) return bilder(Object.keys(ch.art));
            dienst.tu("x/plextu", {do: "save", rk: c.rk, fields: ch.fields, tags: ch.tags, locks: ch.locks, prefs: ch.prefs}, (r, e) => { if (e) return ende(e); ch = {fields: {}, tags: {}, locks: {}, prefs: {}, art: ch.art}; rev++; bilder(Object.keys(ch.art)); });
        }
        links: Knopf { visible: ["movie", "show"].includes(ed.c.kind); hoch: 42; n: "movie-search-outline"; text: "Falsch erkannt?"; onKlick: { if (ed.etwas) return void (ed.fehler = "Speichere zuerst deine Änderungen."); const c = ed.c; ed.weg(); p.zuordnen(c); } }
        Row {
            width: parent.width; spacing: 18
            height: Math.max(240, Math.min(600, p.height - 220))
            Column {
                width: 190; spacing: 2
                Repeater {
                    model: ed.tabs
                    Rectangle { width: 190; height: 42; radius: 21; readonly property bool an: ed.tab === modelData[0]; color: an ? Qt.rgba(1, 1, 1, .17) : rm.containsMouse ? Qt.rgba(1, 1, 1, .08) : "transparent"; Bild { x: 14; anchors.verticalCenter: parent.verticalCenter; n: modelData[2]; gr: 20; farbe: parent.an ? Stil.akzent : Stil.ink } Wort { x: 46; height: 42; text: modelData[1]; font.weight: parent.an ? 700 : 400 } Rectangle { visible: ed.geaendert(modelData[0]); anchors { right: parent.right; rightMargin: 16; verticalCenter: parent.verticalCenter } width: 8; height: 8; radius: 4; color: Stil.akzent } MouseArea { id: rm; anchors.fill: parent; hoverEnabled: true; onClicked: ed.zeig(modelData[0]) } }
                }
            }
            Item {
                width: parent.width - 208; height: parent.height
                Loader { id: es; anchors.fill: parent; sourceComponent: !ed.visible || !ed.tab ? null : ({main: allgemein, tags: marken, info: angaben, prefs: erweitert})[ed.tab] || bilder }
                Rolle { anchors.fill: parent; ziel: es.item && es.item.rollt ? es.item.rollt : null }
                Rectangle { visible: ed.warten; anchors.fill: parent; radius: 18; color: Qt.rgba(.08, .09, .11, .6); Wort { anchors.centerIn: parent; text: "Wird übernommen …" } MouseArea { anchors.fill: parent } }
            }
        }
    }
    component Schloss: Knopf { property var o; readonly property bool zu: !!o && ed.zu_(o); visible: ed.j.kind !== "playlist"; leer: true; hoch: 38; n: zu ? "lock" : "lock-open-variant-outline"; zeichen: zu ? Stil.akzent : Stil.matt; onKlick: ed.setze("locks", o.k, !zu, o.k in ed.ch.fields || o.k in ed.ch.tags ? undefined : !!o.lock) }
    Component {
        id: allgemein
        Flickable {
            id: afl
            property Flickable rollt: afl
            interactive: false; clip: true; contentHeight: asp.height + 10
            Column {
                id: asp
                width: afl.width - 18; spacing: 12
                Repeater {
                    model: ed.j.fields
                    Column {
                        width: asp.width; spacing: 5
                        readonly property bool lang: modelData.k === "summary"
                        readonly property string jetzt: modelData.k in ed.ch.fields ? ed.ch.fields[modelData.k] : modelData.v
                        Wort { text: modelData.t + (modelData.k === "originallyAvailableAt" ? " (Jahr-Monat-Tag)" : ""); font.pixelSize: 13; color: Stil.matt }
                        Row {
                            spacing: 6
                            Eingabe { visible: !parent.parent.lang; width: asp.width - 46; Component.onCompleted: text = parent.parent.jetzt; onTippt: t => ed.setze("fields", modelData.k, t, modelData.v); onNimmt: ed.nimm() }
                            Rectangle {
                                visible: parent.parent.lang
                                width: asp.width - 46; height: Math.max(130, te.implicitHeight + 24); radius: 20; color: Stil.knopf; border.width: 2; border.color: te.activeFocus ? Stil.akzent : "transparent"
                                TextEdit { id: te; anchors { fill: parent; margins: 14 } color: Stil.ink; font.pixelSize: 15; wrapMode: TextEdit.Wrap; selectByMouse: true; selectionColor: Stil.akzent; property bool da: false; Component.onCompleted: { text = parent.parent.parent.jetzt; da = true; } onTextChanged: if (da && parent.parent.parent.lang) ed.setze("fields", modelData.k, text, modelData.v) }
                            }
                            Schloss { o: modelData }
                        }
                    }
                }
                Wort { visible: ed.j.kind !== "playlist"; width: parent.width; wrapMode: Text.Wrap; maximumLineCount: 3; color: Stil.matt; font.pixelSize: 13; text: "Geschlossenes Schloss: Plex überschreibt diese Angabe beim Aktualisieren nicht." }
            }
        }
    }
    Component {
        id: marken
        Flickable {
            id: mfl
            property Flickable rollt: mfl
            interactive: false; clip: true; contentHeight: msp.height + 10
            Column {
                id: msp
                width: mfl.width - 18; spacing: 18
                Repeater {
                    model: ed.j.tags
                    Column {
                        id: mt
                        readonly property var o: modelData
                        width: msp.width; spacing: 8
                        Row { spacing: 4; Wort { height: 38; text: mt.o.t; font.weight: 700; font.pixelSize: 16 } Schloss { o: mt.o } }
                        Flow {
                            width: parent.width; spacing: 7
                            Repeater { model: ed.marken(mt.o); Rectangle { height: 36; width: mw.implicitWidth + 50; radius: 18; color: Stil.knopf; Wort { id: mw; x: 15; height: 36; text: modelData; font.pixelSize: 14 } Knopf { anchors { right: parent.right; rightMargin: 4; verticalCenter: parent.verticalCenter } leer: true; hoch: 28; n: "close"; onKlick: ed.setzeMarken(mt.o, ed.marken(mt.o).filter((x, i) => i !== index)) } } }
                            Eingabe { id: mi; width: 190; height: 36; leer: "Hinzufügen"; property string t; onTippt: x => { if (x.endsWith(",")) { ed.marke(mt.o, x); text = t = ""; } else t = x; } onNimmt: { ed.marke(mt.o, text); text = t = ""; } }
                        }
                        Flow { width: parent.width; spacing: 6; Repeater { model: mi.t.length ? (ed.vor[mt.o.k] || []).filter(x => x.toLowerCase().includes(mi.t.toLowerCase()) && !ed.marken(mt.o).includes(x)).slice(0, 8) : []; Knopf { hoch: 32; leer: true; n: "plus"; text: modelData; onKlick: { ed.marke(mt.o, modelData); mi.text = mi.t = ""; } } } }
                    }
                }
            }
        }
    }
    Component {
        id: angaben
        Flickable {
            id: ifl
            property Flickable rollt: ifl
            interactive: false; clip: true; contentHeight: isp.height + 10
            Column { id: isp; width: ifl.width - 18; spacing: 14; Repeater { model: ed.j.info.map(x => [x[0], typeof x[1] === "number" ? new Date(x[1] * 1000).toLocaleString(Qt.locale("de_DE"), "d. MMMM yyyy, HH:mm") : x[1]]).concat(ed.j.files.map(f => ["Datei, " + (f.size / 1e9).toFixed(f.size < 1e10 ? 1 : 0).replace(".", ",") + " GB", f.f])); Column { width: isp.width; spacing: 2; Wort { text: modelData[0]; font.pixelSize: 13; color: Stil.matt } TextEdit { width: parent.width; readOnly: true; selectByMouse: true; selectionColor: Stil.akzent; wrapMode: TextEdit.WrapAnywhere; color: Stil.ink; font.pixelSize: 15; text: modelData[1] } } } }
        }
    }
    Component {
        id: erweitert
        Flickable {
            id: pfl
            property Flickable rollt: pfl
            interactive: false; clip: true; contentHeight: psp.height + 10
            Column {
                id: psp
                width: pfl.width - 18; spacing: 14
                Repeater {
                    model: ed.j.prefs
                    Column {
                        id: pz
                        readonly property var o: modelData
                        readonly property string jetzt: (ed.rev, o.k in ed.ch.prefs ? ed.ch.prefs[o.k] : o.v)
                        width: psp.width; spacing: 5
                        Wort { width: parent.width; text: pz.o.t; font.weight: 600 }
                        Wort { visible: !!text; width: parent.width; text: pz.o.s; wrapMode: Text.Wrap; maximumLineCount: 3; font.pixelSize: 13; color: Stil.matt }
                        Knopf { id: pk; n: "chevron-down"; text: (pz.o.vals.find(v => v[0] === pz.jetzt) || ["", pz.jetzt])[1]; onKlick: { const q = pk.mapToItem(null, 0, 42); p.haupt.menue.zeig(q.x, q.y, pz.o.vals.map(v => ({t: v[1], an: v[0] === pz.jetzt, f: () => ed.setze("prefs", pz.o.k, v[0], pz.o.v)}))); } }
                    }
                }
            }
        }
    }
    Component {
        id: bilder
        Item {
            id: bi
            property alias rollt: bg
            readonly property string was: ed.tab
            readonly property var l: (ed.rev, ed.pics[was])
            readonly property real breit: ({poster: 148, art: 262, logo: 220, square: 160})[was] || 148
            readonly property real hoehe: ({poster: 1.5, art: .5625, logo: .5, square: 1})[was] || 1.5
            Row {
                spacing: 8
                Knopf { hoch: 40; n: "upload"; text: "Bild wählen"; onKlick: dienst.waehle({art: "oeffnen", titel: "Bild wählen", ja: "Übernehmen", app: "raidpool-medien", filter: [{name: "Bilder", muster: ["*.jpg", "*.jpeg", "*.png", "*.webp"]}]}, l => l.length && ed.eigenes({datei: l[0]})) }
                Knopf { hoch: 40; n: "link-variant"; text: "Adresse eingeben"; onKlick: p.haupt.frage.frage({t: "Bild aus dem Internet", s: "Adresse des Bildes, sie beginnt mit https://", feld: "", ja: "Übernehmen", f: u => ed.eigenes({url: u})}) }
                Wort { height: 40; text: "oder ein Bild hierher ziehen"; color: Stil.matt; font.pixelSize: 13 }
            }
            GridView {
                id: bg
                anchors { fill: parent; topMargin: 54 }
                clip: true; interactive: false
                cellWidth: Math.floor((width - 14) / Math.max(1, Math.round(width / (bi.breit + 12)))); cellHeight: (cellWidth - 12) * bi.hoehe + 14
                model: bi.l || []
                delegate: Item {
                    width: bg.cellWidth; height: bg.cellHeight
                    readonly property bool an: (ed.rev, ed.ch.art[bi.was] ? ed.ch.art[bi.was] === modelData.id : modelData.on)
                    Rectangle { width: parent.width - 12; height: parent.height - 14; radius: 14; color: Stil.flaeche }
                    Rundbild { visible: bi.was !== "logo"; width: parent.width - 12; height: parent.height - 14; radius: 14; quelle: visible ? p.bild(modelData.th, bi.was === "art" ? 640 : 320) : ""; ersatz: "image" }
                    Image { visible: bi.was === "logo"; x: 10; y: 10; width: parent.width - 32; height: parent.height - 34; fillMode: Image.PreserveAspectFit; asynchronous: true; source: visible ? p.bild(modelData.th, 640) : "" }
                    Rectangle { width: parent.width - 12; height: parent.height - 14; radius: 14; color: bm.containsMouse ? Qt.rgba(1, 1, 1, .08) : "transparent"; border.width: 3; border.color: parent.an ? Stil.akzent : "transparent" }
                    Rectangle { visible: parent.an; x: parent.width - 48; y: 8; width: 28; height: 28; radius: 14; color: Stil.akzent; Bild { anchors.centerIn: parent; n: "check"; gr: 20; farbe: Stil.aufAkzent } }
                    Rectangle { readonly property string von: ({local: "Datei", upload: "Eigenes"})[modelData.by] || (/themoviedb/.test(modelData.by) ? "TMDB" : /fanart/.test(modelData.by) ? "fanart.tv" : /tvdb/.test(modelData.by) ? "TVDB" : ""); visible: !!von; x: 8; y: parent.height - 44; height: 22; width: vw.implicitWidth + 16; radius: 11; color: Qt.rgba(0, 0, 0, .65); Wort { id: vw; x: 8; height: 22; text: parent.von; font.pixelSize: 12 } }
                    MouseArea { id: bm; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: modelData.on ? ed.setze("art", bi.was, "", "") : ed.setze("art", bi.was, modelData.id, "") }
                }
            }
            Wort { visible: !bi.l || !bi.l.length; anchors.centerIn: parent; color: Stil.matt; horizontalAlignment: Text.AlignHCenter; text: !bi.l ? ed.fehler ? "" : "Wird geladen …" : "Plex kennt hier noch kein Bild.\nNimm ein eigenes." }
            DropArea {
                id: dr
                anchors.fill: parent
                onDropped: d => { const u = d.hasUrls ? d.urls[0].toString() : (d.text || "").trim(); if (/^file:/.test(u)) ed.eigenes({datei: decodeURIComponent(u.replace(/^file:\/\//, ""))}); else if (/^https?:/.test(u)) ed.eigenes({url: u}); d.accept(Qt.CopyAction); }
                Rectangle { visible: dr.containsDrag; anchors.fill: parent; radius: 18; color: Qt.rgba(.42, .75, .94, .14); border.width: 2; border.color: Stil.akzent; Wort { anchors.centerIn: parent; text: "Hier ablegen"; font.pixelSize: 20; font.weight: 700 } }
            }
        }
    }

    // ---------- Seitenleiste: Reihenfolge und Sichtbarkeit
    function anpassen() { an.auf(); }
    Blatt {
        id: an
        titel: "Seitenleiste anpassen"; ja: "Fertig"; nein: "Zurücksetzen"
        property bool zurueck: false
        function weg() { if (!zurueck) p.haupt.setzeLeiste({order: [], hide: []}); zurueck = false; visible = false; p.haupt.leisteFertig(); p.haupt.tasten(); }
        onFertig: { zurueck = true; weg(); }
        Wort { width: parent.width; wrapMode: Text.Wrap; maximumLineCount: 4; color: Stil.matt; text: "Zieh die Einträge in deine Reihenfolge. Ausgeblendete Mediatheken fehlen auch auf der Startseite und bei den Sammlungen, über die Suche findest du sie weiterhin." }
        Item {
            id: al
            width: parent.width; height: Math.min(p.haupt.leisteAlle.length * 50, p.height - 290)
            property int zieht: -1
            property int ziel: -1
            Flickable {
                id: afk
                anchors.fill: parent; interactive: false; clip: true; contentHeight: p.haupt.leisteAlle.length * 50
                Repeater {
                    model: p.haupt.leisteAlle
                    Rectangle {
                        id: az
                        readonly property bool weg: p.haupt.verborgen(modelData.k)
                        readonly property bool dran: al.zieht === index
                        readonly property int platz: al.zieht < 0 || dran ? index : index > al.zieht && index <= al.ziel ? index - 1 : index < al.zieht && index >= al.ziel ? index + 1 : index
                        width: al.width - 14; height: 46; radius: 23; z: dran ? 2 : 0
                        color: dran ? Qt.rgba(.25, .28, .34, 1) : Stil.flaeche
                        opacity: weg && !dran ? .5 : 1
                        y: dran ? Math.max(0, Math.min(afk.contentHeight - 50, am.ab + am.weit)) : platz * 50
                        Behavior on y { enabled: !az.dran && al.zieht >= 0; NumberAnimation { duration: Stil.kurz; easing.type: Easing.OutQuad } }
                        Bild { x: 14; anchors.verticalCenter: parent.verticalCenter; n: "drag"; gr: 22; farbe: Stil.matt }
                        Bild { x: 48; anchors.verticalCenter: parent.verticalCenter; n: modelData.n; gr: 21; farbe: "#ffb13d" }
                        Wort { x: 82; width: parent.width - 140; height: 46; text: modelData.t; font.weight: 600 }
                        MouseArea { id: am; property real ab; property real y0; property real weit: 0; anchors { fill: parent; rightMargin: 56 } preventStealing: true; cursorShape: Qt.SizeVerCursor; onPressed: e => { ab = index * 50; y0 = mapToItem(al, e.x, e.y).y; weit = 0; al.ziel = index; al.zieht = index; } onPositionChanged: e => { if (!pressed) return; weit = mapToItem(al, e.x, e.y).y - y0; al.ziel = Math.max(0, Math.min(p.haupt.leisteAlle.length - 1, Math.round((ab + weit) / 50))); } onReleased: { const von = al.zieht, nach = al.ziel; al.zieht = al.ziel = -1; if (von === nach || von < 0) return; const l = p.haupt.leisteAlle.map(x => x.k); l.splice(nach, 0, l.splice(von, 1)[0]); p.haupt.setzeLeiste({order: l}); } onCanceled: al.zieht = al.ziel = -1 }
                        Knopf { anchors { right: parent.right; rightMargin: 6; verticalCenter: parent.verticalCenter } leer: true; hoch: 36; n: az.weg ? "eye-off-outline" : "eye-outline"; onKlick: p.haupt.verbirg(modelData.k, !az.weg) }
                    }
                }
            }
            Rolle { anchors.fill: afk; ziel: afk }
        }
    }

    // ---------- Administrator: Profile aus Plex Home den Benutzern zuordnen
    function leute() { lt.d = null; lt.auf(); lt.lade(); }
    Blatt {
        id: lt
        property var d: null
        titel: "Benutzer zuordnen"; breit: 600; ja: ""; nein: "Schließen"
        onZu: p.haupt.frischAuf()
        function lade() { p.frag("people", {}, r => d = r, lt); }
        function gib(u, h, pin) { p.tu({do: "link", link: {do: "assign", user: u.id, home: h ? h.id : "", pin: pin || ""}}, () => { p.haupt.sag(h ? u.name + " ist mit „" + h.name + "“ verbunden" : u.name + " ist getrennt"); lade(); }, lt); }
        Wort { width: parent.width; wrapMode: Text.Wrap; maximumLineCount: 5; color: Stil.matt; text: "Wähle für jeden Benutzer von Home Assistant sein Profil aus Plex Home. Er ist dann ohne Anmeldung verbunden. Was ein Profil sehen darf, stellst du in Plex ein." }
        Item {
            width: parent.width; height: Math.min(Math.max(1, (lt.d || {users: []}).users.length) * 60, p.height - 330)
            ListView {
                id: ll
                anchors.fill: parent; clip: true; interactive: false; model: lt.d ? lt.d.users : []
                delegate: Item {
                    id: lz
                    readonly property var u: modelData
                    width: ll.width - 14; height: 60
                    Bild { x: 4; anchors.verticalCenter: parent.verticalCenter; n: "account-circle"; gr: 36; farbe: Stil.matt }
                    Column { x: 54; anchors.verticalCenter: parent.verticalCenter; Wort { text: lz.u.name; font.weight: 600 } Wort { text: lz.u.plex ? "Plex: " + lz.u.plex : "Noch nicht verbunden"; font.pixelSize: 13; color: Stil.matt } }
                    Knopf { id: lk; anchors { right: parent.right; verticalCenter: parent.verticalCenter } text: lz.u.plex ? "Ändern" : "Zuordnen"; onKlick: { const q = lk.mapToItem(null, 0, 42), u = lz.u; p.haupt.menue.zeig(q.x, q.y, lt.d.home.map(h => ({t: h.name + (h.own ? " (Konto des Servers)" : ""), n: h.pin && !h.own ? "account-lock" : "account", f: () => h.pin && !h.own ? p.haupt.frage.frage({t: "PIN für „" + h.name + "“", s: "Die vier Ziffern, die dieses Profil in Plex schützen.", feld: "", geheim: true, ja: "Verbinden", f: x => lt.gib(u, h, x)}) : lt.gib(u, h)})).concat(u.plex ? [{hr: 1}, {t: "Verbindung trennen", n: "close", f: () => lt.gib(u, null)}] : [])); } }
                }
            }
            Rolle { anchors.fill: ll; ziel: ll }
        }
        Wort { visible: !!text; width: parent.width; wrapMode: Text.Wrap; maximumLineCount: 4; font.pixelSize: 13; color: Stil.matt; text: !lt.d ? lt.fehler ? "" : "Wird geladen …" : lt.d.error ? "Die Profile aus Plex Home sind nicht abrufbar: " + lt.d.error : lt.d.home.length < 2 ? "In Plex Home gibt es noch keine weiteren Profile. Du legst sie in Plex unter „Benutzer & Freigabe“ an, oder jeder meldet sich mit seinem eigenen Plex-Konto an." : "" }
    }

    /** Administrator: Noten von IMDb. Die Bedingungen bestätigt er selbst. */
    function imdb() {
        frag("imdb", {}, s => {
            if (s.on) return haupt.frage.frage({t: "IMDb-Bewertungen abschalten?", s: (s.since ? "Stand " + new Date(s.since * 1000).toLocaleDateString(Qt.locale("de_DE"), "d. MMMM yyyy") + ". " : s.busy ? "Sie werden gerade geladen. " : s.error ? s.error + ". " : "") + "Beim Abschalten löscht der Server das Datenpaket.", ja: "Abschalten", rot: true, f: () => tu({do: "imdb", on: false}, () => haupt.sag("IMDb-Bewertungen sind aus"))});
            haupt.frage.frage({t: "IMDb-Bewertungen laden?", s: "Der Server lädt einmal pro Woche das offizielle Datenpaket von IMDb (Noten und Stimmen). IMDb erlaubt das nur für private, nicht kommerzielle Nutzung. Die Bedingungen stehen auf developer.imdb.com/non-commercial-datasets.", ja: "Einverstanden, laden", f: () => tu({do: "imdb", on: true}, () => haupt.sag("Die Bewertungen werden geladen, das dauert ein paar Minuten"))});
        });
    }
}
