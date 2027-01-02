.pragma library
// Zahlen und Zeiten in Worten, für alle Programme gleich
function gross(n) { if (!n) return "0 B"; const e = ["B", "KB", "MB", "GB", "TB", "PB"]; let i = 0; while (n >= 1000 && i < 5) { n /= 1000; i++; } return (n < 10 && i > 1 ? n.toFixed(1) : Math.round(n).toString()).replace(".", ",") + " " + e[i]; }
function prozent(n) { return (n > 0 && n < 9.95 ? n.toFixed(1).replace(".", ",") : Math.round(n)) + " %"; }
function vor(t) { const s = Date.now() / 1000 - t, f = (n, e, m) => "vor " + n + " " + (n === 1 ? e : m); return s < 90 ? "gerade eben" : s < 3600 ? f(Math.round(s / 60), "Minute", "Minuten") : s < 86400 ? f(Math.round(s / 3600), "Stunde", "Stunden") : s < 86400 * 45 ? f(Math.round(s / 86400), "Tag", "Tagen") : f(Math.round(s / 2629800), "Monat", "Monaten"); }
function wann(t) { return new Date(t * 1000).toLocaleString(Qt.locale("de_DE"), "ddd, d. MMM, HH:mm"); }
function sek(x) { return x ? new Date(x).getTime() / 1000 : 0; }
