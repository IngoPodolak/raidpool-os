import QtQuick
import QtQuick.Window
import RAIDPool 1.0
import "."
import "Typen.js" as Typen

Fenster {
    id: w
    property string sicht: dienst.einstellung("sicht", dienst.einstellung("kacheln", false) ? "kacheln" : "liste")
    property string nach: dienst.einstellung("nach", "name")
    property bool ab: !!dienst.einstellung("ab", false)
    property string gruppe: dienst.einstellung("gruppe", "")
    property string fotoGruppe: dienst.einstellung("fotoGruppe", "monat")
    property string fotoNach: dienst.einstellung("fotoNach", "neu")
    property bool tief: !!dienst.einstellung("tief", true)         // Fotos und Medien: mit Unterordnern
    property bool nurHaupt: !!dienst.einstellung("nurHaupt", false)   // RAW, Untertitel und andere Begleitdateien eingeklappt
    onNurHauptChanged: dienst.stelle("nurHaupt", nurHaupt)
    property string ziehen: dienst.einstellung("ziehen", "fragen")  // was beim Ablegen passiert: fragen, kopieren, verschieben
    property var spalten: String(dienst.einstellung("spalten", "zeit,groesse")).split(",").filter(Boolean)
    property var breiten: { try { return JSON.parse(dienst.einstellung("breiten", "{}")); } catch (e) { return {}; } }
    property string dichte: dienst.einstellung("dichte", "normal")
    readonly property int zeile: ({eng: 36, normal: 46, weit: 58})[dichte] || 46
    property bool endungen: !!dienst.einstellung("endungen", true)
    property bool haken: !!dienst.einstellung("haken", false)
    property bool versteckte: !!dienst.einstellung("versteckte", false)
    property real kachel: Number(dienst.einstellung("kachel", 168))
    property bool info: !!dienst.einstellung("info", false)
    property bool schmal: !!dienst.einstellung("schmal", false)
    property bool auf: false                       // schmales Fenster: Menü kurz aufgeklappt
    readonly property bool eng: width < 860
    readonly property bool klein: eng ? !auf : schmal
    readonly property bool breit: width > 980     // Platz für die rechte Spalte mit Eigenschaften und Übertragungen
    property real spalteB: Number(dienst.einstellung("spalteB", 300))
    readonly property bool zeigtInfo: info && breit && !(feld && feld.start)
    readonly property bool spalteDa: breit && (zeigtInfo || auftraege.da)
    property int jetzt: 0
    // ---------- Dateidialog für andere Programme: gesucht = {art: "oeffnen"|"ordner"|"speichern", titel, ja, mehrere, name, pfad, app, filter: [{name, muster}], filterNr, wahlen}
    readonly property bool dialog: !!gesucht.art
    readonly property bool speichert: gesucht.art === "speichern"
    property int filterNr: gesucht.filterNr || 0
    readonly property var filter: dialog && gesucht.filter || []
    readonly property var muster: !dialog ? [] : gesucht.art === "ordner" ? ["/"] : filter.length ? filter[filterNr].muster : []
    property var wahlen: { const x = {}; for (const c of gesucht.wahlen || []) x[c.id] = c.jetzt; return x; }
    property bool holt: false
    property var rueck: []                         // was Strg+Z zurücknimmt
    readonly property var blatt: blaetter.count > jetzt ? blaetter.itemAt(jetzt) : null
    readonly property var feld: blatt ? blatt.feld : null
    readonly property int felder: blatt ? blatt.felder : 1
    zeichen: "folder"
    farbe: "#5aa2ff"
    nurZu: dialog
    kopf: dialog ? gesucht.titel : "Dateien"
    unter: dialog && gesucht.von ? "für " + gesucht.von : feld ? feld.name : ""
    title: dialog ? gesucht.titel : feld && feld.name ? feld.name + " – Dateien" : "Dateien"
    width: dialog ? Number(dienst.einstellung("dialogBreite", 1040)) : Number(dienst.einstellung("breite", 1280))
    height: dialog ? Number(dienst.einstellung("dialogHoehe", 680)) : Number(dienst.einstellung("hoehe", 820))
    nurInhalt: ansicht.visible && ansicht.gross || kino.visible && kino.gross
    onClosing: {
        kino.film && kino.schliessen();
        if (dialog) { dienst.stelle("dialogBreite", width); dienst.stelle("dialogHoehe", height); return dienst.antworte({}); }
        if (!gross && visibility !== Window.FullScreen) { dienst.stelle("breite", width); dienst.stelle("hoehe", height); } dienst.stelle("reiter", JSON.stringify(stand()));
    }
    onSichtChanged: dienst.stelle("sicht", sicht)
    onNachChanged: dienst.stelle("nach", nach)
    onAbChanged: dienst.stelle("ab", ab)
    onGruppeChanged: dienst.stelle("gruppe", gruppe)
    onFotoGruppeChanged: dienst.stelle("fotoGruppe", fotoGruppe)
    onFotoNachChanged: dienst.stelle("fotoNach", fotoNach)
    onTiefChanged: dienst.stelle("tief", tief)
    onZiehenChanged: dienst.stelle("ziehen", ziehen)
    onSpaltenChanged: dienst.stelle("spalten", spalten.join(","))
    onBreitenChanged: dienst.stelle("breiten", JSON.stringify(breiten))
    onDichteChanged: dienst.stelle("dichte", dichte)
    onEndungenChanged: dienst.stelle("endungen", endungen)
    onHakenChanged: dienst.stelle("haken", haken)
    onVersteckteChanged: dienst.stelle("versteckte", versteckte)
    onKachelChanged: dienst.stelle("kachel", kachel)
    onInfoChanged: dienst.stelle("info", info)
    onSchmalChanged: dienst.stelle("schmal", schmal)
    onEngChanged: auf = false

    // ---------- Helfer
    function ortName(r) { if (r === "papierkorb") return "Papierkorb"; if (r === "start") return "Übersicht"; const x = dienst.orte.find(o => o.id === r); return x ? x.name : r ? r.replace(/^\w+:/, "") : ""; }
    function sag(t, knopf, f) { zettel.text = t; zettel.knopf = knopf || ""; zettel.f = f || null; zettel.opacity = 1; ruhe.restart(); }
    function tasten() { mitte.forceActiveFocus(); }
    function ergebnis(text) { return (r, e) => { if (e) return frage.frage({t: "Das hat nicht geklappt", s: e, ja: "Gut"}); if (text) sag(text); }; }
    property var ersatz: null
    function ausVoll() { ersatz === "gross" ? showMaximized() : showNormal(); }
    function inVoll() { ersatz = visibility === Window.Maximized ? "gross" : ""; showFullScreen(); }
    function stand() { const l = []; for (let i = 0; i < blaetter.count; i++) { const b = blaetter.itemAt(i); l.push({felder: b.felder, orte: b.alle().map(x => [x.o.root, x.o.pfad, "", x.sicht])}); } return {l, jetzt}; }

    // ---------- Ordnertypen und Vorschaubilder
    function ordnerTyp(root, pfad, name) { return Typen.von(dienst.typen, root, pfad, name); }
    function ordnerZeichen(root, pfad, name) { return pfad ? Typen.alle[ordnerTyp(root, pfad, name)].z : symbol(root); }
    function setzeTyp(root, pfad, t) { const x = Object.assign({}, dienst.typen); t ? x[root + "|" + pfad] = t : delete x[root + "|" + pfad]; dienst.tu("x/merken", {typen: x}, () => dienst.ladeOrte()); }
    function typListe(root, pfad, name) { const jetzt = dienst.typen[root + "|" + pfad] || ""; return [{t: "Automatisch: " + Typen.alle[Typen.von({}, root, pfad, name)].n, n: "auto-fix", an: !jetzt, f: () => setzeTyp(root, pfad, "")}, {hr: 1}].concat(Object.keys(Typen.alle).map(k => ({t: Typen.alle[k].n, n: Typen.alle[k].z, an: jetzt === k, f: () => setzeTyp(root, pfad, k)}))); }
    /** Adresse des Vorschaubilds. Mediatheken liefern Cover und Gesichter, sonst kommt es aus der Datei. */
    function vorschau(d, g) {
        if (!d || !d.root) return "";
        const lib = (dienst.orte.find(x => x.id === d.root) || {}).kind === "lib";
        if (d.thumb && lib) return dienst.adresse("libthumb", {root: d.root, key: d.thumb, size: g});
        if (d.root === "immich" && d.ordner) return d.face || d.cover ? dienst.adresse("immthumb", d.face ? {person: d.face, size: g} : {id: d.cover, size: g}) : "";
        if (d.ordner || d.online) return "";
        return ["image", "video", "pdf"].includes(d.art) || /\.(docx|docm|dotx|xlsx|xlsm|pptx|pptm|ppsx|potx|odt|ods|odp|odg)$/i.test(d.name) ? dienst.adresse("thumb", {root: d.root, path: d.path, size: g, v: d.zeit}) : "";
    }

    // ---------- Zuletzt verwendet
    property var zuletzt: { try { return JSON.parse(dienst.einstellung("zuletzt", "[]")); } catch (e) { return []; } }
    property var zuletztOrdner: { try { return JSON.parse(dienst.einstellung("zuletztOrdner", "[]")); } catch (e) { return []; } }
    function merkeDatei(d) { if (!d.root || dialog) return; zuletzt = [{root: d.root, path: d.path, name: d.name, art: d.art, t: Math.floor(Date.now() / 1000)}].concat(zuletzt.filter(x => x.root !== d.root || x.path !== d.path)).slice(0, 30); dienst.stelle("zuletzt", JSON.stringify(zuletzt)); }
    function merkeOrdner(root, pfad) { if (!pfad || ["start", "papierkorb"].includes(root) || dialog) return; zuletztOrdner = [{root, path: pfad}].concat(zuletztOrdner.filter(x => x.root !== root || x.path !== pfad)).slice(0, 30); dienst.stelle("zuletztOrdner", JSON.stringify(zuletztOrdner)); }
    function vergiss(d) { zuletzt = zuletzt.filter(x => x.root !== d.root || x.path !== d.path); dienst.stelle("zuletzt", JSON.stringify(zuletzt)); }
    /** Eine Datei ohne ihren Ordner öffnen, etwa aus „Zuletzt verwendet“. */
    function oeffneEins(b, d) { dienst.frage("info", {root: d.root, path: d.path}, (r, e) => { if (e) { vergiss(d); return sag("„" + d.name + "“ gibt es dort nicht mehr"); } const x = Object.assign({ordner: false, groesse: r.size || 0, zeit: r.mtime || 0, echt: ""}, d); oeffne({o: {vonArt: () => [x]}}, x); }); }
    function zeigMenue(x, y, l) { menue.zeig(x, y, l); }
    function zeigAuftraege() { auftraege.zu = false; auftraege.klein = false; }

    // ---------- Ansicht, Ordnung und Spalten
    readonly property var alleSpalten: [["Allgemein", ["art", "endung", "zeit", "erstellt", "zugriff", "groesse"]], ["Fotos, Videos, Musik", ["aufnahme", "masse", "laenge", "kamera"]], ["Nur auf dem Pool", ["kopien", "platten"]]]
    function breite(k) { return breiten[k] || ({groesse: 92, art: 120, endung: 104, masse: 124, laenge: 78, kopien: 78, kamera: 150, platten: 150})[k] || 168; }
    function stelleBreite(k, b) { const x = Object.assign({}, breiten); x[k] = Math.round(Math.max(60, Math.min(400, b))); breiten = x; }
    function ordne(k) { if (nach === k) ab = !ab; else { nach = k; ab = false; } }
    function zeigeAls(x) { if (!feld || feld.start) return; feld.frei = ""; feld.sicht = x; if (!["fotos", "medien"].includes(x)) sicht = x; tasten(); }
    function menueSpalten(x, y) {
        const l = () => [].concat(...alleSpalten.map(g => [{kopf: g[0]}].concat(g[1].map(k => ({t: wahl ? wahl.titel(k) : k, an: spalten.includes(k), bleibt: true, f: () => { spalten = spalten.includes(k) ? spalten.filter(z => z !== k) : spalten.concat([k]); return l(); }}))))).concat([{hr: 1}, {t: "Zurücksetzen", n: "restore", f: () => { spalten = ["zeit", "groesse"]; breiten = {}; }}]);
        menue.zeig(x, y, l());
    }
    function ordnungListe() {
        const foto = feld && feld.art === "fotos";
        const nl = foto ? [] : [{kopf: "Sortieren nach"}].concat(["name", "zeit", "groesse", "art", "endung", "erstellt", "aufnahme"].map(k => ({t: wahl ? wahl.titel(k) : k, k: nach === k ? ab ? "↑" : "↓" : "", kraeftig: nach === k, bleibt: true, f: () => { ordne(k); return ordnungListe(); }})));
        return nl.concat([{kopf: "Gruppieren"}], (foto ? [["", "Gar nicht"], ["tag", "Nach Tag"], ["monat", "Nach Monat"], ["jahr", "Nach Jahr"], ["ordner", "Nach Ordner"]] : [["", "Gar nicht"], ["art", "Nach Typ"], ["zeit", "Nach Datum"], ["groesse", "Nach Größe"], ["buchstabe", "Nach Anfangsbuchstabe"]]).map(z => ({t: z[1], an: (foto ? fotoGruppe : gruppe) === z[0], bleibt: true, f: () => { foto ? fotoGruppe = z[0] : gruppe = z[0]; return ordnungListe(); }})));
    }
    readonly property var sichten: [["liste", "Details", "view-list", "Strg 1"], ["namen", "Liste", "view-headline", "Strg 2"], ["kacheln", "Kacheln", "view-grid", "Strg 3"], ["spalten", "Spalten", "view-column", "Strg 4"], ["fotos", "Fotos", "image-multiple", "Strg 5"], ["medien", "Medien", "play-box-multiple", "Strg 6"]]
    function ansichtListe() {
        const neu = f => () => { f(); return ansichtListe(); };
        return [{kopf: "Ansicht"}].concat(sichten.map(z => ({t: z[1], n: z[2], k: feld && feld.art === z[0] ? "" : z[3], an: feld && feld.art === z[0], f: () => zeigeAls(z[0])})), [
            {hr: 1}, {t: "Sortieren und gruppieren", n: "sort-variant", unter: ordnungListe()}, {t: "Spalten wählen", n: "view-column", aus: !feld || feld.art !== "liste", f: () => menueSpalten(menue.wo.x, menue.wo.y)},
            {kopf: "Abstand"}].concat([["eng", "Eng"], ["normal", "Normal"], ["weit", "Weit"]].map(z => ({t: z[1], an: dichte === z[0], bleibt: true, f: neu(() => dichte = z[0])}))), [
            {hr: 1}, {t: "Markierfelder", n: "checkbox-marked", an: haken, bleibt: true, f: neu(() => haken = !haken)}, {t: "Dateiendungen", n: "label-outline", an: endungen, bleibt: true, f: neu(() => endungen = !endungen)}, {t: "Versteckte Dateien", n: "eye", k: versteckte ? "" : "Strg H", an: versteckte, bleibt: true, f: neu(() => versteckte = !versteckte)}]);
    }

    // ---------- Reiter
    ListModel { id: reiter }
    function neuerReiter(root, pfad, hinten, wahl) { reiter.append({vor: JSON.stringify({felder: 1, orte: [[root, pfad, wahl || ""]]})}); if (!hinten) jetzt = reiter.count - 1; }
    function zu(i) { if (reiter.count < 2) return w.close(); reiter.remove(i); if (jetzt > i || jetzt >= reiter.count) jetzt = Math.max(0, jetzt - 1); }
    function ortNeu() {}
    Component.onCompleted: {
        if (start || dialog) return dienst.da ? beginn() : undefined;
        let d = null;
        try { d = JSON.parse(dienst.einstellung("reiter", "")); } catch (e) {}
        if (d && d.l && d.l.length) { for (const x of d.l.slice(0, 12)) reiter.append({vor: JSON.stringify(x)}); jetzt = Math.min(d.jetzt || 0, reiter.count - 1); }
        else neuerReiter("local:home", "");
    }
    property bool begonnen: false
    readonly property bool allein: false
    function beginn() {
        if (begonnen || !start && !dialog) return;
        begonnen = true;
        if (dialog) {
            nf.text = gesucht.name || "";
            const alt = dienst.einstellung("dialog/" + (gesucht.app || "x"), ""), da = gesucht.pfad || alt || (speichert ? "~/Downloads" : "");
            if (speichert) { nf.forceActiveFocus(); const i = nf.text.lastIndexOf("."); i > 0 ? nf.select(0, i) : nf.selectAll(); }
            if (da.startsWith("rp:")) { const t = da.slice(3), i = t.indexOf("/"); return neuerReiter(t.slice(0, i), t.slice(i + 1)); }
            return da ? dienst.frage("x/wo", {pfad: da}, (r, e) => e ? neuerReiter("local:home", "") : neuerReiter(r.root, r.path, false, r.wahl)) : neuerReiter("local:home", "");
        }
        if (start.startsWith("rp:")) { const t = start.slice(3), i = t.search(/\/(?!.*:)/) < 0 ? t.length : t.indexOf("/"); const r = t.slice(0, i), p = t.slice(i + 1); return dienst.frage("info", {root: r, path: p}, (x, e) => x && !e && x.dir === false ? neuerReiter(r, p.split("/").slice(0, -1).join("/"), false, p.split("/").pop()) : neuerReiter(r, e ? "" : p)); }
        dienst.frage("x/wo", {pfad: start}, (r, e) => e ? neuerReiter("local:home", "") : neuerReiter(r.root, r.path, false, r.wahl));
    }
    Connections {
        target: dienst
        function onStand() { if (dienst.da) w.beginn(); }
        function onMeldung(text) { w.sag(text); }
    }

    // ---------- Öffnen
    /** Was liefert der Dialog, wenn man jetzt bestätigt? */
    function gemeint() {
        const l = dinge();
        if (gesucht.art === "ordner") return l.length ? l.filter(d => d.ordner) : feld && feld.o.root && !feld.korb ? [{root: feld.o.root, path: feld.o.pfad, name: feld.name, ordner: true, echt: feld.o.echt}] : [];
        return l.filter(d => !d.ordner);
    }
    readonly property bool kann: {
        if (!dialog) return false;   // sonst entstünde bei jeder Auswahl die ganze Liste
        feld ? feld.stand : 0;
        if (holt || !feld || feld.korb) return false;
        if (speichert) return !!nf.text.trim() && (feld.o.schreibbar || dinge().length === 1 && dinge()[0].ordner);
        const l = dinge(), n = gemeint().length;
        return gesucht.art === "oeffnen" && l.length === 1 && l[0].ordner || n > 0 && (gesucht.mehrere || n === 1);
    }
    function gewaehlt() { if (!speichert) return; const l = dinge(); if (l.length === 1 && !l[0].ordner) nf.text = l[0].name; }
    function fertig(l, mehr) {
        holt = true;
        dienst.stelle("dialog/" + (gesucht.app || "x"), "rp:" + feld.o.root + "/" + feld.o.pfad);
        dienst.stelle("dialogBreite", width); dienst.stelle("dialogHoehe", height);
        dienst.tu("x/fuerdialog", {art: gesucht.art, items: l.map(d => ({root: d.root, path: d.path, name: d.name, size: Math.max(0, d.groesse || 0)}))}, (r, e) => {
            if (e) { holt = false; return ergebnis()(r, e); }
            dienst.antworte({pfade: r.pfade, filterNr, wahlen});
        });
    }
    function bestaetige() {
        if (!kann) return;
        const l = dinge();
        if (!speichert) { if (gesucht.art === "oeffnen" && l.length === 1 && l[0].ordner) return feld.auf(feld.o.zeiger); return fertig(gemeint()); }
        if (l.length === 1 && l[0].ordner && !nf.activeFocus) return feld.auf(feld.o.zeiger);
        let t = nf.text.trim();
        if (/\//.test(t) || t === "." || t === "..") return sag("Ein Schrägstrich geht im Namen nicht");
        const m = filter.length ? filter[filterNr].muster : [], e = m.length && /^\*(\.[A-Za-z0-9]+)+$/.test(m[0]) ? m[0].slice(1) : "";
        if (e && !m.some(x => x === "*" || t.toLowerCase().endsWith(x.slice(1).toLowerCase()))) t += e;
        const o = feld.o, los = () => fertig([{root: o.root, path: (o.pfad ? o.pfad + "/" : "") + t, name: t}]);
        dienst.frage("info", {root: o.root, path: (o.pfad ? o.pfad + "/" : "") + t}, (r, e) => e ? los() : r.dir ? sag("So heißt hier schon ein Ordner") : frage.frage({t: "„" + t + "“ ersetzen?", s: "In „" + feld.name + "“ gibt es schon eine Datei mit diesem Namen.", ja: "Ersetzen", rot: true, f: los}));
    }
    function oeffne(b, d) {
        if (dialog) { if (speichert) nf.text = d.name; return bestaetige(); }
        if (d.online && d.croot) return d.ordner ? b.geh(d.croot, d.cpath) : oeffne(b, Object.assign({}, d, {online: false, root: d.croot, path: d.cpath}));
        merkeDatei(d);
        const roh = d.zu && d.marke === "RAW", zeig = (x, l) => { ansicht.zeig(x, l, Math.max(0, l.findIndex(y => y.path === (roh ? d.zu : d.path)))); if (roh) ansicht.roh = true; };
        if (d.art === "video" || d.art === "audio") { const l = b.o.vonArt(d.art); return kino.zeig(d.art, l, Math.max(0, l.findIndex(y => y.path === d.path && y.root === d.root))); }
        if (d.art === "image") return zeig("image", b.o.vonArt("image,video"));
        if (Stil.schrift(d.name) && d.groesse < 4e6) return zeig("text", [d]);
        if (Stil.dokument(d.name)) return zeig("doc", [d]);
        if (d.art === "archive") return frage.frage({t: d.name, s: "In einen neuen Ordner daneben entpacken?", ja: "Entpacken", f: () => entpacke(d, "folder"), mehr: [d.root.startsWith("local:") ? {t: "Öffnen", f: () => extern(d)} : {t: "Hineinsehen", f: () => b.geh(d.root, d.path)}]});
        extern(d);
    }
    function spieleAb(d) { ansicht.schliessen(); kino.zeig(d.art, [d], 0); }
    function spiele(l) { kino.zeig(l[0].art, [l[0]], 0); if (l.length > 1) kino.reihe(l.slice(1), true); }
    function gesuchtText(l) { return !l.length ? gesucht.art === "ordner" ? "Ordner wählen" : gesucht.mehrere ? "Eine oder mehrere Dateien wählen" : "Datei wählen" : l.length === 1 ? l[0].name : l.length + " ausgewählt"; }
    function extern(d, app) { dienst.tu("x/oeffnen", {cmd: "open", app: app || "", root: d.root, path: d.path, name: d.name, size: Math.max(0, d.groesse), dir: d.ordner}, ergebnis()); }

    // ---------- Ändern
    readonly property var wahl: feld ? feld.o : null
    function dinge() { return feld ? feld.o.auswahl() : []; }
    function mit() { return feld ? feld.o.mitBegleitern() : []; }   // eingeklappte Begleitdateien gehen mit
    function kopieren(schneiden) { const l = mit(); if (!l.length || feld.korb) return; dienst.ablegen(l, schneiden); sag((l.length === 1 ? "„" + l[0].name + "“" : l.length + " Elemente") + (schneiden ? " ausgeschnitten" : " kopiert")); }
    function einfuegen(root, pfad) { const a = dienst.abgelegt(); if (!a.dinge || !a.dinge.length) return; uebertrage(a.schneiden ? "move" : "copy", a.dinge, root, pfad); if (a.schneiden) dienst.ablegen([], false); }
    function uebertrage(op, l, root, pfad, wie) {
        if ((dienst.orte.find(x => x.id === root) || {}).kind === "lib" && !wie) return inMediathek(l, root, pfad);
        const k = l.map(x => x.datei ? {datei: x.datei} : {root: x.root, path: x.path});
        dienst.tu("x/uebertragen", {op, items: k, dest: {root, path: pfad}, conflict: wie || "ask"}, (r, e) => {
            if (e) return ergebnis()(r, e);
            if (r.conflicts) return frage.frage({t: r.conflicts.length === 1 ? "„" + r.conflicts[0] + "“ gibt es dort schon" : r.conflicts.length + " Namen gibt es dort schon", s: r.conflicts.length > 1 ? r.conflicts.slice(0, 6).join("\n") + (r.conflicts.length > 6 ? "\n …" : "") : "", ja: "Ersetzen", rot: true, f: () => uebertrage(op, l, root, pfad, "overwrite"), mehr: [{t: "Überspringen", f: () => uebertrage(op, l, root, pfad, "skip")}, {t: "Beide behalten", f: () => uebertrage(op, l, root, pfad, "rename")}]});
            if (r.zurueck) { const t = op === "move" ? "Verschieben" : "Kopieren"; merkRueck(t, () => dienst.tu("x/zuruecknehmen", {id: r.zurueck}, ergebnis(t + " zurückgenommen"))); }
        });
    }
    /** Ablegen in Plex, Siteloader oder Paperless heißt einsortieren lassen, nicht kopieren. */
    function inMediathek(l, root, pfad, kennwort) {
        if (l.some(x => x.datei || x.root.startsWith("local:"))) return frage.frage({t: "Erst auf den Server", s: "Dateien von diesem Laptop kopierst du zuerst auf den Server, zum Beispiel nach Downloads. Von dort lassen sie sich hierher ziehen.", ja: "Gut"});
        const was = l.length === 1 ? "„" + l[0].path.split("/").pop() + "“" : l.length + " Elemente", ziel = pfad ? pfad.split("/").pop() : ortName(root), papier = root === "paperless";
        const los = pw => dienst.tu("transfer", Object.assign({op: papier ? "copy" : "move", items: l.map(x => ({root: x.root, path: x.path})), dest: {root, path: pfad}}, pw ? {password: pw} : {}), (r, e) => {
            if (e) return ergebnis()(r, e);
            if (r.need_password) return frage.frage({t: r.wrong ? "Das Kennwort stimmt nicht" : "Kennwort", s: "Ein Archiv ist geschützt.", feld: "", geheim: true, ja: "Weiter", f: los});
            sag(r.msg || "Erledigt"); feld.o.frisch();
        });
        frage.frage({t: papier ? "An Paperless übergeben?" : root === "siteloader" ? "An Siteloader übergeben?" : "In Plex einsortieren?", s: was + " nach „" + ziel + "“.\n" + (papier ? "Paperless nimmt eine Kopie auf und erkennt den Text. Die Dateien bleiben, wo sie sind." : root === "siteloader" ? "Die Dateien werden verschoben, verglichen und einsortiert. Doppelte werden gelöscht." : "Die Videos werden passend benannt und in den Ordner verschoben. Reste landen im Papierkorb."), ja: papier ? "Übergeben" : "Einsortieren", f: () => los("")});
    }
    function merkRueck(t, f) { rueck = rueck.concat([{t, f}]).slice(-20); }
    function rueckgaengig() { const l = rueck.slice(), x = l.pop(); if (!x) return sag("Nichts zum Zurücknehmen"); rueck = l; x.f(); }
    function loeschen(ganz) {
        const l = feld.korb ? dinge() : mit();
        if (!l.length) return;
        const was = l.length === 1 ? "„" + l[0].name + "“" : l.length + " Elemente";
        if (feld.korb) return frage.frage({t: was + " endgültig löschen?", s: "Das lässt sich nicht rückgängig machen.", ja: "Löschen", rot: true, f: () => dienst.tu("x/endgueltig", {items: l.map(x => ({wo: x.wo, id: x.id}))}, ergebnis())});
        const los = () => dienst.tu("delete", {root: l[0].root, paths: l.map(x => x.path), permanent: !!ganz}, (r, e) => {
            if (e) return ergebnis()(r, e);
            feld.o.frisch();
            if (ganz) return sag(was + " gelöscht");
            const zur = () => l[0].root.startsWith("local:") ? dienst.tu("x/rueckgaengig", {root: l[0].root, paths: l.map(x => x.path)}, ergebnis("Löschen zurückgenommen")) : dienst.frage("x/papierkorb", {}, (p, f) => { if (f) return; const n = new Set(l.map(x => x.name)), ids = []; for (const x of p.items) if (x.wo === "server" && n.has(x.name)) { n.delete(x.name); ids.push({wo: x.wo, id: x.id}); } dienst.tu("x/zurueckholen", {items: ids}, ergebnis("Löschen zurückgenommen")); });
            merkRueck("Löschen", zur);
            sag(was + " in den Papierkorb gelegt", "Rückgängig", () => w.rueckgaengig());
        });
        ganz ? frage.frage({t: was + " endgültig löschen?", s: "Das lässt sich nicht rückgängig machen.", ja: "Löschen", rot: true, f: los}) : los();
    }
    function umbenennen(was) {
        const d = was || dinge()[0], b = feld;
        if (!d || b.korb) return;
        const alle = b.o.mitBegleitern(), mitUm = alle.length > 1 && b.o.gewaehlt === 1 ? alle.slice(1) : [];
        if (!was && b.nenne(d)) return;   // gleich an Ort und Stelle
        const punkt = d.ordner ? 0 : d.name.lastIndexOf(".");
        frage.frage({t: "Umbenennen", feld: d.name, stamm: punkt > 0 ? punkt : 0, ja: "Umbenennen", pruefe: t => /\//.test(t) ? "Ein Schrägstrich geht im Namen nicht" : "", f: t => benenne(b, d, t, mitUm)});
    }
    function benenne(b, d, t, mitUm) {
            if (t === d.name) return;
            dienst.tu("rename", {root: d.root, path: d.path, name: t}, (r, e) => {
                if (e) return ergebnis()(r, e);
                const p = d.path.split("/").slice(0, -1).concat([t]).join("/"), st = x => x.lastIndexOf(".") > 0 ? x.slice(0, x.lastIndexOf(".")) : x;
                // Eingeklappte Begleitdateien heißen danach wieder wie die Hauptdatei
                if (!d.ordner && st(d.name) !== st(t) && mitUm.length) for (const y of mitUm) if (y.name.toLowerCase().startsWith(st(d.name).toLowerCase())) dienst.tu("rename", {root: y.root, path: y.path, name: st(t) + y.name.slice(st(d.name).length)}, () => b.o.frisch());
                const neben = mitUm.filter(y => !d.ordner && y.name.toLowerCase().startsWith(st(d.name).toLowerCase()) && st(d.name) !== st(t));
                merkRueck("Umbenennen", () => dienst.tu("rename", {root: d.root, path: p, name: d.name}, (x, f) => { for (const y of neben) dienst.tu("rename", {root: y.root, path: y.path.split("/").slice(0, -1).concat([st(t) + y.name.slice(st(d.name).length)]).join("/"), name: y.name}, () => b.o.frisch()); ergebnis("Umbenennen zurückgenommen")(x, f); b.o.frisch(); }));
                b.o.geh(b.o.root, b.o.pfad, t);
            });
    }
    function neu(ordner) {
        const b = feld;
        frage.frage({t: ordner ? "Neuer Ordner" : "Neue Textdatei", feld: ordner ? "Neuer Ordner" : "Neue Datei.txt", stamm: ordner ? 0 : 10, ja: "Anlegen", pruefe: t => /\//.test(t) ? "Ein Schrägstrich geht im Namen nicht" : "", f: t => dienst.tu(ordner ? "mkdir" : "newfile", {root: b.o.root, path: b.o.pfad, name: t}, (r, e) => e ? ergebnis()(r, e) : b.o.geh(b.o.root, b.o.pfad, t))});
    }
    function gepaeck(l) { const m = {"application/x-raidpool-zug": JSON.stringify(l.map(x => ({root: x.root, path: x.path})))}, u = l.filter(x => x.echt).map(x => "file://" + x.echt.split("/").map(encodeURIComponent).join("/")); if (u.length) m["text/uri-list"] = u.join("\r\n"); return m; }
    property string zugZiel: ""                     // wohin es beim Loslassen ginge, für den Hinweis unten
    /** Abgelegt. Strg kopiert, Umschalt verschiebt, sonst gilt die Einstellung, und „fragen“ zeigt die Wahl gleich an der Maus. */
    function fallen(d, root, pfad, wo) {
        const t = d.getDataAsString("application/x-raidpool-zug");
        const l = t ? JSON.parse(t) : d.urls.map(u => ({datei: decodeURIComponent(u.toString().replace(/^file:\/\//, ""))}));
        zugZiel = "";
        if (!l.length) return;
        const m = dienst.tasten(), fest = m & Qt.ControlModifier || t && d.proposedAction === Qt.CopyAction ? "copy" : m & Qt.ShiftModifier ? "move" : ({kopieren: "copy", verschieben: "move"})[ziehen] || "";
        d.accept(Qt.CopyAction);   // verschieben macht der Dateidienst selbst, das andere Programm soll nichts löschen
        const q = wo ? wo.mapToItem(null, d.x, d.y) : Qt.point(width / 2, height / 2), nurLesen = l.some(x => x.root && (dienst.orte.find(o => o.id === x.root) || {}).writable === false);
        if (l.every(x => x.root === root && x.path.split("/").slice(0, -1).join("/") === pfad) && fest !== "copy") return;   // liegt schon da
        if (fest) return uebertrage(nurLesen ? "copy" : fest, l, root, pfad);
        let merke = false;
        const los = op => { if (merke) ziehen = op === "copy" ? "kopieren" : "verschieben"; uebertrage(op, l, root, pfad); };
        const liste = () => [{kopf: (l.length === 1 ? "1 Element" : l.length + " Elemente") + " nach „" + (pfad ? pfad.split("/").pop() : ortName(root)) + "“"}, {t: "Hierher kopieren", n: "content-copy", k: "Strg", f: () => los("copy")}, {t: "Hierher verschieben", n: "file-move-outline", k: "⇧", aus: nurLesen, f: () => los("move")}, {hr: 1}, {t: "Künftig nicht mehr fragen", an: merke, bleibt: true, f: () => { merke = !merke; return liste(); }}, {t: "Abbrechen", n: "close", f: () => {}}];
        Qt.callLater(() => { requestActivate(); menue.zeig(q.x, q.y, liste()); });
    }
    function menueZiehen(x, y) { menue.zeig(x, y, [{kopf: "Dateien ablegen"}].concat([["fragen", "Jedes Mal fragen", "help-circle-outline"], ["kopieren", "Kopieren", "content-copy"], ["verschieben", "Verschieben", "file-move-outline"]].map(z => ({t: z[1], n: z[2], an: ziehen === z[0], f: () => ziehen = z[0]})))); }
    function diashow(b) { const l = b.o.vonArt("image,video"), d = b.o.gewaehlt === 1 ? b.o.auswahl()[0] : null; if (!l.length) return; ansicht.zeig("image", l, Math.max(0, d ? l.findIndex(y => y.path === d.path) : 0)); ansicht.gross = true; ansicht.diaUm(); }
    function spieleAlle(b, bunt) { const l = b.o.vonArt("video,audio"); if (bunt) for (let i = l.length - 1; i > 0; i--) { const j = Math.floor(Math.random() * (i + 1)); [l[i], l[j]] = [l[j], l[i]]; } if (l.length) kino.zeig(l[0].art, l, 0); }
    function nachOrdner(op, l) { zielwahl.zeige({t: (l.length === 1 ? "„" + l[0].name + "“" : l.length + " Elemente") + (op === "move" ? " verschieben nach" : " kopieren nach"), ja: op === "move" ? "Hierher verschieben" : "Hierher kopieren", root: l[0].root, pfad: feld.o.verstreut ? "" : feld.o.pfad, f: (root, pfad) => uebertrage(op, l, root, pfad)}); }
    function daneben(op, l) { const z = blatt.alle()[(blatt.aktiv + 1) % blatt.felder]; if (z && z.o.root && !z.korb) uebertrage(op, l, z.o.root, z.o.pfad); }
    function packe(l) { const eins = l.length === 1; packen.zeige({root: l[0].root, path: feld.o.pfad, names: l.map(z => z.name), name: eins ? l[0].ordner ? l[0].name : l[0].name.replace(/\.\w{1,5}$/, "") : feld.name}); }
    function entpacke(d, mode, dest, pw) {
        dienst.tu("x/entpacken", {root: d.root, path: d.path, mode, dest, password: pw || ""}, (r, e) => {
            if (r && r.kennwort) return frage.frage({t: pw ? "Das Kennwort stimmt nicht" : "Kennwort", s: d.name + " ist geschützt.", feld: "", geheim: true, ja: "Entpacken", f: k => entpacke(d, mode, dest, k)});
            ergebnis()(r, e);
        });
    }
    function entpackenNach(d) { zielwahl.zeige({t: "„" + d.name + "“ entpacken nach", ja: "Hierher entpacken", root: d.root, pfad: feld.o.verstreut ? "" : feld.o.pfad, f: (root, pfad) => entpacke(d, "to", {root, path: pfad})}); }
    function teile(d) { const o = d.ordner === false; teilen.zeige({root: d.root, path: o ? d.path.split("/").slice(0, -1).join("/") : d.path, name: o ? d.path.split("/").slice(-2, -1)[0] || ortName(d.root) : d.name || ortName(d.root), datei: o}); }
    function fenster(root, pfad) { dienst.starte("raidpool-dateien", ["rp:" + root + "/" + pfad]); }
    function auftragZeichen(k) { return ({copy: "content-copy", move: "file-move-outline", offline: "cloud-download", zip: "folder-zip", extract: "folder-zip", open: "open-in-new"})[k] || "content-copy"; }
    function offline(l, an) { dienst.tu("x/offline", {root: l[0].root, paths: l.map(x => x.path), an}, ergebnis(an ? "Wird für unterwegs geladen" : "Nur noch auf dem Server")); }
    function favorit(root, pfad, name) { const l = dienst.favoriten.slice(), i = l.findIndex(x => x.root === root && x.path === pfad); i >= 0 ? l.splice(i, 1) : l.push({root, path: pfad, name}); dienst.tu("x/merken", {favoriten: l}, () => dienst.ladeOrte()); }
    function istFavorit(root, pfad) { return dienst.favoriten.some(x => x.root === root && x.path === pfad); }

    // ---------- Menüs
    function menueDinge(b, x, y) {
        const l = b.o.auswahl(), ganz = b.o.mitBegleitern(), d = l[0], eins = l.length === 1;
        if (!d) return;
        if (b.korb) return menue.zeig(x, y, [{t: "Zurückholen", n: "restore", f: () => zurueckholen()}, {hr: 1}, {t: "Endgültig löschen", n: "trash-can-outline", rot: true, k: "Entf", f: () => loeschen()}]);
        const lokal = d.root.startsWith("local:"), darf = b.o.schreibbar || b.o.verstreut, pool = d.root.startsWith("pool:"), filme = l.every(z => z.art === "video" || z.art === "audio");
        menue.zeig(x, y, [
            eins && {t: "Öffnen", n: d.ordner ? "folder-open-outline" : "open-in-new", k: "Enter", f: () => b.auf(b.o.zeiger)},
            eins && d.ordner && {t: "In neuem Reiter", n: "tab-plus", f: () => neuerReiter(d.root, d.path)},
            eins && d.ordner && {t: "In neuem Fenster", n: "window-restore", f: () => fenster(d.root, d.path)},
            eins && !d.ordner && b.o.verstreut && {t: "Ordner zeigen", n: "folder-open", f: () => neuerReiter(d.root, d.path.split("/").slice(0, -1).join("/"), false, d.name)},
            eins && d.ordner && felder < 3 && {t: "Daneben öffnen", n: "view-split-vertical", f: () => blatt.mehr(d.root, d.path)},
            filme && {hr: 1},
            filme && !eins && {t: "Alle abspielen", n: "play", f: () => spiele(l)},
            filme && {t: "Als Nächstes abspielen", n: "playlist-play", f: () => kino.reihe(l, true)},
            filme && {t: "Zur Warteschlange hinzufügen", n: "playlist-plus", f: () => kino.reihe(l, false)},
            filme && {t: "Zu einer Playlist …", n: "playlist-star", f: () => zurPlaylist(l)},
            filme && {hr: 1},
            eins && !d.ordner && {t: "Bearbeiten", n: "pencil", f: () => extern(d)},
            eins && !d.ordner && {t: "Öffnen in …", n: "open-in-new", f: () => dienst.frage("x/programme", {name: d.name}, (r, e) => menue.zeig(x, y, e || !r.programme.length ? [{t: "Kein Programm dafür installiert", n: "apps", aus: true}] : r.programme.map(z => ({t: z.name, n: z.craft ? "pencil" : "application-outline", f: () => extern(d, z.id)}))))},
            {hr: 1},
            {t: "Ausschneiden", n: "content-cut", k: "Strg X", aus: !darf, f: () => kopieren(true)},
            {t: "Kopieren", n: "content-copy", k: "Strg C", f: () => kopieren(false)},
            eins && d.ordner && {t: "Hier einfügen", n: "content-paste", aus: !dienst.ablageVoll, f: () => einfuegen(d.root, d.path)},
            {t: "Kopieren nach …", n: "folder-plus", f: () => nachOrdner("copy", ganz)},
            !lokal && {t: "Auf den Laptop laden", n: "download", f: () => uebertrage("copy", ganz, "local:downloads", "")},
            {t: "Verschieben nach …", n: "folder-move", aus: !darf, f: () => nachOrdner("move", ganz)},
            felder > 1 && {t: "In das andere Feld", n: "view-parallel", unter: [{t: "Kopieren", n: "content-copy", f: () => daneben("copy", ganz)}, {t: "Verschieben", n: "file-move-outline", aus: !darf, f: () => daneben("move", ganz)}]},
            {hr: 1},
            eins && {t: "Umbenennen", n: "pencil", k: "F2", aus: !darf, f: () => umbenennen()},
            d.art === "archive" && eins && {t: "Entpacken", n: "folder-zip", unter: [{t: "In neuen Ordner „" + d.name.replace(/\.(tar\.\w+|\w+)$/i, "") + "“", n: "folder-plus", aus: !darf, f: () => entpacke(d, "folder")}, {t: "Direkt hierher", n: "folder-open", aus: !darf, f: () => entpacke(d, "here")}, {t: "Entpacken nach …", n: "folder-move", f: () => entpackenNach(d)}]},
            {t: "Packen …", n: "folder-zip", aus: !b.o.schreibbar, f: () => packe(l)},
            eins && pool && {t: "Link teilen …", n: "share-variant-outline", aus: !dienst.online, f: () => teile(d)},
            !lokal && (d.dev ? {t: "Nicht mehr offline behalten", n: "cloud-outline", f: () => offline(l, false)} : {t: "Offline verfügbar machen", n: "cloud-download", f: () => offline(l, true)}),
            b.o.wolke && {t: "Cloud", n: "cloud-sync", unter: [
                {t: "Auf den Server holen", n: "cloud-download", aus: !l.some(z => z.online), f: () => wolke("fetch", b, l.filter(z => z.online))},
                {t: "Nur online behalten", n: "cloud-outline", aus: !darf || !l.some(z => !z.online), f: () => { const n = l.filter(z => !z.online); frage.frage({t: n.length === 1 ? "„" + n[0].name + "“ nur online behalten?" : n.length + " Elemente nur online behalten?", s: "Auf dem Server wird der Platz frei, in der Cloud bleibt alles. Plex, Immich und die Suche sehen es dann nicht mehr. Du kannst es jederzeit zurückholen.", ja: "Nur online", f: () => wolke("online", b, n)}); }},
                {t: l.every(z => z.fest) ? "Nicht mehr fest auf dem Server" : "Immer auf dem Server behalten", n: l.every(z => z.fest) ? "pin-off" : "pin", aus: !l.some(z => !z.online), f: () => wolke(l.every(z => z.fest) ? "unpin" : "pin", b, l.filter(z => !z.online))},
                {t: "Jetzt abgleichen", n: "cloud-sync", f: () => wolke("sync", b, [{path: b.o.pfad}])}]},
            eins && d.ordner && {t: "Ordnertyp", n: "folder-star", unter: typListe(d.root, d.path, d.name)},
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
            rueck.length && {t: "Rückgängig: " + rueck[rueck.length - 1].t, n: "undo", k: "Strg Z", f: () => rueckgaengig()},
            {hr: 1},
            {t: "Neuer Ordner", n: "folder-plus", k: "Strg ⇧ N", aus: !sch, f: () => neu(true)},
            {t: "Neue Textdatei", n: "file-plus-outline", aus: !sch, f: () => neu(false)},
            {t: "Dateien hierher holen …", n: "tray-arrow-down", aus: !sch, f: () => hole(b)},
            {t: "Einfügen", n: "content-paste", k: "Strg V", aus: !sch || !dienst.ablageVoll, f: () => einfuegen(o.root, o.pfad)},
            {hr: 1},
            {t: "Alles auswählen", n: "select-all", k: "Strg A", f: () => o.alle()},
            {t: "Auswahl umkehren", n: "swap-horizontal", f: () => o.umkehren()},
            {t: "Ansicht", n: "view-grid", unter: ansichtListe()},
            {t: "Sortieren und gruppieren", n: "sort-variant", unter: ordnungListe()},
            {t: "Aktualisieren", n: "restore", k: "F5", f: () => o.frisch()},
            {hr: 1},
            {t: "In neuem Fenster", n: "window-restore", f: () => fenster(o.root, o.pfad)},
            o.root.startsWith("pool:") && {t: "Link teilen …", n: "share-variant-outline", aus: !dienst.online, f: () => teile({root: o.root, path: o.pfad, name: b.name})},
            {t: istFavorit(o.root, o.pfad) ? "Aus Favoriten entfernen" : "Zu Favoriten", n: "star-outline", f: () => favorit(o.root, o.pfad, b.name)},
            o.pfad && {t: "Ordnertyp", n: "folder-star", unter: typListe(o.root, o.pfad, b.name)},
            {t: "Eigenschaften", n: "information-outline", f: () => { o.keine(); info = true; }},
            {hr: 1},
            o.echt && {t: "Terminal hier öffnen", n: "console", f: () => dienst.terminal(o.echt)},
            {t: "Im bisherigen Dateimanager öffnen", n: "web", f: () => dienst.starte("raidpool", o.echt ? [o.echt] : [])}
        ]);
    }
    function wolke(was, b, l) { dienst.tu("api/mirror/" + was, {id: b.o.wolke, paths: l.map(x => x.path)}, (r, e) => { ergebnis(({fetch: "Wird auf den Server geholt", online: "Nur noch online", pin: "Bleibt auf dem Server", unpin: "Nicht mehr fest", sync: "Wird abgeglichen"})[was])(r, e); b.o.frisch(); }); }
    function hole(b) { const o = b.o, root = o.root, pfad = o.pfad; dienst.waehle({art: "oeffnen", titel: "Hierher kopieren", ja: "Kopieren", mehrere: true, app: "holen"}, l => uebertrage("copy", l.map(x => ({datei: x})), root, pfad)); }
    // ---------- Playlists
    function zurPlaylist(l) { const neu = l.map(x => ({root: x.root, path: x.path, name: x.name})); dienst.frage("x/playlists", {}, (r, e) => { const q = Qt.point(menue.wo.x, menue.wo.y); menue.zeig(q.x, q.y, [{t: "Neue Playlist …", n: "playlist-plus", f: () => frage.frage({t: "Neue Playlist", feld: neu.length === 1 ? neu[0].name.replace(/\.[^.]+$/, "") : feld.name, ja: "Speichern", f: n => dienst.tu("x/playlist", {name: n, items: neu}, ergebnis("Playlist gespeichert"))})}, {hr: 1}].concat((e ? [] : r.playlists).map(p => ({t: p.name, n: "playlist-music", k: String(p.items.length), f: () => dienst.tu("x/playlist", {weg: p.id}, () => dienst.tu("x/playlist", {name: p.name, items: p.items.concat(neu)}, ergebnis("Zu „" + p.name + "“ hinzugefügt")))})))); }); }
    function playlists(x, y) { dienst.frage("x/playlists", {}, (r, e) => { const l = e ? [] : r.playlists, als = z => z.items.map(i => ({root: i.root, path: i.path, name: i.name || i.path.split("/").pop(), art: /\.(mp3|flac|ogg|m4a|wav|aac|opus|wma)$/i.test(i.path) ? "audio" : "video", groesse: 0})); menue.zeig(x, y, [{kopf: "Playlists"}].concat(l.length ? l.map(z => ({t: z.name, n: "playlist-music", unter: [{t: "Abspielen", n: "play", f: () => { const q = als(z); kino.zeig(q[0].art, q, 0); }}, {t: "Zufällig", n: "shuffle-variant", f: () => { const q = als(z).sort(() => Math.random() - .5); kino.zeig(q[0].art, q, 0); }}, {hr: 1}, {t: "Löschen", n: "trash-can-outline", rot: true, f: () => dienst.tu("x/playlist", {weg: z.id}, ergebnis("Playlist gelöscht"))}]})) : [{t: "Noch keine", n: "playlist-music", aus: true}], [{hr: 1}, {t: feld.o.gewaehlt ? "Auswahl als Playlist speichern" : "Diesen Ordner als Playlist speichern", n: "playlist-plus", f: () => { menue.wo = Qt.point(x, y); zurPlaylist((feld.o.gewaehlt ? feld.o.auswahl() : feld.o.vonArt("video,audio")).filter(d => ["video", "audio"].includes(d.art))); }}])); }); }

    // Rechtsklick in der Seitenleiste
    function menueOrt(d, x, y) {
        if (d.root === "start") return menue.zeig(x, y, [{t: "Öffnen", n: "home", f: () => feld.geh("start", "")}, {t: "In neuem Reiter", n: "tab-plus", f: () => neuerReiter("start", "")}]);
        if (d.root === "papierkorb") return menue.zeig(x, y, [{t: "Öffnen", n: "folder-open", f: () => feld.geh(d.root, "")}, {t: "Papierkorb leeren", n: "trash-can-outline", rot: true, f: () => leeren()}]);
        const ort = dienst.orte.find(o => o.id === d.root) || {}, sch = ort.writable !== false, fav = istFavorit(d.root, d.path), i = dienst.favoriten.findIndex(o => o.root === d.root && o.path === d.path), oben = d.path.split("/").slice(0, -1).join("/");
        const ruecke = n => { const l = dienst.favoriten.slice(); l.splice(i + n, 0, l.splice(i, 1)[0]); dienst.tu("x/merken", {favoriten: l}, () => dienst.ladeOrte()); };
        const ding = {root: d.root, path: d.path, name: d.name, ordner: true, art: "folder"};
        menue.zeig(x, y, [
            {t: "Öffnen", n: "folder-open", f: () => feld.geh(d.root, d.path)},
            {t: "In neuem Reiter", n: "tab-plus", f: () => neuerReiter(d.root, d.path)},
            {t: "In neuem Fenster", n: "window-restore", f: () => fenster(d.root, d.path)},
            felder < 3 && {t: "Daneben öffnen", n: "view-split-vertical", f: () => blatt.mehr(d.root, d.path)},
            {hr: 1},
            {t: "Hier einfügen", n: "content-paste", aus: !sch || !dienst.ablageVoll, f: () => einfuegen(d.root, d.path)},
            {t: "Neuer Ordner hier", n: "folder-plus", aus: !sch, f: () => { feld.geh(d.root, d.path); neu(true); }},
            {hr: 1},
            {t: fav ? "Aus Favoriten entfernen" : "Zu Favoriten", n: "star-outline", f: () => favorit(d.root, d.path, d.name)},
            d.fav && i > 0 && {t: "Nach oben", n: "arrow-up", f: () => ruecke(-1)},
            d.fav && i < dienst.favoriten.length - 1 && {t: "Nach unten", n: "arrow-down", f: () => ruecke(1)},
            {hr: 1},
            d.path && {t: "Umbenennen", n: "pencil", aus: !sch, f: () => { feld.geh(d.root, oben, d.name); umbenennen(ding); }},
            d.path && {t: "Kopieren", n: "content-copy", f: () => { dienst.ablegen([ding], false); sag("„" + d.name + "“ kopiert"); }},
            d.root.startsWith("pool:") && {t: "Link teilen …", n: "share-variant-outline", aus: !dienst.online, f: () => teile(ding)},
            d.root.startsWith("local:") && {t: "Terminal hier öffnen", n: "console", f: () => dienst.frage("x/echt", {root: d.root, path: d.path}, r => r.pfad && dienst.terminal(r.pfad))},
            {t: "Eigenschaften", n: "information-outline", f: () => { feld.geh(d.root, d.path); feld.o.keine(); info = true; }},
            ort.local && ort.kind === "usb" && !d.path && {t: "Auswerfen", n: "eject", f: () => dienst.tu("x/auswerfen", {root: d.root}, ergebnis("Du kannst das Laufwerk jetzt abziehen"))}
        ]);
    }
    // Ordnerbaum in der Seitenleiste
    property var offen: ({})
    function klappe(root, pfad) { const k = root + "|" + pfad, x = Object.assign({}, offen); if (x[k]) { for (const z of Object.keys(x)) if (z === k || z.startsWith(pfad ? k + "/" : root + "|")) delete x[z]; offen = x; } else ladeAst(root, pfad); }
    function ladeAst(root, pfad) { dienst.frage("tree", {root, path: pfad}, (r, e) => { const x = Object.assign({}, offen), k = root + "|" + pfad; if (e) delete x[k]; else x[k] = r.dirs || []; if (JSON.stringify(x[k]) !== JSON.stringify(offen[k])) offen = x; }); }
    function aeste(root, pfad, tief) { const l = offen[root + "|" + pfad]; return !l || klein || tief > 7 ? [] : l.length ? [].concat(...l.slice(0, 300).map(x => [{name: x.name, root, path: x.path, n: w.ordnerZeichen(root, x.path, x.name), tief}].concat(aeste(root, x.path, tief + 1)))) : []; }
    Connections { target: dienst; function onDateienNeu() { for (const k of Object.keys(w.offen)) { const i = k.indexOf("|"); w.ladeAst(k.slice(0, i), k.slice(i + 1)); } } }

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
        Timer { id: tippen; interval: 1300; onTriggered: mitte.getippt = "" }
        Keys.onPressed: e => {
            const b = w.feld, k = e.key, strg = e.modifiers & Qt.ControlModifier, um = e.modifiers & Qt.ShiftModifier, alt = e.modifiers & Qt.AltModifier;
            if (!b) return;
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
            else if (strg && k === Qt.Key_F) b.suchen();
            else if (strg && (k === Qt.Key_P || k === Qt.Key_L) && !w.dialog) sprung.auf();
            else if (strg && k === Qt.Key_I) b.o.umkehren();
            else if (strg && k === Qt.Key_H) w.versteckte = !w.versteckte;
            else if (strg && k === Qt.Key_B) w.menueUm();
            else if (strg && k >= Qt.Key_1 && k <= Qt.Key_6) w.zeigeAls(w.sichten[k - Qt.Key_1][0]);
            else if (k === Qt.Key_F5) b.o.frisch();
            else if (k === Qt.Key_F2) w.umbenennen();
            else if (k === Qt.Key_F3) w.felder > 1 ? w.blatt.weniger() : w.blatt.mehr(b.o.root, b.o.pfad);
            else if (k === Qt.Key_Tab && w.felder > 1) w.blatt.aktiv = (w.blatt.aktiv + 1) % w.felder;
            else if (k === Qt.Key_Delete) w.loeschen(um);
            else if (w.dialog && k === Qt.Key_Escape && auftraege.zu) w.close();
            else if (w.dialog && (k === Qt.Key_Return || k === Qt.Key_Enter)) w.bestaetige();
            else if (k === Qt.Key_Escape) { if (b.o.gewaehlt) b.o.keine(); else if (!auftraege.zu && !w.breit) auftraege.zu = true; }
            else if (k === Qt.Key_Return || k === Qt.Key_Enter) b.o.zeiger >= 0 && b.auf(b.o.zeiger);
            else if (k === Qt.Key_Down) b.runter(1, um);
            else if (k === Qt.Key_Up) b.runter(-1, um);
            else if (k === Qt.Key_Right && b.art === "spalten") { if (b.o.zeiger >= 0 && b.o.nimm(b.o.zeiger).ordner) b.auf(b.o.zeiger); }
            else if (k === Qt.Key_Left && b.art === "spalten") b.hoch();
            else if (k === Qt.Key_Right && b.kacheln) b.bewege(1, um);
            else if (k === Qt.Key_Left && b.kacheln) b.bewege(-1, um);
            else if (k === Qt.Key_Home) b.bewege(-1e9, um);
            else if (k === Qt.Key_End) b.bewege(1e9, um);
            else if (k === Qt.Key_PageDown) b.runter(10, um);
            else if (k === Qt.Key_PageUp) b.runter(-10, um);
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
                    visible: !w.dialog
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
                Knopf { visible: !!w.feld && !w.feld.korb && w.dialog; n: "folder-plus"; text: "Neuer Ordner"; enabled: !!w.feld && w.feld.o.schreibbar; onKlick: w.neu(true) }
                Knopf { id: nk; visible: !!w.feld && !w.feld.korb && !w.dialog; text: w.width > 1000 ? "Neu" : ""; n: "plus"; enabled: !!w.feld && w.feld.o.schreibbar; onKlick: { const q = nk.mapToItem(null, 0, nk.height + 6); menue.zeig(q.x, q.y, [{t: "Neuer Ordner", n: "folder-plus", k: "Strg ⇧ N", f: () => w.neu(true)}, {t: "Neue Textdatei", n: "file-plus-outline", f: () => w.neu(false)}, {hr: 1}, {t: "Dateien hierher holen …", n: "tray-arrow-down", f: () => w.hole(w.feld)}]); } }
                Knopf { visible: !!w.feld && !w.feld.korb && !w.dialog; n: "trash-can-outline"; enabled: !!w.feld && w.feld.o.gewaehlt > 0 && w.feld.o.schreibbar; onKlick: w.loeschen() }
                Item { width: 4; height: 1 }
                Knopf { visible: !!w.feld && !w.feld.korb && !w.dialog && w.width > 900; n: "undo"; enabled: w.rueck.length > 0; onKlick: w.rueckgaengig() }
                Item { width: 4; height: 1 }
                Repeater { model: w.width > 1080 && !w.dialog ? w.sichten.filter(x => x[0] !== "medien") : w.sichten.filter(x => ["liste", "kacheln"].includes(x[0])); Knopf { n: modelData[2]; an: !!w.feld && w.feld.art === modelData[0]; onKlick: w.zeigeAls(modelData[0]) } }
                Knopf { id: ak; n: "tune-variant"; text: w.width > 1240 ? "Ansicht" : ""; an: wahlfeld.visible; onKlick: { const q = ak.mapToItem(null, ak.width - 356, ak.height + 6); wahlfeld.zeig(q.x, q.y); } }
                Knopf { visible: w.width > 1000 && !w.dialog; n: "magnify"; onKlick: sprung.auf() }
                Knopf { visible: !w.eng && !w.dialog; n: "view-split-vertical"; an: w.felder > 1; onKlick: w.felder > 1 ? w.blatt.weniger() : w.blatt.mehr(w.feld.o.root, w.feld.o.pfad) }
                Knopf { visible: !w.eng; n: "information-outline"; an: w.info; onKlick: w.info = !w.info }
            }
        }

        // ---------- Inhalt: je Reiter ein Blatt mit ein bis drei Feldern
        Item {
            id: inhalt
            anchors { left: seite.right; leftMargin: 12; right: parent.right; rightMargin: w.spalteDa ? w.spalteB + 12 : 0; top: leiste.bottom; topMargin: 10; bottom: auftrag.top }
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
                                Component.onCompleted: { const x = bl.orte[index] || ["local:home", ""]; if (x[3]) sicht = x[3]; const los = () => o.geh(x[0], x[1], x[2] || ""); if (dienst.da) los(); else dienst.stand.connect(function f() { if (!dienst.da) return; dienst.stand.disconnect(f); los(); }); }
                            }
                        }
                    }
                }
            }
        }

        // ---------- Eigenschaften
        Eigenschaften {
            id: tafel
            haupt: w
            visible: w.zeigtInfo
            anchors { right: parent.right; top: inhalt.top; bottom: inhalt.bottom; bottomMargin: auftraege.da ? auftraege.height + 10 : 0 }
            width: w.spalteB
        }

        // ---------- Dateidialog: Name, Dateityp und Bestätigen
        Item {
            id: antwort
            anchors { left: inhalt.left; right: parent.right; bottom: parent.bottom }
            visible: w.dialog
            height: w.dialog ? 54 : 0
            Rectangle {
                visible: w.speichert
                y: 10; width: parent.width - ar.width - 12; height: 44; radius: 22; color: Stil.knopf; border.width: 2; border.color: nf.activeFocus ? Stil.akzent : "transparent"
                TextInput {
                    id: nf
                    anchors { fill: parent; leftMargin: 18; rightMargin: 18 }
                    color: Stil.ink; font.pixelSize: 15; verticalAlignment: TextInput.AlignVCenter; clip: true; selectByMouse: true; selectionColor: Stil.akzent
                    Accessible.name: "Dateiname"
                    onTextEdited: if (w.feld && w.feld.o.gewaehlt) { const t = text; w.feld.o.keine(); text = t; }
                    Keys.onPressed: k => { if (k.key === Qt.Key_Escape) { w.close(); k.accepted = true; } else if (k.key === Qt.Key_Return || k.key === Qt.Key_Enter) { w.bestaetige(); k.accepted = true; } }
                }
                Wort { visible: !nf.text; x: 18; height: 44; text: "Dateiname"; color: Stil.matt }
            }
            Wort { visible: !w.speichert; y: 10; height: 44; width: parent.width - ar.width - 12; x: 8; color: Stil.matt; font.pixelSize: 14; text: { w.feld ? w.feld.stand : 0; const l = w.gemeint(); return w.holt ? "Wird vom Server geholt …" : w.gesuchtText(l); } }
            Row {
                id: ar
                anchors.right: parent.right
                y: 10; spacing: 8
                Repeater {
                    model: gesucht.wahlen || []
                    Knopf { id: wk; hoch: 44; text: { const o = modelData.liste.find(x => x[0] === w.wahlen[modelData.id]); return modelData.liste.length ? modelData.name + ": " + (o ? o[1] : "") : modelData.name; } an: !modelData.liste.length && w.wahlen[modelData.id] === "true"
                        onKlick: { const c = modelData, setz = v => { const x = Object.assign({}, w.wahlen); x[c.id] = v; w.wahlen = x; }; if (!c.liste.length) return setz(w.wahlen[c.id] === "true" ? "false" : "true"); const q = wk.mapToItem(null, 0, 0); menue.zeig(q.x, q.y - 20 - c.liste.length * 38, c.liste.map(x => ({t: x[1], an: w.wahlen[c.id] === x[0], f: () => setz(x[0])}))); } }
                }
                Knopf { id: fk; visible: w.filter.length > 1; hoch: 44; n: "tune-variant"; text: w.filter.length ? kurz(w.filter[w.filterNr].name) : ""; function kurz(t) { return t.length > 30 ? t.slice(0, 29) + "…" : t; }
                    onKlick: { const q = fk.mapToItem(null, 0, 0); menue.zeig(q.x, Math.max(20, q.y - 24 - w.filter.length * 38), w.filter.map((x, i) => ({t: x.name, an: i === w.filterNr, f: () => w.filterNr = i}))); } }
                Knopf { text: "Abbrechen"; hoch: 44; onKlick: w.close() }
                Knopf { text: gesucht.ja || (w.speichert ? "Speichern" : gesucht.art === "ordner" ? "Auswählen" : "Öffnen"); hoch: 44; an: true; enabled: w.kann; onKlick: { nf.focus = false; w.bestaetige(); } }
            }
        }

        // ---------- Laufende Übertragungen
        Rectangle {
            id: auftrag
            readonly property var l: auftraege.da ? [] : dienst.auftraege.filter(x => ["läuft", "wartet", "pausiert", "fehler"].includes(x.state))
            readonly property var j: l.find(y => y.state === "läuft") || l[0] || null
            anchors { left: inhalt.left; right: parent.right; bottom: antwort.top }
            height: j ? 54 : 0
            visible: height > 4
            Behavior on height { NumberAnimation { duration: Stil.lang; easing.type: Easing.OutCubic } }
            clip: true
            color: "transparent"
            Rectangle {
                y: 8; width: parent.width; height: 46; radius: 23; color: auftrag.j && auftrag.j.state === "fehler" ? Qt.rgba(.9, .28, .3, .32) : Stil.tief; clip: true
                Rectangle { height: parent.height; radius: 23; color: Qt.rgba(.42, .75, .94, .22); width: auftrag.j && auftrag.j.total ? Math.max(46, parent.width * Math.min(1, auftrag.j.bytes / auftrag.j.total)) : 0; Behavior on width { NumberAnimation { duration: 500 } } }
                Bild { x: 16; anchors.verticalCenter: parent.verticalCenter; n: !auftrag.j ? "" : auftrag.j.state === "fehler" ? "alert-circle-outline" : auftrag.j.state === "pausiert" ? "pause" : w.auftragZeichen(auftrag.j.kind); gr: 20 }
                Wort { x: 46; height: 46; width: parent.width - 330; text: auftrag.j ? auftrag.j.state === "fehler" ? auftrag.j.name + ": " + (auftrag.j.error || "Fehler") : auftrag.j.name + (auftrag.j.dest ? "  →  " + auftrag.j.dest : "") + (auftrag.l.length > 1 ? "   und " + (auftrag.l.length - 1) + " weitere" : "") : ""; font.weight: 600; font.pixelSize: 14 }
                Wort { anchors { right: parent.right; rightMargin: 54 } height: 46; font.pixelSize: 13; color: Stil.matt; text: !auftrag.j || auftrag.j.state === "fehler" ? "" : auftrag.j.state === "wartet" ? "wartet" : auftrag.j.state === "pausiert" ? "angehalten" : [auftrag.j.total ? Math.floor(100 * auftrag.j.bytes / auftrag.j.total) + " %" : "", auftrag.j.speed && w.wahl ? w.wahl.menge(auftrag.j.speed) + "/s" : "", auftrag.j.speed && auftrag.j.total > auftrag.j.bytes ? w.rest((auftrag.j.total - auftrag.j.bytes) / auftrag.j.speed) : ""].filter(Boolean).join("   ") }
                MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: { if (auftraege.unten) auftraege.klein = false; else auftraege.zu = !auftraege.zu; } }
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
                const f = dienst.favoriten.map(x => ({name: x.name, root: x.root, path: x.path, n: x.path ? w.ordnerZeichen(x.root, x.path, x.name) : w.symbol(x.root), fav: true})), m = x => [{name: x.name, root: x.id, path: "", n: w.symbol(x.id), frei: x.total ? w.menge(x.free) + " frei" : "", voll: x.total ? 1 - x.free / x.total : -1, aus: x.mounted === false, ast: x.mounted !== false}].concat(w.aeste(x.id, "", 1));
                const hier = [].concat(...dienst.orte.filter(x => x.local).map(m)), da = [].concat(...dienst.orte.filter(x => !x.local).map(m));
                return [{menue: true}, {name: "Übersicht", root: "start", path: "", n: "home"}].concat(f.length ? [{kopf: "Favoriten"}].concat(f) : [], [{kopf: "Dieser Laptop"}], hier, da.length ? [{kopf: dienst.server + (dienst.online ? "" : ", nicht verbunden")}].concat(da) : dienst.gekoppelt ? [] : [{koppeln: true, name: "Mit Server verbinden", n: "server-network"}], [{hr: true}, {name: "Übertragungen", liste: true, n: "file-move-outline"}, {name: "Papierkorb", root: "papierkorb", path: "", n: "trash-can-outline"}]);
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
                    height: d.hr ? 13 : d.kopf ? w.klein ? 13 : 30 : d.voll >= 0 && !w.klein ? 54 : d.tief ? 36 : 42
                    Rectangle { visible: !!se.d.hr || !!se.d.kopf && w.klein; x: 10; y: 6; width: parent.width - 20; height: 1; color: Stil.linie }
                    Wort { visible: !!se.d.kopf && !w.klein; x: 12; height: 32; width: parent.width - 16; text: se.d.kopf || ""; font.pixelSize: 12; font.weight: 600; color: Stil.matt }
                    Rectangle {
                        visible: !se.d.hr && !se.d.kopf
                        anchors.fill: parent
                        radius: 21
                        opacity: se.d.aus ? .45 : 1
                        color: se.ziel ? Qt.rgba(.42, .75, .94, .45) : se.da ? Qt.rgba(1, 1, 1, .16) : sm.containsMouse ? Qt.rgba(1, 1, 1, .08) : "transparent"
                        readonly property int vor: (se.d.tief || 0) * 14
                        Bild { visible: !w.klein && (!!se.d.ast || !!se.d.tief) && (sm.containsMouse || km.containsMouse || !!w.offen[se.d.root + "|" + se.d.path]); x: parent.vor - 3; y: se.d.tief ? 10 : 13; n: "chevron-right"; gr: 16; farbe: Stil.matt; rotation: w.offen[se.d.root + "|" + se.d.path] ? 90 : 0; Behavior on rotation { NumberAnimation { duration: Stil.kurz } } }
                        Bild { x: 12 + parent.vor; y: se.d.tief ? 8 : 10; n: se.d.menue ? "menu" : se.d.n || ""; gr: se.d.tief ? 20 : 22; farbe: se.d.menue ? Stil.matt : se.da ? Stil.akzent : se.d.root === "papierkorb" ? Stil.matt : se.d.fav ? "#ffd166" : "#f5b84a" }
                        Wort { visible: !w.klein; x: 46 + parent.vor - (se.d.tief ? 4 : 0); height: se.d.tief ? 36 : 42; width: parent.width - x - 8 - fr.implicitWidth; text: se.d.menue ? "Menü" : se.d.name || ""; font.weight: se.da ? 600 : 400; color: se.d.menue ? Stil.matt : Stil.ink }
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
                                if (d.liste) return void (auftraege.unten ? auftraege.klein = false : auftraege.zu = !auftraege.zu);
                                if (m.button === Qt.RightButton) { const q = sm.mapToItem(null, m.x, m.y); return w.menueOrt(d, q.x, q.y); }
                                if (m.button === Qt.MiddleButton) return w.neuerReiter(d.root, d.path, true);
                                ansicht.visible && ansicht.schliessen();
                                kino.visible && !kino.mini && kino.klein_();
                                w.feld.geh(d.root, d.path);
                                if (w.eng) w.auf = false;
                            }
                        }
                        MouseArea { id: km; enabled: !w.klein && (!!se.d.ast || !!se.d.tief); visible: enabled; x: parent.vor - 6; width: 20; height: parent.height; hoverEnabled: true; onClicked: w.klappe(se.d.root, se.d.path) }
                        DropArea { anchors.fill: parent; enabled: !!se.d.root; onEntered: { se.ziel = true; w.zugZiel = se.d.name; } onExited: se.ziel = false; onDropped: e => { se.ziel = false; if (se.d.root === "papierkorb") { const t = e.getDataAsString("application/x-raidpool-zug"); if (t) w.loeschen(); return e.accept(Qt.CopyAction); } w.fallen(e, se.d.root, se.d.path, se); } }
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
        return ({"local:desktop": "monitor", "local:downloads": "download", "local:documents": "file-document", "local:pictures": "image", "local:music": "music-note", "local:videos": "movie-open", "local:home": "account", papierkorb: "trash-can-outline", start: "home", plex: "plex", siteloader: "download", paperless: "file-document-multiple"})[r] || ({pool: "nas", share: "folder-network", ha: "home-assistant", immich: "image-multiple", plex: "plex", paperless: "file-document-multiple", usb: "usb-flash-drive", gdrive: "google-drive", disk: "harddisk"})[k] || "folder";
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
        Ansicht {
            id: kino
            kino: true
            haupt: w
            width: mini ? 400 : gross ? w.width : w.width - 22 - seite.width - 12 - 22
            x: gross ? 0 : mini ? w.width - 430 : 22 + seite.width + 12
            y: gross ? 0 : mini ? w.height - 255 : 74 + 50
            height: mini ? 225 : gross ? w.height : w.height - 146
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
        Auftraege {
            id: auftraege
            readonly property bool da: visible && w.breit
            readonly property bool unten: w.breit && klein && !w.zeigtInfo   // dann reicht die schmale Zeile unter den Dateien
            haupt: w
            visible: !zu && !unten && !w.nurInhalt && !w.dialog
            width: w.breit ? w.spalteB : Math.min(460, w.width - 44)
            height: w.breit && !w.zeigtInfo ? w.height - 74 - 50 - 22 : Math.min(hoch, w.height - 220)
            x: w.width - width - 22; y: w.height - height - 22 - (w.breit ? 0 : auftrag.height)
            color: w.breit ? Stil.tief : Qt.rgba(.10, .11, .14, .98)
            z: w.breit ? 0 : 60
            Behavior on height { NumberAnimation { duration: Stil.lang; easing.type: Easing.OutCubic } }
        },
        Ansichtswahl { id: wahlfeld; haupt: w },
        Schnellsprung { id: sprung; haupt: w },
        // Breite der rechten Spalte
        MouseArea { visible: w.spalteDa && !w.nurInhalt; x: w.width - 22 - w.spalteB - 11; y: 130; width: 10; height: w.height - 160; cursorShape: Qt.SplitHCursor; property real g; onPressed: m => g = m.x; onPositionChanged: m => { if (pressed) w.spalteB = Math.round(Math.max(240, Math.min(520, w.width * .45, w.width - 22 - (x + m.x - g) - 11))); } onReleased: dienst.stelle("spalteB", w.spalteB); onDoubleClicked: { w.spalteB = 300; dienst.stelle("spalteB", 300); } },
        Rectangle {   // wohin es beim Loslassen ginge
            visible: opacity > 0
            opacity: w.zugZiel ? 1 : 0
            Behavior on opacity { NumberAnimation { duration: Stil.kurz } }
            anchors { horizontalCenter: parent.horizontalCenter; bottom: parent.bottom; bottomMargin: 34 }
            width: zzt.implicitWidth + 64; height: 42; radius: 21; color: Qt.rgba(.10, .11, .14, .97); border.color: Stil.akzent; z: 79
            Bild { x: 16; anchors.verticalCenter: parent.verticalCenter; n: w.ziehen === "verschieben" ? "file-move-outline" : "content-copy"; gr: 20; farbe: Stil.akzent }
            Wort { id: zzt; property string ziel; x: 46; height: 42; text: ({fragen: "Ablegen in „", kopieren: "Kopieren nach „", verschieben: "Verschieben nach „"})[w.ziehen] + ziel + "“   ·   Strg kopiert, ⇧ verschiebt"; font.pixelSize: 14; Connections { target: w; function onZugZielChanged() { if (w.zugZiel) zzt.ziel = w.zugZiel; } } }
        },
        Zielwahl { id: zielwahl; haupt: w; onZu: w.tasten() },
        Packen { id: packen; onZu: w.tasten(); onLos: b => dienst.tu("x/packen", b, w.ergebnis()) },
        Teilen { id: teilen; haupt: w; onZu: w.tasten() },
        Menue { id: menue },
        Frage { id: frage; onZu: w.tasten() }
    ]
    // Seitentasten der Maus: zurück und vor
    MouseArea { anchors.fill: parent; acceptedButtons: Qt.BackButton | Qt.ForwardButton; z: 50; onPressed: m => { if (ansicht.visible) return ansicht.zurueck(); if (kino.visible && !kino.mini) return kino.zurueck(); m.button === Qt.BackButton ? w.feld.zurueck() : w.feld.vor(); } }
}
