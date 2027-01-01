import QtQuick
import QtQuick.Window
import RAIDPool 1.0
import "."

// Maschinen auf diesem Laptop: Übersicht, Neu anlegen, Abbilder und alles zu einer Maschine. Proxmox auf dem Server zeigt die Startseite
Programm {
    id: w
    merkname: "maschinen"
    zeichen: "monitor"
    farbe: "#ff7eb0"
    kopf: "Maschinen"
    title: m ? m.n + " – Maschinen" : "Maschinen"
    readonly property int laufen: o ? o.vms.filter(v => v.state !== "off").length : 0
    unter: m ? arten[m.kind][2] + (m.ip ? ", " + m.ip : "") : ort === "neu" ? "Neue Maschine" : ort === "iso" ? "Abbilder" : o && o.ready ? laufen + (laufen === 1 ? " läuft, " : " laufen, ") + (o.vms.length - laufen) + " aus" : ""
    readonly property real gb: 1073741824
    readonly property var arten: ({win11: ["microsoft-windows", "#3f9ae0", "Windows 11"], win10: ["microsoft-windows", "#3f7fd0", "Windows 10"], linux: ["linux", "#f0a63a", "Linux"], other: ["desktop-classic", "#8f98a8", "Anderes System"]})
    readonly property var zustaende: ({running: ["Läuft", "#5fd08a"], paused: ["Pausiert", "#ffa64d"], stopping: ["Fährt herunter", "#ffa64d"], off: ["Aus", "#8a8f99"]})
    readonly property var netze: [["nat", "Über den Laptop", "Kommt ins Internet, ist aber von anderen Geräten nicht zu sehen", "laptop"], ["lan", "Eigene Adresse im Heimnetz", "Wie ein eigenes Gerät im Netzwerk, nur mit Kabel", "lan"], ["off", "Kein Netzwerk", "Abgeschottet", "lan-disconnect"]]
    property var o: null                            // Übersicht
    property var m: null                            // offene Maschine mit allen Angaben
    property string eine                            // ihre Kennung
    property string blatt: ""                       // "", hw, usb, punkte
    property var abb: null                          // Abbilder
    property var n: null                            // neue Maschine
    property string fehler
    property int bildNr: 0
    ort: "alle"
    punkte: [{kopf: "Dieser Laptop"}, {id: "alle", t: "Maschinen", n: "monitor"}, {id: "neu", t: "Neu anlegen", n: "plus-circle-outline"}, {id: "iso", t: "Abbilder", n: "disc"}].concat(dienst.gekoppelt ? [{kopf: "Mein Server"}, {id: "srv", t: "Proxmox", n: "server"}] : [])
    onGehe: id => { if (id === "srv") return dienst.tu("x/bereich", {key: "machines", arg: {srv: 1}}, (r, e) => { if (e) sag(e); }); ort = id; eine = ""; m = null; if (id !== "neu") n = null; else if (!n) vorgabe("win11", ""); rolle.geh(0, true); lade(); }
    Component.onCompleted: { const s = decodeURIComponent(start), t = /vm:(.+)$/.exec(s); if (t) eine = t[1]; else if (/new$/.test(s)) ort = "neu"; else if (/iso$/.test(s)) ort = "iso"; lade(); }
    Connections { target: dienst; function onStand() { if (dienst.da && !w.o) w.lade(); } }
    Timer { interval: 2500; repeat: true; running: w.visible && w.visibility !== Window.Minimized; onTriggered: w.lade() }
    Timer { interval: 5000; repeat: true; running: w.active && w.laufen > 0 && w.ort === "alle"; onTriggered: w.bildNr++ }
    function tasten() { halt.forceActiveFocus(); }
    function groesse(b) { return b >= 1e12 ? (b / 1e12).toFixed(1).replace(".", ",") + " TB" : b >= 1e9 ? (b / 1e9).toFixed(b < 1e10 ? 1 : 0).replace(".", ",") + " GB" : Math.max(1, Math.round(b / 1e6)) + " MB"; }
    function gig(b) { const x = b / gb; return (x < 10 && x % 1 ? x.toFixed(1).replace(".", ",") : Math.round(x)) + " GB"; }
    function wann(t) { return new Date(t * 1000).toLocaleString(Qt.locale("de_DE"), "ddd, d. MMMM, HH:mm"); }
    function lade() {
        if (!dienst.da) return;
        const i = eine;
        dienst.frage("os/vms", {}, (r, e) => { if (e) return void (o || (fehler = e)); fehler = ""; if (o) for (const j of r.jobs) if (j.state === "bad" && o.jobs.some(x => x.id === j.id && x.state === "run")) sag(j.err); if (JSON.stringify(o) !== JSON.stringify(r)) o = r; if (ort === "neu" && n && !n.cores) { const k = Object.assign({}, n, best(n.kind)); n = k; } });
        if (i) dienst.frage("os/vms/one", {id: i}, (r, e) => { if (i !== eine) return; if (e) { if (!m) { eine = ""; sag(e); } return; } if (JSON.stringify(m) !== JSON.stringify(r)) m = r; });
        if (ort === "neu" || ort === "iso") dienst.frage("os/vms/isos", {}, (r, e) => { if (!e && JSON.stringify(abb) !== JSON.stringify(r.liste)) abb = r.liste || []; });
    }
    function tu(d, text, f) { dienst.tu("os/vms", d, (r, e) => { if (e) { lade(); return frage.frage({t: "Das hat nicht geklappt", s: e, ja: "Gut"}); } if (text) sag(text); lade(); f && f(r); }); }
    function zeige(id) { eine = id; m = null; blatt = ""; rolle.geh(0, true); lade(); }
    function zurueck() { if (eine) { eine = ""; m = null; rolle.geh(0, true); } else if (ort !== "alle") gehe("alle"); }
    function strom(v, was) {
        const los = () => tu({do: "power", id: v.id, v: was}, ({start: v.n + " startet", stop: v.n + " wird heruntergefahren", restart: v.n + " startet neu"})[was]);
        if (was === "off") return frage.frage({t: v.n + " sofort ausschalten?", s: "Das ist wie Stecker ziehen. Nicht gespeicherte Arbeit darin geht verloren.", ja: "Ausschalten", rot: true, f: los});
        los();
    }
    function sichere(v) { frage.frage({t: "Sicherungspunkt anlegen", s: v.state === "off" ? "Gib ihm einen Namen, an dem du ihn wiedererkennst." : "Die Maschine fährt dafür herunter und startet danach wieder. Bitte vorher darin speichern.", feld: "Stand " + new Date().toLocaleDateString(Qt.locale("de_DE"), "d. MMMM"), ja: "Sichern", f: t => tu({do: "point", id: v.id, n: t}, "Wird gesichert")}); }
    function kopiere(v) { frage.frage({t: v.n + " kopieren", s: "Die Kopie ist eine eigene Maschine. Unter Windows kann eine neue Aktivierung nötig sein.", feld: (v.n + " Kopie").slice(0, 40), ja: "Kopieren", f: t => tu({do: "clone", id: v.id, n: t}, "Wird kopiert")}); }
    function loesche(v) { frage.frage({t: v.n + " löschen?", s: "Die Maschine, ihre Festplatten und alle Sicherungspunkte werden endgültig gelöscht. Abbilder bleiben erhalten.\nGib zur Sicherheit ihren Namen ein.", feld: "", ja: "Löschen", rot: true, pruefe: t => t.toLowerCase() === v.n.toLowerCase() ? "" : "Der Name lautet „" + v.n + "“", f: () => { tu({do: "delete", id: v.id}, "Gelöscht"); eine = ""; m = null; }}); }
    function nenne(v) { frage.frage({t: "Umbenennen", feld: v.n, ja: "Übernehmen", f: t => tu({do: "set", id: v.id, n: t})}); }
    function zahl(t, s, v, f) { frage.frage({t, s, feld: String(v), ja: "Übernehmen", pruefe: x => parseInt(x) > 0 ? "" : "Bitte eine Zahl in GB eingeben", f: x => f(parseInt(x))}); }
    function einlegen(v, x, y) { dienst.frage("os/vms/isos", {}, (r, e) => { const l = e ? [] : (r.liste || []).filter(i => i.k === "iso"); menue.zeig(x, y, l.length ? [{kopf: "Abbild einlegen"}].concat(l.map(i => ({t: i.n, n: "disc", f: () => tu({do: "disc", id: v.id, src: i.id}, "Eingelegt")}))) : [{t: "Keine ISO-Datei gefunden", n: "disc", aus: true}]); }); }
    function mehr(v, x, y) {
        const an = v.state !== "off";
        menue.zeig(x, y, [{t: "Einstellungen", n: "tune", f: () => zeige(v.id)}, an ? {t: "Fenster öffnen", n: "fullscreen", f: () => strom(v, "view")} : {t: "Starten", n: "play", f: () => strom(v, "start")}, an && {t: "Herunterfahren", n: "power", f: () => strom(v, "stop")}, {t: "Sicherungspunkt anlegen", n: "history", f: () => sichere(v)}, !an && {t: "Kopieren", n: "content-copy", f: () => kopiere(v)}, {hr: 1}, an ? {t: "Ausschalten erzwingen", n: "power-plug-off", rot: true, f: () => strom(v, "off")} : {t: "Löschen", n: "trash-can-outline", rot: true, f: () => loesche(v)}]);
    }
    // ---------- Neu anlegen
    function best(art) { const h = o.host, win = art.startsWith("win"); return {cores: Math.max(1, Math.min(win ? 4 : 2, Math.floor(h.cores / 2))), ram: Math.max(1, Math.min(win ? 8 : 4, Math.floor(h.ram / gb / 2))), disk: Math.max(20, Math.min(win ? 128 : 40, Math.floor(h.disk / gb / 2)))}; }
    function vorgabe(art, src) { n = Object.assign({kind: art, src, n: "", net: "nat"}, o ? best(art) : {}); }
    function neu(k, v) { const x = Object.assign({}, n); x[k] = v; if (k === "kind") Object.assign(x, best(v)); n = x; }
    function rate(t) { return /win.*11|11.*win/i.test(t) ? "win11" : /win.*10|10.*win/i.test(t) ? "win10" : /ubuntu|debian|zorin|mint|fedora|arch|linux|suse|manjaro/i.test(t) ? "linux" : "other"; }
    function anlegen() {
        const los = () => tu({do: "create", n: name.text.trim() || arten[n.kind][2], kind: n.kind, src: n.src, cores: n.cores, ram: n.ram, disk: n.disk, net: n.net, start: true}, "Wird angelegt", () => { name.text = ""; gehe("alle"); });
        n.src ? los() : frage.frage({t: "Ohne Abbild anlegen?", s: "Die Maschine startet dann ohne System. Ein Abbild kannst du später einlegen.", ja: "Trotzdem", f: los});
    }

    component Schirm: Item {   // Bildschirm der Maschine, aus mit ihrem Zeichen
        id: s
        property var v
        property real rund: 20
        readonly property bool an: !!v && v.state !== "off"
        readonly property var a: v ? w.arten[v.kind] : w.arten.other
        Rectangle { anchors.fill: parent; radius: s.rund; color: "#0c0d10"; gradient: s.an ? lauf : null; Gradient { id: lauf; GradientStop { position: 0; color: Qt.darker(s.a[1], 1.4) } GradientStop { position: 1; color: "#10131a" } } }
        // Zwei Bilder im Wechsel, damit das neue erst erscheint, wenn es ganz da ist
        Ecken { id: b1; anchors.fill: parent; radius: s.rund; visible: s.an }
        Ecken { id: b2; anchors.fill: parent; radius: s.rund; visible: s.an; quelle: s.an ? dienst.adresse("os/vms/pic", {id: s.v.id, z: w.bildNr}) : ""; onNeu: if (da) b1.quelle = quelle }
        Bild { visible: !b1.da && !b2.da; anchors.centerIn: parent; n: s.a[0]; gr: Math.min(84, parent.height * .4); farbe: s.an ? "white" : "#5b606b" }
        Rectangle { x: 12; y: 12; height: 28; width: zt.implicitWidth + 36; radius: 14; color: Qt.rgba(0, 0, 0, .62); Rectangle { x: 11; y: 10; width: 8; height: 8; radius: 4; color: s.v ? s.v.job ? "#ffa64d" : w.zustaende[s.v.state][1] : "gray" } Wort { id: zt; x: 26; height: 28; text: !s.v ? "" : s.v.job ? s.v.job.t + ", " + s.v.job.pct + " %" : w.zustaende[s.v.state][0]; font.pixelSize: 13; font.weight: 600 } }
    }
    component Wahl: Bild { property bool an; anchors.verticalCenter: parent.verticalCenter; n: an ? "check-circle" : "circle-outline"; gr: 26; farbe: an ? "#5fd08a" : Stil.matt }

    mitte: [
        Item {
            id: halt
            anchors.fill: parent
            focus: true
            Keys.onPressed: e => { const k = e.key; if (e.modifiers & Qt.ControlModifier && k === Qt.Key_W) w.close(); else if (k === Qt.Key_Escape || k === Qt.Key_Backspace) w.zurueck(); else if (k === Qt.Key_Down || k === Qt.Key_Up) rolle.rolle(k === Qt.Key_Down ? 120 : -120); else if (k === Qt.Key_PageDown || k === Qt.Key_PageUp) rolle.rolle((k === Qt.Key_PageDown ? 1 : -1) * height * .85); else return; e.accepted = true; }
            Flickable {
                id: fl
                anchors { fill: parent; leftMargin: 18; rightMargin: 24 }
                interactive: false; clip: true
                contentHeight: sp.height + 44
                Column {
                    id: sp
                    y: 16
                    width: fl.width
                    spacing: 8
                    readonly property bool zwei: width > 860
                    // Die Listen ändern sich alle paar Sekunden. Gezählt wird nur ihre Länge, sonst entstünde jede Zeile dabei neu und ein Klick ginge verloren
                    readonly property var auftraege: w.o && !w.eine ? w.o.jobs.filter(j => j.state !== "done") : []
                    readonly property var maschinen: w.ort === "alle" && !w.eine && w.o ? w.o.vms : []
                    readonly property var platten: w.m ? w.m.disks.filter(d => !d.cd) : []
                    readonly property var usb: w.m && w.blatt === "usb" ? w.m.usb : []
                    readonly property var punkte: w.m && w.blatt === "punkte" ? w.m.points.slice().reverse() : []
                    // ---------- Noch nicht eingerichtet
                    Kachel {
                        visible: !!w.o && !w.o.ready
                        n: "monitor-shimmer"; farbe: w.farbe; t: "Maschinen einrichten"
                        s: "Dafür lädt der Laptop einmal die Technik (KVM), rund 200 MB. Danach laufen Windows, Linux und andere Systeme in eigenen Fenstern."
                        Knopf { an: true; enabled: !!w.o && w.o.job !== "run"; text: w.o && w.o.job === "run" ? "Wird eingerichtet …" : w.o && w.o.job === "bad" ? "Noch einmal versuchen" : "Einrichten"; onKlick: w.tu({do: "setup"}) }
                    }
                    Kachel { visible: !!w.o && !w.o.host.kvm; n: "alert-circle-outline"; farbe: "#ff7d76"; t: "Virtualisierung ist ausgeschaltet"; s: "Bitte im BIOS des Laptops einschalten, dort heißt sie VT-x oder Virtualization" }
                    // ---------- Übersicht
                    Row {
                        id: kopfr
                        visible: w.ort === "alle" && !w.eine && !!w.o && w.o.ready
                        width: parent.width; spacing: 8
                        readonly property var an: w.o ? w.o.vms.filter(v => v.state !== "off") : []
                        readonly property real ram: an.reduce((a, v) => a + v.ram, 0)
                        readonly property int kerne: an.reduce((a, v) => a + v.cores, 0)
                        Kachel { width: (sp.width - 16) / 3; n: "memory"; farbe: "#a98bff"; t: "Arbeitsspeicher"; s: w.o ? w.gig(kopfr.ram) + " von " + w.gig(w.o.host.ram) + " vergeben" : ""; voll: w.o ? kopfr.ram / w.o.host.ram * 100 : 0 }
                        Kachel { width: (sp.width - 16) / 3; n: "chip"; farbe: "#5aa2ff"; t: "Prozessor"; s: w.o ? kopfr.kerne + " von " + w.o.host.cores + " Kernen" : ""; voll: w.o ? kopfr.kerne / w.o.host.cores * 100 : 0 }
                        Kachel { width: (sp.width - 16) / 3; n: "harddisk"; farbe: "#4fd0c0"; t: "Festplatte"; s: w.o ? w.groesse(w.o.host.disk) + " frei" : ""; voll: w.o ? 100 - w.o.host.disk / w.o.host.total * 100 : 0 }
                    }
                    Repeater { model: sp.auftraege.length; Kachel { readonly property var e_: sp.auftraege[index] || ({}); width: sp.width; n: e_.state === "bad" ? "alert-circle-outline" : "progress-clock"; farbe: e_.state === "bad" ? "#ff7d76" : "#ffa64d"; t: e_.t; s: e_.state === "bad" ? e_.err : "Du kannst weiterarbeiten"; voll: e_.state === "bad" ? -1 : e_.pct; r: e_.state === "bad" ? "" : e_.pct + " %" } }
                    Grid {
                        id: gr
                        visible: w.ort === "alle" && !w.eine && !!w.o && w.o.vms.length > 0
                        topPadding: 8
                        columns: Math.max(1, Math.round(width / 400))
                        width: parent.width; spacing: 14
                        Repeater {
                            model: sp.maschinen.length
                            Rectangle {
                                id: vk
                                readonly property var v: sp.maschinen[index] || ({n: "", kind: "other", state: "off", ram: 0, cores: 0})
                                width: (gr.width - (gr.columns - 1) * 14) / gr.columns; height: width * .5625 + 66; radius: 24; color: vm.containsMouse ? Qt.rgba(1, 1, 1, .13) : Stil.flaeche
                                MouseArea { id: vm; anchors.fill: parent; hoverEnabled: true; acceptedButtons: Qt.LeftButton | Qt.RightButton; onClicked: e => { const q = vm.mapToItem(null, e.x, e.y); e.button === Qt.RightButton ? w.mehr(vk.v, q.x, q.y) : w.zeige(vk.v.id); } }
                                Schirm { x: 8; y: 8; width: parent.width - 16; height: parent.width * .5625 - 8; v: vk.v }
                                Bild { x: 18; y: parent.height - 45; n: w.arten[vk.v.kind][0]; gr: 28; farbe: w.arten[vk.v.kind][1] }
                                Column { x: 58; y: parent.height - 54; width: parent.width - 166; Wort { width: parent.width; text: vk.v.n; font.weight: 700 } Wort { width: parent.width; text: vk.v.state === "running" ? "CPU " + Math.round(vk.v.cpu) + " %, " + w.gig(vk.v.ram) : vk.v.cores + " Kerne, " + w.gig(vk.v.ram); font.pixelSize: 13; color: Stil.matt } }
                                Row { anchors { right: parent.right; rightMargin: 12; bottom: parent.bottom; bottomMargin: 12 } spacing: 6; Knopf { an: vk.v.state !== "running"; n: vk.v.state === "running" ? "fullscreen" : "play"; onKlick: w.strom(vk.v, vk.v.state === "running" ? "view" : vk.v.state === "paused" ? "resume" : "start") } Knopf { id: mk; n: "dots-vertical"; onKlick: { const q = mk.mapToItem(null, 0, 44); w.mehr(vk.v, q.x - 250, q.y); } } }
                            }
                        }
                    }
                    Kachel { visible: w.ort === "alle" && !w.eine && !!w.o && w.o.ready && !w.o.vms.length; n: "monitor-shimmer"; farbe: w.farbe; t: "Noch keine Maschine"; s: "Lege eine aus einer ISO-Datei an, zum Beispiel Windows oder ein Linux zum Testen."; Knopf { an: true; n: "plus"; text: "Neu anlegen"; onKlick: w.gehe("neu") } }
                    // ---------- Eine Maschine
                    Item {
                        visible: !!w.m
                        width: parent.width; height: visible ? Math.max(sch.height, rc.height) : 0
                        Schirm { id: sch; width: Math.min(460, parent.width * .44); height: width * .5625; v: w.m; rund: 24; MouseArea { anchors.fill: parent; enabled: parent.an; cursorShape: Qt.PointingHandCursor; onClicked: w.strom(w.m, "view") } }
                        Column {
                            id: rc
                            x: sch.width + 26; width: parent.width - x; spacing: 10
                            Row { spacing: 8; Knopf { n: "arrow-left"; onKlick: w.zurueck() } Wort { height: 38; width: Math.min(implicitWidth, rc.width - 100); text: w.m ? w.m.n : ""; font.pixelSize: 26; font.weight: 700 } Knopf { leer: true; n: "pencil"; onKlick: w.nenne(w.m) } }
                            Wort { width: parent.width; text: !w.m ? "" : [w.arten[w.m.kind][2], w.m.ip, w.m.points.length ? w.m.points.length + (w.m.points.length === 1 ? " Sicherungspunkt" : " Sicherungspunkte") : ""].filter(Boolean).join(" · "); color: Stil.matt }
                            Flow {
                                width: parent.width; spacing: 8
                                readonly property string st: w.m ? w.m.state : ""
                                Knopf { visible: parent.st === "running" || parent.st === "stopping"; an: true; hoch: 42; n: "fullscreen"; text: "Fenster öffnen"; onKlick: w.strom(w.m, "view") }
                                Knopf { visible: parent.st === "off"; an: true; hoch: 42; n: "play"; text: "Starten"; onKlick: w.strom(w.m, "start") }
                                Knopf { visible: parent.st === "paused"; an: true; hoch: 42; n: "play"; text: "Weiter"; onKlick: w.strom(w.m, "resume") }
                                Knopf { visible: parent.st === "running"; hoch: 42; n: "power"; text: "Herunterfahren"; onKlick: w.strom(w.m, "stop") }
                                Knopf { visible: parent.st === "running"; hoch: 42; n: "restart"; text: "Neu starten"; onKlick: w.strom(w.m, "restart") }
                                Knopf { visible: parent.st === "running"; hoch: 42; n: "pause"; text: "Pause"; onKlick: w.strom(w.m, "pause") }
                                Knopf { visible: parent.st !== "off" && !!parent.st; hoch: 42; n: "power-plug-off"; text: "Ausschalten erzwingen"; onKlick: w.strom(w.m, "off") }
                                Knopf { visible: parent.st === "off"; hoch: 42; n: "content-copy"; text: "Kopieren"; onKlick: w.kopiere(w.m) }
                                Knopf { visible: parent.st === "off"; hoch: 42; n: "trash-can-outline"; text: "Löschen"; onKlick: w.loesche(w.m) }
                            }
                        }
                    }
                    Kachel { visible: !!w.m && !!w.m.job; n: "progress-clock"; farbe: "#ffa64d"; t: w.m && w.m.job ? w.m.job.t : ""; s: "Du kannst weiterarbeiten"; voll: w.m && w.m.job ? w.m.job.pct : 0; r: w.m && w.m.job ? w.m.job.pct + " %" : "" }
                    Row { visible: !!w.m; topPadding: 10; spacing: 8; Repeater { model: [["", "Überblick", "speedometer"], ["hw", "Hardware", "chip"], ["usb", "USB-Geräte", "usb"], ["punkte", "Sicherungspunkte", "history"]]; Knopf { an: w.blatt === modelData[0]; n: modelData[2]; text: modelData[1]; onKlick: w.blatt = modelData[0] } } }
                    Flow {   // zwei Spalten, auf schmalen Fenstern untereinander
                        id: zw
                        visible: !!w.m && (w.blatt === "" || w.blatt === "hw")
                        width: parent.width; spacing: 14
                        readonly property real sb: sp.zwei ? (width - 14) / 2 : width
                        readonly property var cd: w.m ? w.m.disks.find(d => d.cd) : null
                        Column {
                            visible: w.blatt === ""; width: zw.sb; spacing: 8
                            Abschnitt { t: "Auslastung"; s: w.m && w.m.state === "running" ? "" : "ausgeschaltet" }
                            Kachel { n: "chip"; farbe: "#5aa2ff"; t: "Prozessor"; s: w.m ? w.m.cores + (w.m.cores === 1 ? " Kern" : " Kerne") : ""; voll: w.m && w.m.state === "running" ? w.m.cpu : 0; r: w.m && w.m.state === "running" ? Math.round(w.m.cpu) + " %" : "" }
                            Kachel { n: "memory"; farbe: "#a98bff"; t: "Arbeitsspeicher"; s: w.m && w.m.state === "running" ? w.groesse(w.m.mem) + " belegt" : ""; voll: w.m && w.m.state === "running" ? w.m.mem / w.m.ram * 100 : 0; r: w.m ? w.gig(w.m.ram) : "" }
                            Kachel { n: "harddisk"; farbe: "#4fd0c0"; t: "Festplatte"; s: w.m ? w.groesse(w.m.used) + " auf dem Laptop belegt" : ""; voll: w.m && w.m.disk ? w.m.used / w.m.disk * 100 : 0; r: w.m ? w.gig(w.m.disk || w.m.disks.reduce((a, d) => a + d.size, 0)) : "" }
                        }
                        Column {
                            visible: w.blatt === ""; width: zw.sb; spacing: 8
                            Abschnitt { t: "Schnell erreichbar" }
                            Kachel { readonly property var p: w.m && w.m.points.length ? w.m.points[w.m.points.length - 1] : null; n: "history"; farbe: "#4fd0c0"; t: p ? "Letzter Sicherungspunkt: " + p.n : "Noch kein Sicherungspunkt"; s: p ? w.wann(p.at) : "Vor größeren Änderungen anlegen, dann kommst du immer zurück"; Knopf { text: "Jetzt sichern"; onKlick: w.sichere(w.m) } }
                            Kachel { n: "disc"; farbe: "#ffa64d"; t: zw.cd && zw.cd.n || "Kein Abbild eingelegt"; s: "CD-Laufwerk"; Knopf { id: ek; text: zw.cd && zw.cd.n ? "Wechseln" : "Einlegen"; onKlick: { const q = ek.mapToItem(null, 0, 44); w.einlegen(w.m, q.x - 160, q.y); } } }
                            Kachel { n: "power-settings"; farbe: "#5fd08a"; t: "Mit dem Laptop starten"; s: w.m && w.m.auto ? "Startet im Hintergrund mit" : "Startet nur, wenn du es willst"; klickbar: true; onKlick: w.tu({do: "auto", id: w.m.id, on: !w.m.auto}); Wahl { an: !!w.m && !!w.m.auto } }
                        }
                        Column {
                            visible: w.blatt === "hw"; width: zw.sb; spacing: 8
                            Kachel { visible: !!w.m && !!w.m.wait; n: "restart"; farbe: "#ffa64d"; t: "Gilt nach dem nächsten Einschalten"; s: "Fahre die Maschine einmal herunter und starte sie wieder, dann wirken die Änderungen" }
                            Abschnitt { t: "Leistung" }
                            Regler { n: "chip"; farbe: "#5aa2ff"; t: "Prozessorkerne"; s: "Lass dem Laptop ein paar übrig"; von: 1; bis: w.o ? w.o.host.cores : 4; wert: w.m ? w.m.cores : 1; onGeaendert: x => w.tu({do: "set", id: w.m.id, cores: x}) }
                            Regler { n: "memory"; farbe: "#a98bff"; t: "Arbeitsspeicher"; s: w.o ? "Gerade sind " + w.groesse(w.o.host.free) + " frei" : ""; einheit: "GB"; von: 1; bis: w.o ? Math.max(1, Math.floor(w.o.host.ram / w.gb)) : 4; wert: w.m ? Math.round(w.m.ram / w.gb) : 1; onGeaendert: x => w.tu({do: "set", id: w.m.id, ram: x}) }
                            Abschnitt { t: "Netzwerk" }
                            Repeater { model: w.netze; Kachel { readonly property bool an: !!w.m && w.m.net === modelData[0]; width: zw.sb; n: modelData[3]; farbe: an ? "#5fd08a" : Stil.matt; t: modelData[1]; s: modelData[0] === "lan" && w.o && !w.o.host.lan && !an ? "Dafür muss ein Netzwerkkabel stecken" : modelData[2]; klickbar: true; onKlick: if (!an) w.tu({do: "set", id: w.m.id, net: modelData[0]}); Wahl { an: parent.parent.an } } }
                        }
                        Column {
                            visible: w.blatt === "hw"; width: zw.sb; spacing: 8
                            Abschnitt { t: "Festplatten" }
                            Repeater { model: sp.platten.length; Kachel { readonly property var e_: sp.platten[index] || ({}); width: zw.sb; n: "harddisk"; farbe: "#4fd0c0"; t: index ? "Festplatte " + (index + 1) : "Systemplatte"; s: w.groesse(e_.used) + " von " + w.gig(e_.size) + " belegt"; voll: e_.size ? e_.used / e_.size * 100 : 0; Knopf { text: "Vergrößern"; onKlick: w.zahl("Festplatte vergrößern", "Neue Größe in GB. Danach im System selbst den neuen Platz zuteilen, unter Windows in der Datenträgerverwaltung.", Math.round(e_.size / w.gb) + 32, x => w.tu({do: "grow", id: w.m.id, dev: e_.dev, size: x})) } Knopf { visible: index > 0; n: "trash-can-outline"; onKlick: w.frage.frage({t: "Festplatte entfernen?", s: "Alles darauf wird endgültig gelöscht.", ja: "Löschen", rot: true, f: () => w.tu({do: "less", id: w.m.id, dev: e_.dev})}) } } }
                            Kachel { n: "plus"; farbe: "#4fd0c0"; t: "Weitere Festplatte"; s: "Zum Beispiel für Daten"; klickbar: true; onKlick: w.zahl("Weitere Festplatte", "Größe in GB", 64, x => w.tu({do: "more", id: w.m.id, size: x})) }
                            Abschnitt { t: "CD-Laufwerk" }
                            Kachel { n: "disc"; farbe: "#ffa64d"; t: zw.cd && zw.cd.n || "Leer"; s: "Eine ISO-Datei einlegen, auch im Betrieb"; Knopf { visible: !!zw.cd && !!zw.cd.n; text: "Auswerfen"; onKlick: w.tu({do: "disc", id: w.m.id}) } Knopf { id: ek2; text: zw.cd && zw.cd.n ? "Wechseln" : "Einlegen"; onKlick: { const q = ek2.mapToItem(null, 0, 44); w.einlegen(w.m, q.x - 160, q.y); } } }
                            Abschnitt { t: "Sicherheit" }
                            Kachel { n: "shield-check"; farbe: w.m && w.m.secure ? "#5fd08a" : Stil.matt; t: w.m && w.m.secure ? "Secure Boot ist an" : "Secure Boot ist aus"; s: w.m && w.m.tpm ? "Mit TPM 2.0" : "Ohne TPM" }
                        }
                    }
                    Kachel { visible: !!w.m && w.blatt === "usb"; n: "information-outline"; farbe: "#4fd0c0"; t: "Was hier an ist, gehört der Maschine"; s: "Solange sie läuft, kann der Laptop das Gerät nicht selbst benutzen. Tastatur und Maus lieber nicht abgeben" }
                    Repeater { model: sp.usb.length; Kachel { readonly property var e_: sp.usb[index] || ({}); width: sp.width; n: ["printer", "webcam", "bluetooth", "keyboard", "mouse", "usb-flash-drive"].includes(e_.k) ? e_.k : "usb"; farbe: e_.on ? "#5fd08a" : "#5aa2ff"; t: e_.n; s: e_.on ? "Gehört dieser Maschine" : e_.id; klickbar: true; onKlick: w.tu({do: "usb", id: w.m.id, usb: e_.id, on: !e_.on}); Wahl { an: !!e_.on } } }
                    Kachel { visible: !!w.m && w.blatt === "punkte"; n: "history"; farbe: "#4fd0c0"; t: "Sicherungspunkt anlegen"; s: w.m && w.m.state === "off" ? "Hält fest, wie die Festplatten jetzt aussehen. Kostet nur Platz für das, was sich danach ändert" : "Dafür fährt die Maschine kurz herunter und startet danach wieder"; Knopf { an: true; n: "plus"; text: "Anlegen"; onKlick: w.sichere(w.m) } }
                    Repeater { model: sp.punkte.length; Kachel { readonly property var e_: sp.punkte[index] || ({}); width: sp.width; n: "bookmark-check-outline"; farbe: "#4fd0c0"; t: e_.n; s: w.wann(e_.at); Knopf { text: "Zurück hierhin"; onKlick: w.frage.frage({t: "Zurück zu „" + e_.n + "“?", s: "Alles, was seitdem in der Maschine geändert wurde, geht verloren.", ja: "Zurück", rot: true, f: () => w.tu({do: "back", id: w.m.id, tag: e_.id})}) } Knopf { n: "trash-can-outline"; onKlick: w.frage.frage({t: "„" + e_.n + "“ löschen?", s: "Die Maschine selbst bleibt, wie sie ist.", ja: "Löschen", rot: true, f: () => w.tu({do: "forget", id: w.m.id, tag: e_.id})}) } } }
                    // ---------- Neu anlegen
                    Column {
                        visible: w.ort === "neu" && !w.eine && !!w.o && w.o.ready && !!w.n && !!w.n.cores
                        width: parent.width; spacing: 8
                        readonly property bool fertig: !!w.n && !!(w.abb || []).find(x => x.id === w.n.src && x.k === "disk")
                        Abschnitt { t: "1. Was soll hinein?" }
                        Row { spacing: 10; Repeater { model: ["win11", "win10", "linux", "other"]; Rectangle { width: Math.min(190, (sp.width - 30) / 4); height: 124; radius: 22; color: w.n && w.n.kind === modelData ? Qt.rgba(1, 1, 1, .2) : am.containsMouse ? Qt.rgba(1, 1, 1, .13) : Stil.flaeche; border.width: 2; border.color: w.n && w.n.kind === modelData ? w.arten[modelData][1] : "transparent"; Bild { anchors.horizontalCenter: parent.horizontalCenter; y: 22; n: w.arten[modelData][0]; gr: 48; farbe: w.arten[modelData][1] } Wort { y: 84; width: parent.width; horizontalAlignment: Text.AlignHCenter; text: w.arten[modelData][2]; font.weight: 600 } MouseArea { id: am; anchors.fill: parent; hoverEnabled: true; onClicked: w.neu("kind", modelData) } } } }
                        Abschnitt { t: "2. Woher kommt es?"; s: "ISO-Dateien und fertige Festplatten aus Downloads" }
                        Kachel { visible: !!w.abb && !w.abb.length; n: "download"; farbe: "#ffa64d"; t: "Noch kein Abbild da"; s: "Lade eine ISO-Datei herunter, sie erscheint hier von selbst" }
                        Repeater { model: w.abb || []; Kachel { readonly property bool an: !!w.n && w.n.src === modelData.id; width: sp.width; n: modelData.k === "iso" ? "disc" : "harddisk"; farbe: an ? "#5fd08a" : "#ffa64d"; t: modelData.n; s: w.groesse(modelData.size) + ", " + (modelData.w === "store" ? "in der Sammlung" : "in Downloads") + (modelData.k === "disk" ? ", fertige Festplatte" : ""); klickbar: true; onKlick: { if (an) return w.neu("src", ""); const art = w.rate(modelData.n); if (art !== "other" && art !== w.n.kind) w.neu("kind", art); w.neu("src", modelData.id); } Wahl { an: parent.parent.an } } }
                        Abschnitt { t: "3. Name und Größe" }
                        Feld { id: name; width: parent.width; leer: w.n ? w.arten[w.n.kind][2] : "" }
                        Flow {
                            id: nf
                            width: parent.width; spacing: 8
                            readonly property real sb: sp.zwei ? (width - 8) / 2 : width
                            Regler { width: nf.sb; n: "chip"; farbe: "#5aa2ff"; t: "Prozessorkerne"; s: w.o ? "Der Laptop hat " + w.o.host.cores : ""; von: 1; bis: w.o ? w.o.host.cores : 4; wert: w.n && w.n.cores || 1; onGeaendert: x => w.neu("cores", x) }
                            Regler { width: nf.sb; n: "memory"; farbe: "#a98bff"; t: "Arbeitsspeicher"; s: w.o ? "Der Laptop hat " + w.gig(w.o.host.ram) : ""; einheit: "GB"; von: 1; bis: w.o ? Math.max(1, Math.floor(w.o.host.ram / w.gb)) : 4; wert: w.n && w.n.ram || 1; onGeaendert: x => w.neu("ram", x) }
                            Regler { visible: !nf.parent.fertig; width: nf.sb; n: "harddisk"; farbe: "#4fd0c0"; t: "Festplatte"; s: "Belegt erst Platz, wenn etwas darauf liegt"; einheit: "GB"; von: 8; bis: w.o ? Math.max(16, Math.min(2000, Math.floor(w.o.host.disk / w.gb))) : 64; wert: w.n && w.n.disk || 40; onGeaendert: x => w.neu("disk", x) }
                            Kachel { visible: nf.parent.fertig; width: nf.sb; height: 112; n: "harddisk"; farbe: "#4fd0c0"; t: "Festplatte"; s: "Kommt aus der gewählten Datei, die bleibt unverändert" }
                            Column { width: nf.sb; spacing: 8; Repeater { model: w.netze.slice(0, 2); Kachel { readonly property bool an: !!w.n && w.n.net === modelData[0]; width: nf.sb; height: 52; n: modelData[3]; farbe: an ? "#5fd08a" : Stil.matt; t: modelData[1]; klickbar: true; onKlick: modelData[0] === "lan" && !w.o.host.lan ? w.sag("Dafür muss ein Netzwerkkabel stecken") : w.neu("net", modelData[0]); Wahl { an: parent.parent.an } } } }
                        }
                        Row { topPadding: 12; spacing: 16; Knopf { an: true; hoch: 46; n: "play"; text: "Anlegen und starten"; onKlick: w.anlegen() } Wort { height: 46; width: Math.min(implicitWidth, sp.width - 260); text: !w.n ? "" : (w.n.kind === "win11" ? "Mit TPM 2.0 und Secure Boot, wie Windows 11 es verlangt. " : "") + (w.n.kind.startsWith("win") ? "Lizenz und Bedingungen bestätigst du selbst in Windows." : ""); font.pixelSize: 13; color: Stil.matt } }
                    }
                    // ---------- Abbilder
                    Abschnitt { visible: w.ort === "iso" && !w.eine && !!w.abb && w.abb.some(x => x.w === "store"); t: "Sammlung"; s: w.groesse((w.abb || []).filter(x => x.w === "store").reduce((a, x) => a + x.size, 0)) }
                    Repeater { model: w.ort === "iso" && !w.eine ? (w.abb || []).filter(x => x.w === "store") : []; Abbild { x_: modelData } }
                    Abschnitt { visible: w.ort === "iso" && !w.eine && !!w.abb && w.abb.some(x => x.w !== "store"); t: "In Downloads" }
                    Repeater { model: w.ort === "iso" && !w.eine ? (w.abb || []).filter(x => x.w !== "store") : []; Abbild { x_: modelData } }
                    Kachel { visible: w.ort === "iso" && !w.eine && !!w.abb && !w.abb.length; n: "disc"; farbe: "#ffa64d"; t: "Noch leer"; s: "Lade eine ISO-Datei herunter. Abbilder landen in der Sammlung, sobald eine Maschine sie benutzt." }
                }
            }
            Rolle { id: rolle; anchors { fill: fl; rightMargin: -18 } ziel: fl }
            Wort { visible: !w.o || !!w.eine && !w.m; anchors.centerIn: parent; text: w.fehler || "Wird geladen …"; color: Stil.matt }
        }
    ]
    component Abbild: Kachel {
        property var x_
        width: sp.width; n: x_.k === "iso" ? "disc" : "harddisk"; farbe: "#ffa64d"; t: x_.n; s: w.groesse(x_.size) + ", " + w.wann(x_.at)
        Knopf { text: "Maschine anlegen"; onKlick: { w.vorgabe(w.rate(x_.n), x_.id); w.gehe("neu"); } }
        Knopf { visible: x_.w === "store"; n: "trash-can-outline"; onKlick: w.frage.frage({t: "Abbild löschen?", s: x_.n, ja: "Löschen", rot: true, f: () => w.tu({do: "drop", src: x_.id})}) }
    }
}
