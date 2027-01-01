import QtQuick
import QtQuick.Window
import RAIDPool 1.0
import "."

// Mail: Ordner, Liste, Lesen, Schreiben. Den Inhalt einer Unterhaltung zeigt ein Helfer hinter der Öffnung rechts (lib/briefbild.py, web/brief.js),
// alles andere kommt vom Dienst dieses Laptops (lib/post.py). Er merkt sich, was schon da war, und schickt Änderungen nach
Programm {
    id: w
    merkname: "mail"
    zeichen: "email"
    farbe: "#ff6a5f"
    kopf: "Mail"
    title: "Mail"
    unter: wort ? "Suche: " + wort : (koerbe.find(k => k[0] === box) || labels.find(l => l.id === box) || ["", "Mail"])[1] || (labels.find(l => l.id === box) || {n: "Mail"}).n
    readonly property var koerbe: [["INBOX", "Posteingang", "inbox"], ["STARRED", "Markiert", "star-outline"], ["SENT", "Gesendet", "send-outline"], ["DRAFT", "Entwürfe", "file-outline"], ["ALL", "Alle Mails", "email-multiple-outline"], ["SPAM", "Spam", "alert-octagon-outline"], ["TRASH", "Papierkorb", "trash-can-outline"]].concat(st.aus && st.aus.length || box === "AUS" ? [["AUS", "Postausgang", "tray-arrow-up"]] : [])
    readonly property var labels: st.labels || []
    property var st: ({})                           // verbunden, ungelesen, Adresse, Labels, was noch wartet
    property bool kennt: false
    property string box: "INBOX"
    property string wort
    property var liste: []
    property string weiter
    property bool laedt: false
    property bool off: false
    property string fehler
    property int turn: 0
    property string cur
    property var t: null
    property var wahl: ({})
    readonly property var gewaehlt: liste.filter(r => wahl[r.id]).map(r => r.id)
    property string anker
    property var brief: null                        // was gerade geschrieben wird
    readonly property bool eng: width < 1080
    readonly property bool lies: !!t && !brief
    readonly property bool rechtsDa: !!(cur || brief)
    property real jetzt: Date.now()
    Timer { interval: 60000; repeat: true; running: w.visible; onTriggered: { w.jetzt = Date.now(); w.stand(); } }
    onActiveChanged: if (active && Date.now() - zuletzt > 30000) { stand(); hole(true); }
    property real zuletzt: 0

    // ---------- Laden
    Component.onCompleted: { try { st = JSON.parse(dienst.einstellung("mailStand", "{}")); kennt = st.on !== undefined; } catch (e) {} if (dienst.da) los_(); }
    Connections { target: dienst; function onStand() { if (dienst.da && !w.zuletzt) w.los_(); } }
    function los_() {
        zuletzt = Date.now(); stand(true); hole();
        const a = start || "";
        if (/^mailto:/i.test(a)) { const u = a.slice(7).split("?"), q = {}; for (const x of (u[1] || "").split("&")) { const i = x.indexOf("="); if (i > 0) q[x.slice(0, i).toLowerCase()] = decodeURIComponent(x.slice(i + 1)); } schreibe({to: [decodeURIComponent(u[0]), q.to].filter(Boolean).join(", "), cc: q.cc || "", bcc: q.bcc || "", subject: q.subject || "", text: (q.body || "").replace(/\r/g, "")}); }
        else if (a.startsWith("rp:id:")) oeffne(a.slice(6));
        else if (a.startsWith("rp:an:")) schreibe({to: a.slice(6)});
        else if (a.startsWith("rp:q:")) { suche.text = a.slice(5); suchen(a.slice(5)); }
    }
    function stand(ganz) {
        dienst.frage("os/mit/mail/stand", ganz ? {full: 1} : {}, (r, e) => {
            if (e) return void (kennt ? 0 : fehler = e);
            const mehr = r.n > (st.n || 0) || (r.aus || []).length < (st.aus || []).length;
            st = r; kennt = true; off = !!r.off;
            dienst.stelle("mailStand", JSON.stringify({on: r.on, n: r.n, me: r.me, labels: r.labels}));
            lb.sende({ich: r.me || ""});
            if (mehr && !ganz) hole(true);
            if (box === "AUS") hole(true);
        });
    }
    function zeigListe(l, n) { const y = lv.contentY - lv.originY, j = JSON.stringify(l); weiter = n || ""; if (j === zeigListe.j) return; zeigListe.j = j; liste = l; lr.geh(y, true); }
    function hole(still, blaettern) {
        if (!dienst.da) return;
        const n = ++turn, q = {box, q: wort};
        if (blaettern) q.page = weiter;
        fehler = ""; laedt = true; zuletzt = Date.now();
        if (!still && !blaettern) { zeigListe([]); dienst.frage("os/mit/mail", Object.assign({alt: 1}, q), (r, e) => { if (n === turn && laedt && !e && !r.leer) zeigListe(r.list, r.next); }); }
        dienst.frage("os/mit/mail", q, (r, e) => {
            if (n !== turn) return;
            laedt = false;
            if (e) return void (fehler = e);
            off = !!r.off;
            zeigListe(blaettern ? liste.concat(r.list.filter(x => !liste.some(y => y.id === x.id))) : r.list, r.next);
        });
    }
    function suchen(x) { wort = x; wahl = {}; hole(); }
    function oeffne(id) {
        wahl = {}; anker = id;
        if (/^[ew]:/.test(id) || box === "DRAFT") return weiterschreiben(id);
        if (brief) return schliesse(() => oeffne(id));
        cur = id; t = null;
        dienst.frage("os/mit/mail/t", {id, alt: 1}, (r, e) => { if (cur === id && !t && !e && !r.leer) t = r; });
        dienst.frage("os/mit/mail/t", {id}, (r, e) => {
            if (cur !== id) return;
            if (e) { if (!t) { cur = ""; sag(e); } return; }
            t = r;
            if (r.labels.includes("UNREAD") || liste.some(x => x.id === id && x.new)) tu("read", [id], true);
        });
        const i = liste.findIndex(x => x.id === id);
        if (i >= 0) { const y = i * 78, o = lv.contentY - lv.originY; if (y < o) lr.geh(y - 8); else if (y + 78 > o + lv.height) lr.geh(y + 86 - lv.height); }
    }
    onTChanged: lb.sende({t: t})
    function zu_() { cur = ""; t = null; }
    function naechste(d) { const i = liste.findIndex(x => x.id === cur), z = liste[i < 0 ? 0 : i + d]; if (z && !/^[ew]:/.test(z.id)) oeffne(z.id); }

    // ---------- Ändern: sofort zeigen, der Dienst schickt es nach
    readonly property var gesagt: ({archive: ["Archiviert", "inbox"], trash: ["In den Papierkorb gelegt", "untrash"], spam: ["Als Spam gemeldet", "inbox"], inbox: ["Im Posteingang", "archive"], untrash: ["Wiederhergestellt", "trash"]})
    function tu(was, ids, leise) {
        if (!ids.length) return;
        const fest = was === "archive" ? box === "INBOX" : was === "trash" ? box !== "TRASH" : was === "spam" ? box !== "SPAM" : was === "inbox" ? box === "SPAM" : was === "untrash" ? box === "TRASH" : was === "unstar" ? box === "STARRED" : was === "-" + box;
        const i = liste.findIndex(x => x.id === ids[0]), alt = liste, war = ids.includes(cur);
        const un = liste.filter(x => ids.includes(x.id) && x.new).length, raus = was === "read" || fest && box === "INBOX";
        if (raus && un) st = Object.assign({}, st, {n: Math.max(0, (st.n || 0) - un)});
        if (was === "unread") st = Object.assign({}, st, {n: (st.n || 0) + liste.filter(x => ids.includes(x.id) && !x.new).length});
        zeigListe(fest ? liste.filter(x => !ids.includes(x.id)) : liste.map(x => !ids.includes(x.id) ? x : Object.assign({}, x, was === "read" ? {new: false} : was === "unread" ? {new: true} : was === "star" ? {star: true} : was === "unstar" ? {star: false} : {})), weiter);
        if (t && war && (was === "star" || was === "unstar")) t = Object.assign({}, t, {labels: was === "star" ? t.labels.concat("STARRED") : t.labels.filter(x => x !== "STARRED")});
        if (was === "unread" && war) zu_();
        wahl = {};
        if (war && (fest || was === "trash" || was === "spam" || was === "archive")) { const z = liste[Math.min(i, liste.length - 1)]; zu_(); if (z && !eng && !/^[ew]:/.test(z.id) && ids.length === 1) oeffne(z.id); }
        dienst.tu("os/mit/mail", {do: was, ids}, (r, e) => { if (e) { zeigListe(alt, weiter); return sag(e); } if (!leise && was[0] === "+") sag("Label gesetzt"); });
        if (!leise && gesagt[was]) { const echt = ids.filter(x => !/^[ew]:/.test(x)); sag(ids.length > 1 ? ids.length + " Mails: " + gesagt[was][0] : gesagt[was][0], echt.length ? "Rückgängig" : "", () => dienst.tu("os/mit/mail", {do: gesagt[was][1], ids: echt}, () => hole(true))); }
    }
    function menueZu(ids, x, y) {
        const l = liste.filter(r => ids.includes(r.id)), neu = l.some(r => r.new), stern = l.every(r => r.star), eigen = l.every(r => /^[ew]:/.test(r.id));
        menue.zeig(x, y, eigen ? [{t: "Weiterschreiben", n: "pencil", f: () => weiterschreiben(ids[0])}, {t: "Verwerfen", n: "trash-can-outline", rot: true, f: () => tu("trash", ids)}] : [
            ids.length === 1 && {t: "Antworten", n: "reply", k: "R", f: () => { oeffne(ids[0]); antwortet = "one"; }},
            ids.length === 1 && {hr: 1},
            {t: neu ? "Als gelesen markieren" : "Als ungelesen markieren", n: neu ? "email-open-outline" : "email-mark-as-unread", k: "U", f: () => tu(neu ? "read" : "unread", ids)},
            {t: stern ? "Markierung entfernen" : "Markieren", n: stern ? "star" : "star-outline", k: "S", f: () => tu(stern ? "unstar" : "star", ids)},
            labels.length && {t: "Label", n: "label-outline", unter: labels.map(b => ({t: b.n, n: "label-outline", f: () => tu("+" + b.id, ids)})).concat(labels.some(b => b.id === box) ? [{hr: 1}, {t: "Dieses Label entfernen", n: "close", f: () => tu("-" + box, ids)}] : [])},
            {hr: 1},
            box === "TRASH" ? {t: "Wiederherstellen", n: "inbox-arrow-down-outline", f: () => tu("untrash", ids)} : box === "INBOX" ? {t: "Archivieren", n: "archive-arrow-down-outline", k: "E", f: () => tu("archive", ids)} : {t: "In den Posteingang", n: "inbox-arrow-down-outline", f: () => tu("inbox", ids)},
            box !== "SPAM" && {t: "Spam melden", n: "alert-octagon-outline", f: () => tu("spam", ids)},
            box !== "TRASH" && {t: "In den Papierkorb", n: "trash-can-outline", k: "Entf", rot: true, f: () => tu("trash", ids)}]);
    }

    // ---------- Lesen: der Helfer hinter der Öffnung
    property string antwortet
    readonly property bool klickbar: lies && !menue.visible && !frage.visible
    onKlickbarChanged: melde()
    onZettelDaChanged: melde()
    function melde() { const o = loch.mapToItem(null, 0, 0, loch.width, loch.height), an = lies && loch.visible && visible; lb.lage(w, o, an); lb.durchlass(w, an && klickbar ? Qt.rect(o.x, o.y, o.width, Math.max(0, zettelDa ? Math.min(o.height, height - 96 - o.y) : o.height)) : Qt.rect(0, 0, 0, 0)); }
    Nebenbild {
        id: lb
        helfer: "briefbild"
        onKam: d => {
            if (d.da) { lb.sende({ich: w.st.me || "", immer: !!dienst.einstellung("mailBilder", false), akzent: "" + Stil.akzent, grund: w.grund(), t: w.t}); return w.melde(); }
            if (d.weg) return;
            if (d.auf) { if (/^mailto:/i.test(d.auf)) return w.schreibe({to: decodeURIComponent(d.auf.slice(7).split("?")[0])}); return Qt.openUrlExternally(d.auf); }
            if (d.hier) { w.requestActivate(); w.tasten(); }
            if (d.immer) { dienst.stelle("mailBilder", true); w.sag("Bilder in Mails werden ab jetzt immer geladen"); }
            if (d.kopie) { dienst.text(d.kopie); w.sag("Kopiert"); }
            if (d.antwort) w.beantworte(d.antwort, d.text || "");
            if (d.anhang) w.anhang(d.anhang, d.laden);
        }
    }
    // Die Öffnung ist durchsichtig, also färbt die Seite dahinter selbst: erst das Fenster, darüber die Fläche für den Inhalt
    function grund() { const a = Stil.fenster, b = Stil.tief, d = b.a + a.a * (1 - b.a), m = k => Math.round(255 * (b[k] * b.a + a[k] * a.a * (1 - b.a)) / d); return "rgba(" + [m("r"), m("g"), m("b"), d.toFixed(3)].join(",") + ")"; }
    function anhang(a, laden) {
        const heikel = /\.(desktop|sh|run|bin|appimage|deb|rpm|exe|msi|bat|cmd|ps1|vbs|js|jar|py|scr|com|lnk|iso|html?|svg)$/i.test(a.n);
        if (!laden && !heikel) return dienst.tu("os/mit/mail", {anhang: a}, (r, e) => e ? sag(e) : dienst.starte("xdg-open", [r.pfad]));
        const los = () => dienst.tu("os/mit/mail", {anhang: Object.assign({ziel: dienst.einstellung("mailZiel", "") || downloads}, a)}, (r, e) => e ? sag(e) : sag("In Downloads gespeichert", "Zeigen", () => dienst.starte("raidpool-dateien", [r.pfad.replace(/\/[^/]*$/, "")])));
        if (heikel && !laden) return frage.frage({t: "Diese Datei könnte ein Programm enthalten", s: "„" + a.n + "“ wird deshalb nicht direkt geöffnet. Speichere sie nur, wenn du dem Absender vertraust.", ja: "Speichern", f: los});
        los();
    }

    // ---------- Schreiben
    function adresse(x) { return x[0] && x[0] !== x[1] ? (/[,;<>"@]/.test(x[0]) ? "\"" + x[0].replace(/["\\]/g, "") + "\"" : x[0]) + " <" + x[1] + ">" : x[1]; }
    function antworten(was) { if (t) lb.sende({antwort: was}); }
    function beantworte(was, text) {
        if (!t) return;
        const m = t.list[t.list.length - 1], ich = (st.me || "").toLowerCase(), S = t.subject.replace(/^((re|aw|fwd?|wg):\s*)+/i, ""), d = new Date(m.at * 1000), wann = d.toLocaleDateString(Qt.locale("de_DE"), "d. MMMM yyyy") + " um " + Qt.formatTime(d, "HH:mm"), body = text.trim();
        if (was === "fwd") return schreibe({titel: "Weiterleiten", subject: "Fwd: " + S, text: "\n\n---------- Weitergeleitet ----------\nVon: " + adresse(m.from) + "\nAm: " + wann + "\nBetreff: " + t.subject + "\n\n" + body, files: m.files.map(f => ({von: m.id, p: f.p, n: f.n, s: f.s, t: f.t}))});
        const an = m.sent ? m.to : [m.reply && m.reply !== m.from[1] ? ["", m.reply] : m.from], da = an.map(x => x[1].toLowerCase()).concat(ich), rest = m.to.concat(m.cc).filter(x => !da.includes(x[1].toLowerCase()));
        schreibe({titel: "Antwort", to: an.map(adresse).join(", "), cc: was === "all" ? rest.map(adresse).join(", ") : "", subject: "Re: " + S, reply: m.id, text: "\n\nAm " + wann + " schrieb " + (m.from[0] || m.from[1]) + ":\n" + body.split("\n").map(l => "> " + l).join("\n")});
    }
    onLiesChanged: { melde(); if (lies && antwortet) { const a = antwortet; antwortet = ""; Qt.callLater(() => antworten(a)); } }
    function schreibe(b) { if (brief) return schliesse(() => schreibe(b)); brief = Object.assign({id: "", to: "", cc: "", bcc: "", subject: "", text: "", files: [], reply: "", gid: "", tid: "", titel: "Neue Mail"}, b); blatt.fuelle(); }
    function weiterschreiben(id) { if (brief && "e:" + brief.id === id) return; if (brief) return schliesse(() => weiterschreiben(id)); dienst.frage("os/mit/mail/entwurf", {id}, (r, e) => { if (e) { sag(e); return hole(true); } cur = ""; t = null; schreibe(Object.assign(r, {titel: "Entwurf"})); stand(); if (box === "AUS" || box === "DRAFT") hole(true); }); }
    function schliesse(f) {   // Geschriebenes geht nie verloren, es bleibt als Entwurf
        const b = brief, da = !!(b.to || b.subject || b.files.length || b.text.trim()), rein = b.geaendert;
        merke.stop(); brief = null;
        if (rein && da) dienst.tu("os/mit/mail", {entwurf: b}, (r, e) => { sag(e || "Als Entwurf gespeichert", e ? "" : "Verwerfen", () => tu("trash", ["e:" + r.id], true)); stand(); if (box === "DRAFT") hole(true); });
        f ? f() : tasten();
    }
    function verwirf() { const los = () => { const b = brief; merke.stop(); brief = null; if (b.id) { dienst.tu("os/mit/mail", {do: "trash", ids: ["e:" + b.id]}, () => { stand(); if (box === "DRAFT") hole(true); }); } tasten(); }; brief.geaendert || brief.id ? frage.frage({t: "Entwurf verwerfen?", s: "Was du geschrieben hast, ist dann weg.", ja: "Verwerfen", rot: true, f: los}) : los(); }
    Timer { id: merke; interval: 4000; onTriggered: { const b = w.brief; if (b) dienst.tu("os/mit/mail", {entwurf: b}, (r, e) => { if (!e && w.brief === b) b.id = r.id; }); } }
    function geaendert() { brief.geaendert = true; merke.restart(); }
    function sende(ohne) {
        const b = brief;
        if (!b.to.trim() && !b.cc.trim() && !b.bcc.trim()) { sag("An wen soll die Mail gehen?"); return blatt.an.eingabe.forceActiveFocus(); }
        if (!b.subject.trim() && !ohne) return frage.frage({t: "Ohne Betreff senden?", ja: "Senden", f: () => sende(true)});
        merke.stop(); blatt.sendet = true;
        dienst.tu("os/mit/mail", {send: b}, (r, e) => {
            blatt.sendet = false;
            if (e) return sag(e);
            brief = null; tasten();
            sag(off ? "Geht raus, sobald wieder Verbindung da ist" : "Wird gesendet", "Rückgängig", () => weiterschreiben(r.id));
            stand(); nachher.restart();
        });
    }
    Timer { id: nachher; interval: 11000; onTriggered: { w.stand(); w.hole(true); } }
    function dazu(l) { const b = brief; for (const p of l) { const f = ("" + p).replace(/^file:\/\//, ""); if (!b.files.some(x => x.pfad === f)) b.files = b.files.concat([{pfad: f, n: f.split("/").pop()}]); } blatt.dateien = b.files; geaendert(); }

    // ---------- Google verbinden
    function verbinde() { dienst.frage("os/mit/google/login", {ask: 1, mail: 1}, (r, e) => { if (e) return sag(e); Qt.openUrlExternally(r.url); sag("Weiter im Browser. Danach geht es hier von selbst weiter"); zusage.n = 0; zusage.restart(); }); }
    Timer { id: zusage; property int n: 0; interval: 3000; repeat: true; onTriggered: { if (++n > 200) return stop(); dienst.frage("os/mit/google", {}, (r, e) => { if (!e && r.mail && running) { stop(); w.stand(true); w.hole(); } }); } }

    punkte: !kennt || !st.on ? [] : [{id: "neu", t: "Schreiben", n: "pencil"}, {kopf: ""}].concat(koerbe.map(k => ({id: k[0], t: k[1], n: k[2], zahl: k[0] === "INBOX" ? st.n || "" : k[0] === "AUS" ? (st.aus || []).length || "" : ""}))).concat(labels.length ? [{kopf: "Labels"}] : []).concat(labels.map(l => ({id: l.id, t: l.n, n: "label-outline"})))
    ort: wort ? "" : box
    onGehe: id => { if (id === "neu") return schreibe({}); const f = () => { suche.weg(); wort = ""; box = id; wahl = {}; zu_(); hole(); }; brief ? schliesse(f) : f(); }
    rechts: [
        Suchfeld { id: suche; visible: !!w.st.on && w.width > 760; width: w.klein ? 190 : 280; leer: "Mails durchsuchen"; onLos: t => w.suchen(t); onFertig: w.tasten() },
        Knopf { visible: !!w.st.on; leer: true; n: "refresh"; onKlick: { w.stand(true); w.hole(true); } },
        Item { width: 4; height: 1 }
    ]
    function tasten() { halt.forceActiveFocus(); }
    mitte: [
        Item {
            id: halt
            anchors.fill: parent
            focus: true
            Keys.onPressed: k => {
                const c = k.key, strg = k.modifiers & Qt.ControlModifier, um = k.modifiers & Qt.ShiftModifier, ids = w.gewaehlt.length ? w.gewaehlt : w.cur ? [w.cur] : [];
                if (strg && c === Qt.Key_F || c === Qt.Key_Slash) suche.auf(); else if (strg && c === Qt.Key_W) w.close();
                else if (strg && c === Qt.Key_N || c === Qt.Key_N) w.schreibe({});
                else if (strg && c === Qt.Key_A) { const a = {}; for (const r of w.liste) a[r.id] = true; w.wahl = a; }
                else if (strg && c === Qt.Key_C) lb.sende({kopie: 1});
                else if (c === Qt.Key_F5) { w.stand(true); w.hole(true); }
                else if (c === Qt.Key_Down || c === Qt.Key_J) w.naechste(1); else if (c === Qt.Key_Up || c === Qt.Key_K) w.naechste(-1);
                else if (c === Qt.Key_Space || c === Qt.Key_PageDown) lb.sende({roll: um ? -.8 : .8}); else if (c === Qt.Key_PageUp) lb.sende({roll: -.8});
                else if (c === Qt.Key_Delete) w.tu("trash", ids); else if (c === Qt.Key_E) w.tu(w.box === "INBOX" ? "archive" : "inbox", ids); else if (c === Qt.Key_U) w.tu("unread", ids);
                else if (c === Qt.Key_S) w.tu(w.liste.some(r => ids.includes(r.id) && r.star) ? "unstar" : "star", ids);
                else if (c === Qt.Key_R) w.antworten(um ? "all" : "one"); else if (c === Qt.Key_A) w.antworten("all"); else if (c === Qt.Key_F || c === Qt.Key_W) w.antworten("fwd");
                else if (c === Qt.Key_Escape) { if (w.gewaehlt.length) w.wahl = {}; else if (w.brief) w.schliesse(); else w.zu_(); }
                else return;
                k.accepted = true;
            }

            // ---------- Noch nicht verbunden
            Column {
                visible: w.kennt && !w.st.on || !w.kennt && !!w.fehler
                anchors.centerIn: parent
                width: Math.min(560, parent.width - 60); spacing: 16
                Bild { n: "gmail"; gr: 54; farbe: "#ff6a5f"; anchors.horizontalCenter: parent.horizontalCenter }
                Wort { width: parent.width; horizontalAlignment: Text.AlignHCenter; text: w.kennt ? "Deine Mails hier lesen und schreiben" : "Mail startet noch"; font.pixelSize: 21; font.weight: 700 }
                Wort { width: parent.width; horizontalAlignment: Text.AlignHCenter; wrapMode: Text.Wrap; maximumLineCount: 7; lineHeight: 1.2; color: Stil.matt; text: !w.kennt ? w.fehler : w.st.app ? "Google fragt dabei nach der Erlaubnis für deine Mails. Beim Hinweis „Diese App wurde nicht überprüft“ auf „Erweitert“ und dann „Weiter“ klicken, es ist dein eigener Zugang." : "Dafür muss zuerst der Google-Zugang eingerichtet sein. Das geht einmal in den Einstellungen unter Google." }
                Knopf { anchors.horizontalCenter: parent.horizontalCenter; hoch: 44; an: true; n: w.kennt && w.st.app ? "google" : w.kennt ? "cog" : "refresh"; text: !w.kennt ? "Noch einmal" : w.st.app ? "Gmail verbinden" : "Zu den Einstellungen"; onKlick: !w.kennt ? w.stand(true) : w.st.app ? w.verbinde() : dienst.tu("x/bereich", {key: "settings", arg: {web: 1, tab: "google"}}) }
            }

            // ---------- Liste
            Item {
                id: li
                visible: !!w.st.on && !(w.eng && w.rechtsDa)
                x: 8; y: 8; height: parent.height - 16
                width: w.eng ? parent.width - 16 : Math.max(330, Math.min(440, parent.width * .36))
                Row {   // Auswahl
                    visible: w.gewaehlt.length > 0; height: 42; spacing: 2; x: 4
                    Knopf { leer: true; n: "close"; onKlick: w.wahl = {} }
                    Wort { height: 38; width: implicitWidth + 12; text: w.gewaehlt.length + " gewählt"; font.weight: 700 }
                    Knopf { leer: true; n: w.box === "INBOX" ? "archive-arrow-down-outline" : "inbox-arrow-down-outline"; onKlick: w.tu(w.box === "INBOX" ? "archive" : w.box === "TRASH" ? "untrash" : "inbox", w.gewaehlt) }
                    Knopf { visible: w.box !== "TRASH"; leer: true; n: "trash-can-outline"; onKlick: w.tu("trash", w.gewaehlt) }
                    Knopf { leer: true; n: "email-open-outline"; onKlick: w.tu(w.liste.some(r => w.wahl[r.id] && r.new) ? "read" : "unread", w.gewaehlt) }
                    Knopf { id: mw; leer: true; n: "dots-vertical"; onKlick: { const q = mw.mapToItem(null, 0, 42); w.menueZu(w.gewaehlt, q.x, q.y); } }
                }
                ListView {
                    id: lv
                    anchors { fill: parent; topMargin: w.gewaehlt.length ? 44 : 0; bottomMargin: fuss.visible ? 28 : 0 }
                    clip: true; interactive: false; cacheBuffer: 600
                    model: w.liste
                    onContentYChanged: if (w.weiter && !w.laedt && contentY - originY > contentHeight - height - 500 && contentHeight > height) w.hole(true, true)
                    delegate: Item {
                        id: z
                        readonly property var r: modelData
                        readonly property bool an: w.cur === r.id || !!w.brief && "e:" + w.brief.id === r.id
                        readonly property bool dabei: !!w.wahl[r.id]
                        readonly property string wer: r.from.join(", ") || "Unbekannt"
                        width: lv.width - 12; height: 78
                        Rectangle {
                            anchors { fill: parent; bottomMargin: 4 }
                            radius: 20
                            color: z.an || z.dabei ? Qt.rgba(Stil.akzent.r, Stil.akzent.g, Stil.akzent.b, .24) : zm.containsMouse ? Qt.rgba(1, 1, 1, .1) : z.r.new ? Qt.rgba(1, 1, 1, .07) : "transparent"
                            Behavior on color { ColorAnimation { duration: Stil.kurz } }
                            MouseArea {
                                id: zm
                                anchors.fill: parent; hoverEnabled: true; acceptedButtons: Qt.LeftButton | Qt.RightButton
                                onClicked: e => {
                                    if (e.button === Qt.RightButton) { const q = mapToItem(null, e.x, e.y); return w.menueZu(z.dabei ? w.gewaehlt : [z.r.id], q.x, q.y); }
                                    if (e.modifiers & Qt.ShiftModifier && w.anker) { const a = w.liste.findIndex(x => x.id === w.anker), b = index, n = {}; for (let i = Math.min(a, b); i <= Math.max(a, b); i++) n[w.liste[i].id] = true; w.wahl = n; return; }
                                    if (e.modifiers & Qt.ControlModifier) return w.kreuze(z.r.id);
                                    w.oeffne(z.r.id);
                                }
                            }
                            Rectangle {
                                id: kr
                                property real h: { let n = 0; const s = z.r.addr || z.wer; for (let i = 0; i < s.length; i++) n = (n * 31 + s.charCodeAt(i)) % 360; return n / 360; }
                                x: 12; anchors.verticalCenter: parent.verticalCenter; width: 40; height: 40; radius: 20
                                color: z.dabei ? Stil.akzent : Qt.hsla(h, .5, .42, 1)
                                Wort { visible: !z.dabei && !km.containsMouse; anchors.centerIn: parent; text: (z.wer.replace(/^["' ]+/, "")[0] || "?").toUpperCase(); font.weight: 700; color: "white" }
                                Bild { visible: z.dabei || km.containsMouse; anchors.centerIn: parent; n: "check"; gr: 22; farbe: z.dabei ? Stil.aufAkzent : "white" }
                                MouseArea { id: km; anchors.fill: parent; hoverEnabled: true; onClicked: w.kreuze(z.r.id) }
                            }
                            Rectangle { visible: z.r.new; x: 4; anchors.verticalCenter: parent.verticalCenter; width: 5; height: 22; radius: 3; color: Stil.akzent }
                            Column {
                                x: 64; anchors.verticalCenter: parent.verticalCenter; width: parent.width - 78; spacing: 1
                                Item { width: parent.width; height: 20; Wort { width: parent.width - zt.width - 10; height: 20; text: z.wer + (z.r.n > 1 ? "  " + z.r.n : ""); font.weight: z.r.new ? 700 : 500; font.pixelSize: 15 } Row { id: zt; anchors.right: parent.right; height: 20; spacing: 5; Bild { visible: z.r.file; n: "paperclip"; gr: 15; farbe: Stil.matt; anchors.verticalCenter: parent.verticalCenter } Bild { visible: z.r.star; n: "star"; gr: 15; farbe: "#ffd45c"; anchors.verticalCenter: parent.verticalCenter } Wort { height: 20; text: w.wann(z.r.at); font.pixelSize: 12; color: z.r.new ? Stil.akzent : Stil.matt } } }
                                Wort { width: parent.width; text: z.r.subject; font.pixelSize: 14; font.weight: z.r.new ? 600 : 400 }
                                Wort { width: parent.width; text: z.r.text; font.pixelSize: 13; color: z.r.fehler ? "#ff7d76" : Stil.matt; opacity: .85 }
                            }
                        }
                    }
                }
                Rolle { id: lr; anchors.fill: lv; ziel: lv }
                Column { visible: !w.liste.length; anchors.centerIn: parent; spacing: 10; width: parent.width - 40; Bild { anchors.horizontalCenter: parent.horizontalCenter; n: w.fehler ? "alert-circle-outline" : w.wort ? "magnify" : "email-check-outline"; gr: 46; farbe: Stil.matt } Wort { width: parent.width; horizontalAlignment: Text.AlignHCenter; wrapMode: Text.Wrap; maximumLineCount: 4; color: Stil.matt; text: w.fehler || (w.laedt ? "Wird geladen …" : w.wort ? "Nichts gefunden" : "Hier ist nichts") } }
                Wort { id: fuss; visible: w.off; x: 8; width: parent.width - 16; anchors.bottom: parent.bottom; height: 24; font.pixelSize: 13; color: Stil.matt; text: "Ohne Verbindung. Änderungen und Mails gehen später raus." }
            }
            Rectangle { visible: li.visible && !w.eng; x: li.x + li.width + 4; y: 14; width: 1; height: parent.height - 28; color: Stil.linie }

            // ---------- Lesen
            Item {
                id: le
                anchors { fill: parent; leftMargin: w.eng ? 12 : li.x + li.width + 14; topMargin: 8; rightMargin: 4; bottomMargin: 6 }
                visible: !!w.st.on && (!w.eng || w.rechtsDa)
                Column { visible: !w.cur && !w.brief; anchors.centerIn: parent; spacing: 10; Bild { anchors.horizontalCenter: parent.horizontalCenter; n: "email-open-outline"; gr: 50; farbe: Stil.matt } Wort { text: "Wähle eine Mail"; color: Stil.matt } }
                Wort { visible: !!w.cur && !w.t && !w.brief; anchors.centerIn: parent; text: "Wird geladen …"; color: Stil.matt }
                Item {
                    visible: w.lies
                    width: parent.width; height: kt.height + 50
                    Wort { id: kt; x: w.eng ? 46 : 8; y: 4; width: parent.width - x - 16; text: w.t ? w.t.subject : ""; font.pixelSize: 20; font.weight: 700; wrapMode: Text.Wrap; maximumLineCount: 2 }
                    Knopf { visible: w.eng; leer: true; n: "arrow-left"; onKlick: w.zu_() }
                    Row {
                        y: kt.height + 9; x: 2; spacing: 4
                        readonly property var b: w.t ? w.t.labels : []
                        readonly property bool weit: le.width > 620
                        Knopf { hoch: 36; n: "reply"; text: "Antworten"; onKlick: w.antworten("one") }
                        Knopf { visible: !!w.t && w.t.list.length > 0 && (m => m.to.length + m.cc.length > 1)(w.t.list[w.t.list.length - 1]); hoch: 36; n: "reply-all"; text: parent.weit ? "Allen" : ""; onKlick: w.antworten("all") }
                        Knopf { hoch: 36; n: "share"; text: parent.weit ? "Weiterleiten" : ""; onKlick: w.antworten("fwd") }
                        Item { width: 6; height: 1 }
                        Knopf { hoch: 36; leer: true; n: parent.b.includes("INBOX") ? "archive-arrow-down-outline" : "inbox-arrow-down-outline"; onKlick: w.tu(parent.b.includes("INBOX") ? "archive" : parent.b.includes("TRASH") ? "untrash" : "inbox", [w.cur]) }
                        Knopf { visible: !parent.b.includes("TRASH"); hoch: 36; leer: true; n: "trash-can-outline"; onKlick: w.tu("trash", [w.cur]) }
                        Knopf { hoch: 36; leer: true; n: parent.b.includes("STARRED") ? "star" : "star-outline"; zeichen: parent.b.includes("STARRED") ? "#ffd45c" : Stil.ink; onKlick: w.tu(parent.b.includes("STARRED") ? "unstar" : "star", [w.cur]) }
                        Knopf { id: mm; hoch: 36; leer: true; n: "dots-vertical"; onKlick: { const q = mm.mapToItem(null, 0, 40); w.menueZu([w.cur], q.x, q.y); } }
                    }
                }
                Loch { id: loch; visible: w.lies; anchors { fill: parent; topMargin: kt.height + 56 } onOrt: w.melde() }

                // ---------- Schreiben
                Item {
                    id: blatt
                    property alias an: fa
                    property bool sendet: false
                    property bool mehr: false
                    property var dateien: []
                    property var tipp: []
                    property var feld: null
                    visible: !!w.brief
                    anchors.fill: parent
                    function fuelle() { const b = w.brief; fa.text = b.to; fk.text = b.cc; fb.text = b.bcc; fs.text = b.subject; tx.text = b.text; mehr = !!(b.cc || b.bcc); dateien = b.files; tipp = []; sendet = false; tf.contentY = 0; if (b.to) { tx.cursorPosition = 0; tx.forceActiveFocus(); } else fa.eingabe.forceActiveFocus(); }
                    function rate(f) { feld = f; const x = f.text.slice(0, f.eingabe.cursorPosition).split(/[,;]/).pop().trim(); if (x.length < 2 || x.includes(">")) return void (tipp = []); dienst.frage("os/mit/mail/leute", {q: x}, (r, e) => { if (!e && feld === f && f.eingabe.activeFocus) { tipp = r.l; tl.nr = 0; } }); mehrTipp.wort = x; mehrTipp.restart(); }
                    function nimm(p) { const f = feld, c = f.eingabe.cursorPosition, vor = f.text.slice(0, c), i = Math.max(vor.lastIndexOf(","), vor.lastIndexOf(";")) + 1, a = (i ? vor.slice(0, i) + " " : "") + w.adresse([p.n, p.a]) + ", "; f.text = a + f.text.slice(c).replace(/^[,;\s]+/, ""); f.eingabe.cursorPosition = a.length; tipp = []; w.brief[f.wofuer] = f.text; w.geaendert(); f.eingabe.forceActiveFocus(); }
                    Timer { id: mehrTipp; property string wort; interval: 500; onTriggered: if (blatt.feld && blatt.feld.eingabe.activeFocus) dienst.frage("os/mit/mail/leute", {q: wort, mehr: 1}, (r, e) => { if (!e && mehrTipp.wort === wort && blatt.feld.eingabe.activeFocus && r.l.length > blatt.tipp.length) blatt.tipp = r.l; }) }
                    component Empfang: Feld {
                        id: ef
                        property string wofuer
                        width: parent.width - 80
                        Connections { target: ef.eingabe; function onTextEdited() { w.brief[ef.wofuer] = ef.text; w.geaendert(); blatt.rate(ef); } function onActiveFocusChanged() { if (!ef.eingabe.activeFocus) weg.restart(); } }
                        Timer { id: weg; interval: 180; onTriggered: if (blatt.feld === ef && !ef.eingabe.activeFocus) blatt.tipp = [] }
                        Keys.onPressed: k => {
                            const c = k.key, l = blatt.tipp;
                            if (k.modifiers & Qt.ControlModifier && c === Qt.Key_Return) w.sende();
                            else if (l.length && c === Qt.Key_Down) tl.nr = (tl.nr + 1) % l.length; else if (l.length && c === Qt.Key_Up) tl.nr = (tl.nr + l.length - 1) % l.length;
                            else if (l.length && (c === Qt.Key_Return || c === Qt.Key_Enter || c === Qt.Key_Tab)) blatt.nimm(l[tl.nr]);
                            else if (c === Qt.Key_Escape) { if (l.length) blatt.tipp = []; else w.schliesse(); }
                            else if (c === Qt.Key_Tab || c === Qt.Key_Return) fs.eingabe.forceActiveFocus();
                            else return;
                            k.accepted = true;
                        }
                    }
                    Row { id: kz; height: 42; width: parent.width; spacing: 4; Knopf { leer: true; n: "arrow-left"; onKlick: w.schliesse() } Wort { height: 38; text: w.brief ? w.brief.titel : ""; font.pixelSize: 20; font.weight: 700 } }
                    Column {
                        id: kp
                        y: 46; x: 4; width: parent.width - 16; spacing: 8
                        Row { width: parent.width; Wort { width: 80; height: 44; text: "An"; color: Stil.matt; leftPadding: 8 } Empfang { id: fa; wofuer: "to"; width: parent.width - 80 - (kk.visible ? kk.width + 6 : 0) } Item { visible: kk.visible; width: 6; height: 1 } Knopf { id: kk; visible: !blatt.mehr; hoch: 44; text: "Kopie"; onKlick: { blatt.mehr = true; fk.eingabe.forceActiveFocus(); } } }
                        Row { visible: blatt.mehr; width: parent.width; Wort { width: 80; height: 44; text: "Kopie"; color: Stil.matt; leftPadding: 8 } Empfang { id: fk; wofuer: "cc" } }
                        Row { visible: blatt.mehr; width: parent.width; Wort { width: 80; height: 44; text: "Blindkopie"; color: Stil.matt; leftPadding: 8 } Empfang { id: fb; wofuer: "bcc" } }
                        Row { width: parent.width; Wort { width: 80; height: 44; text: "Betreff"; color: Stil.matt; leftPadding: 8 } Feld { id: fs; width: parent.width - 80; Connections { target: fs.eingabe; function onTextEdited() { w.brief.subject = fs.text; w.geaendert(); } } Keys.onPressed: k => { if (k.modifiers & Qt.ControlModifier && k.key === Qt.Key_Return) w.sende(); else if (k.key === Qt.Key_Tab || k.key === Qt.Key_Return) tx.forceActiveFocus(); else if (k.key === Qt.Key_Escape) w.schliesse(); else return; k.accepted = true; } } }
                    }
                    Rectangle {
                        id: tk
                        anchors { left: parent.left; right: parent.right; top: kp.bottom; bottom: kd.top; leftMargin: 4; rightMargin: 12; topMargin: 10; bottomMargin: 10 }
                        radius: 22; color: Stil.flaeche; border.width: 2; border.color: dr.containsDrag ? Stil.akzent : "transparent"
                        Flickable {
                            id: tf
                            anchors { fill: parent; margins: 16 }
                            clip: true; interactive: false; contentHeight: tx.height
                            TextEdit {
                                id: tx
                                width: tf.width - 10; height: Math.max(implicitHeight, tf.height)
                                color: Stil.ink; font.pixelSize: 15; wrapMode: TextEdit.Wrap; selectByMouse: true; selectionColor: Stil.akzent; textFormat: TextEdit.PlainText
                                onTextChanged: if (activeFocus && w.brief && w.brief.text !== text) { w.brief.text = text; w.geaendert(); }
                                onCursorRectangleChanged: { const c = cursorRectangle; if (c.y < tf.contentY) tf.contentY = c.y; else if (c.y + c.height > tf.contentY + tf.height) tf.contentY = c.y + c.height - tf.height; }
                                Keys.onPressed: k => { if (k.modifiers & Qt.ControlModifier && k.key === Qt.Key_Return) w.sende(); else if (k.key === Qt.Key_Escape) w.schliesse(); else return; k.accepted = true; }
                            }
                        }
                        Rolle { anchors { fill: parent; margins: 8 } ziel: tf }
                        Wort { visible: !tx.text && !tx.activeFocus; x: 16; y: 14; text: "Nachricht"; color: Stil.matt }
                        DropArea { id: dr; anchors.fill: parent; onDropped: d => { if (d.hasUrls) { w.dazu(d.urls.map(u => decodeURIComponent("" + u))); d.accept(); } } }
                    }
                    Flow {
                        id: kd
                        anchors { left: parent.left; right: parent.right; bottom: ku.top; leftMargin: 4; rightMargin: 12; bottomMargin: blatt.dateien.length ? 10 : 0 }
                        spacing: 6
                        Repeater { model: blatt.dateien; Rectangle { width: Math.min(300, dt.implicitWidth + 74); height: 36; radius: 18; color: Stil.knopf; Bild { x: 12; anchors.verticalCenter: parent.verticalCenter; n: "paperclip"; gr: 18 } Wort { id: dt; x: 36; width: parent.width - 72; height: 36; text: modelData.n; font.pixelSize: 14 } Knopf { anchors { right: parent.right; rightMargin: 3; verticalCenter: parent.verticalCenter } hoch: 30; leer: true; n: "close"; onKlick: { w.brief.files = w.brief.files.filter((_, i) => i !== index); blatt.dateien = w.brief.files; w.geaendert(); } } } }
                    }
                    Row {
                        id: ku
                        anchors { left: parent.left; bottom: parent.bottom; leftMargin: 4; bottomMargin: 6 }
                        spacing: 8
                        Knopf { an: true; hoch: 42; n: "send"; text: blatt.sendet ? "Einen Moment …" : "Senden"; enabled: !blatt.sendet; onKlick: w.sende() }
                        Knopf { hoch: 42; n: "paperclip"; text: "Anhang"; onKlick: dienst.waehle({art: "oeffnen", mehrere: true, titel: "Anhang wählen", ja: "Anhängen", app: "raidpool-mail"}, l => w.dazu(l)) }
                        Knopf { hoch: 42; leer: true; n: "trash-can-outline"; onKlick: w.verwirf() }
                    }
                    Rectangle {   // Vorschläge zum Empfänger
                        id: tl
                        property int nr: 0
                        readonly property point o: blatt.feld && visible ? blatt.feld.mapToItem(blatt, 0, 48) : Qt.point(0, 0)
                        visible: blatt.tipp.length > 0
                        x: o.x; y: o.y; z: 5; width: blatt.feld ? Math.min(460, blatt.feld.width) : 0; height: ts.height + 12; radius: 20; color: Qt.rgba(.10, .11, .14, .99); border.color: Stil.linie
                        Column { id: ts; x: 6; y: 6; width: parent.width - 12; Repeater { model: blatt.tipp; Rectangle { width: ts.width; height: 46; radius: 15; color: tl.nr === index ? Qt.rgba(1, 1, 1, .13) : "transparent"; Column { x: 12; anchors.verticalCenter: parent.verticalCenter; width: parent.width - 24; Wort { width: parent.width; text: modelData.n || modelData.a; font.weight: 600; font.pixelSize: 14 } Wort { visible: !!modelData.n; width: parent.width; text: modelData.a; font.pixelSize: 12; color: Stil.matt } } MouseArea { anchors.fill: parent; hoverEnabled: true; onEntered: tl.nr = index; onClicked: blatt.nimm(modelData) } } } }
                    }
                }
            }
        }
    ]
    function kreuze(id) { const a = Object.assign({}, wahl); if (a[id]) delete a[id]; else a[id] = true; wahl = a; anker = id; }
    function wann(t) { const d = new Date(t * 1000), n = new Date(jetzt); return d.toDateString() === n.toDateString() ? Qt.formatTime(d, "HH:mm") : d.toLocaleDateString(Qt.locale("de_DE"), d.getFullYear() === n.getFullYear() ? "d. MMM" : "dd.MM.yy"); }
    onClosing: c => { if (brief && brief.geaendert) { c.accepted = false; const b = brief; b.geaendert = false; merke.stop(); dienst.tu("os/mit/mail", {entwurf: b}, () => w.close()); } }
}
