import QtQuick
import QtQuick.Window
import "."
import "Zahl.js" as Z

// Speicher: dieser Laptop und die Pools des Servers auf einen Blick. Verwaltet werden Pools weiter in der App RAIDPool (Dienst: lib/werk.py)
Programm {
    id: w
    merkname: "speicher"
    zeichen: "harddisk"
    farbe: "#2fcfc0"
    kopf: "Speicher"
    title: "Speicher"
    unter: pools.length ? pools.map(p => p.name + ": " + p.members.length + (p.members.length === 1 ? " Platte" : " Platten")).join(", ") : "Dieser Laptop"
    property var d: null
    property var hier: []
    property bool off: false
    property bool server: true
    property real zeit: 0
    property string fehler
    readonly property var pools: d && d.pools || []
    readonly property var platten: d && d.disks || []
    readonly property var frei: platten.filter(x => !x.system && !x.raid_member && x.transport !== "net" && !(x.partitions || []).some(p => p.pool))
    readonly property int offen: pools.reduce((n, p) => n + (p.dup && p.dup.under || 0), 0)
    readonly property var teile: [["overview", "Pools", "server-network"], ["disks", "Platten", "harddisk"], ["dup", "Duplizierung", "content-copy"], ["raid", "RAID", "shield-half-full"], ["protect", "Schutz und Sicherung", "shield-check"], ["shares", "Freigaben", "folder-network"], ["dupes", "Duplikate finden", "content-duplicate"], ["sorter", "Sortieren", "auto-fix"], ["xfer", "Übertragungen", "swap-vertical"], ["ha", "Home Assistant", "home-assistant"]]
    punkte: [{id: "", t: "Überblick", n: "view-dashboard-outline"}].concat(server ? [{kopf: "In RAIDPool verwalten"}].concat(teile.map(x => ({id: "t:" + x[0], t: x[1], n: x[2]}))) : [])
    ort: ""
    onGehe: id => { if (id) raid(id.slice(2)); else rolle.geh(0); }
    function raid(t) { dienst.tu("x/bereich", {key: "storage", arg: {tab: t}}, (r, e) => { if (e) sag(e); }); }
    function bereich(k) { dienst.starte(k, []); }
    Component.onCompleted: hole(true)
    Connections { target: dienst; function onStand() { if (dienst.da && !w.hier.length) w.hole(true); } }
    Timer { interval: 20000; repeat: true; running: w.visible; onTriggered: w.hole() }
    function nimm(r) { hier = r.hier; server = r.server || !!r.s; if (r.s) d = r.s; off = !!r.off; zeit = r.t || 0; fehler = r.fehler || ""; }
    function hole(erst) { if (!dienst.da) return; if (erst) dienst.frage("os/mit/werk/speicher", {alt: 1}, (r, e) => { if (!e && !d) nimm(r); }); dienst.frage("os/mit/werk/speicher", {}, (r, e) => e ? fehler = e : nimm(r)); }
    function stand(m) { const q = platten.find(x => x.path === m.disk), s = q && q.smart || {}; return !m.available ? "fehler" : m.smart_state || ""; }
    function warm(m) { const q = platten.find(x => x.path === m.disk), s = q && q.smart || {}; return s.temperature ? s.temperature + " °C" : s.standby ? "schläft" : ""; }
    rechts: [Knopf { leer: true; n: "refresh"; onKlick: w.hole() }, Item { width: 4; height: 1 }]
    function tasten() { halt.forceActiveFocus(); }
    component Balken: Item {
        property var l: []                          // [Größe, Farbe, Name]
        property real max: 1
        width: parent ? parent.width : 300; height: 20 + lg.height + 12
        Rectangle { width: parent.width; height: 20; radius: 10; color: Qt.rgba(1, 1, 1, .1) }
        Row { Repeater { model: parent.parent.l; Rectangle { width: Math.max(6, parent.parent.width * modelData[0] / parent.parent.max); height: 20; radius: 10; color: modelData[1]; Rectangle { visible: index > 0; width: 10; height: 20; color: parent.color } Rectangle { visible: index < parent.parent.parent.l.length - 1; anchors.right: parent.right; width: 10; height: 20; color: parent.color } } } }
        Flow { id: lg; y: 30; width: parent.width; spacing: 18; Repeater { model: parent.parent.l; Row { spacing: 7; Rectangle { y: 5; width: 10; height: 10; radius: 5; color: modelData[1] } Wort { text: modelData[2] + " " + Z.gross(modelData[0]); font.pixelSize: 13; color: Stil.matt } } } }
    }
    component Platte: Rectangle {
        property string n
        property string s
        property string st
        property real p: 0
        property color f: "#2fcfc0"
        width: 176; height: 168; radius: 22; color: Stil.flaeche
        Canvas { id: kr; anchors.horizontalCenter: parent.horizontalCenter; y: 14; width: 74; height: 74; readonly property real anteil: parent.p; readonly property color ton: parent.p > 92 ? "#f0605e" : parent.f; onAnteilChanged: requestPaint(); onPaint: { const g = getContext("2d"); g.reset(); g.lineWidth = 8; g.lineCap = "round"; g.strokeStyle = Qt.rgba(1, 1, 1, .12); g.beginPath(); g.arc(37, 37, 32, 0, 7); g.stroke(); if (anteil > 0) { g.strokeStyle = ton; g.beginPath(); g.arc(37, 37, 32, -Math.PI / 2, -Math.PI / 2 + Math.PI * 2 * Math.min(1, anteil / 100)); g.stroke(); } } Wort { anchors.centerIn: parent; text: Math.round(kr.anteil) + " %"; font.weight: 700 } }
        Wort { x: 12; y: 94; width: parent.width - 24; horizontalAlignment: Text.AlignHCenter; text: parent.n; font.weight: 600; font.pixelSize: 14 }
        Wort { x: 12; y: 115; width: parent.width - 24; horizontalAlignment: Text.AlignHCenter; text: parent.s; font.pixelSize: 12; color: Stil.matt }
        Row { visible: !!parent.st; anchors.horizontalCenter: parent.horizontalCenter; y: 138; spacing: 5; readonly property string lage: parent.st; Bild { n: parent.lage === "fehler" ? "alert-circle" : parent.lage === "warnung" ? "alert" : parent.lage === "ok" ? "check-circle" : "help-circle-outline"; gr: 15; farbe: parent.lage === "fehler" ? "#f0605e" : parent.lage === "warnung" ? "#ffb13d" : parent.lage === "ok" ? "#5fd08a" : "#8a93a3"; anchors.verticalCenter: parent.verticalCenter } Wort { text: parent.lage === "fehler" ? "Fehler" : parent.lage === "warnung" ? "Warnung" : parent.lage === "ok" ? "Gesund" : "Unbekannt"; font.pixelSize: 12; color: Stil.matt } }
    }
    mitte: Item {
        id: halt
        anchors.fill: parent
        focus: true
        Keys.onPressed: k => { if (k.key === Qt.Key_W && k.modifiers & Qt.ControlModifier) w.close(); else if (k.key === Qt.Key_F5) w.hole(); else return; k.accepted = true; }
        Flickable {
            id: fl
            anchors { fill: parent; leftMargin: 14; rightMargin: 8 }
            contentHeight: sp.height + 30; clip: true; interactive: false
            Column {
                id: sp
                width: fl.width - 14; topPadding: 6; spacing: 8
                Abschnitt { t: "Dieser Laptop" }
                Repeater {
                    model: w.hier
                    Rectangle {
                        width: sp.width; height: 96; radius: 24; color: Stil.flaeche
                        Bild { x: 22; anchors.verticalCenter: parent.verticalCenter; n: modelData.haupt ? "laptop" : "usb-flash-drive"; gr: 38; farbe: "#2fcfc0" }
                        Column { x: 80; anchors.verticalCenter: parent.verticalCenter; width: parent.width - 250; spacing: 8; Wort { text: modelData.n; font.weight: 700 } Rectangle { width: parent.width; height: 12; radius: 6; color: Qt.rgba(1, 1, 1, .12); Rectangle { width: Math.max(12, parent.width * modelData.voll / modelData.max); height: 12; radius: 6; color: modelData.frei / modelData.max < .08 ? "#f0605e" : "#2fcfc0" } } Wort { text: Z.gross(modelData.voll) + " von " + Z.gross(modelData.max) + " belegt"; font.pixelSize: 13; color: Stil.matt } }
                        Column { anchors { right: parent.right; rightMargin: 22; verticalCenter: parent.verticalCenter } Wort { anchors.right: parent.right; text: Z.gross(modelData.frei); font.pixelSize: 22; font.weight: 700 } Wort { anchors.right: parent.right; text: "frei"; color: Stil.matt; font.pixelSize: 13 } }
                        MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: dienst.starte("raidpool-dateien", [modelData.haupt ? "rp:local:home/" : modelData.ort]) }
                    }
                }
                Repeater {
                    model: w.pools
                    Column {
                        readonly property var p: modelData
                        readonly property var s: p.space || {}
                        width: sp.width; spacing: 8
                        Abschnitt { t: p.name; s: w.off ? "Ohne Verbindung, Stand " + Z.vor(w.zeit) : "auf deinem Server" }
                        Kachel { visible: !!p.error; n: "alert-circle"; farbe: "#f0605e"; voll: 100; t: "Pool meldet einen Fehler"; s: p.error || ""; klickbar: true; onKlick: w.raid("overview") }
                        Rectangle {
                            width: parent.width; height: pc.height + 40; radius: 24; color: Stil.flaeche
                            Column { id: pc; x: 22; y: 18; width: parent.width - 44; spacing: 12
                                Item { width: parent.width; height: 52; Column { Wort { text: "Belegt"; color: Stil.matt; font.pixelSize: 13 } Wort { text: Z.gross((s.total || 0) - (s.free || 0)); font.pixelSize: 26; font.weight: 700 } } Column { anchors.right: parent.right; Wort { anchors.right: parent.right; text: "Frei"; color: Stil.matt; font.pixelSize: 13 } Wort { anchors.right: parent.right; text: Z.gross(s.free || 0); font.pixelSize: 26; font.weight: 700 } } }
                                Balken { max: s.total || 1; l: [[Math.min(s.pool_logical || 0, s.pool_stored || 0), "#5aa2ff", "Daten"], [Math.max(0, s.duplication_overhead || 0), "#2fcfc0", "Zweite Kopien"], [s.other || 0, "#ff8a3c", "Sonstiges"]].filter(x => x[0] > (s.total || 1) * .002) }
                            }
                        }
                        Flow { width: parent.width; spacing: 8
                            Repeater { model: p.members; Platte { n: modelData.label || modelData.model || "Platte"; p: modelData.usage ? 100 * modelData.usage.used / modelData.usage.total : 0; s: [modelData.usage ? Z.gross(modelData.usage.total) : "fehlt", w.warm(modelData)].filter(Boolean).join(", "); st: w.stand(modelData) || "?" } }
                            readonly property var cache: p.cache && p.cache.active && p.cache.usage || null
                            Repeater { model: parent.cache ? [parent.cache] : []; Platte { n: "SSD-Cache"; f: "#ff8a3c"; st: "ok"; p: 100 * modelData.bytes / (modelData.total || 1); s: Z.gross(modelData.total) } }
                        }
                    }
                }
                Abschnitt { visible: !!w.d; t: "Schutz" }
                Grid {
                    visible: !!w.d
                    id: sg
                    columns: sp.width > 860 ? 2 : 1; spacing: 8
                    readonly property real b: (sp.width - (columns - 1) * 8) / columns
                    readonly property var rep: w.d && w.d.rep || {}
                    readonly property var si: w.d && w.d.sicherung && (w.d.sicherung.jobs || [])[0] || null
                    readonly property var fs: w.d && w.d.staende || {}
                    Kachel { width: sg.b; klickbar: true; n: "content-copy"; farbe: w.offen ? "#ffb13d" : "#5fd08a"; t: "Duplizierung"; s: sg.rep.job && sg.rep.job.running ? "Abgleich läuft" : sg.rep.queue ? sg.rep.queue.toLocaleString(Qt.locale("de_DE"), "f", 0) + " Dateien warten" : w.offen ? w.offen.toLocaleString(Qt.locale("de_DE"), "f", 0) + " Dateien ohne alle Kopien" : "Alle Kopien vollständig"; onKlick: w.raid("dup") }
                    Kachel { width: sg.b; klickbar: true; n: "backup-restore"; farbe: "#5aa2ff"; t: "Externe Sicherung"; s: sg.si && (sg.si.last_ok || sg.si.last && sg.si.last.t) ? "Zuletzt " + Z.vor(sg.si.last_ok || sg.si.last.t) : sg.si ? "Eingerichtet" : "Noch nicht eingerichtet"; onKlick: dienst.starte("raidpool-sicherung", []) }
                    Kachel { width: sg.b; klickbar: true; n: "history"; farbe: "#a98bff"; t: "Ältere Dateistände"; s: sg.fs.last_run ? "Zuletzt gesichert " + Z.vor(sg.fs.last_run) : sg.fs.folders && sg.fs.folders.length ? "Eingeschaltet" : "Noch für keinen Ordner eingeschaltet"; onKlick: dienst.starte("raidpool-sicherung", ["rp:frueher"]) }
                    Kachel { width: sg.b; klickbar: true; n: "plus-circle-outline"; farbe: "#2fcfc0"; t: w.pools.length ? "Speicher einrichten oder erweitern" : "Speicher einrichten"; s: w.frei.length ? (w.frei.length === 1 ? "Freie Platte: " : w.frei.length + " freie Platten: ") + w.frei.map(x => Z.gross(x.size)).join(", ") : "Pool und RAID im Vergleich"; onKlick: dienst.tu("x/bereich", {key: "wizard", arg: {}}, (r, e) => { if (e) w.sag(e); }) }
                }
                Kachel { visible: !w.d && (!!w.fehler || !w.server); n: "server-off"; farbe: "#8a93a3"; t: w.fehler || "Nicht mit einem Server verbunden"; s: "Der Speicher deines Servers erscheint hier, sobald RAIDPool erreichbar ist." }
            }
        }
        Rolle { id: rolle; anchors.fill: fl; ziel: fl }
    }
}
