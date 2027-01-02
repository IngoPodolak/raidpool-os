import QtQuick
import QtQuick.Window
import "."
import "Zahl.js" as Z

// Sicherung: Ampel, Sicherungen der Dateien und von Home Assistant, frühere Stände zurückholen (Dienst: lib/werk.py)
Programm {
    id: w
    merkname: "sicherung"
    zeichen: "shield-check"
    farbe: "#5fd08a"
    kopf: "Sicherung"
    title: "Sicherung"
    unter: blick === "stand" ? "Dateien und Home Assistant" : pool ? [poolName].concat(pfad ? pfad.split("/") : []).join(" › ") : "Frühere Stände deiner Dateien"
    property string blick: "stand"
    property var d: null
    property bool off: false
    property real zeit: 0
    property string fehler
    property bool server: true
    property bool haLaeuft: false
    readonly property var dt: d && d.dateien
    readonly property var ha: d && d.ha
    readonly property var lauf: dt && dt.running || null
    // ---------- Ampel, dieselben Regeln wie auf der Startseite
    readonly property var punkte_: {
        const P = [], n = Date.now() / 1000, T = 86400;
        if (dt) { const l = (dt.jobs || []).filter(j => j.enabled !== false); if (!l.length) P.push([1, "Deine Dateien haben keine externe Sicherung"]); for (const j of l) { const x = j.last; if (x && x.ok === false && x.error !== "abgebrochen") P.push([2, "„" + j.name + "“ ist fehlgeschlagen"]); else if (x && n - x.t > 8 * T) P.push([2, "„" + j.name + "“ lief zuletzt " + Z.vor(x.t)]); else if (!x) P.push([1, "„" + j.name + "“ ist noch nie gelaufen"]); } }
        if (ha) { const t = Z.sek(ha.last_completed_automatic_backup), a = Z.sek(ha.last_attempted_automatic_backup); if (!t) P.push([1, "Home Assistant sichert sich nicht von selbst"]); else if (n - t > 8 * T) P.push([2, "Home Assistant wurde zuletzt " + Z.vor(t) + " gesichert"]); else if (a - t > 7200) P.push([1, "Die letzte Sicherung von Home Assistant hat nicht geklappt"]); }
        return P.sort((x, y) => y[0] - x[0]);
    }
    readonly property int stufe: !d ? -1 : punkte_.length ? punkte_[0][0] : 0
    readonly property color lampe: ["#8a93a3", "#5fd08a", "#ffb13d", "#f0605e"][stufe + 1]
    punkte: [{id: "stand", t: "Übersicht", n: "shield-check", farbe: lampe}, {id: "frueher", t: "Frühere Stände", n: "history"}]
    ort: blick
    onGehe: id => { blick = id; if (id === "frueher" && !pool) ordnerNeu(); }
    Component.onCompleted: { if (/frueher/.test(start || "")) { blick = "frueher"; if (dienst.da) ordnerNeu(); } hole(true); }
    Connections { target: dienst; function onStand() { if (dienst.da && !w.d && !w.fehler) { w.hole(true); if (w.blick === "frueher" && !w.pool) w.ordnerNeu(); } } }
    Timer { interval: w.lauf || w.haLaeuft ? 4000 : 120000; repeat: true; running: w.visible; onTriggered: w.hole() }
    function nimm(r) { server = r.server; if (r.s) d = r.s; zeit = r.t || 0; off = !!r.off; fehler = r.fehler || ""; if (ha && ha.state === "idle" && Date.now() - haSeit > 20000) haLaeuft = false; }
    property real haSeit: 0
    function hole(erst) { if (!dienst.da) return; if (erst) dienst.frage("os/mit/werk/sicherung", {alt: 1}, (r, e) => { if (!e && !d && r.s) nimm(r); }); dienst.frage("os/mit/werk/sicherung", {}, (r, e) => e ? fehler = e : nimm(r)); }
    function tu(b, text) { dienst.tu("os/mit/werk", b, (r, e) => { if (e) return frage.frage({t: "Das hat nicht geklappt", s: e, ja: "Gut"}); if (text) sag(text); nach.restart(); }); }
    Timer { id: nach; interval: 1200; onTriggered: w.hole() }
    function einstellen() { dienst.tu("x/bereich", {key: "storage", arg: {tab: "protect"}}, (r, e) => { if (e) sag(e); }); }
    function ziele(x) { return Object.keys(x.wo).map(k => /local/.test(k) ? "auf dem Server" : k.split(".")[0].replace(/_/g, " ").replace(/\b\w/g, y => y.toUpperCase())).join(" und "); }

    // ---------- Frühere Stände
    property var ordner: []
    property string pool
    property string poolName
    property string wurzel
    property string pfad
    property var dinge: []
    property var datei: null
    property var staende: []
    property int st: 0
    property bool laedt: false
    property string fehlerF
    function ordnerNeu() { laedt = true; fehlerF = ""; dienst.frage("os/mit/werk/ordner", {}, (r, e) => { laedt = false; if (e) return void (fehlerF = e); ordner = r.l; if (r.l.length === 1) oeffneO(r.l[0]); }); }
    function oeffneO(o) { pool = o.pool; poolName = o.pool_name || "Pool"; wurzel = o.path || ""; geh(wurzel); }
    function geh(p) { pfad = p; datei = null; staende = []; dinge = []; laedt = true; fehlerF = ""; rf.geh(0, true); dienst.frage("os/mit/werk/ordner", {pool, path: p}, (r, e) => { if (p !== pfad) return; laedt = false; if (e) return void (fehlerF = e); dinge = r.l; }); }
    function hoch() { if (pfad === wurzel) { pool = ""; pfad = ""; dinge = []; datei = null; if (ordner.length < 2) blick = "stand"; } else geh(pfad.split("/").slice(0, -1).join("/")); }
    function zeigD(x) { datei = x; staende = []; st = 0; dienst.frage("os/mit/werk/staende", {pool, path: x.path}, (r, e) => { if (datei !== x) return; if (e) return sag(e); staende = r.l; }); }
    function zurueck(kopie) { const v = staende[st], los = () => tu({do: "zurueck", pool, path: datei.path, snap: v.snap, kopie}, kopie ? "Als Kopie danebengelegt" : "Wiederhergestellt"); kopie ? los() : frage.frage({t: "Diesen Stand wiederherstellen?", s: "„" + datei.name + "“ vom " + Z.wann(v.t) + ". Die jetzige Fassung wird vorher selbst als älterer Stand aufgehoben.", ja: "Wiederherstellen", f: los}); }

    rechts: [Knopf { leer: true; n: "refresh"; onKlick: w.blick === "stand" ? w.hole() : w.pool ? w.geh(w.pfad) : w.ordnerNeu() }, Knopf { n: "cog"; text: w.klein ? "" : "Einstellen"; onKlick: w.einstellen() }, Item { width: 4; height: 1 }]
    function tasten() { halt.forceActiveFocus(); }
    mitte: Item {
        id: halt
        anchors.fill: parent
        focus: true
        Keys.onPressed: k => { if (k.key === Qt.Key_W && k.modifiers & Qt.ControlModifier) w.close(); else if (k.key === Qt.Key_F5) w.hole(); else if ((k.key === Qt.Key_Backspace || k.key === Qt.Key_Escape) && w.blick === "frueher" && w.pool) w.hoch(); else return; k.accepted = true; }
        // ---------- Übersicht
        Flickable {
            id: fl
            visible: w.blick === "stand" && !!w.d
            anchors { fill: parent; leftMargin: 14; rightMargin: 8 }
            contentHeight: sp.height + 30; clip: true; interactive: false
            Column {
                id: sp
                width: fl.width - 14; topPadding: 14; spacing: 8
                Rectangle {
                    width: parent.width; height: Math.max(112, am.height + 40); radius: 26; color: Qt.rgba(w.lampe.r, w.lampe.g, w.lampe.b, .17); border.color: Qt.rgba(w.lampe.r, w.lampe.g, w.lampe.b, .4)
                    Rectangle { x: 24; anchors.verticalCenter: parent.verticalCenter; width: 72; height: 72; radius: 36; color: w.lampe; Bild { anchors.centerIn: parent; n: w.stufe === 0 ? "shield-check" : w.stufe === 2 ? "shield-alert" : "shield-half-full"; gr: 40; farbe: "#10131a" } }
                    Column { id: am; x: 118; anchors.verticalCenter: parent.verticalCenter; width: parent.width - 140; spacing: 4; Wort { text: ["Alles gesichert", "Noch nicht rundum gesichert", "Bitte nachsehen"][Math.max(0, w.stufe)]; font.pixelSize: 22; font.weight: 700 } Repeater { model: w.punkte_.length ? w.punkte_.map(x => x[1]) : ["Deine Dateien und Home Assistant wurden in den letzten acht Tagen gesichert."]; Wort { width: am.width; text: modelData; wrapMode: Text.Wrap; color: Stil.matt } } Wort { visible: w.off; text: "Ohne Verbindung, Stand " + Z.vor(w.zeit); color: Stil.matt; font.pixelSize: 13 } }
                }
                Grid {
                    id: gr
                    columns: sp.width > 860 ? 2 : 1; spacing: 16
                    readonly property real b: (sp.width - (columns - 1) * 16) / columns
                    Column {
                        width: gr.b; spacing: 8
                        Abschnitt { t: "Deine Dateien"; s: "verschlüsselt, mit älteren Ständen" }
                        Kachel { visible: !w.dt; n: "server-off"; farbe: "#8a93a3"; t: "RAIDPool antwortet nicht" }
                        Repeater { model: w.dt ? w.dt.jobs : []; Kachel {
                            readonly property var letzte: modelData.last
                            readonly property bool an: !!w.lauf && w.lauf.job === modelData.id
                            n: "backup-restore"; farbe: letzte && letzte.ok === false ? "#f0605e" : letzte ? "#5fd08a" : "#ffb13d"; t: modelData.name; voll: an ? w.lauf.percent || 2 : -1; r: an && w.lauf.percent ? Math.round(w.lauf.percent) + " %" : ""
                            s: an ? (w.lauf.phase || "Läuft") + (w.lauf.eta ? ", noch " + Math.ceil(w.lauf.eta / 60) + " Min." : "") : (!letzte ? "Noch nie gelaufen" : letzte.ok === false ? "Fehlgeschlagen " + Z.vor(letzte.t) + (letzte.error ? ": " + letzte.error : "") : "Zuletzt " + Z.vor(letzte.t)) + (modelData.dest_text ? ". Ziel: " + modelData.dest_text : "") + (modelData.next ? ". Nächste " + Z.wann(modelData.next) : "")
                            Knopf { hoch: 38; n: parent.parent.an ? "stop" : "play"; text: parent.parent.an ? "Abbrechen" : "Jetzt sichern"; enabled: !w.off && (parent.parent.an || !w.lauf); onKlick: parent.parent.an ? w.tu({do: "abbrechen"}, "Wird abgebrochen") : w.tu({do: "sichern", id: modelData.id}, "Sicherung gestartet") }
                        } }
                        Kachel { n: "plus"; farbe: "#5aa2ff"; klickbar: true; t: w.dt && w.dt.jobs.length ? "Weitere Sicherung" : "Sicherung einrichten"; s: "Zweite Platte, NAS im Netz, Google Drive, OneDrive oder Speicher im Internet"; onKlick: w.einstellen() }
                        Kachel { n: "history"; farbe: "#a98bff"; klickbar: true; t: "Frühere Stände"; s: "Versehentlich Geändertes oder Gelöschtes zurückholen"; onKlick: w.gehe("frueher") }
                    }
                    Column {
                        width: gr.b; spacing: 8
                        Abschnitt { t: "Home Assistant"; s: "mit allen Apps und Einstellungen" }
                        Kachel { visible: !w.ha; n: "lock"; farbe: "#8a93a3"; t: "Keine Auskunft"; s: "Das sehen nur Administratoren, und nur mit Verbindung" }
                        Kachel {
                            visible: !!w.ha
                            readonly property real zul: w.ha ? Z.sek(w.ha.last_completed_automatic_backup) : 0
                            readonly property bool an: w.haLaeuft || !!w.ha && w.ha.state === "create_backup"
                            n: "home-assistant"; farbe: zul > Date.now() / 1000 - 8 * 86400 ? "#5fd08a" : "#ffb13d"; t: zul ? "Zuletzt " + Z.vor(zul) : "Keine automatische Sicherung"
                            s: an ? "Wird gerade gesichert …" : w.ha && w.ha.next_automatic_backup ? "Nächste " + Z.wann(Z.sek(w.ha.next_automatic_backup)) : "In Home Assistant unter Einstellungen, System, Backups einschalten"
                            Knopf { visible: !parent.parent.an; hoch: 38; n: "play"; text: "Jetzt sichern"; enabled: !w.off; onKlick: { w.haLaeuft = true; w.haSeit = Date.now(); w.tu({do: "ha"}, "Home Assistant wird gesichert"); } }
                        }
                        Repeater { model: w.ha ? w.ha.l.slice(0, 8) : []; Kachel { n: Object.keys(modelData.wo).some(k => !/local/.test(k)) ? "cloud-check-outline" : "harddisk"; farbe: modelData.halb ? "#ffb13d" : "#9aa8c4"; t: modelData.n; s: Z.wann(Z.sek(modelData.t)) + ", " + w.ziele(modelData) + (modelData.halb ? ", unvollständig" : ""); r: Z.gross(Object.values(modelData.wo)[0] || 0) } }
                    }
                }
            }
        }
        Rolle { anchors.fill: fl; ziel: fl; visible: fl.visible }
        Column { visible: w.blick === "stand" && !w.d; anchors.centerIn: parent; spacing: 10; Bild { anchors.horizontalCenter: parent.horizontalCenter; n: w.server ? "shield-check" : "server-off"; gr: 50; farbe: Stil.matt } Wort { width: Math.min(implicitWidth, halt.width - 60); horizontalAlignment: Text.AlignHCenter; wrapMode: Text.Wrap; color: Stil.matt; text: w.fehler || (w.server ? "Wird geladen …" : "Dafür muss der Laptop mit deinem Server verbunden sein") } }

        // ---------- Frühere Stände
        Item {
            anchors.fill: parent
            visible: w.blick === "frueher"
            Flow {
                id: of
                visible: !w.pool && w.ordner.length > 0
                anchors { fill: parent; margins: 16 } spacing: 10
                Repeater { model: w.ordner; Kachel { width: 320; klickbar: true; n: "folder"; farbe: "#f5b84a"; t: modelData.path ? modelData.path.split("/").pop() : modelData.pool_name; s: modelData.pool_name + (modelData.path ? " › " + modelData.path.split("/").join(" › ") : ""); onKlick: w.oeffneO(modelData) } }
            }
            Knopf { id: ho; visible: !!w.pool; x: 12; y: 12; n: "arrow-up"; text: "Ordner darüber"; onKlick: w.hoch() }
            ListView {
                id: fd
                visible: !!w.pool
                anchors { left: parent.left; top: ho.bottom; bottom: parent.bottom; margins: 12 } width: parent.width * (w.datei ? .5 : 1) - 24
                clip: true; interactive: false; model: w.dinge; spacing: 4
                Behavior on width { NumberAnimation { duration: Stil.lang; easing.type: Easing.OutCubic } }
                delegate: Rectangle {
                    width: fd.width - 14; height: 56; radius: 18
                    readonly property bool an: !!w.datei && w.datei.path === modelData.path
                    color: an ? Qt.rgba(Stil.akzent.r, Stil.akzent.g, Stil.akzent.b, .26) : dm.containsMouse ? Qt.rgba(1, 1, 1, .12) : Stil.flaeche
                    readonly property string a: modelData.dir ? "folder" : Stil.bild(modelData.name) ? "image" : /\.pdf$/i.test(modelData.name) ? "pdf" : Stil.dokument(modelData.name) ? "doc" : /\.(mp4|mkv|mov|avi|webm)$/i.test(modelData.name) ? "video" : "file"
                    Bild { x: 16; anchors.verticalCenter: parent.verticalCenter; n: Stil.zeichen(parent.a, modelData.name); gr: 26; farbe: Stil.farbe[parent.a] }
                    Column { x: 56; anchors.verticalCenter: parent.verticalCenter; width: parent.width - 70 - (gl.visible ? gl.width + 10 : 0); Wort { width: parent.width; text: modelData.name; font.weight: 600 } Wort { visible: !modelData.dir; width: parent.width; font.pixelSize: 13; color: Stil.matt; text: modelData.versions ? modelData.versions + (modelData.versions === 1 ? " älterer Stand" : " ältere Stände") : "Keine älteren Stände" } }
                    Rectangle { id: gl; visible: !!modelData.deleted; anchors { right: parent.right; rightMargin: 14; verticalCenter: parent.verticalCenter } width: gt.implicitWidth + 20; height: 24; radius: 12; color: "#b3423f"; Wort { id: gt; anchors.centerIn: parent; text: "Gelöscht"; font.pixelSize: 12; font.weight: 600 } }
                    MouseArea { id: dm; anchors.fill: parent; hoverEnabled: true; onClicked: modelData.dir ? w.geh(modelData.path) : w.zeigD(modelData) }
                }
            }
            Rolle { id: rf; visible: fd.visible; anchors.fill: fd; ziel: fd }
            Rectangle {
                visible: !!w.datei
                anchors { left: fd.right; right: parent.right; top: parent.top; bottom: parent.bottom; margins: 12 }
                radius: 22; color: Stil.flaeche
                Wort { id: dn; x: 20; y: 16; width: parent.width - 70; text: w.datei ? w.datei.name : ""; font.pixelSize: 18; font.weight: 700 }
                Knopf { anchors { right: parent.right; rightMargin: 10 } y: 10; leer: true; n: "close"; onKlick: w.datei = null }
                ListView {
                    id: sl
                    anchors { fill: parent; topMargin: 56; leftMargin: 14; rightMargin: 8; bottomMargin: 66 }
                    clip: true; interactive: false; model: w.staende; spacing: 4
                    delegate: Rectangle { width: sl.width - 12; height: 46; radius: 15; color: w.st === index ? Qt.rgba(.66, .55, 1, .3) : sm.containsMouse ? Qt.rgba(1, 1, 1, .1) : "transparent"; Bild { x: 12; anchors.verticalCenter: parent.verticalCenter; n: "history"; gr: 20; farbe: "#a98bff" } Wort { x: 44; height: 46; width: parent.width - 150; text: Z.wann(modelData.t) + "  ·  " + Z.vor(modelData.t) } Wort { anchors { right: parent.right; rightMargin: 14 } height: 46; text: Z.gross(modelData.size); color: Stil.matt; font.pixelSize: 13 } MouseArea { id: sm; anchors.fill: parent; hoverEnabled: true; onClicked: w.st = index } }
                }
                Rolle { anchors.fill: sl; ziel: sl }
                Wort { visible: !w.staende.length; anchors.centerIn: parent; color: Stil.matt; text: w.datei && w.datei.versions ? "Wird geladen …" : "Keine älteren Stände" }
                Row { visible: w.staende.length > 0; anchors { right: parent.right; bottom: parent.bottom; margins: 14 } spacing: 8; Knopf { visible: !!w.datei && !w.datei.deleted; hoch: 42; n: "content-copy"; text: "Als Kopie"; onKlick: w.zurueck(true) } Knopf { hoch: 42; an: true; n: "backup-restore"; text: "Wiederherstellen"; onKlick: w.zurueck(false) } }
            }
            Column { visible: w.pool ? !w.dinge.length : !w.ordner.length; anchors.centerIn: parent; spacing: 12; width: Math.min(460, parent.width - 60); Bild { anchors.horizontalCenter: parent.horizontalCenter; n: "history"; gr: 50; farbe: Stil.matt } Wort { width: parent.width; horizontalAlignment: Text.AlignHCenter; wrapMode: Text.Wrap; maximumLineCount: 4; color: Stil.matt; text: w.fehlerF || (w.laedt ? "Wird geladen …" : w.pool ? "Hier ist noch nichts" : "Noch nicht eingeschaltet. Sobald RAIDPool für einen Ordner ältere Stände aufhebt, kannst du hier zurückblättern.") } Knopf { visible: !w.laedt && !w.pool && !w.fehlerF; anchors.horizontalCenter: parent.horizontalCenter; hoch: 42; an: true; text: "In RAIDPool einschalten"; onKlick: w.einstellen() } }
        }
    }
}
