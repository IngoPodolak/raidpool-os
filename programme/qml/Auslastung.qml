import QtQuick
import QtQuick.Window
import "."
import "Zahl.js" as Z

// Auslastung: dieser Laptop und der Server, live (Dienst: lib/werk.py)
Programm {
    id: w
    merkname: "auslastung"
    zeichen: "chart-donut"
    farbe: "#5fd08a"
    kopf: "Auslastung"
    title: "Auslastung"
    unter: blick === "hier" ? "Dieser Laptop" : "Dein Server"
    property string blick: "hier"
    property var d: null
    property string fehler
    property string nach: "cpu"
    property string wort
    property var verlauf: ({hier: {cpu: [], mem: [], netz: [], platte: []}, server: {cpu: [], mem: [], netz: [], platte: []}})
    readonly property var x: !d ? null : blick === "hier" ? d.hier : d.s
    readonly property var v: verlauf[blick]
    readonly property var prog: !x ? [] : x.prog.filter(p => !wort || p.n.toLowerCase().includes(wort.toLowerCase())).slice().sort((a, b) => b[nach] - a[nach]).slice(0, 40)
    ort: blick
    punkte: [{id: "hier", t: "Dieser Laptop", n: "laptop", zahl: d ? Math.round(d.hier.cpu) + " %" : ""}, {id: "server", t: "Server", n: "server-network", zahl: d && d.s ? Math.round(d.s.cpu) + " %" : ""}]
    onGehe: id => { blick = id; rolle.geh(0, true); }
    property bool fragt: false
    function hole() {
        if (!dienst.da || fragt) return;
        fragt = true;
        dienst.frage("os/mit/werk/last", {}, (r, e) => {
            fragt = false; fehler = e || "";
            if (e) return;
            d = r;
            const n = {};
            for (const k of ["hier", "server"]) { const q = k === "hier" ? r.hier : r.s, a = verlauf[k]; n[k] = !q ? a : {cpu: a.cpu.concat(q.cpu).slice(-60), mem: a.mem.concat(100 * q.mem / q.mem_max).slice(-60), netz: a.netz.concat(q.netz[0] + q.netz[1]).slice(-60), platte: a.platte.concat(q.platte[0] + q.platte[1]).slice(-60)}; }
            verlauf = n;
        });
    }
    Component.onCompleted: { if (/server/.test(start || "")) blick = "server"; hole(); }
    Timer { interval: w.active ? 2000 : 5000; repeat: true; running: w.visible && w.visibility !== Window.Minimized; onTriggered: w.hole() }
    Connections { target: dienst; function onStand() { if (dienst.da && !w.d) w.hole(); } }
    rechts: [Suchfeld { id: suche; visible: w.width > 700; leer: "Programm suchen"; ruhe: 80; onLos: t => w.wort = t; onFertig: w.tasten() }, Row { spacing: 4; Repeater { model: [["cpu", "Prozessor"], ["mem", "Speicher"]]; Knopf { hoch: 34; text: modelData[1]; an: w.nach === modelData[0]; onKlick: w.nach = modelData[0] } } }, Item { width: 4; height: 1 }]
    function tasten() { halt.forceActiveFocus(); }
    mitte: Item {
        id: halt
        anchors.fill: parent
        focus: true
        Keys.onPressed: k => { const s = k.modifiers & Qt.ControlModifier; if (s && k.key === Qt.Key_F) suche.auf(); else if (s && k.key === Qt.Key_W) w.close(); else return; k.accepted = true; }
        Flickable {
            id: fl
            anchors { fill: parent; leftMargin: 14; rightMargin: 8 }
            contentHeight: sp.height + 30; clip: true; interactive: false
            Column {
                id: sp
                width: fl.width - 14; topPadding: 14; spacing: 8
                Grid {
                    visible: !!w.x
                    readonly property real b: (sp.width - (columns - 1) * 10) / columns
                    columns: sp.width > 900 ? 4 : 2; spacing: 10
                    Kurve { width: parent.b; n: "cpu-64-bit"; t: "Prozessor"; farbe: "#5aa2ff"; l: w.v.cpu; bis: 100; wert: w.x ? Z.prozent(w.x.cpu) : ""; s: w.x ? [w.x.warm ? Math.round(w.x.warm) + " °C" : "", w.x.kerne ? w.x.kerne + " Kerne" : ""].filter(Boolean).join(", ") : "" }
                    Kurve { width: parent.b; n: "memory"; t: "Arbeitsspeicher"; farbe: "#a98bff"; l: w.v.mem; bis: 100; wert: w.x ? Z.gross(w.x.mem) : ""; s: w.x ? "von " + Z.gross(w.x.mem_max) : "" }
                    Kurve { width: parent.b; n: "swap-vertical"; t: "Netzwerk"; farbe: "#2fcfc0"; l: w.v.netz; wert: w.x ? Z.gross(w.x.netz[0] + w.x.netz[1]) + "/s" : ""; s: w.x ? "↓ " + Z.gross(w.x.netz[0]) + "  ↑ " + Z.gross(w.x.netz[1]) : "" }
                    Kurve { width: parent.b; n: "harddisk"; t: "Festplatten"; farbe: "#ff8a3c"; l: w.v.platte; wert: w.x ? Z.gross(w.x.platte[0] + w.x.platte[1]) + "/s" : ""; s: w.x ? "Lesen " + Z.gross(w.x.platte[0]) + ", Schreiben " + Z.gross(w.x.platte[1]) : "" }
                }
                Abschnitt { visible: w.prog.length > 0; t: w.nach === "cpu" ? "Was braucht gerade Leistung" : "Was belegt den Arbeitsspeicher" }
                Grid {
                    id: gr
                    columns: sp.width > 900 ? 2 : 1; spacing: 8
                    Repeater {
                        model: w.prog.length
                        Kachel {
                            readonly property var p: w.prog[index] || {n: "", cpu: 0, mem: 0}
                            width: (sp.width - (gr.columns - 1) * 8) / gr.columns
                            n: p.s === "VM" ? "monitor" : p.s === "Container" ? "cube-outline" : p.s ? "puzzle" : "application-outline"
                            farbe: w.nach === "cpu" ? "#5aa2ff" : "#a98bff"
                            t: p.n; s: p.s || (p.anz > 1 ? p.anz + " Teile" : "")
                            r: w.nach === "cpu" ? Z.prozent(p.cpu) : Z.gross(p.mem)
                            voll: w.nach === "cpu" ? Math.min(100, p.cpu) : w.x ? 100 * p.mem / w.x.mem_max : 0
                        }
                    }
                }
            }
        }
        Rolle { id: rolle; anchors.fill: fl; ziel: fl }
        Column { visible: !w.x; anchors.centerIn: parent; spacing: 10; Bild { anchors.horizontalCenter: parent.horizontalCenter; n: w.blick === "server" && w.d ? "server-off" : "chart-donut"; gr: 50; farbe: Stil.matt } Wort { width: Math.min(implicitWidth, halt.width - 60); horizontalAlignment: Text.AlignHCenter; wrapMode: Text.Wrap; color: Stil.matt; text: w.fehler || (w.blick === "server" && w.d ? "Vom Server kommen gerade keine Werte. Dafür müssen RAIDPool oder der Proxmox Manager laufen." : "Wird gemessen …") } }
    }
}
