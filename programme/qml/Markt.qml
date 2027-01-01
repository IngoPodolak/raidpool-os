import QtQuick
import QtQuick.Window
import RAIDPool 1.0
import "."

// Marktplatz: Programme für diesen Laptop laden, entfernen und aktuell halten. Die Apps des Servers zeigt weiter die Startseite
Programm {
    id: w
    merkname: "markt"
    zeichen: "storefront-outline"
    farbe: "#a98bff"
    kopf: "Marktplatz"
    title: "Marktplatz"
    unter: sucht ? "Suche nach „" + sucht + "“" : (punkte.find(p => p.id === ort) || {}).t || ""
    property string sucht
    property var d: null                            // {n, list}
    property var u: null                            // {at, list, job, stands}
    property var c: null                            // Claude
    property var apps: []                           // was sonst noch installiert ist
    property bool netz: true
    property string fehler
    property bool wartet: false
    readonly property bool laeuft: !!u && u.job && u.job.state === "run"
    readonly property var art: ({flatpak: ["Flatpak", "Abgeschirmt vom System, meist die neueste Fassung", "package-variant"], apt: ["Paket", "Fest ins System eingebaut, startet schnell", "laptop"], snap: ["Snap", "Aus dem Snap Store von Canonical", "package-variant"]})
    ort: ""
    punkte: [{id: "", t: "Entdecken", n: "compass-outline"}, {id: "own", t: "Installiert", n: "check-circle-outline"}, {id: "upd", t: "Updates" + (u && u.list.length ? "  ·  " + u.list.length : ""), n: "update"}, {kopf: "Programme"}, {id: "media", t: "Medien", n: "play-box-multiple"}, {id: "art", t: "Grafik", n: "palette"}, {id: "office", t: "Büro", n: "briefcase"}, {id: "net", t: "Internet", n: "web"}, {id: "game", t: "Spiele", n: "gamepad-variant"}, {id: "tool", t: "Werkzeuge", n: "wrench"}, {id: "dev", t: "Entwicklung", n: "code-tags"}, {id: "learn", t: "Lernen", n: "school"}].concat(dienst.gekoppelt ? [{kopf: "Mein Server"}, {id: "srv", t: "Apps für den Server", n: "server"}] : [])
    onGehe: id => { if (id === "srv") return dienst.tu("x/bereich", {key: "market", arg: {to: "srv"}}, (r, e) => { if (e) sag(e); }); suche.weg(); sucht = ""; ort = id; d = null; rolle.geh(0, true); lade(); }
    Component.onCompleted: { const m = /suche:(.+)$/.exec(decodeURIComponent(start)); if (m) { suche.text = sucht = m[1]; } lade(); }
    Connections { target: dienst; function onStand() { if (dienst.da && !w.d) w.lade(); } }
    Timer { interval: 2500; repeat: true; running: w.visible && (w.active || w.laeuft) && (w.laeuft || w.wartet || !!w.c && w.c.job === "run" || !!w.d && w.d.list.some(x => x.job === "run")); onTriggered: w.lade() }
    onActiveChanged: if (active && d) lade()
    function tasten() { halt.forceActiveFocus(); }
    function lade() {
        if (!dienst.da) return;
        const k = ort + "|" + sucht;
        dienst.frage("os/updates", {}, (r, e) => { if (!e) { if (wartet && u && (r.at !== u.at || r.job && r.job.state)) wartet = false; if (JSON.stringify(u) !== JSON.stringify(r)) u = r; } });
        dienst.frage("os/state", {}, (r, e) => { if (!e) netz = !!r.net; });
        if (ort === "upd" && !sucht) return;
        if (!ort) dienst.frage("os/claude", {}, (r, e) => { if (!e && JSON.stringify(c) !== JSON.stringify(r)) c = r; });
        if (ort === "own") dienst.frage("os/apps", {}, (r, e) => { if (!e) apps = r.liste || []; });
        dienst.frage("os/store", {q: sucht, c: sucht ? "" : ort}, (r, e) => { if (k !== ort + "|" + sucht) return; if (e) { fehler = d ? "" : e; return; } fehler = ""; if (JSON.stringify(d) !== JSON.stringify(r)) { const y = rolle.ziel.contentY; d = r; Qt.callLater(() => { rolle.ziel.contentY = Math.min(y, rolle.weit); }); } });
    }
    function los(was, b, text) { dienst.tu("os/" + was, b, (r, e) => { if (e) return frage.frage({t: "Das hat nicht geklappt", s: e, ja: "Gut"}); if (text) sag(text); lade(); }); }
    function hole(x, f) {
        if (!netz) return sag("Zum Laden braucht der Laptop Internet");
        los("store", !f || f.k === "flatpak" ? {id: x.id, on: true} : {id: x.id, on: true, art: f.k, name: f.id}, "„" + x.n + "“ wird geladen");
    }
    function weg(x, f) {
        const k = f ? f.k : x.art || "flatpak";
        const ja = () => { if (f) return los("store", k === "flatpak" ? {id: x.id, on: false} : {id: x.id, on: false, art: k, name: f.id}); if (x.id.startsWith("apt:")) return los("store", {id: x.id, on: false, art: "apt", name: x.id.slice(4)}); if (k === "flatpak") return los("store", {id: x.id, on: false}); dienst.frage("os/store/wahl", {id: x.id}, (r, e) => { const p = !e && r.list.find(y => y.k === k); p ? los("store", {id: x.id, on: false, art: p.k, name: p.id}) : sag(e || "Diese Fassung ist nicht zu finden"); }); };
        frage.frage({t: "„" + x.n + "“ entfernen?", s: "Entfernt wird die Fassung als " + art[k][0] + ". Deine eigenen Dateien bleiben erhalten.", ja: "Entfernen", rot: true, f: ja});
    }
    function auf(id) { los("launch", {id}); }
    property var wahl: null                         // {x, list}
    function fassungen(x) { wahl = {x, list: null}; blatt.auf(); dienst.frage("os/store/wahl", {id: x.id}, (r, e) => { if (!wahl || wahl.x.id !== x.id) return; if (e) { blatt.weg(); return sag(e); } wahl = {x, list: r.list}; }); }
    function menge(b) { return b >= 1e9 ? (b / 1e9).toFixed(1).replace(".", ",") + " GB" : Math.max(1, Math.round(b / 1e6)) + " MB"; }
    function pruefe() { if (!netz) return sag("Dafür braucht der Laptop Internet"); wartet = true; los("updates", {do: "check"}, "Suche nach Updates"); genug.restart(); }
    Timer { id: genug; interval: 180000; onTriggered: w.wartet = false }
    function alles() { if (!netz) return sag("Dafür braucht der Laptop Internet"); frage.frage({t: "Alle Updates installieren?", s: "Das läuft im Hintergrund. Schalte den Laptop dabei nicht aus. Danach kann ein Neustart nötig sein.", ja: "Installieren", f: () => { wartet = true; genug.restart(); los("updates", {do: "run"}); }}); }
    function claude() {
        if (!netz && !c.have) return sag("Zum Laden braucht der Laptop Internet");
        if (!c.have) return frage.frage({t: "Claude laden?", s: "Das Programm kommt direkt von Anthropic und ist für Linux noch eine Beta. Es bleibt mit den Updates aktuell. Danach meldest du dich dort mit deinem Claude-Konto an.", ja: "Laden", f: () => los("claude", {do: "install"})});
        if (c.look) return los("claude", {do: "look", on: false}, "Abgeschaltet");
        frage.frage({t: "Darf Claude hier nachsehen?", s: "Claude kann dann Geräte, Versionen und Protokolle lesen und ein Bildschirmfoto machen. Dabei erscheint ein Hinweis. Was es liest, geht an Anthropic. Befehle ausführen, Dateien öffnen oder etwas ändern kann es damit nicht. Du kannst das jederzeit abschalten.", ja: "Erlauben", f: () => los("claude", {do: "look", on: true}, "Erlaubt. Bitte Claude einmal beenden und neu öffnen")});
    }

    rechts: [Suchfeld { id: suche; visible: w.width > 640; width: w.klein ? 190 : 280; leer: "Programme suchen"; ruhe: 200; onLos: t => { if (t === w.sucht) return; w.sucht = t; w.d = null; rolle.geh(0, true); w.lade(); } onFertig: w.tasten() }, Item { width: 6; height: 1 }]

    component Prog: Rectangle {
        id: p
        property var e_
        height: 92; radius: 22
        color: pm.containsMouse ? Qt.rgba(1, 1, 1, .13) : Stil.flaeche
        MouseArea { id: pm; anchors.fill: parent; hoverEnabled: true; acceptedButtons: Qt.LeftButton | Qt.RightButton; onClicked: e => { const q = pm.mapToItem(null, e.x, e.y); if (e.button === Qt.RightButton) return w.menue.zeig(q.x, q.y, [p.e_.on ? {t: "Öffnen", n: "open-in-new", f: () => w.auf(p.e_.app || p.e_.id + ".desktop")} : {t: "Laden", n: "download", f: () => w.hole(p.e_)}, p.e_.mehr && {t: "Fassung wählen", n: "package-variant", f: () => w.fassungen(p.e_)}, p.e_.on && {hr: 1}, p.e_.on && {t: "Entfernen", n: "trash-can-outline", rot: true, f: () => w.weg(p.e_)}]); if (p.e_.mehr) w.fassungen(p.e_); } }
        Image { id: bi; x: 16; y: 18; width: 56; height: 56; asynchronous: true; sourceSize: Qt.size(112, 112); fillMode: Image.PreserveAspectFit; source: p.e_.i ? dienst.adresse("os/store/icon", {n: p.e_.i}) : "" }
        Rectangle { visible: bi.status !== Image.Ready; anchors.fill: bi; radius: 16; color: Qt.rgba(.66, .55, 1, .2); Bild { anchors.centerIn: parent; n: "package-variant"; gr: 30; farbe: w.farbe } }
        Column {
            x: 86; anchors.verticalCenter: parent.verticalCenter; width: parent.width - 86 - kn.width - 24; spacing: 2
            Wort { width: parent.width; text: p.e_.n; font.weight: 700; font.pixelSize: 16 }
            Wort { width: parent.width; text: p.e_.job === "bad" ? "Das hat nicht geklappt. Bitte noch einmal versuchen" : p.e_.s; font.pixelSize: 13; color: p.e_.job === "bad" ? "#ff7d76" : Stil.matt; wrapMode: Text.Wrap; maximumLineCount: 2 }
            Wort { text: w.art[p.e_.art || "flatpak"][0] + (p.e_.mehr ? " und andere Fassungen" : ""); font.pixelSize: 12; color: Stil.matt; opacity: .75 }
        }
        Row {
            id: kn
            anchors { right: parent.right; rightMargin: 16; verticalCenter: parent.verticalCenter }
            spacing: 7
            Wort { visible: p.e_.job === "run"; height: 38; text: "Lädt …"; color: Stil.matt }
            Knopf { visible: p.e_.job !== "run" && !!p.e_.on && w.ort === "own"; n: "trash-can-outline"; onKlick: w.weg(p.e_) }
            Knopf { visible: p.e_.job !== "run"; an: !p.e_.on; text: p.e_.on ? "Öffnen" : "Laden"; onKlick: p.e_.on ? w.auf(p.e_.app || p.e_.id + ".desktop") : w.hole(p.e_) }
        }
    }
    component Updates: Column {
        spacing: 8
        readonly property var j: w.u && w.u.job || {}
        Kachel { visible: parent.j.state === "run"; n: "update"; farbe: "#ffa64d"; t: "Updates werden installiert"; s: (parent.j.text || "") + ". Du kannst weiterarbeiten"; voll: parent.j.pct || 0; r: (parent.j.pct || 0) + " %" }
        Kachel { visible: !!parent.j.reboot; n: "restart"; farbe: "#ff7d76"; t: "Neustart nötig"; s: "Damit alle Updates wirken"; Knopf { text: "Neu starten"; onKlick: w.frage.frage({t: "Neu starten?", s: "Nicht Gespeichertes in offenen Fenstern geht verloren.", ja: "Neu starten", f: () => w.los("power", {do: "restart"})}) } }
        Kachel { visible: parent.j.state === "bad"; n: "alert-circle-outline"; farbe: "#ff7d76"; t: "Beim letzten Update klemmte es"; s: parent.j.text || "" }
        Kachel {
            visible: !!w.u && parent.j.state !== "run"
            readonly property int zahl: w.u ? w.u.list.length : 0
            readonly property var rest: w.u ? w.u.list.filter(x => x.k !== "sys").map(x => x.n) : []
            n: zahl ? "update" : "check-circle"; farbe: zahl ? "#ffa64d" : "#5fd08a"
            t: zahl ? zahl === 1 ? "1 Update bereit" : zahl + " Updates bereit" : "Alles aktuell"
            s: zahl ? rest.concat(zahl > rest.length ? [(zahl - rest.length) + "× Grundsystem"] : []).join(", ") : w.u && w.u.at ? "Zuletzt geprüft: " + new Date(w.u.at * 1000).toLocaleString(Qt.locale("de_DE"), "d. MMMM, HH:mm") : "Noch nicht geprüft"
            Knopf { text: w.wartet ? "Prüft …" : "Jetzt prüfen"; enabled: !w.wartet; onKlick: w.pruefe() }
            Knopf { visible: parent.parent.zahl > 0; an: true; text: "Alle installieren"; onKlick: w.alles() }
        }
    }
    mitte: [
        Item {
            id: halt
            anchors.fill: parent
            focus: true
            Keys.onPressed: e => { const k = e.key; if (e.modifiers & Qt.ControlModifier && k === Qt.Key_F) suche.auf(); else if (e.modifiers & Qt.ControlModifier && k === Qt.Key_W) w.close(); else if (k === Qt.Key_Down || k === Qt.Key_Up) rolle.rolle(k === Qt.Key_Down ? 120 : -120); else if (k === Qt.Key_PageDown || k === Qt.Key_PageUp) rolle.rolle((k === Qt.Key_PageDown ? 1 : -1) * height * .85); else return; e.accepted = true; }
            Flickable {
                id: fl
                anchors { fill: parent; leftMargin: 18; rightMargin: 24 }
                interactive: false; clip: true
                contentHeight: sp.height + 40
                Column {
                    id: sp
                    y: 16
                    width: fl.width
                    spacing: 8
                    readonly property bool erst: !w.ort && !w.sucht
                    readonly property var fremd: w.ort === "own" && !w.sucht && w.d ? w.apps.filter(a => !w.d.list.some(x => (x.app || x.id + ".desktop") === a.id)) : []
                    Updates { visible: sp.erst || w.ort === "upd" && !w.sucht; width: parent.width }
                    Kachel {
                        visible: sp.erst && !!w.c
                        n: "creation"; farbe: "#ffa64d"; t: "Claude"
                        s: !w.c ? "" : w.c.job === "run" ? "Wird geladen und installiert" : w.c.job === "bad" ? "Das hat nicht geklappt. Bitte noch einmal versuchen" : !w.c.have ? "Hilft beim Arbeiten und bei Problemen am Laptop" : w.c.look ? "Darf hier nachsehen: Geräte, Protokolle, Bildschirmfoto. Ändern kann es nichts" : "Installiert. Nachsehen auf diesem Laptop ist aus"
                        Knopf { visible: !!w.c && w.c.job !== "run"; an: !!w.c && !w.c.have; text: !w.c || !w.c.have ? "Laden" : w.c.look ? "Nachsehen aus" : "Nachsehen erlauben"; onKlick: w.claude() }
                        Knopf { visible: !!w.c && w.c.have && w.c.job !== "run"; an: true; text: "Öffnen"; onKlick: w.auf(w.c.app) }
                    }
                    Abschnitt { visible: sp.erst && !!w.d && w.d.list.length > 0; t: "Beliebte Programme" }
                    Grid {
                        id: gr
                        visible: !!w.d && (w.ort !== "upd" || !!w.sucht)
                        columns: Math.max(1, Math.floor(width / 430))
                        width: parent.width
                        spacing: 8
                        Repeater { model: gr.visible ? w.d.list : []; Prog { e_: modelData; width: (gr.width - (gr.columns - 1) * 8) / gr.columns } }
                    }
                    Abschnitt { visible: sp.fremd.length > 0; t: "Weitere Programme auf diesem Laptop"; s: sp.fremd.length }
                    Flow { width: parent.width; spacing: 8; Repeater { model: sp.fremd; Rectangle { width: 118; height: 108; radius: 20; color: am.containsMouse ? Qt.rgba(1, 1, 1, .13) : "transparent"; Image { id: ai; visible: !modelData.i; anchors.horizontalCenter: parent.horizontalCenter; y: 12; width: 48; height: 48; sourceSize: Qt.size(96, 96); asynchronous: true; source: modelData.i ? "" : dienst.adresse("os/icon", {id: modelData.id}) } Rectangle { visible: !!modelData.i || ai.status === Image.Error; anchors.horizontalCenter: parent.horizontalCenter; y: 12; width: 48; height: 48; radius: 24; color: modelData.c || "#8f98a8"; Bild { anchors.centerIn: parent; n: modelData.i || "application-outline"; gr: 26 } } Wort { y: 66; x: 4; width: parent.width - 8; horizontalAlignment: Text.AlignHCenter; text: modelData.n; font.pixelSize: 13 } Wort { y: 85; x: 4; width: parent.width - 8; horizontalAlignment: Text.AlignHCenter; text: modelData.q || ""; font.pixelSize: 11; color: Stil.matt } MouseArea { id: am; anchors.fill: parent; hoverEnabled: true; onClicked: w.auf(modelData.id) } } } }
                    Abschnitt { visible: w.ort === "upd" && !w.sucht && !!w.u && w.u.list.length > 0; t: "Was sich ändert" }
                    Repeater { model: w.ort === "upd" && !w.sucht && w.u ? w.u.list.slice().sort((a, b) => (a.k === "sys") - (b.k === "sys")).slice(0, 120) : []; Kachel { width: sp.width; height: 58; n: ({sys: "cog-outline", app: "apps", own: "nas"})[modelData.k] || "package-variant"; farbe: "#ffa64d"; t: modelData.n; s: modelData.from ? modelData.from + " auf " + modelData.to : modelData.to || "" } }
                    Abschnitt { visible: (sp.erst || w.ort === "upd" && !w.sucht) && !!w.u && (w.u.stands || []).length > 0 && !w.laeuft; t: "Zurück zum vorigen Stand" }
                    Repeater { model: (sp.erst || w.ort === "upd" && !w.sucht) && w.u && !w.laeuft ? w.u.stands || [] : []; Kachel { width: sp.width; n: "history"; farbe: "#4fd0c0"; t: new Date(modelData.at * 1000).toLocaleString(Qt.locale("de_DE"), "ddd, d. MMMM, HH:mm"); s: modelData.why + (modelData.v ? ", RAIDPool OS " + modelData.v.split("-")[0] : ""); Knopf { text: "Zurück"; onKlick: w.frage.frage({t: "Zu diesem Stand zurück?", s: "Der Laptop startet neu. Danach sind System und Programme wieder wie damals. Deine eigenen Dateien bleiben, wie sie sind. Der jetzige Stand bleibt auch erhalten.", ja: "Neu starten", f: () => w.los("back", {id: modelData.id}, "Der Laptop startet gleich neu")}) } } }
                    Abschnitt { visible: sp.erst || !!w.sucht; t: "Mehr" }
                    Kachel { visible: sp.erst || !!w.sucht; n: "storefront-outline"; farbe: "#4fd0c0"; t: "Alle Quellen von Zorin"; s: "Im Programm „Software“"; klickbar: true; onKlick: w.auf("org.gnome.Software.desktop"); Bild { anchors.verticalCenter: parent.verticalCenter; n: "chevron-right"; gr: 22; farbe: Stil.matt } }
                }
            }
            Rolle { id: rolle; anchors { fill: fl; rightMargin: -18 } ziel: fl }
            Column {
                id: leer
                readonly property bool laedt: !w.d && !w.fehler && w.ort !== "upd"
                visible: laedt || !!w.fehler || !!w.d && (w.ort !== "upd" || !!w.sucht) && (!w.d.n || !w.d.list.length && !sp.fremd.length)
                anchors.centerIn: parent
                spacing: 12
                Bild { anchors.horizontalCenter: parent.horizontalCenter; n: w.fehler ? "alert-circle-outline" : w.d && !w.d.n ? "cloud-off-outline" : w.d ? "magnify" : "storefront-outline"; gr: 52; farbe: Stil.matt; SequentialAnimation on opacity { running: leer.visible && leer.laedt; loops: Animation.Infinite; alwaysRunToEnd: true; NumberAnimation { to: .3; duration: 600 } NumberAnimation { to: 1; duration: 600 } } }
                Wort { anchors.horizontalCenter: parent.horizontalCenter; horizontalAlignment: Text.AlignHCenter; color: Stil.matt; text: w.fehler || (leer.laedt ? "Wird geladen …" : w.d && !w.d.n ? "Das Programmverzeichnis fehlt noch.\nSobald der Laptop online ist, lädt es sich von selbst." : "Nichts gefunden") }
            }
        }
    ]
    darueber: [
        Blatt {
            id: blatt
            titel: w.wahl ? w.wahl.x.n : ""
            ja: ""
            breit: 620
            onZu: { w.wahl = null; w.tasten(); }
            Wort { visible: !!w.wahl && !w.wahl.list; text: "Fassungen werden gesucht …"; color: Stil.matt }
            Repeater {
                model: w.wahl && w.wahl.list || []
                Kachel {
                    width: 568
                    n: w.art[modelData.k][2]; farbe: modelData.on ? "#5fd08a" : w.farbe
                    t: w.art[modelData.k][0] + (modelData.v ? " " + modelData.v : "")
                    s: [modelData.on ? "Installiert" : w.art[modelData.k][1], modelData.von, modelData.gr ? w.menge(modelData.gr) : ""].filter(Boolean).join(" · ")
                    Knopf { visible: !!modelData.on; n: "trash-can-outline"; onKlick: { const x = w.wahl.x; blatt.weg(); w.weg(x, modelData); } }
                    Knopf { an: !modelData.on; text: modelData.on ? "Öffnen" : "Laden"; onKlick: { const x = w.wahl.x, f = modelData, da = w.wahl.list.find(y => y.on); blatt.weg(); if (f.on) return w.auf(f.app); if (!da) return w.hole(x, f); w.frage.frage({t: "Zusätzlich installieren?", s: "Das Programm ist schon als " + w.art[da.k][0] + " da. Beide Fassungen stehen dann nebeneinander und haben eigene Einstellungen.", ja: "Laden", f: () => w.hole(x, f)}); } }
                }
            }
        }
    ]
}
