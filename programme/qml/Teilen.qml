import QtQuick

// Link zu einem Ordner auf dem Server: anlegen, kopieren, beenden
Blatt {
    id: t
    property var haupt
    property var d: ({})
    property var da: []
    titel: "„" + (d.name || "") + "“ teilen"
    ja: "Link erstellen"
    breit: 560
    geht: !!nm.text.trim() && (zu_.wert !== "password" || !!bn.text.trim() && kw.text.length > 5)
    function lade(erst) { dienst.frage("x/links", {root: d.root, path: d.path}, (r, e) => { if (e) return fehler = e; da = r.links; if (erst && r.tage && [1, 7, 30].includes(r.tage)) frist.wert = r.tage; }); }
    function zeige(x) { d = x; da = []; nm.text = x.name; zu_.wert = "public"; recht.wert = "r"; frist.wert = 30; bn.text = kw.text = ""; auf(); lade(true); }
    onFertig: dienst.tu("x/link", {pool: d.root.slice(5), path: d.path, name: nm.text.trim(), mode: zu_.wert, perm: recht.wert, expires: frist.wert ? Math.floor(Date.now() / 1000) + frist.wert * 86400 : null, login_user: bn.text.trim(), login_password: kw.text}, (r, e) => { if (e) return fehler = e; fehler = ""; kw.text = ""; dienst.text(r.url); haupt.sag("Link erstellt und kopiert"); lade(); })
    Wort { visible: !!t.d.datei; width: parent.width; text: "Geteilt wird immer ein Ordner, hier der Ordner der Datei."; color: Stil.matt; font.pixelSize: 14; wrapMode: Text.Wrap }
    Repeater {
        model: t.da
        Rectangle {
            width: parent.width; height: 54; radius: 20; color: Stil.flaeche
            Bild { x: 14; anchors.verticalCenter: parent.verticalCenter; n: "link-variant"; gr: 20; farbe: Stil.akzent }
            Wort { x: 46; y: 7; width: parent.width - 150; text: modelData.url; font.pixelSize: 14; elide: Text.ElideMiddle }
            Wort { x: 46; y: 29; width: parent.width - 150; font.pixelSize: 12; color: Stil.matt; text: ({"public": "für alle mit dem Link", ha: "mit Home-Assistant-Konto", password: "mit Kennwort"})[modelData.mode] + ({r: ", nur ansehen", rw: ", auch hochladen", rwd: ", auch ändern und löschen"})[modelData.perm] + (modelData.expires ? ", bis " + Qt.formatDate(new Date(modelData.expires * 1000), "d.M.yyyy") : "") }
            Row { anchors { right: parent.right; rightMargin: 8; verticalCenter: parent.verticalCenter } spacing: 4
                Knopf { n: "content-copy"; leer: true; onKlick: { dienst.text(modelData.url); t.haupt.sag("Link kopiert"); } }
                Knopf { n: "trash-can-outline"; leer: true; onKlick: dienst.tu("x/link", {weg: modelData.id}, (r, e) => { if (e) t.fehler = e; else t.lade(); }) } }
        }
    }
    Feld { id: nm; name: "Name"; width: parent.width }
    Reihe { id: zu_; name: "Zugang"; width: parent.width; l: [["public", "Alle mit dem Link"], ["password", "Mit Kennwort"], ["ha", "Home-Assistant-Konto"]] }
    Row { visible: zu_.wert === "password"; width: parent.width; spacing: 10; Feld { id: bn; name: "Benutzername"; width: (parent.width - 10) / 2 } Feld { id: kw; name: "Kennwort, mindestens 6 Zeichen"; geheim: true; width: (parent.width - 10) / 2 } }
    Reihe { id: recht; name: "Darf"; width: parent.width; l: [["r", "Ansehen"], ["rw", "Auch hochladen"], ["rwd", "Auch ändern und löschen"]] }
    Reihe { id: frist; name: "Gültig"; width: parent.width; l: [[1, "1 Tag"], [7, "7 Tage"], [30, "30 Tage"], [0, "Unbegrenzt"]] }
}
