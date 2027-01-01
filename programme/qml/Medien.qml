import QtQuick
import QtQuick.Window
import RAIDPool 1.0
import "."

// Filme, Serien und Musik: Plex vom Server, Mitgenommenes und eigene Videos vom Laptop, abgespielt vom eigenen Player
Programm {
    id: w
    merkname: "medien"
    zeichen: "play-box-multiple"
    farbe: "#ffb13d"
    kopf: "Medien"
    title: kino.film && !kino.mini ? kino.buehne.name + " – Medien" : "Medien"
    unter: !dienst.online && dienst.gekoppelt ? "Ohne Verbindung" : blick.art === "titel" && daten ? daten.secname || "" : blick.t || ""
    property var blick: ({art: "start", t: "Start", id: "start"})
    property var daten: null
    property var stapel: []
    property var theken: []
    property string fehler
    property int stand: 0                           // zählt, wenn eine weitere Seite der Wand da ist
    property string sortierung: dienst.einstellung("medienSort", "addedAt:desc")
    readonly property bool musik: kino.art === "audio" && kino.mini
    ort: blick.id || ""
    punkte: (dienst.gekoppelt ? [{id: "start", t: "Start", n: "home-variant"}].concat(theken.map(s => ({id: "sec" + s.k, t: s.t, n: ({movie: "movie-open-outline", show: "television-classic", artist: "music"})[s.kind] || "movie-open-outline"}))) : []).concat(theken.length ? [{id: "samml", t: "Sammlungen", n: "archive"}, {id: "listen", t: "Wiedergabelisten", n: "playlist-play"}] : [], [{kopf: "Dieses Gerät"}], dienst.gekoppelt ? [{id: "da", t: "Mitgenommen", n: "cloud-check"}] : [], [{id: "filme", t: "Videos", n: "video"}, {id: "musik", t: "Musik", n: "music-note"}])
    zu: kino.visible && kino.gross
    onClosing: kino.film && kino.schliessen()
    onGehe: id => { stapel = []; wechsle(id === "start" ? {art: "start", t: "Start", id} : id.startsWith("sec") ? {art: "wand", id, k: id.slice(3), t: (theken.find(s => "sec" + s.k === id) || {}).t, kind: (theken.find(s => "sec" + s.k === id) || {}).kind} : {art: id, id, t: (punkte.find(p => p.id === id) || {}).t}); }
    property bool begonnen: false
    function beginn() { if (begonnen || !dienst.da) return; begonnen = true; try { theken = JSON.parse(dienst.einstellung("theken", "[]")); } catch (e) {} const t = /titel:(\d+)/.exec(start); if (t) return wechsle({art: "titel", id: "start", rk: t[1], t: ""}); gehe((dienst.gekoppelt ? "start" : "filme")); }
    Component.onCompleted: beginn()
    Connections {
        target: dienst
        function onStand() { w.beginn(); }
        function onDateienNeu() { if (w.blick.art === "da") w.lade(w.blick); }
        function onAuftraegeNeu() { if (w.blick.art === "da") w.lade(w.blick); }
    }

    // ---------- Wege und Daten
    function tasten() { halt.forceActiveFocus(); }
    function geh(b) { blick.y = rolle.ziel ? rolle.ziel.contentY - rolle.ziel.originY : 0; stapel = stapel.concat([blick]); wechsle(b); }
    function zurueck() { const l = stapel.slice(), b = l.pop(); if (!b) return; stapel = l; wechsle(b); }
    function wechsle(b) {
        fehler = "";
        if (b.art !== "suche") suche.weg();
        daten = null;
        blick = b;
        daten = b.d || null;
        lade(b);
        Qt.callLater(() => rolle.geh(b.y || 0, true));
        tasten();
    }
    /** Sofort zeigen, was beim letzten Mal da war, und dann auffrischen. */
    function hol(was, q, b) {
        const los = schnell => dienst.frage("x/plex", Object.assign({was, schnell}, q), (r, e) => {
            if (schnell && (e || r.leer || b.d)) return;
            if (e) { if (b === blick && !b.d) fehler = e; return; }
            delete r.alt;
            if (b.d && r.rows) for (const z of r.rows) if (z.t.startsWith("Noch nicht gesehen")) { const alt = (b.d.rows || []).find(y => y.t === z.t); if (alt) z.items = alt.items; }   // Plex würfelt diese Reihe jedes Mal neu
            const s = JSON.stringify(r);
            if (b.s === s) return;
            b.s = s;
            b.d = r;
            if (r.sections) { theken = r.sections; dienst.stelle("theken", JSON.stringify(theken)); }
            if (b === blick) { const y = rolle.ziel ? rolle.ziel.contentY : 0; daten = r; if (y > 1) Qt.callLater(() => { if (rolle.ziel && b === w.blick) rolle.ziel.contentY = y; }); }
        });
        if (!b.d) los("1");
        los("");
    }
    function lade(b) {
        if (b.art === "start") hol("home", {}, b);
        else if (b.art === "titel") hol("item", {rk: b.rk}, b);
        else if (b.art === "liste") hol("children", {rk: b.rk, kind: "playlist"}, b);
        else if (b.art === "samml") hol("collections", {}, b);
        else if (b.art === "listen") hol("playlists", {}, b);
        else if (b.art === "suche") hol("search", {q: b.q}, b);
        else if (b.art === "wand") { if (!b.seiten) wandNeu(b); if (!b.filter) dienst.frage("x/plex", {was: "filters", sec: b.k}, (r, e) => { if (!e) { b.filter = r.filters || []; stand++; } }); }
        else if (b.art === "da") dienst.frage("x/mitgenommen", {}, (r, e) => { if (b !== blick) return; if (e) return void (fehler = e); const s = JSON.stringify(r); if (b.s !== s) { b.s = s; b.d = r; daten = r; } });
        else if (b.art === "filme" || b.art === "musik") eigen.geh("fotos", b.art);
    }
    function frischAuf() { if (blick.art === "wand") { const b = blick; b.holt = {}; for (const s in b.seiten) seite_(b, +s, true); } else lade(blick); }

    // Wand einer Mediathek: Die Zahl der Titel steht gleich fest, die Seiten kommen beim Rollen
    function wandFrage(b) { const q = {was: "browse", sec: b.k, sort: sortierung}; if (b.offen) q.left = "1"; for (const k in b.f || {}) q[k] = b.f[k][0]; return q; }
    function wandNeu(b) { b.seiten = {}; b.holt = {}; b.total = 0; b.letters = []; b.da = false; daten = null; stand++; seite_(b, 0); rolle.geh(0, true); }
    function seite_(b, s, nochmal) {
        if (b.holt[s]) return;
        b.holt[s] = true;
        const q = Object.assign(wandFrage(b), {start: s * 120}), seiten = b.seiten;
        const los = schnell => dienst.frage("x/plex", Object.assign({schnell}, q), (r, e) => {
            if (b.seiten !== seiten || schnell && (e || r.leer || seiten[s])) return;
            if (e) { b.holt[s] = false; if (!s && !seiten[0] && b === blick) fehler = e; return; }
            if (JSON.stringify(seiten[s]) === JSON.stringify(r.items) && b.total === r.total) return;
            seiten[s] = r.items;
            if (!s) { b.total = r.total; b.letters = r.letters || []; b.da = true; }
            stand++;
        });
        if (!nochmal) los("1");
        los("");
    }
    function wandDing(i) { stand; const b = blick, s = Math.floor(i / 120); if (!b.seiten) return null; if (!b.seiten[s]) { Qt.callLater(seite_, b, s); return null; } return b.seiten[s][i - s * 120] || null; }

    // ---------- Öffnen und abspielen
    function oeffne(d) {
        if (d.kind === "track") return spiele(d);
        if (d.kind === "playlist") return geh({art: "liste", id: blick.id, rk: d.rk, t: d.t, ding: d});
        if (d.kind === "actor" || d.kind === "director") return;
        geh({art: "titel", id: blick.id, rk: d.rk, t: d.t});
    }
    function titel(d) { return d.kind === "episode" ? [d.show, "S" + d.s + " E" + d.e, d.t].filter(Boolean).join(" · ") : d.kind === "track" && d.by ? d.t + " – " + d.by : d.t; }
    function film(d, ab) {
        const pfad = x => { if (x.echt) return x.echt; const t = ((x.media || [])[0] || {parts: []}).parts[0]; return t && t.path ? dienst.adresse("raw", {root: t.root, path: t.path}).toString() : ""; };
        return {name: titel(d), art: d.kind === "track" ? "audio" : "video", film: {name: titel(d), rk: d.rk, ding: d, cover: d.th, hole: f => dienst.frage("x/plex", {was: "item", rk: d.rk}, (x, e) => { const p = e ? "" : pfad(x); f(p ? {pfad: p, ab: ab !== undefined ? ab : x.seen || !x.off ? 0 : x.off} : null); })}};
    }
    function los(l, i, ab) {
        if (!l.length) return sag("Hier gibt es nichts abzuspielen");
        const k = l.map((d, j) => film(d, j === i ? ab : undefined)), ton = l[i].kind === "track", war = kino.mini && kino.film;
        kino.zeig(ton ? "audio" : "video", k, i);
        if (ton || war) { kino.mini = true; tasten(); }
    }
    /** Was gehört zu diesem Titel? Eine Folge zieht die weiteren nach sich, ein Lied sein Album. f bekommt (Liste, Stelle) */
    function kette(d, f) {
        const hole = (was, q, g) => dienst.frage("x/plex", Object.assign({was}, q), (r, e) => e ? f([d], 0) : g(r.items || []));
        const ab = (l, rk) => f(l.length ? l : [d], Math.max(0, l.findIndex(x => x.rk === rk)));
        if (d.kind === "episode" && d.showrk) hole("leaves", {rk: d.showrk, kind: "show"}, l => ab(l, d.rk));
        else if (d.kind === "show" || d.kind === "season") hole("leaves", {rk: d.rk, kind: d.kind}, l => { const n = l.findIndex(x => !x.seen && x.off > 0), m = n >= 0 ? n : l.findIndex(x => !x.seen); f(l, Math.max(0, m)); });
        else if (d.kind === "album" || d.kind === "collection" || d.kind === "playlist") hole("children", {rk: d.rk, kind: d.kind}, l => f(l.filter(x => ["movie", "episode", "track"].includes(x.kind)), 0));
        else f([d], 0);
    }
    function spiele(d, ab) {
        if (d.kind === "track" && daten && daten.items && daten.items.some(x => x.rk === d.rk)) return los(daten.items, daten.items.findIndex(x => x.rk === d.rk), ab);
        kette(d, (l, i) => los(l, i, ab));
    }
    function reihe(d, vorn) { if (["show", "season", "album", "playlist", "collection"].includes(d.kind)) return kette(d, (l, i) => kino.reihe((d.kind === "show" || d.kind === "season" ? l.slice(i) : l).map(x => film(x)), vorn)); kino.reihe([film(d)], vorn); }
    function tu(b, text) { dienst.tu("x/plextu", b, (r, e) => { if (e) return sag(e); if (text) sag(text); frischAuf(); }); }
    function gesehen(d, an) { tu({rk: d.rk, do: an ? "seen" : "unseen"}, an ? "Als gesehen markiert" : "Als ungesehen markiert"); }
    function mitnehmen(d, an) {
        const eins = x => dienst.tu("x/mitnehmen", {rk: x.rk, an}, (r, e) => { if (e) sag(e); frischAuf(); });
        if (d.kind === "movie" || d.kind === "episode" || d.kind === "track") { eins(d); return sag(an ? "„" + d.t + "“ wird auf den Laptop geladen" : "Vom Laptop entfernt"); }
        kette(d, (l, i) => { const k = d.kind === "show" || d.kind === "season" ? l.filter(x => !x.seen) : l; frage.frage({t: k.length + " Titel mitnehmen?", s: "Sie werden auf den Laptop geladen und laufen dann auch ohne Verbindung.", ja: "Laden", f: () => k.forEach(eins)}); });
    }
    function menueTitel(d, x, y) {
        const spielbar = !["artist", "actor", "director"].includes(d.kind), sehbar = ["movie", "episode", "show", "season"].includes(d.kind);
        menue.zeig(x, y, [
            {t: "Öffnen", n: "information-outline", aus: d.kind === "track", f: () => oeffne(d)},
            spielbar && {t: d.off > 0 && !d.seen ? "Weiter bei " + zeit(d.off) : "Abspielen", n: "play", f: () => spiele(d)},
            spielbar && d.off > 0 && {t: "Von vorn", n: "replay", f: () => spiele(d, 0)},
            spielbar && {t: "Als Nächstes abspielen", n: "playlist-play", f: () => reihe(d, true)},
            spielbar && {t: "Zur Warteschlange hinzufügen", n: "playlist-plus", f: () => reihe(d, false)},
            {hr: 1},
            sehbar && {t: d.seen ? "Als ungesehen markieren" : "Als gesehen markieren", n: d.seen ? "eye-off" : "eye-check", f: () => gesehen(d, !d.seen)},
            spielbar && (d.da || blick.art === "da" ? {t: "Vom Laptop entfernen", n: "cloud-outline", f: () => mitnehmen(d, false)} : {t: "Mitnehmen", n: "cloud-download", aus: !dienst.online, f: () => mitnehmen(d, true)}),
            d.kind === "episode" && d.showrk && blick.rk !== d.showrk && {t: "Zur Serie", n: "television-classic", f: () => oeffne({kind: "show", rk: d.showrk, t: d.show})}
        ]);
    }
    function zeit(s) { return kino.buehne ? kino.buehne.zeit(s) : ""; }
    function dauer(s) { const h = Math.floor(s / 3600), m = Math.round(s % 3600 / 60); return s < 60 ? "" : (h ? h + " Std " : "") + (m ? m + " Min" : ""); }
    function bild(key, g) { return key ? dienst.adresse("x/bild", {art: "plex", key, size: g}) : ""; }
    Connections {
        target: kino.buehne
        ignoreUnknownSignals: true
        function onGemeldet(x, pos, dauer, fertig) {
            if (!fertig && pos < 20) return;
            dienst.tu("x/plextu", fertig ? {rk: x.rk, do: "seen"} : {rk: x.rk, do: "progress", at: Math.floor(pos), end: kino.buehne.film.pause ? 1 : 0}, () => {});
            spaeter.restart();
        }
    }
    Timer { id: spaeter; interval: 1500; onTriggered: if (!kino.film || kino.mini) w.frischAuf() }

    // ---------- Plex-Konto verbinden
    property var code: null
    property string codeFehler
    function anmelden() { codeFehler = ""; dienst.tu("x/plextu", {do: "link", link: {do: "start"}}, (r, e) => { if (e) codeFehler = e; else { code = r; warte.restart(); } }); }
    function verbunden(name) { code = null; warte.stop(); sag(name ? "Verbunden als " + name : "Verbunden"); blick.d = null; lade(blick); }
    Timer { id: warte; interval: 3000; repeat: true; onTriggered: { if (!w.code || !w.visible) return stop(); dienst.tu("x/plextu", {do: "link", link: {do: "poll"}}, (r, e) => { if (!w.code) return; if (e) { w.code = null; w.codeFehler = e; stop(); } else if (!r.wait) w.verbunden(r.name); }); } }

    readonly property var sorten: [["titleSort", "Name"], ["addedAt:desc", "Zuletzt hinzugefügt"], ["originallyAvailableAt:desc", "Erschienen"], ["audienceRating:desc", "Bewertung"], ["lastViewedAt:desc", "Zuletzt gesehen"], ["duration:desc", "Länge"], ["random", "Zufall"]]
    onSortierungChanged: dienst.stelle("medienSort", sortierung)
    function menueFilter(f, x, y) { const b = blick, jetzt = (b.f || {})[f.k]; menue.zeig(x, y, [{t: "Alle", an: !jetzt, f: () => { delete b.f[f.k]; wandNeu(b); }, aus: !jetzt}, {hr: 1}].concat(f.vals.map(v => ({t: v[1], an: !!jetzt && jetzt[0] === v[0], f: () => { b.f = Object.assign({}, b.f); b.f[f.k] = v; wandNeu(b); }})))); }

    rechts: [
        Suchfeld { id: suche; visible: dienst.gekoppelt && w.width > 640; width: w.klein ? 180 : 260; leer: "Filme, Serien, Musik"; onLos: t => { if (t.length > 1) { const b = {art: "suche", q: t, t: "Suche"}; w.blick.art === "suche" ? w.wechsle(b) : w.geh(b); suche.auf(); } else if (!t && w.blick.art === "suche") w.zurueck(); } onFertig: w.tasten() },
        Item { width: 6; height: 1 }
    ]
    mitte: [
        Ordner { id: eigen; aktiv: w.visible && ["filme", "musik"].includes(w.blick.art); nach: w.blick.art === "filme" ? "zeit" : "name" },
        Item {
            id: halt
            anchors.fill: parent
            focus: true
            Keys.onPressed: e => {
                const k = e.key, strg = e.modifiers & Qt.ControlModifier;
                if (strg && k === Qt.Key_F) suche.auf();
                else if (strg && k === Qt.Key_W) w.close();
                else if (k === Qt.Key_Escape || k === Qt.Key_Backspace) w.zurueck();
                else if (kino.mini && kino.buehne.taste(e)) {}
                else if (k === Qt.Key_Down || k === Qt.Key_Up) rolle.rolle(k === Qt.Key_Down ? 120 : -120, false);
                else if (k === Qt.Key_PageDown || k === Qt.Key_PageUp) rolle.rolle((k === Qt.Key_PageDown ? 1 : -1) * halt.height * .85, false);
                else if (k === Qt.Key_Home || k === Qt.Key_End) rolle.geh(k === Qt.Key_Home ? 0 : rolle.weit);
                else return;
                e.accepted = true;
            }
            Loader {
                id: seite
                anchors { fill: parent; bottomMargin: w.musik ? 86 : 0 }
                sourceComponent: w.daten && w.daten.link ? konto : ({start: startseite, titel: titelseite, wand: wand, filme: eigene, musik: eigene, suche: reihen, liste: folgen})[w.blick.art] || kacheln
            }
            Rolle { id: rolle; z: 2; anchors { fill: seite; rightMargin: 4 } ziel: seite.item && seite.item.rollt ? seite.item.rollt : null }
            Rectangle {   // zurück, liegt über dem großen Bild der Titelseite
                visible: w.stapel.length > 0
                z: 3
                x: 16; y: 14; width: 42; height: 42; radius: 21; color: Qt.rgba(.07, .08, .11, .74)
                Knopf { anchors.fill: parent; leer: true; n: "arrow-left"; onKlick: w.zurueck() }
            }
            Column {
                id: leer
                readonly property bool eigenes: ["filme", "musik"].includes(w.blick.art)
                readonly property bool laedt: !w.fehler && (eigenes ? eigen.laedt : w.blick.art === "wand" ? !(w.stand, w.blick.da) : !w.daten)
                visible: laedt || !!w.fehler || (eigenes ? !eigen.anzahl : w.blick.art === "wand" ? (w.stand, w.blick.total === 0) : w.blick.art === "suche" ? !w.daten.groups.length : !!w.daten.items && !w.daten.items.length && !w.daten.rk)
                anchors.centerIn: parent
                spacing: 12
                Bild { anchors.horizontalCenter: parent.horizontalCenter; n: w.fehler ? "alert-circle-outline" : w.blick.art === "da" ? "cloud-check" : w.blick.art === "suche" ? "magnify" : w.blick.art === "musik" ? "music-note" : "movie-open-outline"; gr: 52; farbe: Stil.matt; SequentialAnimation on opacity { running: leer.visible && leer.laedt; loops: Animation.Infinite; alwaysRunToEnd: true; NumberAnimation { to: .3; duration: 600 } NumberAnimation { to: 1; duration: 600 } } }
                Wort { anchors.horizontalCenter: parent.horizontalCenter; width: Math.min(implicitWidth, halt.width - 60); wrapMode: Text.Wrap; horizontalAlignment: Text.AlignHCenter; color: Stil.matt; text: w.fehler || (leer.laedt ? "Wird geladen …" : ({da: "Noch nichts mitgenommen.\nBei jedem Film und jeder Folge gibt es „Mitnehmen“, dann läuft sie auch unterwegs.", filme: "Im Ordner Videos liegt noch nichts", musik: "Im Ordner Musik liegt noch nichts", suche: "Nichts gefunden"})[w.blick.art] || "Hier ist noch nichts") }
            }
            // ---------- Musik läuft: schmale Leiste unten, der Rest bleibt benutzbar
            Rectangle {
                id: band
                readonly property var b: kino.buehne
                readonly property var lied: w.musik && b && b.stelle >= 0 ? b.liste[b.stelle] : null
                visible: w.musik
                z: 4
                anchors { left: parent.left; right: parent.right; bottom: parent.bottom; margins: 10 }
                height: 74; radius: 22; color: Qt.rgba(.10, .11, .14, .96); border.color: Stil.linie
                Rundbild { id: cover; x: 9; y: 9; width: 56; height: 56; radius: 14; quelle: band.lied && band.lied.cover ? w.bild(band.lied.cover, 320) : ""; ersatz: "music-note" }
                Column { x: 78; anchors.verticalCenter: parent.verticalCenter; width: Math.max(90, parent.width * .26); Wort { width: parent.width; text: band.lied ? band.lied.ding ? band.lied.ding.t : band.lied.name : ""; font.weight: 600 } Wort { width: parent.width; visible: !!text; text: band.lied && band.lied.ding ? band.lied.ding.by || "" : ""; font.pixelSize: 13; color: Stil.matt } }
                Row {
                    id: kn
                    x: parent.width * .26 + 94
                    anchors.verticalCenter: parent.verticalCenter
                    spacing: 4
                    Knopf { leer: true; n: "skip-previous"; onKlick: band.b.weiter(-1) }
                    Knopf { an: true; hoch: 44; n: band.b && band.b.film.pause ? "play" : "pause"; onKlick: band.b.spiel() }
                    Knopf { leer: true; n: "skip-next"; enabled: !!band.b && band.b.folgt; onKlick: band.b.weiter(1) }
                }
                Item {
                    anchors { left: kn.right; leftMargin: 14; right: re.left; rightMargin: 14; verticalCenter: parent.verticalCenter }
                    height: 30
                    readonly property real teil: bm.pressed ? Math.max(0, Math.min(1, bm.mouseX / width)) : band.b && band.b.film.dauer ? band.b.film.pos / band.b.film.dauer : 0
                    Rectangle { anchors.verticalCenter: parent.verticalCenter; width: parent.width; height: 5; radius: 3; color: Qt.rgba(1, 1, 1, .2); Rectangle { height: 5; radius: 3; width: parent.width * Math.min(1, parent.parent.teil); color: Stil.akzent } }
                    MouseArea { id: bm; anchors.fill: parent; onReleased: band.b.film.pos = parent.teil * band.b.film.dauer }
                }
                Row { id: re; anchors { right: parent.right; rightMargin: 12; verticalCenter: parent.verticalCenter } spacing: 4; Wort { height: 38; text: band.b ? w.zeit(band.b.film.pos) + " / " + w.zeit(band.b.film.dauer) : ""; font.pixelSize: 13; color: Stil.matt } Knopf { leer: true; n: "arrow-expand"; onKlick: kino.gross_() } Knopf { leer: true; n: "close"; onKlick: kino.schliessen() } }
            }
        }
    ]

    // ---------- Start
    Component {
        id: startseite
        Item {
            property alias rollt: fl
            readonly property var held: { const r = w.daten && w.daten.rows || []; const d = r.find(x => x.deck) || r[0]; return d ? d.items[0] : null; }
            Flickable {
                id: fl
                anchors.fill: parent
                interactive: false
                clip: true
                contentHeight: sp.height + 20
                Column {
                    id: sp
                    width: fl.width
                    spacing: 14
                    Item {
                        visible: !!held
                        width: parent.width; height: Math.min(340, Math.max(240, fl.height * .46))
                        Rundbild { anchors.fill: parent; radius: 22; quelle: held ? w.bild(held.art || held.th, 1600) : ""; oben: true }
                        Rectangle { anchors.fill: parent; radius: 22; gradient: Gradient { orientation: Gradient.Horizontal; GradientStop { position: 0; color: Qt.rgba(.05, .06, .08, .92) } GradientStop { position: .55; color: Qt.rgba(.05, .06, .08, .45) } GradientStop { position: 1; color: "transparent" } } }
                        Column {
                            x: 30; anchors { bottom: parent.bottom; bottomMargin: 26 }
                            width: parent.width * .56
                            spacing: 8
                            Wort { text: held && held.off > 0 ? "Weiterschauen" : "Als Nächstes"; color: Stil.akzent; font.pixelSize: 14; font.weight: 600 }
                            Wort { width: parent.width; text: held ? held.show || held.t : ""; font.pixelSize: 32; font.weight: 700 }
                            Wort { width: parent.width; text: !held ? "" : held.kind === "episode" ? "Staffel " + held.s + ", Folge " + held.e + " · " + held.t : [held.y, w.dauer(held.dur || 0)].filter(Boolean).join(" · "); color: Stil.matt }
                            Rectangle { visible: !!held && held.off > 0; width: 260; height: 5; radius: 3; color: Qt.rgba(1, 1, 1, .3); Rectangle { height: 5; radius: 3; color: Stil.akzent; width: held ? 260 * Math.min(1, held.off / Math.max(1, held.dur)) : 0 } }
                            Row { topPadding: 6; spacing: 10; Knopf { an: true; hoch: 44; n: "play"; text: held && held.off > 0 ? "Weiter bei " + w.zeit(held.off) : "Abspielen"; onKlick: w.spiele(held) } Knopf { hoch: 44; n: "information-outline"; text: "Mehr dazu"; onKlick: w.oeffne(held) } }
                        }
                    }
                    Repeater { model: w.daten && w.daten.rows || []; Regal { x: 16; width: sp.width - 36; t: modelData.t; dinge: modelData.items; haupt: w; mehr: modelData.sec ? () => w.gehe("sec" + modelData.sec) : null } }
                }
            }
        }
    }
    // ---------- Suche
    Component {
        id: reihen
        Item {
            property alias rollt: fl
            Flickable { id: fl; anchors { fill: parent; leftMargin: 18; rightMargin: 18 } interactive: false; clip: true; contentHeight: sp.height + 80; Column { id: sp; y: 64; width: fl.width; spacing: 14; Repeater { model: w.daten && w.daten.groups ? w.daten.groups.filter(g => g.k !== "actor" && g.k !== "director") : []; Regal { t: modelData.t; dinge: modelData.items; haupt: w } } } }
        }
    }
    // ---------- Wand einer Mediathek
    Component {
        id: wand
        Item {
            property alias rollt: g
            readonly property bool quadrat: w.blick.kind === "artist"
            Row {
                id: zeile
                x: 16; y: 12; spacing: 8
                Knopf { id: so; n: "sort-variant"; text: (w.sorten.find(s => s[0] === w.sortierung) || ["", "Sortieren"])[1]; onKlick: { const q = so.mapToItem(null, 0, 44); w.menue.zeig(q.x, q.y, w.sorten.map(s => ({t: s[1], an: s[0] === w.sortierung, f: () => { w.sortierung = s[0]; w.wandNeu(w.blick); }}))); } }
                Knopf { visible: !parent.parent.quadrat; an: (w.stand, !!w.blick.offen); n: "eye"; text: "Ungesehen"; onKlick: { w.blick.offen = !w.blick.offen; w.wandNeu(w.blick); } }
                Repeater { model: (w.stand, w.blick.filter || []).slice(0, Math.max(0, Math.floor((halt.width - 420) / 130))); Knopf { id: fk; readonly property var jetzt: (w.stand, (w.blick.f || {})[modelData.k]); an: !!jetzt; n: "filter-variant"; text: jetzt ? jetzt[1] : modelData.t; onKlick: { const q = fk.mapToItem(null, 0, 44); w.menueFilter(modelData, q.x, q.y); } } }
                Wort { height: 38; leftPadding: 8; text: (w.stand, w.blick.total ? w.blick.total + " Titel" : ""); color: Stil.matt; font.pixelSize: 14 }
            }
            GridView {
                id: g
                readonly property int zahl: Math.max(2, Math.round(width / 176))
                anchors { fill: parent; topMargin: 62; leftMargin: 18; rightMargin: bs.visible ? 50 : 24 }
                interactive: false; clip: true; reuseItems: true
                cacheBuffer: 500
                cellWidth: Math.floor(width / zahl)
                cellHeight: (cellWidth - 16) * (parent.quadrat ? 1 : 1.5) + 64
                model: (w.stand, w.blick.total || 0)
                delegate: Item { width: g.cellWidth; height: g.cellHeight; Plakat { anchors { fill: parent; rightMargin: 16; bottomMargin: 14 } haupt: w; d: w.wandDing(index) } }
            }
            Column {   // A bis Z
                id: bs
                visible: (w.stand, (w.blick.letters || []).length > 3)
                anchors { right: parent.right; rightMargin: 18; verticalCenter: g.verticalCenter }
                Repeater { model: (w.stand, w.blick.letters || []); Item { width: 24; height: Math.min(22, g.height / 28); Wort { anchors.centerIn: parent; text: modelData[0]; font.pixelSize: 12; font.weight: bm2.containsMouse ? 700 : 400; color: bm2.containsMouse ? Stil.akzent : Stil.matt } MouseArea { id: bm2; anchors.fill: parent; hoverEnabled: true; onClicked: rolle.geh(Math.floor(modelData[1] / g.zahl) * g.cellHeight) } } }
            }
        }
    }
    // ---------- Sammlungen, Wiedergabelisten, Mitgenommenes
    Component {
        id: kacheln
        Item {
            property alias rollt: g
            GridView {
                id: g
                readonly property bool breit: w.blick.art === "da"
                anchors { fill: parent; topMargin: 18; leftMargin: 18; rightMargin: 24 }
                interactive: false; clip: true
                cellWidth: Math.floor(width / Math.max(2, Math.round(width / (breit ? 290 : 176))))
                cellHeight: (cellWidth - 16) * (breit ? .5625 : w.blick.art === "listen" ? 1 : 1.5) + 64
                model: w.daten && w.daten.items || []
                delegate: Item {
                    width: g.cellWidth; height: g.cellHeight
                    Plakat { anchors { fill: parent; rightMargin: 16; bottomMargin: 14 } haupt: w; d: w.blick.art === "da" ? Object.assign({}, modelData, {still: modelData.still || modelData.art}) : modelData; opacity: modelData.laedt ? .5 : 1 }
                    Rectangle { visible: !!modelData.laedt; x: 12; y: 12; height: 26; width: lw.implicitWidth + 22; radius: 13; color: Qt.rgba(0, 0, 0, .7); Wort { id: lw; x: 11; height: 26; text: modelData.pct + " % geladen"; font.pixelSize: 12 } }
                }
            }
        }
    }
    // ---------- Wiedergabeliste
    Component {
        id: folgen
        Item {
            property alias rollt: l
            Wort { x: 74; y: 14; height: 42; text: w.blick.t; font.pixelSize: 22; font.weight: 700 }
            Row { anchors { right: parent.right; rightMargin: 24 } y: 16; spacing: 8; Knopf { an: true; n: "play"; text: "Alle abspielen"; onKlick: w.los(w.daten.items, 0) } Knopf { n: "shuffle-variant"; onKlick: { const k = w.daten.items.slice(); for (let i = k.length - 1; i > 0; i--) { const j = Math.floor(Math.random() * (i + 1)); [k[i], k[j]] = [k[j], k[i]]; } w.los(k, 0); } } }
            ListView { id: l; anchors { fill: parent; topMargin: 72; leftMargin: 18; rightMargin: 24 } interactive: false; clip: true; model: w.daten && w.daten.items || []; delegate: Zeile { width: l.width; d: modelData; nr: index + 1; onSpielt: w.los(w.daten.items, index) } }
        }
    }
    component Zeile: Rectangle {
        id: z
        property var d
        property int nr
        signal spielt
        height: 54; radius: 18
        color: zm.containsMouse ? Qt.rgba(1, 1, 1, .09) : "transparent"
        readonly property bool laeuft: !!band.lied && band.lied.rk === d.rk
        Wort { visible: !zm.containsMouse; width: 48; height: parent.height; horizontalAlignment: Text.AlignHCenter; text: z.laeuft ? "♪" : z.nr; color: z.laeuft ? Stil.akzent : Stil.matt }
        Bild { visible: zm.containsMouse; x: 13; anchors.verticalCenter: parent.verticalCenter; n: "play"; gr: 22 }
        Column { x: 54; anchors.verticalCenter: parent.verticalCenter; width: parent.width - 150; Wort { width: parent.width; text: z.d.kind === "episode" ? w.titel(z.d) : z.d.t; color: z.laeuft ? Stil.akzent : Stil.ink; font.weight: 500 } Wort { visible: !!text; width: parent.width; text: z.d.kind === "episode" ? "" : String(z.d.by || z.d.y || ""); font.pixelSize: 12; color: Stil.matt } }
        Wort { anchors { right: parent.right; rightMargin: 18 } height: parent.height; text: z.d.dur ? w.zeit(z.d.dur) : ""; font.pixelSize: 13; color: Stil.matt }
        MouseArea { id: zm; anchors.fill: parent; hoverEnabled: true; acceptedButtons: Qt.LeftButton | Qt.RightButton; onClicked: e => { const q = zm.mapToItem(null, e.x, e.y); e.button === Qt.RightButton ? w.menueTitel(z.d, q.x, q.y) : z.spielt(); } }
    }
    // ---------- Ein Titel: Film, Serie, Staffel, Folge, Album, Interpret oder Sammlung
    Component {
        id: titelseite
        Item {
            id: ts
            property alias rollt: fl
            readonly property var d: w.daten || {}
            readonly property bool ton: ["album", "artist"].includes(d.kind)
            readonly property var naechste: d.deck || null
            Ecken { id: gross; width: parent.width; height: Math.min(460, parent.height * .7); radius: 22; oben: true; quelle: w.bild(ts.d.art || "", 1600); opacity: da ? .75 * Math.max(0, 1 - fl.contentY / 420) : 0; Behavior on opacity { NumberAnimation { duration: Stil.kurz } } }
            Rectangle { anchors.fill: gross; gradient: Gradient { GradientStop { position: 0; color: Qt.rgba(.07, .08, .10, .25) } GradientStop { position: 1; color: Qt.rgba(.07, .08, .10, 1) } } radius: 22; visible: gross.da; opacity: gross.opacity / .75 }
            Flickable {
                id: fl
                anchors.fill: parent
                interactive: false
                clip: true
                contentHeight: sp.height + 110
                Column {
                    id: sp
                    x: 34; y: 78
                    width: fl.width - 72
                    spacing: 22
                    Row {
                        visible: !!w.daten
                        width: parent.width
                        spacing: 30
                        Rundbild { id: pl; visible: sp.width > 620; width: visible ? ts.ton ? 220 : ts.d.kind === "episode" ? 320 : 200 : 0; height: ts.ton ? 220 : ts.d.kind === "episode" ? 180 : 300; radius: ts.d.kind === "artist" ? 110 : 20; quelle: w.bild(ts.d.kind === "episode" ? ts.d.still || ts.d.th : ts.d.th, 640); ersatz: ts.ton ? "music-note" : "movie-open" }
                        Column {
                            width: parent.width - pl.width - 30
                            spacing: 10
                            Wort { visible: !!text; text: ts.d.kind === "episode" || ts.d.kind === "season" ? ts.d.show || "" : ts.d.by || ""; color: Stil.akzent; font.weight: 600; MouseArea { anchors.fill: parent; enabled: !!ts.d.showrk; cursorShape: Qt.PointingHandCursor; onClicked: w.oeffne({kind: "show", rk: ts.d.showrk, t: ts.d.show}) } }
                            Wort { width: parent.width; text: ts.d.t || ""; font.pixelSize: 32; font.weight: 700; wrapMode: Text.Wrap; maximumLineCount: 2 }
                            Wort { visible: !!ts.d.tag; width: parent.width; text: ts.d.tag || ""; color: Stil.matt; font.italic: true }
                            Wort { width: parent.width; color: Stil.matt; text: [ts.d.kind === "episode" ? "Staffel " + ts.d.s + ", Folge " + ts.d.e : ts.d.y, w.dauer(ts.d.dur || 0), ts.d.age ? "ab " + String(ts.d.age).replace(/^\D+/, "") : "", ts.d.n && !ts.ton ? ts.d.n + (ts.d.kind === "collection" ? " Titel" : " Folgen") : "", ((ts.d.media || [])[0] || {parts: [{}]}).parts[0].video ? ts.d.media[0].parts[0].video[0] : ""].concat((ts.d.marks || []).map(m => m[0] + " " + m[1])).filter(Boolean).join("   ·   ") }
                            Flow {
                                width: parent.width
                                spacing: 10
                                topPadding: 6; bottomPadding: 4
                                Knopf { visible: ts.d.kind !== "artist"; an: true; hoch: 44; n: "play"; text: ts.naechste ? "S" + ts.naechste.s + " E" + ts.naechste.e + (ts.naechste.off > 0 ? " weiter" : " abspielen") : ts.d.off > 0 && !ts.d.seen ? "Weiter bei " + w.zeit(ts.d.off) : "Abspielen"; onKlick: w.spiele(ts.naechste || ts.d) }
                                Knopf { visible: !ts.naechste && ts.d.off > 0 && !ts.d.seen; hoch: 44; n: "replay"; text: "Von vorn"; onKlick: w.spiele(ts.d, 0) }
                                Knopf { visible: ["movie", "episode", "show", "season"].includes(ts.d.kind); hoch: 44; n: ts.d.seen ? "check-circle" : "check-circle-outline"; text: ts.d.seen ? "Gesehen" : "Ungesehen"; onKlick: w.gesehen(ts.d, !ts.d.seen) }
                                Knopf { visible: !["artist", "collection"].includes(ts.d.kind); hoch: 44; n: ts.d.da ? "cloud-check" : "cloud-download"; text: ts.d.da ? "Auf dem Laptop" : "Mitnehmen"; onKlick: w.mitnehmen(ts.d, !ts.d.da) }
                                Knopf { visible: ts.d.kind !== "artist"; hoch: 44; n: "playlist-plus"; onKlick: w.reihe(ts.d, false) }
                            }
                            Wort { visible: !!ts.d.text; width: Math.min(parent.width, 820); text: ts.d.text || ""; wrapMode: Text.Wrap; lineHeight: 1.25; maximumLineCount: mehr ? 60 : 5; property bool mehr: false; MouseArea { anchors.fill: parent; onClicked: parent.mehr = !parent.mehr } }
                            Wort { visible: !!text; width: parent.width; text: [].concat(ts.d.genres || []).map(g => g.t || g).join(", "); color: Stil.matt; font.pixelSize: 13 }
                        }
                    }
                    // Folgen einer Staffel mit Standbild und Inhalt
                    Column {
                        visible: ts.d.kind === "season"
                        width: parent.width
                        spacing: 6
                        Repeater {
                            model: ts.d.kind === "season" ? ts.d.items || [] : []
                            Rectangle {
                                width: sp.width; height: 122; radius: 20; color: fm.containsMouse ? Qt.rgba(1, 1, 1, .1) : "transparent"
                                MouseArea { id: fm; anchors.fill: parent; hoverEnabled: true; acceptedButtons: Qt.LeftButton | Qt.RightButton; onClicked: e => { const q = fm.mapToItem(null, e.x, e.y); e.button === Qt.RightButton ? w.menueTitel(modelData, q.x, q.y) : w.oeffne(modelData); } }
                                Plakat { x: 10; y: 10; width: 181; height: 102; bildH: 102; haupt: w; d: Object.assign({}, modelData, {t: "", show: ""}) ; clip: true }
                                Column { x: 210; y: 14; width: parent.width - 300; spacing: 5; Wort { width: parent.width; text: modelData.e + ". " + modelData.t; font.weight: 600; font.pixelSize: 16 } Wort { width: parent.width; text: modelData.text || ""; color: Stil.matt; font.pixelSize: 13; wrapMode: Text.Wrap; maximumLineCount: 3 } }
                                Wort { anchors { right: parent.right; rightMargin: 20 } y: 14; text: w.dauer(modelData.dur || 0); font.pixelSize: 13; color: Stil.matt }
                            }
                        }
                    }
                    Column { visible: ts.d.kind === "album"; width: parent.width; Repeater { model: ts.d.kind === "album" ? ts.d.items || [] : []; Zeile { width: sp.width; d: modelData; nr: modelData.e || index + 1; onSpielt: w.los(ts.d.items, index) } } }
                    Regal { dinge: ts.d.kind === "show" || ts.d.kind === "artist" ? ts.d.items || [] : []; t: ts.d.kind === "artist" ? "Alben" : "Staffeln"; haupt: w }
                    Regal { dinge: ts.d.after ? [ts.d.after] : []; t: "Nächste Folge"; haupt: w }
                    Flow { visible: ts.d.kind === "collection"; width: parent.width; spacing: 16; Repeater { model: ts.d.kind === "collection" ? ts.d.items || [] : []; Plakat { width: 156; height: 284; haupt: w; d: modelData } } }
                    Repeater { model: ts.d.sets || []; Regal { t: modelData.t; dinge: modelData.items; haupt: w } }
                    Item {
                        visible: (ts.d.cast || []).length > 0
                        width: parent.width; height: 196
                        Wort { height: 36; x: 4; text: "Besetzung"; font.pixelSize: 18; font.weight: 700 }
                        ListView { id: bl; y: 42; width: parent.width; height: 154; orientation: ListView.Horizontal; interactive: contentWidth > width; spacing: 16; clip: true; model: ts.d.cast || []; delegate: Column { width: 96; spacing: 4; Rundbild { width: 96; height: 96; radius: 48; oben: true; quelle: w.bild(modelData.th || "", 320); ersatz: "account" } Wort { width: 96; horizontalAlignment: Text.AlignHCenter; text: modelData.t; font.pixelSize: 13; font.weight: 600 } Wort { width: 96; horizontalAlignment: Text.AlignHCenter; text: modelData.role || ""; font.pixelSize: 12; color: Stil.matt } } }
                    }
                    Regal { dinge: ts.d.like || []; t: "Ähnliche Titel"; haupt: w }
                }
            }
        }
    }
    // ---------- Videos und Musik vom Laptop
    Component {
        id: eigene
        Item {
            property alias rollt: g
            readonly property bool film: w.blick.art === "filme"
            function auf(i) { const d = eigen.nimm(i), l = eigen.vonArt(d.art); w.kino_(d.art, l, l.findIndex(x => x.path === d.path)); }
            GridView {
                id: g
                anchors { fill: parent; topMargin: 18; leftMargin: 18; rightMargin: 24 }
                interactive: false; clip: true
                cellWidth: parent.film ? Math.floor(width / Math.max(1, Math.round(width / 290))) : width
                cellHeight: parent.film ? (cellWidth - 16) * .5625 + 48 : 54
                model: eigen
                delegate: Item {
                    id: ez
                    required property int index
                    required property string name
                    readonly property var d: eigen.nimm(index)
                    width: g.cellWidth; height: g.cellHeight
                    Item {
                        visible: g.parent.film
                        anchors { fill: parent; rightMargin: 16; bottomMargin: 10 }
                        Rundbild { width: parent.width; height: parent.height - 38; radius: 16; quelle: g.parent.film && ez.d.path ? dienst.adresse("x/bild", {art: "datei", root: ez.d.root, path: ez.d.path, size: 640, v: ez.d.zeit}) : ""; ersatz: "movie-open" }
                        Rectangle { visible: !!ez.d.dauer; anchors { right: parent.right; rightMargin: 8 } y: parent.height - 70; height: 22; width: du.implicitWidth + 16; radius: 11; color: Qt.rgba(0, 0, 0, .65); Wort { id: du; x: 8; height: 22; text: ez.d.dauer || ""; font.pixelSize: 12 } }
                        Wort { y: parent.height - 32; width: parent.width; height: 24; text: ez.name.replace(/\.\w{2,4}$/, ""); font.weight: 600; font.pixelSize: 14 }
                    }
                    Rectangle { visible: !g.parent.film; anchors.fill: parent; radius: 18; color: em.containsMouse ? Qt.rgba(1, 1, 1, .09) : "transparent"; Bild { x: 16; anchors.verticalCenter: parent.verticalCenter; n: "music-note"; gr: 22; farbe: "#a98bff" } Column { x: 54; anchors.verticalCenter: parent.verticalCenter; width: parent.width - 150; Wort { width: parent.width; text: ez.name.replace(/\.\w{2,4}$/, ""); font.weight: 500 } Wort { visible: !!text; width: parent.width; text: (ez.d.path || "").split("/").slice(0, -1).join(" · "); font.pixelSize: 12; color: Stil.matt } } Wort { anchors { right: parent.right; rightMargin: 18 } height: parent.height; text: ez.d.dauer || ""; font.pixelSize: 13; color: Stil.matt } }
                    MouseArea {
                        id: em
                        anchors.fill: parent; hoverEnabled: true; acceptedButtons: Qt.LeftButton | Qt.RightButton
                        onClicked: e => {
                            if (e.button === Qt.LeftButton) return g.parent.auf(ez.index);
                            const q = em.mapToItem(null, e.x, e.y), d = ez.d;
                            w.menue.zeig(q.x, q.y, [{t: "Abspielen", n: "play", f: () => g.parent.auf(ez.index)}, {t: "Als Nächstes abspielen", n: "playlist-play", f: () => kino.reihe([d], true)}, {t: "Zur Warteschlange hinzufügen", n: "playlist-plus", f: () => kino.reihe([d], false)}, {hr: 1}, {t: "Im Ordner zeigen", n: "folder-open", f: () => dienst.starte("raidpool-dateien", ["rp:" + d.root + "/" + d.path])}]);
                        }
                    }
                }
            }
        }
    }
    function kino_(art, l, i) { kino.zeig(art, l, i); if (art === "audio") { kino.mini = true; tasten(); } }
    // ---------- Konto wählen
    Component {
        id: konto
        Item {
            property var rollt: null
            Column {
                anchors.centerIn: parent
                width: Math.min(560, parent.width - 60)
                spacing: 18
                Bild { anchors.horizontalCenter: parent.horizontalCenter; n: "plex"; gr: 54; farbe: "#ffb13d" }
                Wort { width: parent.width; horizontalAlignment: Text.AlignHCenter; text: "Wer schaut hier?"; font.pixelSize: 26; font.weight: 700 }
                Wort { width: parent.width; horizontalAlignment: Text.AlignHCenter; wrapMode: Text.Wrap; color: Stil.matt; text: w.code ? "Mit dem Handy scannen oder plex.tv/link öffnen und den Code eingeben. Danach geht es hier von selbst weiter." : "Verbinde einmal dein Plex-Konto. Danach siehst du hier deine eigenen und die gemeinsamen Mediatheken, mit deinem Stand." }
                Row {
                    visible: !!w.code
                    anchors.horizontalCenter: parent.horizontalCenter
                    spacing: 28
                    Rectangle { width: 190; height: 190; radius: 20; color: "white"; Image { anchors { fill: parent; margins: 14 } sourceSize: Qt.size(324, 324); source: w.code ? "data:image/svg+xml;utf8," + encodeURIComponent(w.code.qr) : "" } }
                    Column { anchors.verticalCenter: parent.verticalCenter; spacing: 12; Wort { text: w.code ? w.code.code : ""; font.pixelSize: 44; font.weight: 700; font.letterSpacing: 6 } Knopf { n: "open-in-new"; text: "Hier im Browser bestätigen"; onKlick: Qt.openUrlExternally(w.code.url) } }
                }
                Wort { visible: !!w.codeFehler; width: parent.width; horizontalAlignment: Text.AlignHCenter; wrapMode: Text.Wrap; color: "#ff7d76"; text: w.codeFehler }
                Row { visible: !w.code; anchors.horizontalCenter: parent.horizontalCenter; spacing: 10; Knopf { an: true; hoch: 46; n: "qrcode"; text: "Mit meinem Plex-Konto"; onKlick: w.anmelden() } Knopf { visible: !!w.daten && !!w.daten.link && w.daten.link.admin !== false; hoch: 46; n: "server"; text: "Konto des Servers"; onKlick: dienst.tu("x/plextu", {do: "link", link: {do: "own"}}, (r, e) => e ? w.codeFehler = e : w.verbunden("")) } }
            }
        }
    }
    darueber: [
        Ansicht {
            id: kino
            kino: true
            haupt: w
            opacity: w.musik ? 0 : 1
            enabled: !w.musik
            x: gross ? 0 : mini ? w.width - width - 34 : 22 + w.menueBreit + 12; y: gross ? 0 : mini ? w.height - height - 34 : 74
            width: mini ? 400 : gross ? w.width : w.width - w.menueBreit - 56; height: mini ? 225 : gross ? w.height : w.height - 96
        }
    ]
}
