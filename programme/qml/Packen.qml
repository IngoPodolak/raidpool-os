import QtQuick

// Packen mit Name, Format und Kennwort
Blatt {
    id: p
    property var d: ({})
    titel: d.names && d.names.length > 1 ? d.names.length + " Elemente packen" : "Packen"
    ja: "Packen"
    geht: !!nm.text.trim() && !/\//.test(nm.text)
    signal los(var b)
    function zeige(x) { d = x; nm.text = x.name; fm.wert = "zip"; kw.text = ""; auf(); nm.eingabe.forceActiveFocus(); nm.eingabe.selectAll(); }
    onFertig: { if (fm.wert === "zip" && /[^\x20-\x7e]/.test(kw.text)) return void (fehler = "Bei Zip geht ein Kennwort nur ohne Umlaute. Nimm 7z oder ein anderes Kennwort"); const b = {root: d.root, path: d.path, names: d.names, name: nm.text.trim() + "." + fm.wert, format: fm.wert, password: kw.text}; kw.text = ""; weg(); los(b); }
    Feld { id: nm; name: "Name"; width: parent.width }
    Reihe { id: fm; name: "Format"; width: parent.width; l: [["zip", "Zip, öffnet jeder"], ["7z", "7z, kleiner"]] }
    Feld { id: kw; name: "Kennwort"; leer: "ohne"; geheim: true; width: parent.width }
}
