.pragma library
// Ordnertypen wie „Ordner anpassen“: eigenes Zeichen, und Ordner mit Bildern oder Videos öffnen gleich als Kacheln. Erkannt am Namen, von Hand änderbar
var alle = {
    bilder: {n: "Bilder und Fotos", z: "folder-image", kacheln: true, re: /bild|foto|photo|picture|dcim|camera|kamera|screenshot|urlaub|album/i},
    videos: {n: "Videos und Filme", z: "folder-play", kacheln: true, re: /video|film|movie|serie|tv\b|aufnahme|clips?/i},
    musik: {n: "Musik und Hörbücher", z: "folder-music", re: /musik|music|audio|hörbuch|hoerbuch|podcast|sound/i},
    dokumente: {n: "Dokumente", z: "folder-text", re: /dokument|document|docs?\b|papier|rechnung|vertr|brief|unterlagen|scan/i},
    downloads: {n: "Downloads", z: "folder-download", re: /download/i},
    projekte: {n: "Projekte und Code", z: "folder-wrench", re: /projekt|project|code|src|source|git|repo|entwickl|firmware/i},
    arbeit: {n: "Arbeit", z: "folder-account", re: /arbeit|work|büro|buero|firma|kunde/i},
    sicherung: {n: "Sicherungen", z: "folder-clock", re: /backup|sicherung|snapshot/i},
    archiv: {n: "Archiv", z: "folder-zip", re: /archiv|archive|^alt$|^old$/i},
    programme: {n: "Programme", z: "folder-cog", re: /software|programm|install|setup|tools?\b|apps?\b/i},
    geteilt: {n: "Geteilt", z: "folder-network", re: /geteilt|shared?|austausch|public|öffentlich/i},
    zuhause: {n: "Zuhause", z: "folder-home", re: /home.?assistant|smart.?home|haus|zuhause/i},
    allgemein: {n: "Allgemein", z: "folder"}
};
function von(wahl, root, pfad, name) {
    const s = wahl[root + "|" + pfad];
    if (s && alle[s]) return s;
    for (const k in alle) if (alle[k].re && alle[k].re.test(name)) return k;
    return "allgemein";
}
