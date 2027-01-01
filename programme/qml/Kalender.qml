import QtQuick
import QtQuick.Window
import "."

// Kalender: alle Kalender aus Home Assistant und einer, der nur auf diesem Laptop liegt (Dienst: lib/kalender.py)
Programm {
    id: w
    merkname: "kalender"
    zeichen: "calendar-month"
    farbe: "#5aa2ff"
    kopf: "Kalender"
    title: "Kalender"
    unter: wort ? "Suche: " + wort : art === "woche" ? spanne(von, plus(bis, -1)) : art === "tag" ? tagText(at) : art === "liste" ? "Die nächsten Wochen" : at.toLocaleDateString(de, "MMMM yyyy")
    readonly property var de: Qt.locale("de_DE")
    readonly property var palette_: ["#5aa2ff", "#ff8a3c", "#5fd08a", "#a98bff", "#ff7eb0", "#2fcfc0", "#ffd45c", "#f0605e", "#4fbdf5", "#c0ca5a"]
    readonly property var laut: /zustellung|deliver|paket|paketdienst|kinostart|haushaltsger|home_connect|planung/i   // füllen sich von selbst und wären sonst zu laut
    property string art: dienst.einstellung("kalenderArt", "monat")
    property date at: tag0(new Date())
    property var cals: []
    property var an: ({})
    property var farben: ({})
    property var alle: []
    property bool off: false
    property bool laedt: false
    property string fehler
    property string wort
    property int turn: 0
    property var merk: ({})
    property real jetzt: Date.now()
    property var ziehtWas: null                     // gezogener Termin in Woche und Tag
    Timer { interval: 30000; repeat: true; running: w.visible; onTriggered: w.jetzt = Date.now() }
    Timer { interval: 300000; repeat: true; running: w.visible; onTriggered: w.lade(true) }
    onActiveChanged: if (active && Date.now() - zuletzt > 60000) lade(true)
    property real zuletzt: 0

    // ---------- Tage
    function tag0(d) { return new Date(d.getFullYear(), d.getMonth(), d.getDate()); }
    function plus(d, n) { return new Date(d.getFullYear(), d.getMonth(), d.getDate() + n); }
    function montag(d) { return plus(d, -((d.getDay() + 6) % 7)); }
    function gleich(a, b) { return a.getFullYear() === b.getFullYear() && a.getMonth() === b.getMonth() && a.getDate() === b.getDate(); }
    function iso(d) { return Qt.formatDate(d, "yyyy-MM-dd"); }
    function hm(t) { return Qt.formatTime(new Date(t), "HH:mm"); }
    function tagText(d) { return new Date(d).toLocaleDateString(de, "dddd, d. MMMM yyyy"); }
    function spanne(a, b) { return a.toLocaleDateString(de, a.getMonth() === b.getMonth() ? "d." : "d. MMM") + " bis " + b.toLocaleDateString(de, "d. MMMM yyyy"); }
    readonly property date von: art === "monat" ? montag(new Date(at.getFullYear(), at.getMonth(), 1)) : art === "woche" ? montag(at) : at
    readonly property int tage: art === "monat" ? Math.ceil(Math.round((new Date(at.getFullYear(), at.getMonth() + 1, 0) - von) / 864e5 + 1) / 7) * 7 : art === "woche" ? 7 : art === "tag" ? 1 : 60
    readonly property date bis: plus(von, tage)
    readonly property var liste: alle.filter(e => sichtbar(e.cal))
    readonly property var punkteTage: { const p = {}; for (const e of liste) for (let d = tag0(new Date(e.s)), n = 0; d.getTime() < e.e && n < 62; d = plus(d, 1), n++) p[iso(d)] = true; return p; }
    function sichtbar(id) { return an[id] !== undefined ? an[id] : !laut.test(id); }
    function farbeVon(id) { return farben[id] || palette_[Math.max(0, cals.findIndex(c => c.id === id)) % palette_.length]; }
    function kann(id, f) { const c = cals.find(x => x.id === id); return !!c && !!(c.kann & f); }
    function calName(id) { return (cals.find(x => x.id === id) || {n: ""}).n; }
    function am(d) { const a = d.getTime(), z = plus(d, 1).getTime(); return liste.filter(e => e.s < z && e.e > a); }

    // ---------- Laden: sofort was hier liegt, dann frisch vom Server
    Component.onCompleted: { try { cals = JSON.parse(dienst.einstellung("kalenderCals", "[]")); } catch (e) {} const m = /^(?:rp:)?(\d{4})-(\d\d)-(\d\d)$/.exec(start || ""); if (m) at = new Date(+m[1], m[2] - 1, +m[3]); lade(); }
    Connections { target: dienst; function onStand() { if (dienst.da && !w.zuletzt) w.lade(); } }
    function nimm(r) { const c = JSON.stringify(r.cals); if (c !== JSON.stringify(cals)) { cals = r.cals; dienst.stelle("kalenderCals", c); } an = Object.assign({}, r.an, eigenAn); farben = Object.assign({}, r.farbe, eigenFarbe); const s = JSON.stringify(r.l); if (s !== nimm.s) { nimm.s = s; alle = r.l; } }
    property var eigenAn: ({})
    property var eigenFarbe: ({})
    function lade(frisch) {
        if (!dienst.da) return;
        const n = ++turn, suche_ = !!wort, a = suche_ ? plus(tag0(new Date()), -200).getTime() : von.getTime(), z = suche_ ? plus(tag0(new Date()), 500).getTime() : bis.getTime(), q = {a: String(a), z: String(z)}, k = a + "|" + z + "|" + wort;
        if (suche_) q.q = wort;
        fehler = ""; laedt = true; zuletzt = Date.now();
        if (merk[k]) nimm(merk[k]);
        else if (!frisch) dienst.frage("os/mit/kal", Object.assign({alt: 1}, q), (r, e) => { if (n === turn && !e && laedt) nimm(r); });
        if (frisch) q.neu = 1;
        dienst.frage("os/mit/kal", q, (r, e) => {
            if (n !== turn) return;
            laedt = false;
            if (e) return void (fehler = e);
            off = !!r.off; merk[k] = r; nimm(r);
            if (r.fehlt.length && !r.off) fehler = "Gerade nicht erreichbar: " + r.fehlt.join(", ");
        });
    }
    function zeig(d, a) { at = tag0(d); if (a) art = a; }
    onVonChanged: Qt.callLater(lade)
    onArtChanged: { dienst.stelle("kalenderArt", art); karte.weg(); Qt.callLater(lade); }
    function blaettern(n) { karte.weg(); at = n === 0 ? tag0(new Date()) : art === "monat" ? new Date(at.getFullYear(), at.getMonth() + n, 1) : plus(at, n * (art === "woche" ? 7 : art === "tag" ? 1 : 30)); }

    // ---------- Menü: kleiner Monat und Kalender
    punkte: [{id: "neu", t: "Neuer Termin", n: "plus"}, {kopf: "Kalender"}].concat(cals.map(c => ({id: "k:" + c.id, t: c.n, n: sichtbar(c.id) ? "checkbox-marked" : "checkbox-blank-outline", farbe: farbeVon(c.id)})))
    menueOben: Minimonat { visible: !w.klein; x: 6; width: w.menueBreit - 12; height: visible ? implicitHeight + 12 : 0; gewaehlt: w.at; punkte: w.punkteTage; onNimmt: d => w.zeig(d) }
    onGehe: id => { if (id === "neu") return neu(); const c = id.slice(2), x = {}; x[c] = !sichtbar(c); eigenAn = Object.assign({}, eigenAn, x); an = Object.assign({}, an, x); setz({cals: an}); }
    onRechts_: (id, x, y) => { if (!id.startsWith("k:")) return; const c = id.slice(2); menue.zeig(x, y, [{kopf: calName(c)}, {t: "Nur diesen zeigen", n: "eye-outline", f: () => { const a = {}; for (const k of cals) a[k.id] = k.id === c; eigenAn = a; an = a; setz({cals: a}); }}, {t: "Alle zeigen", n: "calendar-month", f: () => { const a = {}; for (const k of cals) a[k.id] = true; eigenAn = a; an = a; setz({cals: a}); }}, {hr: 1}, {t: "Farbe", n: "palette", unter: palette_.map((f, i) => ({t: ["Blau", "Orange", "Grün", "Lila", "Rosa", "Türkis", "Gelb", "Rot", "Hellblau", "Oliv"][i], an: farbeVon(c) === f, f: () => { const o = {}; o[c] = f; eigenFarbe = Object.assign({}, eigenFarbe, o); farben = Object.assign({}, farben, o); setz({calc: farben}); }}))}]); }
    function setz(d) { dienst.tu("x/bereich", {key: "_setz", arg: {do: "setze", d}}, () => {}); }

    // ---------- Anlegen, ändern, löschen
    function neu(s, e, voll) {
        const h = new Date(); let a = s;
        if (!a) { a = new Date(at.getFullYear(), at.getMonth(), at.getDate(), Math.min(22, h.getHours() + 1)); }
        form.zeig(null, a, e || new Date(a.getTime() + 36e5), !!voll);
    }
    function wasNun(e, text, f) {   // bei Serien fragen, was gemeint ist
        if (!e.rid && !e.rule) return f("alle");
        frage.frage({t: text, s: "„" + e.n + "“ wiederholt sich.", mehr: [{t: "Nur diesen", f: () => f("nur")}, {t: "Diesen und alle danach", f: () => f("ab")}]});
    }
    function sende(b, text) {
        dienst.tu("os/mit/kal", b, (r, e) => { if (e) { frage.frage({t: "Das hat nicht geklappt", s: e, ja: "Gut"}); ziehtWas = null; return lade(true); } merk = {}; ziehtWas = null; if (text) sag(text); lade(true); });
    }
    function loesche(e) {
        karte.weg();
        const los = was => sende({alt: {cal: e.cal, uid: e.uid, rid: e.rid, was}}, "Gelöscht");
        if (e.rid || e.rule) return wasNun(e, "Welche Termine löschen?", los);
        frage.frage({t: "„" + e.n + "“ löschen?", s: e.cal === "lokal" ? "Der Termin liegt nur auf diesem Laptop." : "Der Termin verschwindet auch auf deinen anderen Geräten.", ja: "Löschen", rot: true, f: () => los("alle")});
    }
    function wandle(e, s, z) {   // verschoben oder verlängert
        const neuE = {n: e.n, d: e.d, l: e.l, voll: e.voll, s: Qt.formatDateTime(new Date(s), "yyyy-MM-ddTHH:mm"), e: Qt.formatDateTime(new Date(z), "yyyy-MM-ddTHH:mm"), rule: ""};
        ziehtWas = Object.assign({}, e, {s, e: z});
        const los = was => sende({cal: e.cal, neu: Object.assign(neuE, {rule: was === "ab" ? e.rule : ""}), alt: {cal: e.cal, uid: e.uid, rid: e.rid, was}}, "Verschoben");
        if (e.rid || e.rule) { wasNun(e, "Welche Termine verschieben?", los); ziehtWas = null; } else los("alle");
    }
    property var gitter: null
    function raster() { const q = gitter.mapToItem(null, gitter.parent.links, 0); return {x: q.x, y: q.y, b: gitter.parent.breite, st: gitter.parent.st, r: gitter.contentY}; }
    function rasterZu(h) { gitter.contentY = Math.max(0, Math.min(gitter.contentHeight - gitter.height, h * gitter.parent.st)); }
    function aendern(e) { return !!e.uid && kann(e.cal, 2); }

    rechts: [
        Suchfeld { id: suche; visible: w.width > 980; width: w.klein ? 160 : 210; leer: "Termine suchen"; onLos: t => { w.wort = t.length > 1 ? t : ""; w.lade(); } onFertig: w.tasten() },
        Row { spacing: 4; Repeater { model: [["tag", "Tag"], ["woche", "Woche"], ["monat", "Monat"], ["liste", "Liste"]]; Knopf { hoch: 34; text: modelData[1]; an: w.art === modelData[0] && !w.wort; onKlick: { suche.weg(); w.wort = ""; w.art = modelData[0]; } } } },
        Row { spacing: 2; Knopf { hoch: 34; leer: true; n: "chevron-left"; onKlick: w.blaettern(-1) } Knopf { hoch: 34; text: "Heute"; onKlick: w.blaettern(0) } Knopf { hoch: 34; leer: true; n: "chevron-right"; onKlick: w.blaettern(1) } },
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
                if (strg && c === Qt.Key_F) suche.auf(); else if (strg && c === Qt.Key_W) w.close();
                else if (strg && c === Qt.Key_N || c === Qt.Key_N) w.neu();
                else if (c === Qt.Key_Left) w.blaettern(-1); else if (c === Qt.Key_Right) w.blaettern(1); else if (c === Qt.Key_H) w.blaettern(0);
                else if (c === Qt.Key_T) w.art = "tag"; else if (c === Qt.Key_W) w.art = "woche"; else if (c === Qt.Key_M) w.art = "monat"; else if (c === Qt.Key_L) w.art = "liste";
                else if (c === Qt.Key_Escape) karte.weg();
                else return;
                k.accepted = true;
            }
            Loader { anchors { fill: parent; margins: 10; bottomMargin: fuss.visible ? 34 : 10 } sourceComponent: w.wort || w.art === "liste" ? liste_ : w.art === "monat" ? monat : woche }
            Wort { id: fuss; visible: !!text; x: 18; anchors { bottom: parent.bottom; bottomMargin: 8 } font.pixelSize: 13; color: Stil.matt; text: w.off ? "Ohne Verbindung. Du siehst den letzten Stand, der Kalender dieses Laptops geht trotzdem." : w.fehler }
        }
    ]

    // ---------- Monat
    Component {
        id: monat
        Item {
            id: mo
            readonly property int wochen: w.tage / 7
            readonly property real hoehe: (height - 26) / wochen
            WheelHandler { property real z: 0; onWheel: e => { z += e.angleDelta.y; if (Math.abs(z) >= 120) { w.blaettern(z > 0 ? -1 : 1); z = 0; } } }
            Row { Repeater { model: ["Montag", "Dienstag", "Mittwoch", "Donnerstag", "Freitag", "Samstag", "Sonntag"]; Wort { width: mo.width / 7; height: 24; leftPadding: 10; text: mo.width > 760 ? modelData : modelData.slice(0, 2); font.pixelSize: 12; font.weight: 600; color: Stil.matt } } }
            Repeater {
                model: mo.wochen
                Item {
                    id: wo
                    readonly property date a: w.plus(w.von, index * 7)
                    readonly property real breite: mo.width / 7
                    readonly property int platz: Math.max(1, Math.floor((height - 34) / 23))
                    // Jeder Termin bekommt in seiner Woche eine Spur, mehrtägige laufen als Balken durch
                    readonly property var balken: {
                        const a0 = a.getTime(), tage = [0, 1, 2, 3, 4, 5, 6, 7].map(i => w.plus(a, i).getTime()), l = w.liste.filter(e => e.s < tage[7] && e.e > a0), spur = [[], [], [], [], [], [], []], out = [], mehr = [0, 0, 0, 0, 0, 0, 0];
                        const mass = l.map(e => { let p = 0, q = 6; while (p < 6 && tage[p + 1] <= e.s) p++; while (q > p && tage[q] >= e.e) q--; return {e, p, q, lang: q > p || e.voll}; }).sort((x, y) => x.p - y.p || (y.q - y.p) - (x.q - x.p) || y.lang - x.lang || x.e.s - y.e.s);
                        for (const x of mass) { let s = 0; while (true) { let frei = true; for (let i = x.p; i <= x.q; i++) if (spur[i][s]) frei = false; if (frei) break; s++; } for (let i = x.p; i <= x.q; i++) spur[i][s] = true; x.s = s; }
                        const voll = spur.map(x => x.length > platz);
                        for (const x of mass) { let eng = false; for (let i = x.p; i <= x.q; i++) if (voll[i]) eng = true; if (x.s < (eng ? platz - 1 : platz)) out.push(x); else for (let i = x.p; i <= x.q; i++) mehr[i]++; }
                        return {out, mehr};
                    }
                    y: 26 + index * mo.hoehe; width: mo.width; height: mo.hoehe
                    Repeater {
                        model: 7
                        Rectangle {
                            id: ze
                            readonly property date d: w.plus(wo.a, index)
                            readonly property bool heute: (w.jetzt, w.gleich(d, new Date()))
                            x: index * wo.breite + 2; y: 2; width: wo.breite - 4; height: wo.height - 4; radius: 16
                            color: w.gleich(d, w.at) ? Qt.rgba(1, 1, 1, .13) : zm.containsMouse ? Qt.rgba(1, 1, 1, .09) : index > 4 ? Qt.rgba(1, 1, 1, .03) : Qt.rgba(1, 1, 1, .055)
                            opacity: d.getMonth() === w.at.getMonth() ? 1 : .5
                            Rectangle { visible: ze.heute; x: 6; y: 5; width: 26; height: 26; radius: 13; color: Stil.akzent }
                            Wort { x: 6; y: 5; width: 26; height: 26; horizontalAlignment: Text.AlignHCenter; text: ze.d.getDate(); font.pixelSize: 13; font.weight: 700; color: ze.heute ? Stil.aufAkzent : Stil.ink }
                            Wort { visible: wo.balken.mehr[index] > 0; x: 10; anchors { bottom: parent.bottom; bottomMargin: 3 } text: "und " + wo.balken.mehr[index] + " weitere"; font.pixelSize: 11; color: Stil.matt }
                            MouseArea { id: zm; anchors.fill: parent; hoverEnabled: true; onClicked: e => { karte.weg(); w.at = w.tag0(ze.d); if (wo.balken.mehr[index] && e.y > height - 24) w.art = "tag"; } onDoubleClicked: w.neu(new Date(ze.d.getFullYear(), ze.d.getMonth(), ze.d.getDate(), 9)) }
                        }
                    }
                    Repeater {
                        model: wo.balken.out
                        Rectangle {
                            id: ba
                            readonly property var e: modelData.e
                            readonly property color f: w.farbeVon(e.cal)
                            x: modelData.p * wo.breite + 7; y: 34 + modelData.s * 23; width: (modelData.q - modelData.p + 1) * wo.breite - 14; height: 21; radius: 8
                            color: modelData.lang ? Qt.rgba(f.r, f.g, f.b, bm.containsMouse ? .55 : .38) : bm.containsMouse ? Qt.rgba(1, 1, 1, .14) : "transparent"
                            opacity: e.e < w.jetzt ? .6 : 1
                            Rectangle { visible: !modelData.lang; x: 5; anchors.verticalCenter: parent.verticalCenter; width: 8; height: 8; radius: 4; color: ba.f }
                            Wort { x: modelData.lang ? 8 : 18; width: parent.width - x - 5; height: 21; text: (ba.e.voll || modelData.lang ? "" : w.hm(ba.e.s) + " ") + ba.e.n; font.pixelSize: 12; font.weight: 500 }
                            MouseArea { id: bm; anchors.fill: parent; hoverEnabled: true; acceptedButtons: Qt.LeftButton | Qt.RightButton; onClicked: karte.zeig(ba.e, ba) ; onDoubleClicked: if (w.aendern(ba.e)) w.bearbeite(ba.e) }
                        }
                    }
                }
            }
        }
    }

    // ---------- Woche und Tag: Stundenraster zum Ziehen
    Component {
        id: woche
        Item {
            id: wk
            readonly property int n: w.tage
            readonly property real links: 54
            readonly property real breite: (width - links - 12) / n
            readonly property real st: 54                     // Höhe einer Stunde
            readonly property var ganz: { const l = w.liste.filter(e => (e.voll || e.e - e.s >= 864e5) && e.s < w.bis.getTime() && e.e > w.von.getTime()), spur = []; return l.map(e => { let p = 0, q = n - 1; while (p < n - 1 && w.plus(w.von, p + 1).getTime() <= e.s) p++; while (q > p && w.plus(w.von, q).getTime() >= e.e) q--; let s = 0; while ((spur[s] || []).some(x => x[0] <= q && x[1] >= p)) s++; (spur[s] = spur[s] || []).push([p, q]); return {e, p, q, s}; }); }
            readonly property int spuren: ganz.reduce((a, x) => Math.max(a, x.s + 1), 0)
            readonly property real oben: 56 + Math.min(5, spuren) * 25 + (spuren ? 6 : 0)
            function zeit(y) { return Math.max(0, Math.min(1440, Math.round(y / st * 4) * 15)); }
            function datum(i, m) { const d = w.plus(w.von, i); return new Date(d.getFullYear(), d.getMonth(), d.getDate(), 0, m); }
            Component.onCompleted: { w.gitter = wf; const h = w.tage === 1 || w.von <= new Date() && new Date() < w.bis ? new Date().getHours() - 2 : 7; wr.geh((h < 7 ? Math.max(0, h) : h > 15 ? h - 7 : 7) * st, true); }
            Row { x: wk.links; Repeater { model: wk.n; Item { readonly property date d: w.plus(w.von, index); readonly property bool heute: (w.jetzt, w.gleich(d, new Date())); width: wk.breite; height: 54; Wort { anchors.horizontalCenter: parent.horizontalCenter; height: 20; text: parent.d.toLocaleDateString(w.de, wk.n === 1 ? "dddd" : "ddd"); font.pixelSize: 12; color: parent.heute ? Stil.akzent : Stil.matt; font.weight: 600 } Rectangle { visible: parent.heute; anchors.horizontalCenter: parent.horizontalCenter; y: 20; width: 32; height: 32; radius: 16; color: Stil.akzent } Wort { anchors.horizontalCenter: parent.horizontalCenter; y: 20; height: 32; text: parent.d.getDate(); font.pixelSize: 18; font.weight: 700; color: parent.heute ? Stil.aufAkzent : Stil.ink } MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: { w.at = w.tag0(parent.d); w.art = "tag"; } } } } }
            Wort { visible: wk.spuren > 0; x: 0; y: 56; width: wk.links - 10; height: 22; horizontalAlignment: Text.AlignRight; text: "Ganztag"; font.pixelSize: 10; color: Stil.matt }
            Repeater { model: wk.ganz.filter(x => x.s < 5); Rectangle { id: gz; readonly property color f: w.farbeVon(modelData.e.cal); x: wk.links + modelData.p * wk.breite + 2; y: 56 + modelData.s * 25; width: (modelData.q - modelData.p + 1) * wk.breite - 4; height: 23; radius: 9; color: Qt.rgba(f.r, f.g, f.b, gm.containsMouse ? .55 : .4); Wort { x: 9; width: parent.width - 14; height: 23; text: modelData.e.n; font.pixelSize: 12; font.weight: 600 } MouseArea { id: gm; anchors.fill: parent; hoverEnabled: true; onClicked: karte.zeig(modelData.e, gz); onDoubleClicked: if (w.aendern(modelData.e)) w.bearbeite(modelData.e) } } }
            Rectangle { y: wk.oben - 1; width: parent.width; height: 1; color: Stil.linie }
            Flickable {
                id: wf
                anchors { fill: parent; topMargin: wk.oben }
                interactive: false; clip: true; contentHeight: 24 * wk.st + 10
                Repeater { model: 24; Item { y: index * wk.st; width: wf.width; height: wk.st; Wort { visible: index > 0; width: wk.links - 10; y: -9; height: 18; horizontalAlignment: Text.AlignRight; text: index + ":00"; font.pixelSize: 11; color: Stil.matt } Rectangle { visible: index > 0; x: wk.links; width: parent.width - x; height: 1; color: Qt.rgba(1, 1, 1, .09) } } }
                Repeater {
                    model: wk.n
                    Item {
                        id: sp
                        readonly property int nr: index
                        readonly property date d: w.plus(w.von, index)
                        readonly property real t0: d.getTime()
                        function minute(t) { const x = new Date(t); return t <= t0 ? 0 : t >= w.plus(d, 1).getTime() ? 1440 : x.getHours() * 60 + x.getMinutes(); }
                        // Was sich überschneidet, steht nebeneinander
                        readonly property var l: {
                            const roh = w.am(d).filter(e => !e.voll && e.e - e.s < 864e5).map(e => w.ziehtWas && w.ziehtWas.uid === e.uid && w.ziehtWas.rid === e.rid && w.ziehtWas.cal === e.cal ? w.ziehtWas : e).map(e => ({e, a: minute(e.s), z: Math.max(minute(e.s) + 24, minute(e.e))})).sort((x, y) => x.a - y.a || y.z - x.z);
                            let g = [], ende = -1; const fertig = () => { const c = g.reduce((m, x) => Math.max(m, x.c + 1), 1); for (const x of g) x.n = c; g = []; };
                            for (const x of roh) { if (x.a >= ende) { fertig(); ende = -1; } x.c = 0; while (g.some(y => y.c === x.c && y.z > x.a)) x.c++; g.push(x); ende = Math.max(ende, x.z); }
                            fertig();
                            return roh;
                        }
                        x: wk.links + index * wk.breite; width: wk.breite; height: 24 * wk.st
                        Rectangle { visible: sp.nr > 0; width: 1; height: parent.height; color: Qt.rgba(1, 1, 1, .09) }
                        Rectangle { visible: w.gleich(sp.d, new Date()); anchors.fill: parent; color: Qt.rgba(.42, .75, .94, .05) }
                        MouseArea {   // auf freier Fläche ziehen legt einen Termin an
                            id: fm
                            property int a0: -1
                            property int z0: -1
                            anchors.fill: parent
                            preventStealing: true
                            onPressed: m => { karte.weg(); a0 = Math.floor(m.y / wk.st * 2) * 30; z0 = -1; }
                            onPositionChanged: m => { if (Math.abs(m.y - a0 / 60 * wk.st) > 14) z0 = wk.zeit(m.y); }
                            onReleased: { const a = a0, z = z0; a0 = z0 = -1; if (z >= 0 && Math.abs(z - a) >= 15) w.neu(wk.datum(sp.nr, Math.min(a, z)), wk.datum(sp.nr, Math.max(a, z))); }
                            onCanceled: a0 = z0 = -1
                            onDoubleClicked: m => { const a = Math.floor(m.y / wk.st * 2) * 30; w.neu(wk.datum(sp.nr, a), wk.datum(sp.nr, a + 60)); }
                            Rectangle { visible: fm.z0 >= 0; x: 3; width: parent.width - 8; y: Math.min(fm.a0, fm.z0) / 60 * wk.st; height: Math.max(8, Math.abs(fm.z0 - fm.a0) / 60 * wk.st); radius: 10; color: Qt.rgba(.42, .75, .94, .35); border.color: Stil.akzent; Wort { x: 8; y: 4; text: fm.z0 >= 0 ? w.hm(wk.datum(sp.nr, Math.min(fm.a0, fm.z0))) + " – " + w.hm(wk.datum(sp.nr, Math.max(fm.a0, fm.z0))) : ""; font.pixelSize: 12; font.weight: 700 } }
                        }
                        Repeater {
                            model: sp.l
                            Rectangle {
                                id: te
                                readonly property var e: modelData.e
                                readonly property color f: w.farbeVon(e.cal)
                                property int dm: 0          // um so viele Minuten und Tage verschoben
                                property int dt: 0
                                property int dl: 0          // um so viele Minuten länger
                                readonly property bool zieht: em.zog || gr.pressed && dl !== 0
                                z: zieht ? 5 : 1
                                x: 2 + modelData.c * (sp.width - 6) / modelData.n + dt * wk.breite; y: (modelData.a + dm) / 60 * wk.st + 1
                                width: (sp.width - 6) / modelData.n - 2; height: Math.max(20, (modelData.z - modelData.a + dl) / 60 * wk.st - 2); radius: 10
                                color: Qt.rgba(f.r * .34 + .05, f.g * .34 + .05, f.b * .34 + .06, zieht ? .8 : .96)
                                border.width: 1; border.color: Qt.rgba(f.r, f.g, f.b, em.containsMouse || zieht ? .95 : .4)
                                opacity: e.e < w.jetzt && !zieht ? .65 : 1
                                clip: true
                                Rectangle { width: 4; height: parent.height; radius: 2; color: te.f }
                                Column { x: 10; y: 4; width: parent.width - 14; Wort { width: parent.width; text: te.e.n; font.pixelSize: 12; font.weight: 700; wrapMode: Text.Wrap; maximumLineCount: te.height > 62 ? 2 : 1 } Wort { visible: te.height > 36; width: parent.width; text: w.hm(te.e.s + te.dm * 6e4) + " – " + w.hm(te.e.e + (te.dm + te.dl) * 6e4) + (te.e.l ? ", " + te.e.l : ""); font.pixelSize: 11; color: Stil.matt } }
                                MouseArea {
                                    id: em
                                    property point p0
                                    property bool zog: false
                                    anchors.fill: parent; hoverEnabled: true; preventStealing: true
                                    onPressed: m => { p0 = mapToItem(wf.contentItem, m.x, m.y); zog = false; }
                                    onPositionChanged: m => { if (!pressed || !w.aendern(te.e)) return; const q = mapToItem(wf.contentItem, m.x, m.y); if (!zog && Math.hypot(q.x - p0.x, q.y - p0.y) < 7) return; zog = true; karte.weg(); te.dm = Math.round((q.y - p0.y) / wk.st * 4) * 15; te.dt = Math.max(-sp.nr, Math.min(wk.n - 1 - sp.nr, Math.round((q.x - p0.x) / wk.breite))); }
                                    onReleased: { if (!zog) return; zog = false; const dt = te.dt, dm = te.dm; te.dt = te.dm = 0; if (!dt && !dm) return; const x = new Date(te.e.s), s = new Date(x.getFullYear(), x.getMonth(), x.getDate() + dt, x.getHours(), x.getMinutes() + dm).getTime(); w.wandle(te.e, s, s + te.e.e - te.e.s); }
                                    onCanceled: { zog = false; te.dt = te.dm = 0; }
                                    onClicked: if (!te.zieht) karte.zeig(te.e, te)
                                    onDoubleClicked: if (w.aendern(te.e)) w.bearbeite(te.e)
                                }
                                MouseArea { id: gr; property real y0; visible: w.aendern(te.e); anchors { left: parent.left; right: parent.right; bottom: parent.bottom } height: 8; cursorShape: Qt.SizeVerCursor; preventStealing: true; onPressed: m => y0 = mapToItem(wf.contentItem, 0, m.y).y; onPositionChanged: m => { if (pressed) te.dl = Math.max(15 - (modelData.z - modelData.a), Math.round((mapToItem(wf.contentItem, 0, m.y).y - y0) / wk.st * 4) * 15); } onReleased: { const l = te.dl; te.dl = 0; if (l) w.wandle(te.e, te.e.s, te.e.e + l * 6e4); } onCanceled: te.dl = 0 }
                            }
                        }
                        Item { visible: (w.jetzt, w.gleich(sp.d, new Date())); z: 8; y: sp.minute(w.jetzt) / 60 * wk.st; width: parent.width; Rectangle { width: parent.width; height: 2; color: "#f0605e" } Rectangle { x: -4; y: -4; width: 10; height: 10; radius: 5; color: "#f0605e" } }
                    }
                }
            }
            Rolle { id: wr; anchors.fill: wf; ziel: wf; z: -1 }
            Rolle { anchors { top: wf.top; bottom: wf.bottom; right: wf.right } width: 12; ziel: wf }
        }
    }

    // ---------- Liste und Suche
    Component {
        id: liste_
        Item {
            readonly property var zeilen: { const l = w.liste.filter(e => w.wort || e.e > w.von.getTime()), out = []; let t = ""; for (const e of l) { const d = new Date(w.wort ? e.s : Math.max(e.s, w.von.getTime())), k = w.iso(d); if (k !== t) { t = k; out.push({tag: d}); } out.push({e}); } return out; }
            ListView {
                id: lv
                anchors.fill: parent; clip: true; interactive: false; cacheBuffer: 400
                model: parent.zeilen
                delegate: Item {
                    width: lv.width - 16; height: modelData.tag ? 46 : 62
                    Wort { visible: !!modelData.tag; x: 8; height: 46; verticalAlignment: Text.AlignBottom; bottomPadding: 7; text: modelData.tag ? (w.gleich(modelData.tag, new Date()) ? "Heute, " : w.gleich(modelData.tag, w.plus(new Date(), 1)) ? "Morgen, " : "") + w.tagText(modelData.tag) : ""; font.weight: 700 }
                    Rectangle {
                        id: lz
                        readonly property var e: modelData.e || null
                        visible: !!e
                        y: 2; width: parent.width; height: 58; radius: 18; color: lm.containsMouse ? Qt.rgba(1, 1, 1, .13) : Stil.flaeche; opacity: e && e.e < w.jetzt ? .6 : 1
                        Rectangle { x: 14; anchors.verticalCenter: parent.verticalCenter; width: 5; height: 34; radius: 3; color: lz.e ? w.farbeVon(lz.e.cal) : "white" }
                        Wort { x: 32; width: 110; height: parent.height; color: Stil.matt; text: !lz.e ? "" : lz.e.voll ? "Ganztägig" : w.hm(lz.e.s) + " – " + w.hm(lz.e.e); font.pixelSize: 14 }
                        Column { x: 150; anchors.verticalCenter: parent.verticalCenter; width: parent.width - 170; Wort { width: parent.width; text: lz.e ? lz.e.n : ""; font.weight: 600 } Wort { width: parent.width; text: lz.e ? [lz.e.l, w.calName(lz.e.cal)].filter(Boolean).join("  ·  ") : ""; font.pixelSize: 12; color: Stil.matt } }
                        MouseArea { id: lm; anchors.fill: parent; hoverEnabled: true; onClicked: karte.zeig(lz.e, lz); onDoubleClicked: if (w.aendern(lz.e)) w.bearbeite(lz.e) }
                    }
                }
            }
            Rolle { anchors.fill: lv; ziel: lv }
            Column { visible: !parent.zeilen.length; anchors.centerIn: parent; spacing: 10; Bild { anchors.horizontalCenter: parent.horizontalCenter; n: w.wort ? "magnify" : "calendar-month"; gr: 50; farbe: Stil.matt } Wort { text: w.laedt ? "Wird geladen …" : w.wort ? "Nichts gefunden" : "Nichts eingetragen"; color: Stil.matt } }
        }
    }

    function bearbeite(e) { karte.weg(); form.zeig(e, new Date(e.s), new Date(e.e), e.voll); }
    function adressen(t) { return t.replace(/&/g, "&amp;").replace(/</g, "&lt;").replace(/>/g, "&gt;").replace(/https?:\/\/[^\s<]+[^\s<.,;:!?)]/g, u => "<a href=\"" + u.replace(/"/g, "%22") + "\">" + u + "</a>").replace(/\n/g, "<br>"); }
    darueber: [
        // ---------- Karte zu einem Termin
        MouseArea { parent: w.contentItem; z: 70; visible: karte.visible; anchors.fill: parent; onPressed: karte.weg(); onWheel: {} },
        Rectangle {
            id: karte
            property var e: null
            parent: w.contentItem
            z: 71
            visible: !!e
            width: 370; height: kc.height + 34; radius: 26; color: Qt.rgba(.10, .11, .14, .99); border.color: Stil.linie
            function weg() { e = null; }
            function zeig(x, von) { e = x; const q = von.mapToItem(w.contentItem, 0, 0), r = q.x + von.width + 10; Qt.callLater(() => { karte.x = Math.max(12, r + width < w.width - 12 ? r : q.x - width - 10 > 12 ? q.x - width - 10 : w.width - width - 30); karte.y = Math.max(80, Math.min(q.y - 10, w.height - height - 20)); }); kommt.restart(); }
            ParallelAnimation { id: kommt; NumberAnimation { target: karte; property: "opacity"; from: 0; to: 1; duration: Stil.kurz } NumberAnimation { target: karte; property: "scale"; from: .97; to: 1; duration: Stil.lang; easing.type: Easing.OutCubic } }
            MouseArea { anchors.fill: parent; hoverEnabled: true }
            Column {
                id: kc
                x: 20; y: 18; width: parent.width - 40; spacing: 10
                Row { width: parent.width; spacing: 10; Rectangle { y: 6; width: 14; height: 14; radius: 5; color: karte.e ? w.farbeVon(karte.e.cal) : "white" } Wort { width: parent.width - 24; text: karte.e ? karte.e.n : ""; font.pixelSize: 19; font.weight: 700; wrapMode: Text.Wrap; maximumLineCount: 4 } }
                Wort { width: parent.width; wrapMode: Text.Wrap; maximumLineCount: 3; text: { const e = karte.e; if (!e) return ""; const a = new Date(e.s), z = new Date(e.voll ? w.plus(new Date(e.e), -1) : e.e); return e.voll ? w.gleich(a, z) ? w.tagText(a) + ", ganztägig" : w.tagText(a) + " bis " + w.tagText(z) : w.gleich(a, z) ? w.tagText(a) + "\n" + w.hm(a) + " bis " + w.hm(z) : w.tagText(a) + ", " + w.hm(a) + " bis " + w.tagText(z) + ", " + w.hm(z); } }
                Wort { visible: !!karte.e && (!!karte.e.rule || !!karte.e.rid); color: Stil.matt; font.pixelSize: 13; text: karte.e ? "Wiederholt sich" + (({DAILY: " täglich", WEEKLY: " jede Woche", MONTHLY: " jeden Monat", YEARLY: " jedes Jahr"})[(/FREQ=(\w+)/.exec(karte.e.rule) || [])[1]] || "") : "" }
                Row { visible: !!karte.e && !!karte.e.l; spacing: 8; width: parent.width; Bild { n: "map-marker"; gr: 18; farbe: Stil.matt; anchors.verticalCenter: parent.verticalCenter } Wort { width: parent.width - 26; text: karte.e ? karte.e.l : ""; wrapMode: Text.Wrap; maximumLineCount: 2; color: Stil.akzent; MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: { dienst.tu("x/bereich", {key: "map", arg: {q: karte.e.l}}, (r, e) => { if (e) w.sag(e); }); karte.weg(); } } } }
                Flickable { visible: !!karte.e && !!karte.e.d; width: parent.width; height: Math.min(170, kd.implicitHeight); contentHeight: kd.implicitHeight; clip: true; Text { id: kd; width: parent.width; text: karte.e ? w.adressen(karte.e.d) : ""; textFormat: Text.StyledText; wrapMode: Text.Wrap; color: Stil.ink; linkColor: Stil.akzent; font.pixelSize: 14; lineHeight: 1.2; onLinkActivated: u => Qt.openUrlExternally(u) } }
                Wort { text: karte.e ? w.calName(karte.e.cal) : ""; color: Stil.matt; font.pixelSize: 13 }
                Row { visible: !!karte.e; spacing: 8; Knopf { visible: !!karte.e && w.aendern(karte.e); an: true; hoch: 38; n: "pencil"; text: "Bearbeiten"; onKlick: w.bearbeite(karte.e) } Knopf { hoch: 38; n: "content-copy"; onKlick: { const e = karte.e; karte.weg(); form.zeig(Object.assign({}, e, {kopie: true}), new Date(e.s), new Date(e.e), e.voll); } } Knopf { visible: !!karte.e && w.aendern(karte.e); hoch: 38; n: "delete-outline"; zeichen: "#ff7d76"; onKlick: w.loesche(karte.e) } }
            }
        },
        // ---------- Termin eintragen und ändern
        Blatt {
            id: form
            parent: w.contentItem
            z: 94
            property var alt: null
            property string cal
            property bool voll: false
            property date a: new Date()
            property date z_: new Date()
            property string rule
            property string datumFuer
            readonly property var wahl: w.cals.filter(c => c.kann & 1)
            readonly property var regeln: [["", "Nie"], ["FREQ=DAILY", "Täglich"], ["FREQ=WEEKLY", "Jede Woche"], ["FREQ=WEEKLY;INTERVAL=2", "Alle zwei Wochen"], ["FREQ=MONTHLY", "Jeden Monat"], ["FREQ=YEARLY", "Jedes Jahr"]]
            titel: alt && !alt.kopie ? "Termin bearbeiten" : "Neuer Termin"
            ja: alt && !alt.kopie ? "Speichern" : "Eintragen"
            breit: 560
            onZu: { datumFuer = ""; w.tasten(); }
            function zeig(e, a_, z, v) {
                alt = e; voll = v; a = a_; z_ = v && e ? w.plus(z, -1) : z; rule = e ? e.rule || "" : ""; datumFuer = "";
                const g = dienst.einstellung("kalenderNeu", ""), l = wahl.map(c => c.id);
                cal = e && l.includes(e.cal) ? e.cal : l.includes(g) ? g : l.find(x => x !== "lokal" && w.sichtbar(x)) || "lokal";
                tn.text = e ? e.n : ""; to.text = e ? e.l : ""; tx.text = e ? e.d : ""; ta.text = w.hm(a_); tz.text = w.hm(z); auf(); tn.eingabe.forceActiveFocus();
            }
            function uhr(t) { const m = /^\s*(\d{1,2})\s*[:. ]?\s*(\d{2})?\s*$/.exec(t); return m && +m[1] < 24 && +(m[2] || 0) < 60 ? [+m[1], +(m[2] || 0)] : null; }
            function mit(d, t) { const u = uhr(t); return u ? new Date(d.getFullYear(), d.getMonth(), d.getDate(), u[0], u[1]) : null; }
            function setzeTag(d) { if (datumFuer === "a") { const n = Math.round((w.tag0(z_) - w.tag0(a)) / 864e5); a = d; z_ = w.plus(d, Math.max(0, n)); } else z_ = d < w.tag0(a) ? a : d; datumFuer = ""; }
            function taSetzt() { const x = mit(a, ta.text), y = mit(z_, tz.text); if (x && y && y <= x && w.gleich(a, z_)) tz.text = w.hm(x.getTime() + 36e5); }
            onFertig: {
                fehler = "";
                if (!tn.text.trim()) return void (fehler = "Gib dem Termin einen Titel");
                const s = voll ? a : mit(a, ta.text), e = voll ? w.plus(z_, 1) : mit(z_, tz.text);
                if (!s || !e) return void (fehler = "Die Uhrzeit verstehe ich nicht. Schreib sie zum Beispiel als 9:30");
                if (e <= s) return void (fehler = "Das Ende liegt vor dem Beginn");
                const neu = {n: tn.text.trim(), l: to.text.trim(), d: tx.text.trim(), voll, rule, s: Qt.formatDateTime(s, "yyyy-MM-ddTHH:mm"), e: Qt.formatDateTime(e, "yyyy-MM-ddTHH:mm")}, x = alt && !alt.kopie ? alt : null, c = cal;
                dienst.stelle("kalenderNeu", c);
                const los = was => { const b = {cal: c, neu: was === "nur" ? Object.assign(neu, {rule: ""}) : neu}; if (x) b.alt = {cal: x.cal, uid: x.uid, rid: x.rid, was}; w.sende(b, x ? "Gespeichert" : "Eingetragen"); };
                if (!w.sichtbar(c)) w.gehe("k:" + c);
                visible = false; zu();
                x ? w.wasNun(x, "Welche Termine ändern?", los) : los("alle");
            }
            Feld { id: tn; width: parent.width; leer: "Titel" }
            Row {
                spacing: 8
                Knopf { id: kk; hoch: 40; zeichen: w.farbeVon(form.cal); n: "calendar-month"; text: w.calName(form.cal) || "Kalender"; onKlick: { const q = kk.mapToItem(null, 0, 44); w.menue.zeig(q.x, q.y, form.wahl.map(c => ({t: c.n, an: c.id === form.cal, f: () => form.cal = c.id}))); } }
                Knopf { hoch: 40; n: form.voll ? "checkbox-marked" : "checkbox-blank-outline"; text: "Ganztägig"; onKlick: form.voll = !form.voll }
                Knopf { id: rw; hoch: 40; n: "repeat"; text: (form.regeln.find(r => r[0] === form.rule) || ["", "Eigene Regel"])[1] === "Nie" ? "Wiederholen" : (form.regeln.find(r => r[0] === form.rule) || ["", "Eigene Regel"])[1]; an: !!form.rule; onKlick: { const q = rw.mapToItem(null, 0, 44); w.menue.zeig(q.x, q.y, form.regeln.map(r => ({t: r[1], an: r[0] === form.rule, f: () => form.rule = r[0]}))); } }
            }
            Repeater {
                model: [["a", "Beginn"], ["z", "Ende"]]
                Row { spacing: 8; Wort { width: 62; height: 44; text: modelData[1]; color: Stil.matt } Knopf { hoch: 44; an: form.datumFuer === modelData[0]; text: (modelData[0] === "a" ? form.a : form.z_).toLocaleDateString(w.de, "ddd, d. MMMM yyyy"); onKlick: form.datumFuer = form.datumFuer === modelData[0] ? "" : modelData[0] } Item { width: 96; height: 44; data: [] ; Component.onCompleted: (modelData[0] === "a" ? ta : tz).parent = this } }
            }
            Item { visible: false; Feld { id: ta; visible: !form.voll; width: 96; eingabe.onEditingFinished: form.taSetzt() } Feld { id: tz; visible: !form.voll; width: 96 } }
            Minimonat { visible: !!form.datumFuer; x: 70; width: 260; gewaehlt: form.datumFuer === "a" ? form.a : form.z_; onNimmt: d => form.setzeTag(d) }
            Feld { id: to; width: parent.width; leer: "Ort" }
            Rectangle { width: parent.width; height: Math.min(150, Math.max(74, tx.implicitHeight + 26)); radius: 22; color: Stil.knopf; clip: true; border.width: 2; border.color: tx.activeFocus ? Stil.akzent : "transparent"; Wort { visible: !tx.text; x: 18; y: 12; text: "Notiz"; color: Stil.matt } TextEdit { id: tx; anchors { fill: parent; leftMargin: 18; rightMargin: 18; topMargin: 12; bottomMargin: 12 } color: Stil.ink; font.pixelSize: 15; wrapMode: TextEdit.Wrap; selectByMouse: true; selectionColor: Stil.akzent } }
        }
    ]
}
