import QtQuick
import QtQuick.Window
import RAIDPool 1.0
import "."

// Das Bild von YouTube mit denselben Eigenschaften wie Film. Gezeigt wird es vom offiziellen Player in einem Fenster dahinter (lib/bildfenster.py),
// hier ist nur die Öffnung dafür. Klicks landen beim Programm, der Player blendet deshalb nichts von sich ein
Item {
    id: f
    property real pos: 0
    property real dauer: 0
    property real geladen: 0
    property real ton: 100
    property bool stumm: false
    property bool pause: false
    property bool wartet: false
    property bool bereit: false
    property bool ende: false
    property bool wiederholen: false
    property real tempo: 1
    property string titel
    property string von
    property string quelle
    property string cc: "off"                       // Sprache der Untertitel oder „off“
    property string guete
    readonly property string technik: ({tiny: "144p", small: "240p", medium: "360p", large: "480p", hd720: "720p", hd1080: "1080p", hd1440: "1440p", hd2160: "4K", highres: "4K und mehr"})[guete] || ""
    readonly property var sprachen: [["de", "de"], ["en", "en"], ["fr", "fr"], ["es", "es"], ["it", "it"], ["tr", "tr"], ["pl", "pl"]]
    readonly property var spuren: [{art: "video", id: 1, an: true}].concat(sprachen.map((s, i) => ({art: "sub", id: i + 1, sprache: s[1], an: cc === s[0]})))
    property var konto: null                        // null: noch unbekannt
    property bool live: false
    property bool rund: true
    property bool wahl: false                       // die Qualität wird gerade in der Bedienung von YouTube gewählt
    readonly property bool deckt: !!quelle && !gesehen && !seltsam && !wahl
    signal fehler(string text)
    signal gesperrt(int code)
    signal angemeldet
    signal oeffne(string adresse)
    property bool rein: false                       // Wert kommt vom Player, nicht zurückschicken
    property bool gesehen: false                    // es war schon ein laufendes Bild zu sehen
    property bool seltsam: false                    // Werbung, Rückfrage oder Hinweis: ganzen Player zeigen und anklickbar machen
    property int s: -2
    property real t0: 0
    property real mv: 0
    property real halte: 0
    property real los: 0
    property bool gestellt: false
    // Weiterschauen: Der Player bleibt hier oft hängen, wenn er gleich mitten im Video anfangen soll. Deshalb beginnt er stumm vorn und springt, sobald er läuft
    property real ziel: 0
    property bool gezielt: false
    property int stufe: 0                           // wie oft schon nachgeholfen wurde
    property real seit: 0
    property real klick: 0                          // fürs Protokoll: wie lange dauert der Start?
    property real helferDa: 0
    function jetzt() { return Date.now(); }
    function tu() { nb.sende({tu: [Array.prototype.slice.call(arguments)]}); }
    function setz(k, v) { if (f[k] === v) return; rein = true; f[k] = v; rein = false; }
    onPosChanged: if (!rein && quelle) { if (ziel) ziel = pos; if (s === 1 || s === 3) los = jetzt() + 1500; halte = jetzt() + 700; mv = jetzt(); tu("seekTo", pos, true); if (ende) { ende = false; tu("playVideo"); } }
    onPauseChanged: if (!rein && quelle) { los = 0; mv = jetzt(); tu(pause ? "pauseVideo" : "playVideo"); }
    onTonChanged: laut()
    onStummChanged: laut()
    onTempoChanged: if (quelle) tu("setPlaybackRate", tempo)
    function laut() { if (!quelle || ziel) return; tu("setVolume", Math.round(ton)); tu(stumm || !ton ? "mute" : "unMute"); }
    function untertitel() { if (cc === "off") nb.sende({tu: [["setOption", "captions", "track", {}], ["unloadModule", "captions"]]}); else nb.sende({tu: [["loadModule", "captions"], ["setOption", "captions", "track", {languageCode: cc}]]}); }
    onCcChanged: if (quelle) { untertitel(); frei(); }
    function spur(art, id) { if (art === "sub") cc = id ? sprachen[id - 1][0] : "off"; }
    function springe(d) { pos = Math.max(0, dauer ? Math.min(dauer - .5, pos + d) : pos + d); }
    function platz(x) {}
    function merken() {}
    function nachbarn() { return []; }
    function lade(v, ab) {
        rein = true;
        pause = false; dauer = 0; pos = Math.max(0, ab || 0); guete = ""; titel = von = ""; live = false;
        rein = false;
        quelle = v; stufe = 0; klick = jetzt();
        starte(false);
        dienst.frage("os/mit/tube/form", {v: v}, (r, e) => { if (!e && r.r && quelle === v) nb.sende({r: r.r}); });
        melde();
    }
    function starte(direkt) {   // direkt: Der Player bekommt die Stelle gleich mit
        s = -2; bereit = ende = gesehen = seltsam = gestellt = gezielt = false; wartet = true; geladen = 0;
        t0 = mv = seit = jetzt();
        ziel = !direkt && pos >= 4 ? pos : 0;
        nb.sende({r: 16 / 9, frei: wahl, v: quelle, ab: ziel ? 0 : Math.floor(pos), ziel: Math.floor(pos), neu: stufe > 0, stumm: ziel > 0, cc: cc === "off" ? "" : cc, zahnrad: wahl});
    }
    /** Hängt der Start, erst anstoßen, dann neu laden, zuletzt den Player selbst zeigen. Das Gleiche bei einem Stocken mittendrin. */
    function helfe() {
        const n = jetzt();
        if (!quelle || wahl || pause || ende || seltsam || s === 1 && !ziel) return void (seit = n);
        if (gesehen) {
            if (s !== 3 || n - mv < 5000 || n - seit < 6000) return;
            seit = n; console.warn("YouTube stockt bei", Math.round(pos), "geladen bis", Math.round(geladen));
            tu("seekTo", pos + .3, true); tu("playVideo");
            return;
        }
        if (n - seit < (stufe ? 3600 : s === 5 || s === 2 || geladen > pos + 3 ? 2600 : 4500)) return;
        console.warn("YouTube-Start hängt: Stufe", stufe, "Zustand", s, "Ziel", Math.round(ziel), "geladen bis", Math.round(geladen), "Konto", konto);
        seit = n; stufe++;
        if (stufe === 2) return starte(ziel > 0);
        if (stufe === 4) { seltsam = true; wartet = false; frei(); durch(); return; }
        if (gezielt && ziel) tu("seekTo", ziel + stufe * .5, true);
        tu("playVideo");
    }
    function neu() { if (quelle) { const p = pos; lade(quelle, p); } }
    function halt() { quelle = ""; wahl = false; nb.sende({halt: 1}); melde(); }
    function guetewahl(an) { wahl = an; neu(); schau(); }
    function anmelden() { nb.sende({konto: "anmelden"}); }
    function verlauf() { nb.sende({konto: "verlauf"}); }
    function abmelden() { nb.sende({konto: "abmelden"}); }
    function melde() { const o = loch.mapToItem(null, 0, 0, loch.width, loch.height); nb.lage(Window.window, o, !!quelle && visible); nb.sende({masse: [Math.ceil(o.width), Math.ceil(o.height)]}); durch(); }
    function durch() { const an = seltsam || wahl, o = loch.mapToItem(null, 0, 0, loch.width, loch.height); nb.sende({klick: an}); nb.durchlass(Window.window, an && quelle ? Qt.rect(o.x, o.y + 62, o.width, Math.max(0, o.height - (wahl ? 62 : 150))) : Qt.rect(0, 0, 0, 0)); }
    function frei() { nb.sende({frei: seltsam || wahl || cc !== "off" && s === 1}); }
    function schau() {
        const n = jetzt(), x = !quelle || wahl ? false : s === 0 || s === 2 ? false : s === 1 ? n - mv > 2500 : s === 3 ? gesehen ? n - mv > 20000 : stufe >= 4
            : stufe >= 4 || !gesehen && (s === -1 || s === 5) && n - t0 > (konto ? 2500 : 1200);   // der Player ist da, spielt aber noch nicht: meist Werbung oder eine Rückfrage. Das zeigen, statt Ladepunkte
        if (x !== seltsam) { seltsam = x; if (x) wartet = false; frei(); durch(); }
    }
    onRundChanged: nb.sende({ecke: rund ? 18 : 0})
    onVisibleChanged: melde()
    Timer { interval: 300; repeat: true; running: !!f.quelle; onTriggered: { f.helfe(); f.schau(); } }
    Nebenbild {
        id: nb
        onKam: d => {
            if (d.konto !== undefined) { const war = f.konto; f.konto = d.konto; if (d.neu) { f.angemeldet(); f.neu(); } return; }
            if (d.auf) return f.oeffne(d.auf);
            if (d.weg) return f.neu();
            if (d.da) { f.helferDa = f.jetzt(); nb.sende({ecke: f.rund ? 18 : 0}); return f.melde(); }
            if (d.v !== f.quelle) return;
            if (d.direkt) { f.ziel = 0; f.laut(); return; }   // der Player war schon da und beginnt gleich an der richtigen Stelle
            if (d.fehler !== undefined) { f.wartet = false; f.gesperrt(d.fehler); return f.fehler(d.fehler === 100 ? "Dieses Video gibt es nicht mehr" : d.fehler === 101 || d.fehler === 150 ? "Dieses Video darf nur bei YouTube selbst laufen" : "YouTube spielt dieses Video gerade nicht ab"); }
            const n = f.jetzt();
            if (d.d) f.dauer = d.d;
            if (d.b !== undefined) f.geladen = d.b * f.dauer;
            if (d.q) f.guete = d.q;
            if (d.titel) { f.titel = d.titel; f.von = d.von || ""; f.live = !!d.live; }
            if (f.ziel && f.dauer && f.ziel > f.dauer - 5) f.ziel = 0;
            if (f.ziel && f.gezielt && (d.s === undefined ? f.s : d.s) === 1 && d.t !== undefined && d.t > f.ziel - 2) { f.ziel = 0; f.seit = n; f.laut(); }
            if (d.t !== undefined && f.ziel) f.mv = n;
            if (d.t !== undefined && !f.ziel) { if (Math.abs(d.t - f.pos) > .05) f.mv = n; if (n > f.halte) f.setz("pos", d.t); if ((d.s === undefined ? f.s : d.s) === 1 && d.t > 0) { if (!f.gesehen) console.warn("YouTube-Start:", n - f.klick, "ms bis zum Bild, Helfer bereit", f.helferDa ? f.helferDa - f.klick : "nie", "ms, Stufe", f.stufe, "Konto", f.konto); f.gesehen = true; f.bereit = true; } }
            if (d.s === undefined || d.s === f.s) return f.schau();
            f.s = d.s; f.mv = n;
            f.wartet = d.s === 3 || d.s < 0;
            if (d.s === 1 && f.ziel && !f.gezielt) { f.gezielt = true; f.seit = n; f.tu("seekTo", f.ziel, true); }
            if (d.s === 1) { f.ende = false; f.setz("pause", false); if (!f.gestellt) { f.gestellt = true; f.laut(); f.untertitel(); if (f.tempo !== 1) f.tu("setPlaybackRate", f.tempo); } }
            if (d.s === 2) { if (f.los > n) { f.los = 0; f.tu("playVideo"); } else f.setz("pause", true); }
            if (d.s === 0) { if (f.wiederholen) { f.tu("seekTo", 0, true); f.tu("playVideo"); } else f.ende = true; }
            f.frei(); f.schau();
        }
    }
    Loch { id: loch; anchors.fill: parent; visible: !!f.quelle; onOrt: f.melde() }
    Rectangle { visible: !f.quelle; anchors.fill: parent; radius: f.rund ? 18 : 0; color: "black" }
    Rundbild { anchors.fill: parent; radius: f.rund ? 18 : 0; grund: "black"; visible: f.deckt || f.ende; quelle: f.quelle ? "https://i.ytimg.com/vi/" + f.quelle + "/hqdefault.jpg" : ""; Rectangle { anchors.fill: parent; radius: parent.radius; color: Qt.rgba(0, 0, 0, .45) } }
}
