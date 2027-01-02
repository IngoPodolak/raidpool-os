import QtQuick
import QtQuick.Window
import RAIDPool 1.0
import "."

// YouTube: Stöbern, Abos, Suche, Warteschlange und Verlauf als eigenes Programm. Das Bild zeigt der offizielle Player (Tube.qml)
Programm {
    id: w
    merkname: "youtube"
    zeichen: "youtube"
    farbe: "#ff6a5f"
    kopf: "YouTube"
    title: laeuft ? b.name + " – YouTube" : "YouTube"
    unter: schau && laeuft ? tube.titel || b.name : blick.q ? "Suche nach „" + blick.q + "“" : blick.n || (punkte.find(p => p.id === blick.p) || {}).t || ""
    ort: schau ? "" : blick.p === "chan" ? "chan:" + blick.ref : blick.p
    zu: fuellt || voll
    readonly property bool laeuft: !!tube.quelle
    readonly property bool voll: visibility === Window.FullScreen
    property bool fuellt: false                     // das Video füllt das Fenster
    property bool schau: false                      // große Ansicht mit Video, sonst läuft es klein unten rechts weiter
    property var blick: ({p: "home", ref: "", n: "", q: ""})
    property var zurueck_: []
    property var d: null
    property string fehler
    property bool laedt: false
    property var kanaele: []
    property var ich: null
    property var ys: ({spot: {sponsor: "auto", selfpromo: "mark", interaction: "off", intro: "off", outro: "off", preview: "off"}})
    property var stellen: []
    property var kapitel: []
    property var info: null                         // {text, n, likes, talks, at, c, by}
    // ---------- Kommentare: erst laden, wenn jemand bis dorthin rollt
    property var reden: []
    property string redenMehr
    property string redenFehler
    property string redenArt: "relevance"
    property bool redenLaedt: false
    property bool redenDa: false
    property bool redenFragt: false                 // YouTube verlangt dafür einmal eine weitere Zustimmung
    property bool redenIch: false
    function gespraechNeu() { reden = []; redenMehr = redenFehler = ""; redenDa = redenLaedt = redenFragt = false; }
    function holeReden(mehr) {
        if (redenLaedt || !tube.quelle) return;
        const v = tube.quelle, art = redenArt;
        redenLaedt = true; redenFehler = "";
        dienst.frage("os/mit/tube/talk", {v, sort: art, page: mehr ? redenMehr : ""}, (r, e) => {
            if (v !== tube.quelle || art !== redenArt) return;
            redenLaedt = false; redenDa = true;
            if (e) return void (redenFehler = e);
            redenFragt = !!r.ask; redenIch = !!r.me;
            reden = mehr ? reden.concat(r.items) : r.items || []; redenMehr = r.next || "";
        });
    }
    function redenSort(a) { if (a === redenArt) return; redenArt = a; redenLaedt = false; reden = []; redenDa = false; holeReden(); }
    function schreibe(text, zu, f) { dienst.tu("os/mit/tube/talk", zu ? {v: tube.quelle, parent: zu, text} : {v: tube.quelle, text}, (r, e) => { if (e) return sag(e); if (r.ask) return zustimmen(); sag("Veröffentlicht"); f(r.item); }); }
    function zustimmen() {
        if (!ich) return dienst.tu("x/bereich", {key: "settings", arg: {web: 1, tab: "google"}});
        dienst.frage("os/mit/google/login", {ask: 1, talk: 1}, (r, e) => { if (e) return sag(e); Qt.openUrlExternally(r.url); sag("Weiter im Browser. Danach geht es hier von selbst weiter"); zusage.n = 0; zusage.restart(); });
    }
    Timer { id: zusage; property int n: 0; interval: 3000; repeat: true; onTriggered: { if (++n > 200) return stop(); dienst.frage("os/mit/google", {}, (r, e) => { if (!e && r.talk && running) { stop(); w.gespraechNeu(); w.holeReden(); } }); } }
    function adressen(t) { return t.replace(/&/g, "&amp;").replace(/</g, "&lt;").replace(/>/g, "&gt;").replace(/https?:\/\/[^\s<]+[^\s<.,;:!?)]/g, u => "<a href=\"" + u.replace(/"/g, "%22") + "\">" + u + "</a>").replace(/(^|[\s(>])((?:\d{1,2}:)?\d{1,2}:\d\d)(?![\d:])/g, (m, a, z) => a + "<a href=\"zeit:" + z.split(":").reduce((x, y) => x * 60 + +y, 0) + "\">" + z + "</a>").replace(/\n/g, "<br>"); }
    function verweis(u) { const m = /^zeit:(\d+)$/.exec(u); if (m) { tube.pos = +m[1]; rk.geh(0); return; } const v = kennung(u); v ? finde(u) : Qt.openUrlExternally(u); }
    property var nicht: ({})                        // diese Stellen will der Benutzer sehen
    property var weg: null                          // gerade übersprungen: {g, zurueck}
    readonly property var akt: b.stelle >= 0 && b.liste[b.stelle] ? b.liste[b.stelle].x : null
    readonly property var arten: ({sponsor: ["Werbung", "#ffd000"], selfpromo: ["Eigenwerbung", "#ff9d3c"], interaction: ["Aufruf zum Abonnieren", "#c77dff"], intro: ["Vorspann", "#3fd0e0"], outro: ["Abspann", "#5a8dff"], preview: ["Vorschau oder Rückblick", "#6fd98f"]})
    readonly property var gelten: stellen.filter(g => (ys.spot[g.k] || "off") !== "off" && (!g.d || !tube.dauer || Math.abs(g.d - tube.dauer) < 3))
    readonly property var nahe: laeuft ? gelten.find(g => tube.pos >= g.a && tube.pos < g.b) : undefined
    punkte: [{id: "home", t: "Start", n: "home-variant-outline"}, {id: "shorts", t: "Shorts", n: "cellphone-play"}, {id: "subs", t: "Abos", n: "youtube-subscription"}, {id: "queue", t: "Warteschlange" + (b.schlange.length ? "  ·  " + b.schlange.length : ""), n: "tray-full"}, {id: "lists", t: "Playlists", n: "playlist-play"}, {id: "liked", t: "Mag ich", n: "thumb-up"}, {id: "hist", t: "Verlauf", n: "history"}]
        .concat(kanaele.length ? [{kopf: "Abos"}] : []).concat(kanaele.map(c => ({id: "chan:" + c.c, t: c.n, bild: c.th})))
        .concat([{kopf: "Konto"}, {id: "konto", t: ich || "Mit Google anmelden", n: ich ? "account" : "google"}, {id: "premium", t: tube.konto ? "Premium gilt hier" : "Premium nutzen", n: "youtube"}])
    onGehe: id => {
        if (id === "konto") return dienst.tu("x/bereich", {key: "settings", arg: {web: 1, tab: "google"}});
        if (id === "premium") return premium();
        const c = id.startsWith("chan:") ? kanaele.find(x => "chan:" + x.c === id) : null;
        geh(c ? {p: "chan", ref: c.c, n: c.n} : {p: id});
    }
    Component.onCompleted: {
        try { const x = JSON.parse(dienst.einstellung("youtube", "{}")); ys = Object.assign({}, ys, x, {spot: Object.assign({}, ys.spot, x.spot)}); } catch (e) {}
        rueste = true; tube.ton = ys.ton === undefined ? 100 : ys.ton; tube.stumm = !!ys.stumm; tube.cc = ys.cc || "off"; tube.tempo = ys.tempo || 1; rueste = false;
        const m = /^(?:rp:)?([vq]):(.+)$/.exec(decodeURIComponent(start || ""));
        if (m && m[1] === "q") { suche.text = m[2]; blick = {p: "home", ref: "", n: "", q: m[2]}; }
        lade(); holeSchlange();
        if (m && m[1] === "v") finde(m[2]);
    }
    Connections { target: dienst; function onStand() { if (dienst.da && !w.d && !w.laedt) { w.lade(); w.holeSchlange(); } } }
    onClosing: { gesehen(true); tube.halt(); }
    property bool rueste: true
    function merke(x) { ys = Object.assign({}, ys, x); dienst.stelle("youtube", JSON.stringify(ys)); }
    Connections { target: tube; function onTonChanged() { w.rueste || w.merke({ton: tube.ton}); } function onStummChanged() { w.rueste || w.merke({stumm: tube.stumm}); } function onCcChanged() { w.rueste || w.merke({cc: tube.cc}); } function onTempoChanged() { w.rueste || w.merke({tempo: tube.tempo}); } }

    function probe() { rk.geh(260, true); }         // für Tests
    function lade_(x, ab) { tube.lade(x.v, ab); }

    // ---------- Seiten
    function geh(x) { if (!schau || blick !== x) zurueck_ = zurueck_.concat([{blick, schau, y: rolle.ziel.contentY}]).slice(-60); schau = false; fuellt = false; blick = Object.assign({p: "home", ref: "", n: "", q: ""}, x); if (!blick.q) suche.weg(); d = null; rolle.geh(0, true); lade(); }
    function rueck() { if (voll) return ausVoll(); if (fuellt) { fuellt = false; return; } if (schau && laeuft) { schau = false; return; } const z = zurueck_.slice(), x = z.pop(); if (!x) return; zurueck_ = z; schau = x.schau && laeuft; if (blick !== x.blick) { blick = x.blick; d = null; lade(x.y); } }
    property int turn: 0
    function lade(y, frisch) {
        if (!dienst.da) return;
        const n = ++turn, q = blick.q ? {p: "search", q: blick.q} : {p: blick.p, id: blick.ref};
        if (frisch) q.new = 1;
        fehler = "";
        if (blick.p === "queue" && !blick.q) { laedt = false; d = {items: []}; return; }
        laedt = true;
        if (!frisch && !blick.q && !d) dienst.frage("os/mit/tube", Object.assign({alt: 1}, q), (r, e) => { if (n !== turn || !laedt || e || r.leer) return; d = r; ich = r.me || null; if (r.channels) kanaele = r.channels; if (y) Qt.callLater(() => rolle.geh(y, true)); });   // sofort zeigen, was zuletzt da war
        dienst.frage("os/mit/tube", q, (r, e) => {
            if (n !== turn) return;
            laedt = false;
            if (!e && d && JSON.stringify(d) === JSON.stringify(r)) return;
            if (e) { fehler = e; spaeter.restart(); return; }
            d = r; ich = r.me || null;
            if (r.channels) kanaele = r.channels; else if (ich && !kanaele.length) dienst.frage("os/mit/tube", {p: "subs"}, (x, f) => { if (!f) kanaele = x.channels || []; });
            if (y) Qt.callLater(() => rolle.geh(y, true));
        });
    }
    Timer { id: spaeter; interval: 4000; onTriggered: if (w.fehler && !w.d) w.lade() }
    function kennung(t) { const m = /(?:youtube(?:-nocookie)?\.com\/(?:watch\?(?:[^#]*&)?v=|shorts\/|live\/|embed\/|v\/)|youtu\.be\/)([\w-]{11})/.exec(t); return m ? m[1] : /^[\w-]{11}$/.test(t) && /[\d_-]/.test(t) && /[A-Z]/.test(t) ? t : ""; }
    function finde(t) { const v = kennung(t); if (!v) return geh({q: t}); const m = /[?&#](?:t|start)=(?:(\d+)h)?(?:(\d+)m)?(\d+)?s?/.exec(t); suche.weg(); spiele({v, t: "", by: "", pos: m ? (+m[1] || 0) * 3600 + (+m[2] || 0) * 60 + (+m[3] || 0) : 0, s: 1e9}); }

    // ---------- Abspielen
    function film(x) { return {name: x.t || "Video", pfad: x.v, ab: x.pos && x.pos < (x.s || 0) * .92 ? x.pos : 0, x}; }
    function spiele(x, l) {
        gesehen(true);
        const reihe = l && (x.short || blick.p === "list" && !blick.q) ? l : [x], i = Math.max(0, reihe.findIndex(y => y.v === x.v));
        if (!schau) zurueck_ = zurueck_.concat([{blick, schau: false, y: rolle.ziel.contentY}]).slice(-60);
        schau = true;
        b.oeffne(reihe.map(film), i);
        tasten();
    }
    function gleich(x) { b.reihe([film(x)], true); }
    function spaeterSehen(x) { b.reihe([film(x)], false); }
    property string zuletzt
    property real zuletztPos: -99
    function gesehen(sofort) {
        const v = tube.quelle, p = Math.round(tube.pos);
        if (!v || p < 3 || !tube.gesehen || (!sofort && v === zuletzt && Math.abs(p - zuletztPos) < 15)) return;
        zuletzt = v; zuletztPos = p;
        dienst.tu("os/mit/tube/seen", {v, t: tube.titel || b.name, by: tube.von, s: Math.round(tube.dauer), pos: p}, () => {});
    }
    Timer { interval: 5000; repeat: true; running: w.laeuft && !tube.pause; onTriggered: w.gesehen(false) }
    Connections {
        target: tube
        function onQuelleChanged() {
            w.stellen = []; w.kapitel = []; w.info = null; w.nicht = {}; rk.geh(0, true); w.gespraechNeu(); w.weg = null;
            const v = tube.quelle;
            if (!v) { w.schau = false; w.fuellt = false; return; }
            dienst.frage("os/mit/tube/spots", {v}, (r, e) => { if (e || tube.quelle !== v) return; w.stellen = r.spots || []; w.kapitel = r.chapters || []; w.info = r.info || null; });
        }
        function onPosChanged() {
            const g = w.nahe;
            if (g && !tube.pause && !w.weg && w.ys.spot[g.k] === "auto" && !w.nicht[g.a] && g.b - tube.pos > .6) { w.weg = {g, zurueck: tube.pos}; wegT.restart(); Qt.callLater(() => { tube.pos = tube.dauer ? Math.min(g.b, tube.dauer) : g.b; }); }
        }
        function onGesperrt(code) { if (b.schlange.length) b.weiter(1); }
        function onAngemeldet() { w.sag("YouTube ist angemeldet"); }
        function onOeffne(a) { const v = w.kennung(a); v ? w.finde(a) : Qt.openUrlExternally(a); }
    }
    Timer { id: wegT; interval: 6000; onTriggered: w.weg = null }
    // Warteschlange: liegt beim Benutzer auf dem Server und gilt auch auf der Startseite
    property string stand_: ""
    function holeSchlange() { dienst.frage("os/mit/tube/queue", {}, (r, e) => { if (e) return; stand_ = JSON.stringify((r.items || []).map(x => x.v)); b.schlange = (r.items || []).map(film); }); }
    Connections { target: b; function onSchlangeChanged() { schickT.restart(); } }
    Timer { id: schickT; interval: 600; onTriggered: { const l = b.schlange.map(x => x.x), k = JSON.stringify(l.map(x => x.v)); if (k === w.stand_) return; w.stand_ = k; dienst.tu("os/mit/tube/queue", {items: l}, (r, e) => { if (e) w.sag(e); }); } }

    function premium() {
        if (tube.konto) return frage.frage({t: "Player abmelden?", s: "Videos laufen dann ohne dein Premium.", ja: "Abmelden", f: () => tube.abmelden()});
        frage.frage({t: "Premium auch hier nutzen", s: "Melde dich dafür einmal im Fenster von Google an. Dein Passwort sieht nur Google. Danach laufen Videos hier ohne Werbung und starten meist schneller.", ja: "Anmelden", f: () => tube.anmelden()});
    }
    function inPlaylist(x, px, py) { dienst.frage("os/mit/tube", {p: "lists"}, (r, e) => { if (e) return sag(e); menue.zeig(px, py, (r.lists || []).map(l => ({t: l.t, n: l.id === "later" ? "clock-outline" : "playlist-play", f: () => inListe(x, {list: l.id})})).concat(r.me ? [{hr: 1}, {t: "Neue Playlist …", n: "plus", f: () => frage.frage({t: "Neue Playlist", feld: "", ja: "Anlegen", f: name => inListe(x, {name})})}] : [])); }); }
    function inListe(x, o) { dienst.tu("os/mit/tube/list", Object.assign({v: x.v, t: x.t, by: x.by, s: x.s}, o), (r, e) => sag(e || r.text)); }
    function karteMenue(x, px, py) { menue.zeig(px, py, [{t: "Abspielen", n: "play", f: () => spiele(x, d && d.items)}, {t: "Als Nächstes", n: "playlist-play", f: () => gleich(x)}, {t: "In die Warteschlange", n: "playlist-plus", f: () => spaeterSehen(x)}, {t: "In Playlist …", n: "star-outline", f: () => inPlaylist(x, px, py)}, x.c && {t: "Kanal öffnen", n: "account", f: () => geh({p: "chan", ref: x.c, n: x.by})}, {hr: 1}, {t: "Link kopieren", n: "content-copy", f: () => { dienst.text("https://youtu.be/" + x.v); sag("Link kopiert"); }}, {t: "Bei YouTube öffnen", n: "open-in-new", f: () => Qt.openUrlExternally("https://www.youtube.com/watch?v=" + x.v)}, blick.p === "hist" && {t: "Aus dem Verlauf entfernen", n: "trash-can-outline", rot: true, f: () => dienst.tu("os/mit/tube/seen", {drop: x.v}, () => lade(rolle.ziel.contentY))}, blick.p === "list" && blick.ref === "later" && {t: "Aus „Später ansehen“ entfernen", n: "trash-can-outline", rot: true, f: () => dienst.tu("os/mit/tube/list", {drop: x.v}, () => lade(rolle.ziel.contentY))}].filter(Boolean)); }
    function laenge(x) { if (x.live) return "Live"; if (!x.s) return ""; const h = Math.floor(x.s / 3600), m = Math.floor(x.s / 60) % 60, z = String(x.s % 60).padStart(2, "0"); return (h ? h + ":" + String(m).padStart(2, "0") : m) + ":" + z; }
    function viele(n) { return (n >= 1e6 ? (n / 1e6).toFixed(1).replace(".", ",").replace(",0", "") + " Mio." : n >= 1e4 ? Math.round(n / 1e3) + " Tsd." : n.toLocaleString(Qt.locale("de_DE"), "f", 0)) + " Aufrufe"; }
    function her(t) { const s = (Date.now() - t) / 1000, f = (n, e, m) => "vor " + n + " " + (n === 1 ? e : m); return s < 3600 ? f(Math.max(1, Math.round(s / 60)), "Minute", "Minuten") : s < 86400 ? f(Math.round(s / 3600), "Stunde", "Stunden") : s < 604800 ? f(Math.round(s / 86400), "Tag", "Tagen") : s < 2629800 ? f(Math.round(s / 604800), "Woche", "Wochen") : s < 31557600 ? f(Math.round(s / 2629800), "Monat", "Monaten") : f(Math.floor(s / 31557600), "Jahr", "Jahren"); }
    function zeile2(x) { return [x.by, x.n ? viele(x.n) : "", x.when ? "gesehen " + her(x.when * 1000) : x.at ? her(Date.parse(x.at)) : ""].filter(Boolean).join("  ·  "); }

    rechts: [Suchfeld { id: suche; visible: w.width > 620; width: w.klein ? 200 : 320; leer: "YouTube durchsuchen oder Link"; ruhe: 100000000; onLos: t => { if (t && t !== w.blick.q) w.finde(t); } onFertig: w.tasten() }, Knopf { n: "refresh"; visible: !w.schau; hoch: 38; leer: true; onKlick: { w.d = null; w.lade(0, true); } }, Item { width: 4; height: 1 }]

    component Karte: Item {
        id: k
        property var x_
        property bool schmal: false                 // in der Spalte neben dem Video
        property bool hoch: !!x_ && !!x_.short && !schmal
        height: schmal ? 94 : width * (hoch ? 16 / 9 : 9 / 16) + 74
        HoverHandler { id: hh }
        MouseArea { anchors.fill: parent; acceptedButtons: Qt.LeftButton | Qt.RightButton; cursorShape: Qt.PointingHandCursor; onClicked: e => { if (e.button === Qt.RightButton) { const p = mapToItem(null, e.x, e.y); return w.karteMenue(k.x_, p.x, p.y); } w.spiele(k.x_, w.d && w.d.items); } }
        Rundbild {
            id: bi
            width: k.schmal ? 158 : parent.width; height: k.schmal ? 89 : width * (k.hoch ? 16 / 9 : 9 / 16); radius: k.schmal ? 14 : 18
            quelle: k.x_ ? k.hoch ? "https://i.ytimg.com/vi/" + k.x_.v + "/hqdefault.jpg" : k.x_.th : ""; ersatz: "youtube"
            Rectangle { anchors.fill: parent; radius: parent.radius; color: Qt.rgba(0, 0, 0, hh.hovered ? .25 : 0); Behavior on color { ColorAnimation { duration: Stil.kurz } } }
            Rectangle { visible: !!lt.text; anchors { right: parent.right; bottom: parent.bottom; margins: 7 } width: lt.implicitWidth + 12; height: 20; radius: 8; color: k.x_ && k.x_.live ? "#e5484d" : Qt.rgba(0, 0, 0, .75); Wort { id: lt; anchors.centerIn: parent; text: k.x_ ? w.laenge(k.x_) : ""; font.pixelSize: 12; font.weight: 600 } }
            Rectangle { visible: !!k.x_ && !!k.x_.pos && !!k.x_.s; x: 8; anchors { bottom: parent.bottom; bottomMargin: 3 } width: parent.width - 16; height: 3; radius: 2; color: Qt.rgba(1, 1, 1, .35); Rectangle { height: 3; radius: 2; color: "#ff4e45"; width: k.x_ && k.x_.s ? parent.width * Math.min(1, (k.x_.pos || 0) / k.x_.s) : 0 } }
            Knopf { visible: hh.hovered; anchors { right: parent.right; top: parent.top; margins: 7 } hoch: 32; n: b.schlange.some(y => y.pfad === k.x_.v) ? "check" : "playlist-plus"; color: Qt.rgba(0, 0, 0, .7); onKlick: { const i = b.schlange.findIndex(y => y.pfad === k.x_.v); i >= 0 ? b.streiche(i) : w.spaeterSehen(k.x_); } }
        }
        Column {
            x: k.schmal ? 170 : 2; y: k.schmal ? 2 : bi.height + 8; width: parent.width - x - 2; spacing: 2
            Wort { width: parent.width; text: k.x_ ? k.x_.t || "Video" : ""; font.pixelSize: k.schmal ? 14 : 15; font.weight: 600; wrapMode: Text.Wrap; maximumLineCount: 2 }
            Wort { width: parent.width; text: k.x_ ? w.zeile2(k.x_) : ""; font.pixelSize: 13; color: Stil.matt; wrapMode: Text.Wrap; maximumLineCount: 2 }
        }
    }
    component Wand: Grid {
        property var l: []
        readonly property bool hoch: l.length > 0 && l.every(x => x.short)
        width: parent ? parent.width : 400
        columns: Math.max(1, Math.round(width / (hoch ? 200 : 290))); columnSpacing: 16; rowSpacing: 14
        Repeater { model: parent.l; Karte { x_: modelData; width: (parent.width - (parent.columns - 1) * 16) / parent.columns } }
    }
    component Hinweis: Column {
        property string n: "youtube"; property string t; property string s; property string ja; signal klick
        anchors.horizontalCenter: parent ? parent.horizontalCenter : undefined; topPadding: 90; spacing: 12; width: Math.min(460, parent ? parent.width : 460)
        Bild { anchors.horizontalCenter: parent.horizontalCenter; n: parent.n; gr: 54; farbe: Stil.matt }
        Wort { width: parent.width; horizontalAlignment: Text.AlignHCenter; text: parent.t; font.pixelSize: 18; font.weight: 700; wrapMode: Text.Wrap }
        Wort { visible: !!text; width: parent.width; horizontalAlignment: Text.AlignHCenter; text: parent.s; color: Stil.matt; wrapMode: Text.Wrap; maximumLineCount: 5 }
        Knopf { visible: !!parent.ja; anchors.horizontalCenter: parent.horizontalCenter; an: true; hoch: 42; text: parent.ja; onKlick: parent.klick() }
    }
    function tasten() { halt.forceActiveFocus(); }
    mitte: [
        Item {
            id: halt
            anchors.fill: parent
            focus: true
            Keys.onPressed: e => {
                const k = e.key, strg = e.modifiers & Qt.ControlModifier;
                if (strg && k === Qt.Key_F || k === Qt.Key_Slash) suche.auf();
                else if (strg && k === Qt.Key_W) w.close();
                else if (e.modifiers & Qt.AltModifier && k === Qt.Key_Left || k === Qt.Key_Back) w.rueck();
                else if (w.laeuft && w.schau && w.akt && w.akt.short && (k === Qt.Key_Down || k === Qt.Key_Up)) b.weiter(k === Qt.Key_Down ? 1 : -1);
                else if (w.laeuft && (w.schau || ![Qt.Key_Up, Qt.Key_Down, Qt.Key_Escape].includes(k)) && b.taste(e)) {}
                else if (k === Qt.Key_Escape) w.rueck();
                else if (k === Qt.Key_Down || k === Qt.Key_Up) rolle.rolle(k === Qt.Key_Down ? 120 : -120);
                else if (k === Qt.Key_PageDown || k === Qt.Key_PageUp) rolle.rolle((k === Qt.Key_PageDown ? 1 : -1) * height * .85);
                else return;
                e.accepted = true;
            }
            Flickable {
                id: fl
                visible: !w.schau
                anchors { fill: parent; leftMargin: 18; rightMargin: 24 }
                interactive: false; clip: true
                contentHeight: sp.height + (w.laeuft ? 250 : 50)
                Column {
                    id: sp
                    y: 8
                    width: fl.width
                    spacing: 10
                    Hinweis { visible: !!w.fehler && !w.d; n: "alert-circle-outline"; t: "YouTube ist gerade nicht zu erreichen"; s: w.fehler; ja: "Noch einmal"; onKlick: w.lade() }
                    Hinweis { visible: !!w.d && w.d.key === false; t: "Melde dich einmal an, dann ist YouTube hier zu Hause"; s: "Dann siehst du hier Suche, Startseite, Shorts und deine Abos. Links kannst du auch ohne Anmeldung abspielen."; ja: w.d && w.d.app ? "Mit Google anmelden" : "Google einrichten"; onKlick: w.gehe("konto") }
                    Hinweis { visible: !!w.d && !!w.d.login; n: "google"; t: "Dafür braucht es dein Google-Konto"; s: "Melde dich einmal an, dann siehst du hier deine Abos, Playlists und Videos, die du magst."; ja: "Mit Google anmelden"; onKlick: w.gehe("konto") }
                    Wort { visible: !!w.d && !!w.d.note; width: parent.width; text: w.d && w.d.note || ""; color: "#ffcf5a"; wrapMode: Text.Wrap; topPadding: 10 }
                    Repeater { model: w.d && w.d.parts || []; Column { width: sp.width; spacing: 10; Abschnitt { t: modelData[0] } Wand { l: modelData[1] } } }
                    Abschnitt { visible: !!w.d && (w.d.items || []).length > 0; t: w.blick.q ? "Suche nach „" + w.blick.q + "“" : w.blick.n || (w.punkte.find(p => p.id === w.blick.p) || {}).t || ""
                        Row { anchors { right: parent.right; bottom: parent.bottom; bottomMargin: 4 } spacing: 8
                            Knopf { visible: w.blick.p === "list" || w.blick.p === "liked"; hoch: 34; n: "playlist-plus"; text: "Alle in die Warteschlange"; onKlick: b.reihe(w.d.items.map(w.film), false) }
                            Knopf { visible: w.blick.p === "hist" && !w.blick.q; hoch: 34; n: "youtube"; text: "Verlauf bei YouTube"; onKlick: tube.konto ? tube.verlauf() : w.premium() }
                            Knopf { visible: w.blick.p === "hist" && !w.blick.q; hoch: 34; n: "trash-can-outline"; text: "Verlauf löschen"; onKlick: w.frage.frage({t: "Verlauf löschen?", s: "Gelöscht wird nur der Verlauf hier, nicht der bei YouTube.", ja: "Löschen", rot: true, f: () => dienst.tu("os/mit/tube/seen", {clear: true}, () => w.lade())}) } } }
                    Wand { visible: !!w.d && !w.d.parts; l: w.d && !w.d.parts && !w.d.lists ? w.d.items || [] : [] }
                    Hinweis { visible: !!w.d && w.d.key !== false && !w.d.login && !w.d.parts && !w.d.lists && !(w.d.items || []).length && w.blick.p !== "queue"; n: "magnify"; t: "Hier ist noch nichts" }
                    Grid {
                        id: lg
                        visible: !!w.d && !!w.d.lists
                        width: parent.width; topPadding: 12; columns: Math.max(1, Math.round(width / 290)); columnSpacing: 16; rowSpacing: 16
                        Repeater { model: w.d && w.d.lists || []; Item { width: (lg.width - (lg.columns - 1) * 16) / lg.columns; height: width * 9 / 16 + 34; Rundbild { width: parent.width; height: parent.height - 34; radius: 18; quelle: modelData.th || ""; ersatz: "playlist-play"; Rectangle { anchors { right: parent.right; bottom: parent.bottom; margins: 8 } width: lz.implicitWidth + 14; height: 22; radius: 9; color: Qt.rgba(0, 0, 0, .75); Wort { id: lz; anchors.centerIn: parent; text: modelData.n + " Videos"; font.pixelSize: 12; font.weight: 600 } } } Wort { anchors.bottom: parent.bottom; x: 2; width: parent.width; height: 28; text: modelData.t; font.weight: 600 } MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: w.geh({p: "list", ref: modelData.id, n: modelData.t}) } } }
                    }
                    Column {
                        visible: w.blick.p === "queue" && !w.blick.q
                        width: parent.width; spacing: 6
                        Abschnitt { visible: b.schlange.length > 0; t: "Warteschlange"; s: b.schlange.length + (b.schlange.length === 1 ? " Video" : " Videos"); Row { anchors { right: parent.right; bottom: parent.bottom; bottomMargin: 4 } spacing: 8; Knopf { hoch: 34; an: true; n: "play"; text: "Abspielen"; onKlick: { w.schau = true; b.zieheVor(0); } } Knopf { hoch: 34; text: "Leeren"; onKlick: b.schlange = [] } } }
                        Hinweis { visible: !b.schlange.length; n: "tray-full"; t: "Die Warteschlange ist leer"; s: "Das Zeichen auf einem Video oder ein Rechtsklick reiht es ein." }
                        Repeater { model: b.schlange; Rectangle { width: parent.width; height: 104; radius: 20; color: Stil.flaeche; Karte { x: 7; y: 7; schmal: true; x_: modelData.x; width: parent.width - 190 } Row { anchors { right: parent.right; rightMargin: 12; verticalCenter: parent.verticalCenter } spacing: 6; Knopf { visible: index > 0; n: "arrow-up"; onKlick: Qt.callLater(b.ruecke, index, index - 1) } Knopf { n: "play"; onKlick: { const i = index; w.schau = true; Qt.callLater(b.zieheVor, i); } } Knopf { n: "close"; onKlick: Qt.callLater(b.streiche, index) } } } }
                    }
                }
            }
            Row { visible: w.laedt && !w.d && !w.schau; anchors.centerIn: parent; spacing: 12; Repeater { model: 3; Rectangle { width: 13; height: 13; radius: 7; color: "white"; SequentialAnimation on opacity { running: w.laedt && !w.d; loops: Animation.Infinite; PauseAnimation { duration: index * 140 } NumberAnimation { from: .3; to: 1; duration: 280 } NumberAnimation { to: .3; duration: 280 } PauseAnimation { duration: (2 - index) * 140 } } } } }
            Rolle { id: rolle; visible: !w.schau; anchors.fill: fl; ziel: fl }
            // ---------- Neben und unter dem Video
            Item {
                id: schauen
                visible: w.schau && !w.zu
                anchors.fill: parent
                readonly property bool spalte: width > 980 && !(w.akt && w.akt.short)
                readonly property real bw: w.akt && w.akt.short ? Math.min(width - 24, (height - 100) * 9 / 16) : width - 24 - (spalte ? 366 : 0)
                readonly property real bh: w.akt && w.akt.short ? height - 100 : Math.min(bw * 9 / 16, height - 150)
                readonly property var andere: (w.d ? w.d.parts ? w.d.parts.reduce((a, p) => a.concat(p[1]), []) : w.d.items || [] : []).filter((x, i, l) => x.v !== tube.quelle && !x.short && l.findIndex(y => y.v === x.v) === i).slice(0, 24)
                Flickable {
                    id: fu
                    anchors { left: parent.left; leftMargin: 12; top: parent.top; topMargin: 12 + schauen.bh + 8; bottom: parent.bottom }
                    width: schauen.width - 24 - (schauen.spalte ? 366 : 0)
                    clip: true; interactive: false; contentHeight: fs.height + 20
                    Column {
                        id: fs
                        width: parent.width; spacing: 8
                        Wort { width: parent.width; text: tube.titel || b.name; font.pixelSize: 20; font.weight: 700; wrapMode: Text.Wrap; maximumLineCount: 2 }
                        Flow {
                            width: parent.width; spacing: 8
                            Wort { height: 38; text: [tube.von || w.akt && w.akt.by, w.akt && w.akt.n ? w.viele(w.akt.n) : "", w.akt && w.akt.at ? w.her(Date.parse(w.akt.at)) : ""].filter(Boolean).join("  ·  ") + "   "; color: Stil.matt }
                            Knopf { visible: !!w.akt && !!w.akt.c; n: "account"; text: "Kanal"; onKlick: w.geh({p: "chan", ref: w.akt.c, n: w.akt.by}) }
                            Knopf { n: "star-outline"; text: "Merken"; onKlick: { const p = mapToItem(null, 0, height + 6); w.inPlaylist({v: tube.quelle, t: tube.titel, by: tube.von, s: Math.round(tube.dauer)}, p.x, p.y); } }
                            Knopf { n: "picture-in-picture-bottom-right"; text: "Klein weiterschauen"; onKlick: w.schau = false }
                            Knopf { n: "open-in-new"; text: "Bei YouTube"; onKlick: { tube.pause = true; Qt.openUrlExternally("https://www.youtube.com/watch?v=" + tube.quelle + "&t=" + Math.floor(tube.pos)); } }
                        }
                        Beschreibung { width: parent.width }
                        Gespraech { id: gsp; width: parent.width }
                        Repeater { model: schauen.spalte || w.akt && w.akt.short ? [] : schauen.andere; Karte { schmal: true; x_: modelData; width: fs.width } }
                    }
                }
                Rolle { id: rk; anchors.fill: fu; ziel: fu; property bool nah: schauen.visible && fu.contentY + fu.height > fs.y + gsp.y - 200; onNahChanged: if (nah && !w.redenDa) w.holeReden(); property bool ende: w.redenDa && weit > 0 && fu.contentY > weit - 500; onEndeChanged: if (ende && w.redenMehr) w.holeReden(true) }
                Connections { target: tube; function onQuelleChanged() { if (tube.quelle) spaet.restart(); } }
                Timer { id: spaet; interval: 2500; onTriggered: if (rk.nah && !w.redenDa) w.holeReden() }
                Flickable {
                    id: fr
                    visible: schauen.spalte
                    anchors { right: parent.right; rightMargin: 12; top: parent.top; topMargin: 12; bottom: parent.bottom }
                    width: 350; clip: true; interactive: false; contentHeight: rs.height + 20
                    Column {
                        id: rs
                        width: parent.width; spacing: 8
                        Wort { visible: b.schlange.length > 0; height: 26; text: "Warteschlange"; font.weight: 700 }
                        Repeater { model: b.schlange.slice(0, 12); Karte { schmal: true; x_: modelData.x; width: rs.width - 8; MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: Qt.callLater(b.zieheVor, index) } } }
                        Wort { visible: b.schlange.length > 0; height: 26; text: "Weitere Videos"; font.weight: 700 }
                        Repeater { model: schauen.andere; Karte { schmal: true; x_: modelData; width: rs.width - 8 } }
                    }
                }
                Rolle { anchors.fill: fr; visible: fr.visible; ziel: fr }
            }
        }
    ]
    component Beschreibung: Rectangle {
        id: be
        property bool auf: false
        readonly property string text: w.info && w.info.text || ""
        visible: !!w.info
        height: visible ? bs.height + 28 : 0
        radius: 22; color: bm.containsMouse && !auf ? Qt.rgba(1, 1, 1, .12) : Stil.flaeche
        Connections { target: tube; function onQuelleChanged() { be.auf = false; } }
        MouseArea { id: bm; anchors.fill: parent; enabled: !be.auf; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: be.auf = true }
        Column {
            id: bs
            x: 18; y: 14; width: parent.width - 36; spacing: 8
            Wort { width: parent.width; font.weight: 700; font.pixelSize: 14; text: w.info ? [w.info.n ? Number(w.info.n).toLocaleString(Qt.locale("de_DE"), "f", 0) + " Aufrufe" : "", w.info.at ? w.her(Date.parse(w.info.at)) : "", w.info.likes ? w.zahl(w.info.likes) + " mögen das" : ""].filter(Boolean).join("   ·   ") : "" }
            Text { visible: !!be.text; width: parent.width; text: be.auf ? w.adressen(be.text) : be.text.replace(/\s*\n\s*/g, "  "); textFormat: be.auf ? Text.StyledText : Text.PlainText; maximumLineCount: be.auf ? 2000 : 2; elide: be.auf ? Text.ElideNone : Text.ElideRight; wrapMode: Text.Wrap; color: Stil.ink; linkColor: Stil.akzent; font.pixelSize: 14; lineHeight: 1.25; onLinkActivated: u => w.verweis(u); HoverHandler { cursorShape: parent.hoveredLink ? Qt.PointingHandCursor : Qt.ArrowCursor } }
            Knopf { visible: be.auf; hoch: 32; text: "Weniger"; onKlick: be.auf = false }
        }
    }
    function zahl(n) { return n >= 1e6 ? (n / 1e6).toFixed(1).replace(".", ",").replace(",0", "") + " Mio." : n >= 1e4 ? Math.round(n / 1000) + " Tsd." : Number(n).toLocaleString(Qt.locale("de_DE"), "f", 0); }
    component Schreiben: Rectangle {
        id: sf
        property string leer
        property string zu                          // Antwort auf diesen Kommentar
        signal fertig(var x)
        signal ab
        property bool sendet: false
        height: Math.max(46, se.implicitHeight + 26) + (se.activeFocus || se.text ? 46 : 0); radius: 22; color: Stil.flaeche; border.width: 1; border.color: se.activeFocus ? Stil.akzent : "transparent"
        function los() { if (sendet || !se.text.trim()) return; sendet = true; w.schreibe(se.text.trim(), zu, x => { se.text = ""; sf.fertig(x); w.tasten(); }); frei.restart(); }
        Timer { id: frei; interval: 3000; onTriggered: sf.sendet = false }
        function auf() { se.forceActiveFocus(); }
        MouseArea { anchors.fill: parent; cursorShape: Qt.IBeamCursor; onClicked: se.forceActiveFocus() }
        Wort { visible: !se.text; x: 18; height: 46; text: sf.leer; color: Stil.matt }
        TextEdit { id: se; x: 18; y: 13; width: parent.width - 36; color: Stil.ink; font.pixelSize: 15; wrapMode: TextEdit.Wrap; selectByMouse: true; selectionColor: Stil.akzent; Keys.onPressed: k => { if (k.key === Qt.Key_Escape) { text = ""; sf.ab(); w.tasten(); k.accepted = true; } else if ((k.key === Qt.Key_Return || k.key === Qt.Key_Enter) && k.modifiers & Qt.ControlModifier) { sf.los(); k.accepted = true; } } }
        Row { visible: se.activeFocus || !!se.text; anchors { right: parent.right; bottom: parent.bottom; margins: 8 } spacing: 6; Knopf { hoch: 34; leer: true; text: "Abbrechen"; onKlick: { se.text = ""; sf.ab(); w.tasten(); } } Knopf { hoch: 34; an: true; enabled: !!se.text.trim() && !sf.sendet; text: "Veröffentlichen"; onKlick: sf.los() } }
    }
    component Rede: Item {
        id: re
        property var d
        property bool klein: false
        property bool lang: false
        signal antworten
        height: rc.height + 6
        Rundbild { width: re.klein ? 28 : 40; height: width; radius: width / 2; quelle: re.d.th || ""; ersatz: "account"; MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: if (re.d.c) w.geh({p: "chan", ref: re.d.c, n: re.d.by}) } }
        Column {
            id: rc
            x: re.klein ? 40 : 54; width: parent.width - x; spacing: 3
            Wort { width: parent.width; text: re.d.by + "   " + w.her(Date.parse(re.d.at)) + (re.d.neu ? " (bearbeitet)" : ""); font.pixelSize: 13; color: Stil.matt; font.weight: 600 }
            Text { id: rt; width: parent.width; text: w.adressen(re.d.t); textFormat: Text.StyledText; wrapMode: Text.Wrap; color: Stil.ink; linkColor: Stil.akzent; font.pixelSize: 15; lineHeight: 1.2; maximumLineCount: re.lang ? 2000 : 4; elide: Text.ElideRight; onLinkActivated: u => w.verweis(u); HoverHandler { cursorShape: parent.hoveredLink ? Qt.PointingHandCursor : Qt.ArrowCursor } }
            Row {
                spacing: 4
                Knopf { visible: rt.truncated || re.lang; hoch: 30; leer: true; text: re.lang ? "Weniger" : "Mehr lesen"; onKlick: re.lang = !re.lang }
                Row { visible: re.d.n > 0; spacing: 5; Bild { anchors.verticalCenter: parent.verticalCenter; n: "thumb-up-outline"; gr: 16; farbe: Stil.matt } Wort { height: 30; text: w.zahl(re.d.n) + "  "; font.pixelSize: 13; color: Stil.matt } }
                Knopf { hoch: 30; leer: true; text: "Antworten"; onKlick: re.antworten() }
            }
        }
    }
    component Gespraech: Column {
        id: gs
        spacing: 14
        topPadding: 10
        Row {
            spacing: 8
            Wort { height: 38; rightPadding: 8; text: (w.info && w.info.talks ? w.zahl(w.info.talks) + " " : "") + "Kommentare"; font.pixelSize: 18; font.weight: 700 }
            Repeater { model: w.reden.length ? [["relevance", "Top"], ["time", "Neueste"]] : []; Knopf { hoch: 34; y: 2; text: modelData[1]; an: w.redenArt === modelData[0]; onKlick: w.redenSort(modelData[0]) } }
        }
        Rectangle {
            visible: w.redenFragt
            width: parent.width; height: kf.height + 36; radius: 22; color: Stil.flaeche
            Column { id: kf; x: 18; y: 18; width: parent.width - 36; spacing: 12; Wort { width: parent.width; wrapMode: Text.Wrap; maximumLineCount: 6; text: w.redenIch ? "Google verlangt für Kommentare einmal eine weitere Zustimmung. Danach kannst du sie hier lesen und selbst schreiben." : "Für Kommentare musst du bei Google angemeldet sein." } Knopf { an: true; hoch: 42; n: "google"; text: w.redenIch ? "Bei Google zustimmen" : "Mit Google anmelden"; onKlick: w.zustimmen() } }
        }
        Schreiben { visible: w.redenDa && !w.redenFragt && !w.redenFehler; width: parent.width; leer: "Kommentieren …"; onFertig: x => w.reden = [Object.assign({re: 0, kann: true}, x)].concat(w.reden) }
        Repeater {
            model: w.reden
            Column {
                id: faden
                property var antworten: []
                property string mehr
                property bool auf: false
                property bool laedt: false
                property bool schreibt: false
                width: gs.width; spacing: 10
                function hole() { laedt = true; dienst.frage("os/mit/tube/talk", {v: tube.quelle, parent: modelData.id, page: mehr}, (r, e) => { laedt = false; if (e) return w.sag(e); antworten = antworten.concat(r.items || []); mehr = r.next || ""; }); }
                Rede { width: parent.width; d: modelData; onAntworten: { faden.schreibt = true; af.auf(); } }
                Schreiben { id: af; visible: faden.schreibt; x: 54; width: parent.width - 54; leer: "Antworten …"; zu: modelData.id; onAb: faden.schreibt = false; onFertig: x => { faden.schreibt = false; faden.auf = true; faden.antworten = faden.antworten.concat([x]); } }
                Knopf { visible: modelData.re > 0; x: 48; hoch: 34; leer: true; n: faden.auf ? "chevron-up" : "chevron-down"; zeichen: Stil.akzent; text: modelData.re + (modelData.re === 1 ? " Antwort" : " Antworten"); onKlick: { faden.auf = !faden.auf; if (faden.auf && !faden.antworten.length) faden.hole(); } }
                Repeater { model: faden.auf ? faden.antworten : []; Rede { x: 54; width: faden.width - 54; klein: true; d: modelData; onAntworten: { faden.schreibt = true; af.auf(); } } }
                Knopf { visible: faden.auf && !!faden.mehr && !faden.laedt; x: 94; hoch: 32; leer: true; text: "Weitere Antworten"; onKlick: faden.hole() }
            }
        }
        Wort { visible: !!text; width: parent.width; wrapMode: Text.Wrap; color: Stil.matt; text: w.redenFehler || (w.redenLaedt ? "Wird geladen …" : w.redenDa && !w.redenFragt && !w.reden.length ? "Noch keine Kommentare" : "") }
    }
    MouseArea { parent: w.contentItem; anchors.fill: parent; z: 90; acceptedButtons: Qt.BackButton; onClicked: w.rueck() }
    QtObject {
        id: gastgeber
        readonly property bool voll: w.voll
        readonly property bool fuellt: w.fuellt
        function bildschirm() { w.voll ? w.ausVoll() : w.inVoll(); w.schau = true; }
        function fenster() { if (w.voll) return w.ausVoll(); w.schau = true; w.fuellt = !w.fuellt; }
        function zurueck() { w.rueck(); }
        function schliessen() { w.gesehen(true); if (w.voll) w.ausVoll(); b.aus(); }
        function minimieren() { w.showMinimized(); }
        function schieben() { if (w.fuellt) w.startSystemMove(); }
        function gross_() { w.schau = true; w.tasten(); }
        function klein_() { if (w.voll) w.ausVoll(); w.fuellt = false; w.schau = false; }
    }
    Buehne {
        id: b
        parent: w.contentItem
        z: 60
        visible: w.laeuft || stelle >= 0
        fremd: tube
        wirt: gastgeber
        eingebettet: !w.zu
        mini: !w.schau && !w.zu
        readonly property real lx: 22 + w.menueBreit + 12
        readonly property real kx: schauen.width - 24 - (schauen.spalte ? 366 : 0)
        x: w.zu ? 0 : mini ? w.width - width - 46 : lx + 12 + (w.akt && w.akt.short ? (kx - width) / 2 : 0)
        y: w.zu ? 0 : mini ? w.height - height - 42 : 74 + 12
        width: w.zu ? w.width : mini ? Math.min(380, w.width * .4) : schauen.bw
        height: w.zu ? w.height : mini ? width * 9 / 16 : schauen.bh
        marken: w.gelten.map(g => ({a: g.a, b: g.b, farbe: w.arten[g.k][1]}))
        kapitel: w.kapitel
        rad: w.akt && w.akt.short ? n => { if (!radT.running) { radT.restart(); b.weiter(n); } } : null
        extra: [{t: "Qualität wählen …", f: () => tube.guetewahl(true)}, {t: "Werbestellen im Video …", f: () => spots.visible = true}, {t: tube.konto ? "Premium gilt hier" : "Mit Premium anmelden", da: !!tube.konto, f: () => w.premium()}]
        Tube { id: tube; parent: b; z: -1; anchors.fill: parent; rund: !w.voll; visible: b.visible }
        Timer { id: radT; interval: 700 }
        drauf: [
            Knopf { visible: !!w.weg || !!w.nahe && !w.nicht[w.nahe.a] && w.ys.spot[w.nahe.k] !== "auto"; anchors { right: parent.right; rightMargin: 22; bottom: parent.bottom; bottomMargin: 100 } hoch: 42; color: Qt.rgba(.07, .08, .11, .9); n: w.weg ? "history" : "skip-next"; text: w.weg ? w.arten[w.weg.g.k][0] + " übersprungen. Rückgängig" : w.nahe ? w.arten[w.nahe.k][0] + " überspringen" : ""; onKlick: { if (w.weg) { const x = Object.assign({}, w.nicht); x[w.weg.g.a] = true; w.nicht = x; tube.pos = w.weg.zurueck; w.weg = null; } else if (w.nahe) tube.pos = w.nahe.b; } },
            Rectangle { visible: tube.wahl; anchors { top: parent.top; horizontalCenter: parent.horizontalCenter; topMargin: 8 } width: qw.width + 30; height: 50; radius: 25; color: Qt.rgba(.07, .08, .11, .96); Row { id: qw; anchors.centerIn: parent; spacing: 12; Wort { height: 38; text: "Im Video auf das Zahnrad, dann „Qualität“ wählen" } Knopf { an: true; text: "Fertig"; onKlick: tube.guetewahl(false) } } },
            Row { visible: tube.deckt && warteT.lang && tube.konto === false; anchors { horizontalCenter: parent.horizontalCenter; verticalCenter: parent.verticalCenter; verticalCenterOffset: 56 } Knopf { hoch: 42; an: true; n: "youtube"; text: "Mit Premium startet es meist schneller. Anmelden"; onKlick: w.premium() } Timer { id: warteT; property bool lang: false; interval: 5000; running: tube.deckt; onRunningChanged: lang = false; onTriggered: lang = true } }
        ]
    }
    Rectangle {
        id: spots
        parent: w.contentItem
        visible: false
        z: 85; anchors.fill: parent; radius: 24; color: Qt.rgba(0, 0, 0, .45)
        MouseArea { anchors.fill: parent; hoverEnabled: true; onClicked: spots.visible = false; onWheel: {} }
        Rectangle {
            anchors.centerIn: parent; width: Math.min(620, parent.width - 40); height: sc.height + 48; radius: 30; color: Qt.rgba(.10, .11, .14, .99); border.color: Stil.linie
            MouseArea { anchors.fill: parent }
            Column {
                id: sc
                x: 26; y: 24; width: parent.width - 52; spacing: 10
                Wort { text: "Werbestellen im Video"; font.pixelSize: 20; font.weight: 700 }
                Wort { width: parent.width; wrapMode: Text.Wrap; color: Stil.matt; text: "Zuschauer tragen diese Stellen bei SponsorBlock ein. Nicht jedes Video hat welche." }
                Repeater { model: Object.keys(w.arten); Item { readonly property string kk: modelData; width: sc.width; height: 42; Rectangle { y: 14; width: 14; height: 14; radius: 7; color: w.arten[modelData][1] } Wort { x: 26; height: 42; text: w.arten[modelData][0]; font.weight: 600 } Row { anchors.right: parent.right; y: 3; spacing: 6; Repeater { model: [["auto", "Überspringen"], ["mark", "Markieren"], ["off", "Aus"]]; Knopf { hoch: 36; text: modelData[1]; an: (w.ys.spot[parent.parent.kk] || "off") === modelData[0]; onKlick: { const s = Object.assign({}, w.ys.spot); s[parent.parent.kk] = modelData[0]; w.merke({spot: s}); } } } } } }
                Knopf { anchors.right: parent.right; hoch: 42; an: true; text: "Fertig"; onKlick: spots.visible = false }
            }
        }
    }
}
