import QtQuick
import QtQuick.Window
import RAIDPool 1.0
import "."

Fenster {
    id: w
    property bool kacheln: !!dienst.einstellung("kacheln", false)
    property bool versteckte: !!dienst.einstellung("versteckte", false)
    property real kachel: Number(dienst.einstellung("kachel", 168))
    property bool info: !!dienst.einstellung("info", false)
    property bool schmal: !!dienst.einstellung("schmal", false)
    property bool auf: false                       // schmales Fenster: Menü kurz aufgeklappt
    readonly property bool eng: width < 860
    readonly property bool klein: eng ? !auf : schmal
    property int jetzt: 0
    property var rueck: []                         // was Strg+Z zurücknimmt
    readonly property var blatt: blaetter.count > jetzt ? blaetter.itemAt(jetzt) : null
    readonly property var feld: blatt ? blatt.feld : null
    readonly property int felder: blatt ? blatt.felder : 1
    zeichen: "folder"
    farbe: "#5aa2ff"
    kopf: "Dateien"
    unter: feld ? feld.name : ""
    title: feld && feld.name ? feld.name + " – Dateien" : "Dateien"
    width: Number(dienst.einstellung("breite", 1280))
    height: Number(dienst.einstellung("hoehe", 820))
    nurInhalt: ansicht.visible && ansicht.gross
    onClosing: { ansicht.film && ansicht.schliessen(); if (!gross && visibility !== Window.FullScreen) { dienst.stelle("breite", width); dienst.stelle("hoehe", height); } dienst.stelle("reiter", JSON.stringify(stand())); }
    onKachelnChanged: dienst.stelle("kacheln", kacheln)
    onVersteckteChanged: dienst.stelle("versteckte", versteckte)
    onKachelChanged: dienst.stelle("kachel", kachel)
    onInfoChanged: dienst.stelle("info", info)
    onSchmalChanged: dienst.stelle("schmal", schmal)
    onEngChanged: auf = false

    // ---------- Helfer
    function ortName(r) { if (r === "papierkorb") return "Papierkorb"; const x = dienst.orte.find(o => o.id === r); return x ? x.name : r ? r.replace(/^\w+:/, "") : ""; }
    function sag(t, knopf, f) { zettel.text = t; zettel.knopf = knopf || ""; zettel.f = f || null; zettel.opacity = 1; ruhe.restart(); }
    function tasten() { mitte.forceActiveFocus(); }
    function ergebnis(text) { return (r, e) => { if (e) return frage.frage({t: "Das hat nicht geklappt", s: e, ja: "Gut"}); if (text) sag(text); }; }
    property var ersatz: null
    function ausVoll() { ersatz === "gross" ? showMaximized() : showNormal(); }
    function inVoll() { ersatz = visibility === Window.Maximized ? "gross" : ""; showFullScreen(); }
    function stand() { const l = []; for (let i = 0; i < blaetter.count; i++) { const b = blaetter.itemAt(i); l.push({felder: b.felder, orte: b.alle().map(x => [x.o.root, x.o.pfad])}); } return {l, jetzt}; }

    // ---------- Reiter
    ListModel { id: reiter }
    function neuerReiter(root, pfad, hinten, wahl) { reiter.append({vor: JSON.stringify({felder: 1, orte: [[root, pfad, wahl || ""]]})}); if (!hinten) jetzt = reiter.count - 1; }
    function zu(i) { if (reiter.count < 2) return w.close(); reiter.remove(i); if (jetzt > i || jetzt >= reiter.count) jetzt = Math.max(0, jetzt - 1); }
    function ortNeu() {}
    Component.onCompleted: {
        if (start) return dienst.da ? beginn() : undefined;
        let d = null;
        try { d = JSON.parse(dienst.einstellung("reiter", "")); } catch (e) {}
        if (d && d.l && d.l.length) { for (const x of d.l.slice(0, 12)) reiter.append({vor: JSON.stringify(x)}); jetzt = Math.min(d.jetzt || 0, reiter.count - 1); }
        else neuerReiter("local:home", "");
    }
    property bool begonnen: false
    readonly property bool allein: false
    function beginn() {
        if (begonnen || !start) return;
        begonnen = true;
        if (start.startsWith("rp:")) { const t = start.slice(3), i = t.search(/\/(?!.*:)/) < 0 ? t.length : t.indexOf("/"); const r = t.slice(0, i), p = t.slice(i + 1); return dienst.frage("info", {root: r, path: p}, (x, e) => x && !e && x.dir === false ? neuerReiter(r, p.split("/").slice(0, -1).join("/"), false, p.split("/").pop()) : neuerReiter(r, e ? "" : p)); }
        dienst.frage("x/wo", {pfad: start}, (r, e) => e ? neuerReiter("local:home", "") : neuerReiter(r.root, r.path, false, r.wahl));
    }
    Connections {
        target: dienst
        function onStand() { if (dienst.da) w.beginn(); }
        function onMeldung(text) { w.sag(text); }
    }

    // ---------- Öffnen
    function oeffne(b, d) {
        const zeig = (x, l) => ansicht.zeig(x, l, Math.max(0, l.findIndex(y => y.path === d.path)));
        if (d.art === "image" || d.art === "video" || d.art === "audio") return zeig(d.art, b.o.vonArt(d.art));
        if (Stil.schrift(d.name) && d.groesse < 4e6) return zeig("text", [d]);
        if (Stil.dokument(d.name)) return zeig("doc", [d]);
        if (d.art === "archive") return frage.frage({t: d.name, s: "In einen neuen Ordner daneben entpacken?", ja: "Entpacken", f: () => dienst.tu("x/entpacken", {root: d.root, path: d.path}, ergebnis()), mehr: [{t: "Öffnen", f: () => extern(d)}]});
        extern(d);
    }
    function extern(d, app) { dienst.tu("x/oeffnen", {cmd: "open", app: app || "", root: d.root, path: d.path, name: d.name, size: Math.max(0, d.groesse), dir: d.ordner}, ergebnis()); }

    // ---------- Ändern
    readonly property var wahl: feld ? feld.o : null
    function dinge() { return feld ? feld.o.auswahl() : []; }
    function kopieren(schneiden) { const l = dinge(); if (!l.length || feld.korb) return; dienst.ablegen(l, schneiden); sag((l.length === 1 ? "„" + l[0].name + "“" : l.length + " Elemente") + (schneiden ? " ausgeschnitten" : " kopiert")); }
    function einfuegen(root, pfad) { const a = dienst.abgelegt(); if (!a.dinge || !a.dinge.length) return; uebertrage(a.schneiden ? "move" : "copy", a.dinge, root, pfad); if (a.schneiden) dienst.ablegen([], false); }
    function uebertrage(op, l, root, pfad, wie) {
        const k = l.map(x => x.datei ? {datei: x.datei} : {root: x.root, path: x.path});
        dienst.tu("x/uebertragen", {op, items: k, dest: {root, path: pfad}, conflict: wie || "ask"}, (r, e) => {
            if (e) return ergebnis()(r, e);
            if (r.conflicts) return frage.frage({t: r.conflicts.length === 1 ? "„" + r.conflicts[0] + "“ gibt es dort schon" : r.conflicts.length + " Namen gibt es dort schon", s: r.conflicts.length > 1 ? r.conflicts.slice(0, 6).join("\n") + (r.conflicts.length > 6 ? "\n …" : "") : "", ja: "Ersetzen", rot: true, f: () => uebertrage(op, l, root, pfad, "overwrite"), mehr: [{t: "Überspringen", f: () => uebertrage(op, l, root, pfad, "skip")}, {t: "Beide behalten", f: () => uebertrage(op, l, root, pfad, "rename")}]});
            if (op === "move" && !wie && l.every(x => x.root && x.root === l[0].root)) {   // zurück an den alten Platz
                const von = l[0].path.split("/").slice(0, -1).join("/");
                if (l.every(x => x.path.split("/").slice(0, -1).join("/") === von)) merkRueck("Verschieben", () => uebertrage("move", l.map(x => ({root, path: (pfad ? pfad + "/" : "") + x.path.split("/").pop()})), l[0].root, von, "rename"));
            }
        });
    }
    function merkRueck(t, f) { rueck = rueck.concat([{t, f}]).slice(-20); }
    function rueckgaengig() { const l = rueck.slice(), x = l.pop(); if (!x) return sag("Nichts zum Zurücknehmen"); rueck = l; x.f(); sag(x.t + " zurückgenommen"); }
    function loeschen(ganz) {
        const l = dinge();
        if (!l.length) return;
        const was = l.length === 1 ? "„" + l[0].name + "“" : l.length + " Elemente";
        if (feld.korb) return frage.frage({t: was + " endgültig löschen?", s: "Das lässt sich nicht rückgängig machen.", ja: "Löschen", rot: true, f: () => dienst.tu("x/endgueltig", {items: l.map(x => ({wo: x.wo, id: x.id}))}, ergebnis())});
        const los = () => dienst.tu("delete", {root: l[0].root, paths: l.map(x => x.path), permanent: !!ganz}, (r, e) => {
            if (e) return ergebnis()(r, e);
            feld.o.frisch();
            if (ganz) return sag(was + " gelöscht");
            const zur = () => l[0].root.startsWith("local:") ? dienst.tu("x/rueckgaengig", {root: l[0].root, paths: l.map(x => x.path)}, ergebnis()) : dienst.frage("x/papierkorb", {}, (p, f) => { if (f) return; const n = new Set(l.map(x => x.name)), ids = []; for (const x of p.items) if (x.wo === "server" && n.has(x.name)) { n.delete(x.name); ids.push({wo: x.wo, id: x.id}); } dienst.tu("x/zurueckholen", {items: ids}, ergebnis()); });
            merkRueck("Löschen", zur);
            sag(was + " in den Papierkorb gelegt", "Rückgängig", () => w.rueckgaengig());
        });
        ganz ? frage.frage({t: was + " endgültig löschen?", s: "Das lässt sich nicht rückgängig machen.", ja: "Löschen", rot: true, f: los}) : los();
    }
    function umbenennen() {
        const d = dinge()[0], b = feld;
        if (!d || b.korb) return;
        const punkt = d.ordner ? 0 : d.name.lastIndexOf(".");
        frage.frage({t: "Umbenennen", feld: d.name, stamm: punkt > 0 ? punkt : 0, ja: "Umbenennen", pruefe: t => /\//.test(t) ? "Ein Schrägstrich geht im Namen nicht" : "", f: t => {
            if (t === d.name) return;
            dienst.tu("rename", {root: d.root, path: d.path, name: t}, (r, e) => {
                if (e) return ergebnis()(r, e);
                const p = d.path.split("/").slice(0, -1).concat([t]).join("/");
                merkRueck("Umbenennen", () => dienst.tu("rename", {root: d.root, path: p, name: d.name}, (x, f) => { ergebnis()(x, f); b.o.frisch(); }));
                b.o.geh(b.o.root, b.o.pfad, t);
            });
        }});
    }
    function neu(ordner) {
        const b = feld;
        frage.frage({t: ordner ? "Neuer Ordner" : "Neue Textdatei", feld: ordner ? "Neuer Ordner" : "Neue Datei.txt", stamm: ordner ? 0 : 10, ja: "Anlegen", pruefe: t => /\//.test(t) ? "Ein Schrägstrich geht im Namen nicht" : "", f: t => dienst.tu(ordner ? "mkdir" : "newfile", {root: b.o.root, path: b.o.pfad, name: t}, (r, e) => e ? ergebnis()(r, e) : b.o.geh(b.o.root, b.o.pfad, t))});
    }
    function gepaeck(l) { const m = {"application/x-raidpool-zug": JSON.stringify(l.map(x => ({root: x.root, path: x.path})))}, u = l.filter(x => x.echt).map(x => "file://" + x.echt.split("/").map(encodeURIComponent).join("/")); if (u.length) m["text/uri-list"] = u.join("\r\n"); return m; }
    function fallen(d, root, pfad) {
        const t = d.getDataAsString("application/x-raidpool-zug");
        let l = t ? JSON.parse(t) : d.urls.map(u => ({datei: decodeURIComponent(u.toString().replace(/^file:\/\//, ""))}));
        if (!l.length) return;
        // Ins selbe Laufwerk wird verschoben, sonst kopiert. Strg kopiert immer
        const selbe = t && l.every(x => x.root === root || x.root.startsWith("local:") && root.startsWith("local:"));
        d.accept(selbe && d.proposedAction !== Qt.CopyAction ? Qt.MoveAction : Qt.CopyAction);
        uebertrage(selbe && d.proposedAction !== Qt.CopyAction ? "move" : "copy", l, root, pfad);
    }
    function offline(l, an) { dienst.tu("x/offline", {root: l[0].root, paths: l.map(x => x.path), an}, ergebnis(an ? "Wird für unterwegs geladen" : "Nur noch auf dem Server")); }
    function favorit(root, pfad, name) { const l = dienst.favoriten.slice(), i = l.findIndex(x => x.root === root && x.path === pfad); i >= 0 ? l.splice(i, 1) : l.push({root, path: pfad, name}); dienst.tu("x/merken", {favoriten: l}, () => dienst.ladeOrte()); }
    function istFavorit(root, pfad) { return dienst.favoriten.some(x => x.root === root && x.path === pfad); }

    // ---------- Menüs
    function menueDinge(b, x, y) {
        const l = b.o.auswahl(), d = l[0], eins = l.length === 1;
        if (!d) return;
        if (b.korb) return menue.zeig(x, y, [{t: "Zurückholen", n: "restore", f: () => zurueckholen()}, {hr: 1}, {t: "Endgültig löschen", n: "trash-can-outline", rot: true, k: "Entf", f: () => loeschen()}]);
        const lokal = d.root.startsWith("local:"), darf = b.o.schreibbar || b.o.suche;
        menue.zeig(x, y, [
            eins && {t: "Öffnen", n: d.ordner ? "folder-open-outline" : "open-in-new", k: "Enter", f: () => b.auf(b.o.zeiger)},
            eins && d.ordner && {t: "In neuem Reiter", n: "tab-plus", f: () => neuerReiter(d.root, d.path)},
            eins && d.ordner && felder < 3 && {t: "Daneben öffnen", n: "view-split-vertical", f: () => blatt.mehr(d.root, d.path)},
            eins && !d.ordner && {t: "Bearbeiten", n: "pencil", f: () => extern(d)},
            eins && !d.ordner && {t: "Öffnen in …", n: "open-in-new", f: () => dienst.frage("x/programme", {name: d.name}, (r, e) => menue.zeig(x, y, e || !r.programme.length ? [{t: "Kein Programm dafür installiert", n: "apps", aus: true}] : r.programme.map(z => ({t: z.name, n: z.craft ? "pencil" : "application-outline", f: () => extern(d, z.id)}))))},
            {hr: 1},
            {t: "Ausschneiden", n: "content-cut", k: "Strg X", aus: !darf, f: () => kopieren(true)},
            {t: "Kopieren", n: "content-copy", k: "Strg C", f: () => kopieren(false)},
            eins && d.ordner && {t: "Hier einfügen", n: "content-paste", aus: !dienst.ablageVoll, f: () => einfuegen(d.root, d.path)},
            {hr: 1},
            eins && {t: "Umbenennen", n: "pencil", k: "F2", aus: !darf, f: () => umbenennen()},
            d.art === "archive" && eins ? {t: "Entpacken", n: "folder-zip", f: () => dienst.tu("x/entpacken", {root: d.root, path: d.path}, ergebnis())} : {t: "Als Zip packen", n: "folder-zip", aus: !darf || !!b.o.suche, f: () => dienst.tu("x/packen", {root: d.root, path: b.o.pfad, names: l.map(z => z.name), name: (eins ? d.name.replace(/\.\w{1,5}$/, "") : b.name) + ".zip"}, ergebnis())},
            !lokal && (d.dev ? {t: "Nicht mehr offline behalten", n: "cloud-outline", f: () => offline(l, false)} : {t: "Offline verfügbar machen", n: "cloud-download", f: () => offline(l, true)}),
            eins && d.ordner && {t: istFavorit(d.root, d.path) ? "Aus Favoriten entfernen" : "Zu Favoriten", n: "star-outline", f: () => favorit(d.root, d.path, d.name)},
            d.echt && {t: eins ? "Pfad kopieren" : "Pfade kopieren", n: "link-variant", f: () => { dienst.text(l.map(z => z.echt).join("\n")); sag("Pfad kopiert"); }},
            {t: "Eigenschaften", n: "information-outline", k: "Alt Enter", f: () => info = true},
            {hr: 1},
            {t: "In den Papierkorb", n: "trash-can-outline", rot: true, k: "Entf", aus: !darf, f: () => loeschen()}
        ]);
    }
    function menueOrdner(b, x, y) {
        if (b.korb) return menue.zeig(x, y, [{t: "Papierkorb leeren", n: "trash-can-outline", rot: true, aus: !b.o.anzahl, f: () => leeren()}]);
        const o = b.o, sch = o.schreibbar;
        menue.zeig(x, y, [
            {t: "Neuer Ordner", n: "folder-plus", k: "Strg ⇧ N", aus: !sch, f: () => neu(true)},
            {t: "Neue Textdatei", n: "file-plus-outline", aus: !sch, f: () => neu(false)},
            {t: "Einfügen", n: "content-paste", k: "Strg V", aus: !sch || !dienst.ablageVoll, f: () => einfuegen(o.root, o.pfad)},
            {hr: 1},
            {t: "Alles auswählen", n: "select-all", k: "Strg A", f: () => o.alle()},
            {t: versteckte ? "Versteckte ausblenden" : "Versteckte anzeigen", n: versteckte ? "eye-off" : "eye", k: "Strg H", f: () => versteckte = !versteckte},
            {t: istFavorit(o.root, o.pfad) ? "Aus Favoriten entfernen" : "Zu Favoriten", n: "star-outline", f: () => favorit(o.root, o.pfad, b.name)},
            {hr: 1},
            o.echt && {t: "Terminal hier öffnen", n: "console", f: () => dienst.terminal(o.echt)},
            {t: "Im bisherigen Dateimanager öffnen", n: "web", f: () => dienst.starte("raidpool", o.echt ? [o.echt] : [])}
        ]);
    }
    function zurueckholen() { const l = dinge(); if (l.length) dienst.tu("x/zurueckholen", {items: l.map(x => ({wo: x.wo, id: x.id}))}, ergebnis("Zurückgeholt")); }
    function leeren() { frage.frage({t: "Papierkorb leeren?", s: dienst.online ? "Das betrifft den Papierkorb auf diesem Laptop und auf dem Server. Es lässt sich nicht rückgängig machen." : "Das lässt sich nicht rückgängig machen.", ja: "Leeren", rot: true, f: () => dienst.tu("x/leeren", {}, ergebnis("Der Papierkorb ist leer"))}); }
    function koppeln() {
        const code = url => frage.frage({t: "Mit dem Server verbinden", s: url + "\nDen Code zeigt RAIDPool unter Freigaben → „Windows-App und Handy“ → „Gerät koppeln“.", feld: "", ja: "Verbinden", f: c => dienst.tu("setup/pair", {url, code: c}, (r, e) => e ? ergebnis()(r, e) : sag("Verbunden mit " + r.server))});
        sag("Sucht den Server im Heimnetz …");
        dienst.frage("setup/discover", {}, (r, e) => { const l = r.found || []; l.length ? code(l[0].url) : frage.frage({t: "Kein Server gefunden", s: "Gib seine Adresse ein, zum Beispiel homeassistant.local", feld: "", ja: "Weiter", f: u => code(u)}); });
    }

    // ---------- Tasten
    Item {
        id: mitte
        anchors.fill: parent
        focus: true
        visible: !w.nurInhalt
        property string getippt
        Timer { id: tippen; interval: 900; onTriggered: mitte.getippt = "" }
        Keys.onPressed: e => {
            const b = w.feld, k = e.key, strg = e.modifiers & Qt.ControlModifier, um = e.modifiers & Qt.ShiftModifier, alt = e.modifiers & Qt.AltModifier;
            if (!b) return;
            const n = b.spalten;
            e.accepted = true;
            if (menue.visible) return menue.zu();   // jede Taste schließt zuerst das Menü
            if (alt && k === Qt.Key_Left || k === Qt.Key_Backspace && !strg) b.zurueck();
            else if (alt && k === Qt.Key_Right) b.vor();
            else if (alt && k === Qt.Key_Up) b.hoch();
            else if (alt && (k === Qt.Key_Return || k === Qt.Key_Enter)) w.info = !w.info;
            else if (strg && k === Qt.Key_A) b.o.alle();
            else if (strg && k === Qt.Key_C) w.kopieren(false);
            else if (strg && k === Qt.Key_X) w.kopieren(true);
            else if (strg && k === Qt.Key_V) b.o.schreibbar && w.einfuegen(b.o.root, b.o.pfad);
            else if (strg && k === Qt.Key_Z) w.rueckgaengig();
            else if (strg && um && k === Qt.Key_N) b.o.schreibbar && w.neu(true);
            else if (strg && k === Qt.Key_N) dienst.starte("raidpool-dateien", b.o.echt ? [b.o.echt] : []);
            else if (strg && k === Qt.Key_T) w.neuerReiter(b.o.root, b.o.pfad);
            else if (strg && k === Qt.Key_W) w.zu(w.jetzt);
            else if (strg && (k === Qt.Key_Tab || k === Qt.Key_Backtab)) w.jetzt = (w.jetzt + (um ? reiter.count - 1 : 1)) % reiter.count;
            else if (strg && (k === Qt.Key_F || k === Qt.Key_L)) b.suchen();
            else if (strg && k === Qt.Key_H) w.versteckte = !w.versteckte;
            else if (strg && k === Qt.Key_B) w.menueUm();
            else if (strg && k === Qt.Key_1) w.kacheln = false;
            else if (strg && k === Qt.Key_2) w.kacheln = true;
            else if (k === Qt.Key_F5) b.o.frisch();
            else if (k === Qt.Key_F2) w.umbenennen();
            else if (k === Qt.Key_F3) w.felder > 1 ? w.blatt.weniger() : w.blatt.mehr(b.o.root, b.o.pfad);
            else if (k === Qt.Key_Tab && w.felder > 1) w.blatt.aktiv = (w.blatt.aktiv + 1) % w.felder;
            else if (k === Qt.Key_Delete) w.loeschen(um);
            else if (k === Qt.Key_Escape) { if (b.o.gewaehlt) b.o.keine(); }
            else if (k === Qt.Key_Return || k === Qt.Key_Enter) b.o.zeiger >= 0 && b.auf(b.o.zeiger);
            else if (k === Qt.Key_Down) b.bewege(n, um);
            else if (k === Qt.Key_Up) b.bewege(-n, um);
            else if (k === Qt.Key_Right && b.kacheln) b.bewege(1, um);
            else if (k === Qt.Key_Left && b.kacheln) b.bewege(-1, um);
            else if (k === Qt.Key_Home) b.bewege(-1e9, um);
            else if (k === Qt.Key_End) b.bewege(1e9, um);
            else if (k === Qt.Key_PageDown) b.bewege(n * 10, um);
            else if (k === Qt.Key_PageUp) b.bewege(-n * 10, um);
            else if (!strg && !alt && e.text && e.text > " ") { getippt += e.text; tippen.restart(); const i = b.o.finde(getippt); if (i >= 0) { b.o.waehle(i); b.zeige(i); } }
            else e.accepted = false;
        }

        // ---------- Reiter und Werkzeuge
        Row {
            id: leiste
            width: parent.width
            height: 40
            spacing: 6
            Item {
                id: rl
                width: leiste.width - wz.width - 6; height: 38; clip: true
                Row {
                    spacing: 5
                    Repeater {
                        model: reiter
                        Rectangle {
                            id: rk
                            readonly property var f: { blaetter.count; const b = blaetter.itemAt(index); return b ? b.feld : null; }
                            width: Math.max(74, Math.min(210, (rl.width - 48) / Math.max(1, reiter.count) - 5)); height: 38; radius: 19
                            color: index === w.jetzt ? Qt.rgba(1, 1, 1, .18) : rm.containsMouse ? Qt.rgba(1, 1, 1, .1) : Stil.flaeche
                            Bild { x: 13; anchors.verticalCenter: parent.verticalCenter; n: rk.f ? w.symbol(rk.f.o.root) : ""; gr: 18; farbe: "#f5b84a" }
                            Wort { x: 39; width: parent.width - 70; height: 38; text: rk.f ? rk.f.name : ""; font.pixelSize: 14; font.weight: index === w.jetzt ? 600 : 400 }
                            MouseArea { id: rm; anchors.fill: parent; hoverEnabled: true; acceptedButtons: Qt.LeftButton | Qt.MiddleButton; onClicked: m => { m.button === Qt.MiddleButton ? w.zu(index) : w.jetzt = index; w.tasten(); } }
                            Knopf { visible: reiter.count > 1; anchors { right: parent.right; rightMargin: 5; verticalCenter: parent.verticalCenter } hoch: 26; n: "close"; leer: true; onKlick: w.zu(index) }
                            DropArea { anchors.fill: parent; onEntered: w.jetzt = index }
                        }
                    }
                    Knopf { n: "plus"; onKlick: w.neuerReiter(w.feld ? w.feld.o.root : "local:home", w.feld ? w.feld.o.pfad : "") }
                }
            }
            Row {
                id: wz
                spacing: 6
                Knopf { visible: !!w.feld && w.feld.korb; text: "Leeren"; n: "trash-can-outline"; enabled: !!w.feld && w.feld.o.anzahl > 0; onKlick: w.leeren() }
                Knopf { visible: !!w.feld && w.feld.korb; text: "Zurückholen"; n: "restore"; enabled: !!w.feld && w.feld.o.gewaehlt > 0; onKlick: w.zurueckholen() }
                Knopf { visible: !!w.feld && !w.feld.korb; text: w.width > 1000 ? "Neuer Ordner" : ""; n: "folder-plus"; enabled: !!w.feld && w.feld.o.schreibbar; onKlick: w.neu(true) }
                Knopf { visible: !!w.feld && !w.feld.korb; n: "trash-can-outline"; enabled: !!w.feld && w.feld.o.gewaehlt > 0 && w.feld.o.schreibbar; onKlick: w.loeschen() }
                Item { width: 4; height: 1 }
                Item { visible: w.kacheln && w.width > 900; width: 92; height: 38; Rectangle { y: 17; width: 92; height: 4; radius: 2; color: Stil.linie } Rectangle { x: (w.kachel - 110) / 210 * 78; y: 12; width: 14; height: 14; radius: 7; color: "white" } MouseArea { anchors.fill: parent; function s(m) { w.kachel = Math.round(110 + Math.max(0, Math.min(1, m.x / width)) * 210); } onPressed: m => s(m); onPositionChanged: m => s(m) } }
                Knopf { n: "view-list"; an: !w.kacheln; onKlick: w.kacheln = false }
                Knopf { n: "view-grid"; an: w.kacheln; onKlick: w.kacheln = true }
                Knopf { visible: !w.eng; n: "view-split-vertical"; an: w.felder > 1; onKlick: w.felder > 1 ? w.blatt.weniger() : w.blatt.mehr(w.feld.o.root, w.feld.o.pfad) }
                Knopf { visible: !w.eng; n: "information-outline"; an: w.info; onKlick: w.info = !w.info }
            }
        }

        // ---------- Inhalt: je Reiter ein Blatt mit ein bis drei Feldern
        Item {
            id: inhalt
            anchors { left: seite.right; leftMargin: 12; right: tafel.visible ? tafel.left : parent.right; rightMargin: tafel.visible ? 12 : 0; top: leiste.bottom; topMargin: 10; bottom: auftrag.top }
            Repeater {
                id: blaetter
                model: reiter
                Item {
                    id: bl
                    required property int index
                    required property string vor
                    property int felder: 0
                    property int aktiv: 0
                    property var orte: []
                    readonly property var feld: { rep.count; return rep.itemAt(Math.min(aktiv, felder - 1)); }
                    function alle() { const l = []; for (let i = 0; i < rep.count; i++) l.push(rep.itemAt(i)); return l; }
                    function mehr(root, pfad) { if (felder > 2) return; orte = orte.concat([[root, pfad]]); felder++; aktiv = felder - 1; }
                    function weniger() { if (felder < 2) return; felder = 1; aktiv = 0; orte = orte.slice(0, 1); }
                    anchors.fill: parent
                    visible: index === w.jetzt
                    Component.onCompleted: { const d = JSON.parse(vor); orte = d.orte; felder = Math.max(1, Math.min(3, d.felder)); }
                    Row {
                        anchors.fill: parent
                        spacing: 10
                        Repeater {
                            id: rep
                            model: bl.felder
                            Bereich {
                                required property int index
                                haupt: w
                                width: (inhalt.width - 10 * (bl.felder - 1)) / bl.felder
                                height: inhalt.height
                                aktiv: bl.visible && bl.aktiv === index
                                onBeruehrt: bl.aktiv = index
                                Component.onCompleted: { const x = bl.orte[index] || ["local:home", ""]; const los = () => o.geh(x[0], x[1], x[2] || ""); if (dienst.da) los(); else dienst.stand.connect(function f() { if (!dienst.da) return; dienst.stand.disconnect(f); los(); }); }
                            }
                        }
                    }
                }
            }
        }

        // ---------- Eigenschaften
        Rectangle {
            id: tafel
            visible: w.info && w.width > 900
            anchors { right: parent.right; top: inhalt.top; bottom: inhalt.bottom }
            width: 270
            radius: 22
            color: Stil.tief
            property var d: null
            property var mehr: null
            Timer { id: spaeter; interval: 120; onTriggered: tafel.lade() }
            Connections { target: w.feld ? w.feld.o : null; function onWahlNeu() { spaeter.restart(); } function onOrtNeu() { spaeter.restart(); } }
            Connections { target: w; function onFeldChanged() { spaeter.restart(); } }
            onVisibleChanged: if (visible) lade()
            function lade() {
                if (!visible || !w.feld) return;
                const l = w.feld.o.auswahl();
                mehr = null;
                d = l.length === 1 ? l[0] : l.length ? {name: l.length + " Elemente", art: "file", viele: w.feld.o.summe} : w.feld.korb ? null : {root: w.feld.o.root, path: w.feld.o.pfad, name: w.feld.name, art: "folder", ordner: true, echt: w.feld.o.echt};
                if (d && d.root && !w.feld.korb) { const x = d; dienst.frage("info", {root: d.root, path: d.path}, (r, e) => { if (d === x && !e) mehr = r; }); }
            }
            Column {
                visible: !!tafel.d
                x: 16; y: 18; width: parent.width - 32
                spacing: 12
                Rectangle {
                    width: parent.width; height: 168; radius: 18; color: Stil.flaeche
                    Bild { visible: tb.status !== Image.Ready; anchors.centerIn: parent; n: tafel.d ? Stil.zeichen(tafel.d.art, tafel.d.name) : ""; gr: 78; farbe: tafel.d ? Stil.farbe[tafel.d.art] || Stil.farbe.file : "white" }
                    Image { id: tb; anchors { fill: parent; margins: 6 } asynchronous: true; fillMode: Image.PreserveAspectFit; source: tafel.d && tafel.d.root && !w.feld.korb && ["image", "video", "pdf"].includes(tafel.d.art) ? dienst.adresse("thumb", {root: tafel.d.root, path: tafel.d.path, size: 320}) : "" }
                }
                Wort { width: parent.width; text: tafel.d ? tafel.d.name : ""; font.pixelSize: 17; font.weight: 700; wrapMode: Text.WrapAnywhere; maximumLineCount: 4 }
                Repeater {
                    model: tafel.d ? [["Größe", tafel.mehr ? tafel.d.ordner && tafel.mehr.size === undefined ? "" : w.wahl.menge(tafel.mehr.size || 0) + (tafel.mehr.partial ? " oder mehr" : "") : tafel.d.viele || (tafel.d.groesse > 0 ? w.wahl.menge(tafel.d.groesse) : "")], ["Inhalt", tafel.mehr && tafel.d.ordner && tafel.mehr.files !== undefined ? tafel.mehr.files + " Dateien, " + tafel.mehr.dirs + " Ordner" : ""], ["Geändert", tafel.mehr ? w.wahl.wann(tafel.mehr.mtime || 0) : ""], ["Erstellt", tafel.mehr && tafel.mehr.ctime ? w.wahl.wann(tafel.mehr.ctime) : ""], ["Ort", tafel.d.root ? [w.ortName(tafel.d.root)].concat(tafel.d.path ? tafel.d.path.split("/").slice(0, -1) : []).join(" › ") : tafel.d.ort || ""]].filter(x => x[1]) : []
                    Column { width: parent.width; Wort { text: modelData[0]; font.pixelSize: 12; color: Stil.matt } Wort { width: parent.width; text: modelData[1]; font.pixelSize: 14; wrapMode: Text.WrapAnywhere; maximumLineCount: 4 } }
                }
                Knopf { visible: !!tafel.d && !!tafel.d.root && !tafel.d.root.startsWith("local:") && !!tafel.d.path; text: tafel.d && tafel.d.dev ? "Offline verfügbar" : "Offline verfügbar machen"; n: tafel.d && tafel.d.dev ? "check-circle" : "cloud-download"; onKlick: w.offline([tafel.d], !tafel.d.dev) }
            }
        }

        // ---------- Laufende Übertragungen
        Rectangle {
            id: auftrag
            readonly property var l: dienst.auftraege.filter(x => ["läuft", "wartet", "fehler"].includes(x.state))
            readonly property var j: l.find(y => y.state === "läuft") || l[0] || null
            anchors { left: inhalt.left; right: parent.right; bottom: parent.bottom }
            height: j ? 54 : 0
            visible: height > 4
            Behavior on height { NumberAnimation { duration: Stil.lang; easing.type: Easing.OutCubic } }
            clip: true
            color: "transparent"
            Rectangle {
                y: 8; width: parent.width; height: 46; radius: 23; color: auftrag.j && auftrag.j.state === "fehler" ? Qt.rgba(.9, .28, .3, .32) : Stil.tief; clip: true
                Rectangle { height: parent.height; radius: 23; color: Qt.rgba(.42, .75, .94, .22); width: auftrag.j && auftrag.j.total ? Math.max(46, parent.width * Math.min(1, auftrag.j.bytes / auftrag.j.total)) : 0; Behavior on width { NumberAnimation { duration: 500 } } }
                Bild { x: 16; anchors.verticalCenter: parent.verticalCenter; n: !auftrag.j ? "" : auftrag.j.state === "fehler" ? "alert-circle-outline" : ({copy: "content-copy", move: "file-move-outline", offline: "cloud-download", zip: "folder-zip", extract: "folder-zip", open: "open-in-new"})[auftrag.j.kind] || "content-copy"; gr: 20 }
                Wort { x: 46; height: 46; width: parent.width - 330; text: auftrag.j ? auftrag.j.state === "fehler" ? auftrag.j.name + ": " + (auftrag.j.error || "Fehler") : auftrag.j.name + (auftrag.j.dest ? "  →  " + auftrag.j.dest : "") + (auftrag.l.length > 1 ? "   und " + (auftrag.l.length - 1) + " weitere" : "") : ""; font.weight: 600; font.pixelSize: 14 }
                Wort { anchors { right: parent.right; rightMargin: 54 } height: 46; font.pixelSize: 13; color: Stil.matt; text: !auftrag.j || auftrag.j.state === "fehler" ? "" : auftrag.j.state === "wartet" ? "wartet" : [auftrag.j.total ? Math.floor(100 * auftrag.j.bytes / auftrag.j.total) + " %" : "", auftrag.j.speed && w.wahl ? w.wahl.menge(auftrag.j.speed) + "/s" : "", auftrag.j.speed && auftrag.j.total > auftrag.j.bytes ? w.rest((auftrag.j.total - auftrag.j.bytes) / auftrag.j.speed) : ""].filter(Boolean).join("   ") }
                Knopf { anchors { right: parent.right; rightMargin: 6; verticalCenter: parent.verticalCenter } n: "close"; hoch: 34; leer: true; onKlick: auftrag.j.state === "fehler" ? dienst.tu("x/aufraeumen", {}) : dienst.tu("x/abbrechen", {id: auftrag.j.id}, w.ergebnis()) }
            }
        }

        // ---------- Seitenmenü: steht immer da, klappt nur ein, wenn es eng wird oder man es einklappt
        Rectangle {
            id: seite
            anchors { top: leiste.bottom; topMargin: 10; bottom: parent.bottom }
            width: w.klein ? 60 : 232
            Behavior on width { NumberAnimation { duration: Stil.lang; easing.type: Easing.OutCubic } }
            radius: 22
            color: w.eng && w.auf ? Qt.rgba(.10, .11, .14, .98) : Stil.tief
            z: 5
            readonly property var l: {
                const f = dienst.favoriten.map(x => ({name: x.name, root: x.root, path: x.path, n: "star", fav: true})), m = x => ({name: x.name, root: x.id, path: "", n: w.symbol(x.id), frei: x.total ? w.menge(x.free) + " frei" : "", voll: x.total ? 1 - x.free / x.total : -1, aus: x.mounted === false});
                const hier = dienst.orte.filter(x => x.local).map(m), da = dienst.orte.filter(x => !x.local).map(m);
                return [{menue: true}].concat(f.length ? [{kopf: "Favoriten"}].concat(f) : [], [{kopf: "Dieser Laptop"}], hier, da.length ? [{kopf: dienst.server + (dienst.online ? "" : ", nicht verbunden")}].concat(da) : dienst.gekoppelt ? [] : [{koppeln: true, name: "Mit Server verbinden", n: "server-network"}], [{hr: true}, {name: "Papierkorb", root: "papierkorb", path: "", n: "trash-can-outline"}]);
            }
            ListView {
                id: sl
                anchors { fill: parent; margins: 7; rightMargin: 4 }
                interactive: false
                clip: true
                model: seite.l
                spacing: 2
                delegate: Item {
                    id: se
                    readonly property var d: modelData
                    readonly property bool da: !!w.feld && !!d.root && w.feld.o.root === d.root && (d.fav || d.root !== "local:home" ? w.feld.o.pfad === d.path || !d.fav && d.path === "" : w.feld.o.pfad === "")
                    property bool ziel: false
                    width: sl.width - 4
                    height: d.hr ? 13 : d.kopf ? w.klein ? 13 : 30 : d.voll >= 0 && !w.klein ? 54 : 42
                    Rectangle { visible: !!se.d.hr || !!se.d.kopf && w.klein; x: 10; y: 6; width: parent.width - 20; height: 1; color: Stil.linie }
                    Wort { visible: !!se.d.kopf && !w.klein; x: 12; height: 32; width: parent.width - 16; text: se.d.kopf || ""; font.pixelSize: 12; font.weight: 600; color: Stil.matt }
                    Rectangle {
                        visible: !se.d.hr && !se.d.kopf
                        anchors.fill: parent
                        radius: 21
                        opacity: se.d.aus ? .45 : 1
                        color: se.ziel ? Qt.rgba(.42, .75, .94, .45) : se.da ? Qt.rgba(1, 1, 1, .16) : sm.containsMouse ? Qt.rgba(1, 1, 1, .08) : "transparent"
                        Bild { x: 12; y: 10; n: se.d.menue ? "menu" : se.d.n || ""; gr: 22; farbe: se.d.menue ? Stil.matt : se.da ? Stil.akzent : se.d.root === "papierkorb" ? Stil.matt : se.d.fav ? "#ffd166" : "#f5b84a" }
                        Wort { visible: !w.klein; x: 46; height: 42; width: parent.width - 54 - fr.implicitWidth; text: se.d.menue ? "Menü" : se.d.name || ""; font.weight: se.da ? 600 : 400; color: se.d.menue ? Stil.matt : Stil.ink }
                        Wort { id: fr; visible: !w.klein; anchors { right: parent.right; rightMargin: 12 } height: 42; text: se.d.frei || ""; font.pixelSize: 12; color: Stil.matt }
                        Rectangle { visible: se.d.voll >= 0 && !w.klein; x: 46; y: 42; width: parent.width - 60; height: 4; radius: 2; color: Stil.knopf; Rectangle { width: parent.width * Math.max(0, se.d.voll || 0); height: 4; radius: 2; color: se.d.voll > .92 ? "#ff7d76" : Stil.akzent } }
                        MouseArea {
                            id: sm
                            anchors.fill: parent
                            hoverEnabled: true
                            acceptedButtons: Qt.LeftButton | Qt.RightButton | Qt.MiddleButton
                            onClicked: m => {
                                const d = se.d;
                                w.tasten();
                                if (d.menue) return w.menueUm();
                                if (d.koppeln) return w.koppeln();
                                if (m.button === Qt.RightButton) { const q = sm.mapToItem(null, m.x, m.y); return menue.zeig(q.x, q.y, d.root === "papierkorb" ? [{t: "Papierkorb leeren", n: "trash-can-outline", rot: true, f: () => w.leeren()}] : [{t: "In neuem Reiter", n: "tab-plus", f: () => w.neuerReiter(d.root, d.path)}, d.fav && {t: "Aus Favoriten entfernen", n: "star-outline", f: () => w.favorit(d.root, d.path, d.name)}]); }
                                if (m.button === Qt.MiddleButton) return w.neuerReiter(d.root, d.path, true);
                                ansicht.visible && ansicht.schliessen();
                                w.feld.geh(d.root, d.path);
                                if (w.eng) w.auf = false;
                            }
                        }
                        DropArea { anchors.fill: parent; enabled: !!se.d.root; onEntered: se.ziel = true; onExited: se.ziel = false; onDropped: e => { se.ziel = false; if (se.d.root === "papierkorb") { const t = e.getDataAsString("application/x-raidpool-zug"); if (t) w.loeschen(); return e.accept(Qt.CopyAction); } w.fallen(e, se.d.root, se.d.path); } }
                    }
                }
            }
            Rolle { anchors { fill: parent; margins: 4 } ziel: sl }
        }
    }
    function menueUm() { eng ? auf = !auf : schmal = !schmal; }
    function menge(n) { return wahl ? wahl.menge(n) : ""; }
    function rest(s) { return s < 60 ? "noch " + Math.ceil(s) + " s" : s < 3600 ? "noch " + Math.ceil(s / 60) + " min" : "noch " + (s / 3600).toFixed(1).replace(".", ",") + " h"; }
    function symbol(r) {
        const x = dienst.orte.find(o => o.id === r), k = x ? x.kind : "";
        return ({"local:desktop": "monitor", "local:downloads": "download", "local:documents": "file-document", "local:pictures": "image", "local:music": "music-note", "local:videos": "movie-open", "local:home": "account", papierkorb: "trash-can-outline"})[r] || ({pool: "nas", share: "folder-network", ha: "home-assistant", immich: "image-multiple", plex: "plex", paperless: "file-document-multiple", usb: "usb-flash-drive", gdrive: "google-drive", disk: "harddisk"})[k] || "folder";
    }

    darueber: [
        Ansicht {
            id: ansicht
            haupt: w
            x: gross ? 0 : 22 + seite.width + 12
            y: gross ? 0 : 74 + 50
            width: gross ? w.width : w.width - x - 22
            height: gross ? w.height : w.height - y - 22
        },
        Rectangle {
            id: zettel
            property alias text: zt.text
            property string knopf
            property var f: null
            opacity: 0
            visible: opacity > 0
            Behavior on opacity { NumberAnimation { duration: Stil.lang } }
            Timer { id: ruhe; interval: zettel.knopf ? 6000 : 2600; onTriggered: zettel.opacity = 0 }
            anchors { horizontalCenter: parent.horizontalCenter; bottom: parent.bottom; bottomMargin: 34 }
            width: zr.width + 40; height: 46; radius: 23; color: Qt.rgba(.10, .11, .14, .97); border.color: Stil.linie
            z: 80
            Row { id: zr; anchors.centerIn: parent; spacing: 14; Wort { id: zt; height: 32; width: Math.min(implicitWidth, w.width - 260) } Knopf { visible: !!zettel.knopf; text: zettel.knopf; hoch: 32; onKlick: { zettel.opacity = 0; zettel.f && zettel.f(); } } }
        },
        Menue { id: menue },
        Frage { id: frage; onZu: w.tasten() }
    ]
    // Seitentasten der Maus: zurück und vor
    MouseArea { anchors.fill: parent; acceptedButtons: Qt.BackButton | Qt.ForwardButton; z: 50; onPressed: m => { if (ansicht.visible) return ansicht.zurueck(); m.button === Qt.BackButton ? w.feld.zurueck() : w.feld.vor(); } }
}
