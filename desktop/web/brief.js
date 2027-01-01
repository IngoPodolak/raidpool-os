// Eine Unterhaltung für das Programm Mail (programme/qml/Mail.qml). Der Inhalt fremder Mails steckt in Rahmen ohne Skripte
const Z = {"bild":"M19,19H5V5H19M19,3H5A2,2 0 0,0 3,5V19A2,2 0 0,0 5,21H19A2,2 0 0,0 21,19V5A2,2 0 0,0 19,3M13.96,12.29L11.21,15.83L9.25,13.47L6.5,17H17.5L13.96,12.29Z","pdf":"M19 3H5C3.9 3 3 3.9 3 5V19C3 20.1 3.9 21 5 21H19C20.1 21 21 20.1 21 19V5C21 3.9 20.1 3 19 3M9.5 11.5C9.5 12.3 8.8 13 8 13H7V15H5.5V9H8C8.8 9 9.5 9.7 9.5 10.5V11.5M14.5 13.5C14.5 14.3 13.8 15 13 15H10.5V9H13C13.8 9 14.5 9.7 14.5 10.5V13.5M18.5 10.5H17V11.5H18.5V13H17V15H15.5V9H18.5V10.5M12 10.5H13V13.5H12V10.5M7 10.5H8V11.5H7V10.5Z","datei":"M16.5,6V17.5A4,4 0 0,1 12.5,21.5A4,4 0 0,1 8.5,17.5V5A2.5,2.5 0 0,1 11,2.5A2.5,2.5 0 0,1 13.5,5V15.5A1,1 0 0,1 12.5,16.5A1,1 0 0,1 11.5,15.5V6H10V15.5A2.5,2.5 0 0,0 12.5,18A2.5,2.5 0 0,0 15,15.5V5A4,4 0 0,0 11,1A4,4 0 0,0 7,5V17.5A5.5,5.5 0 0,0 12.5,23A5.5,5.5 0 0,0 18,17.5V6H16.5Z","laden":"M5,20H19V18H5M19,9H15V3H9V9H5L12,16L19,9Z","aus":"M22 20.7L3.3 2L2 3.3L3 4.3V19C3 20.1 3.9 21 5 21H19.7L20.7 22L22 20.7M5 19V6.3L12.6 13.9L11.1 15.8L9 13.1L6 17H15.7L17.7 19H5M8.8 5L6.8 3H19C20.1 3 21 3.9 21 5V17.2L19 15.2V5H8.8"};
const raus = (d) => window.webkit?.messageHandlers?.bild?.postMessage(JSON.stringify(d)), E = document.querySelector("main");
const el = (t, c, x) => { const e = document.createElement(t); if (c) e.className = c; if (x !== undefined) e.textContent = x; return e; };
const ic = (n) => { const s = document.createElementNS("http://www.w3.org/2000/svg", "svg"), p = document.createElementNS("http://www.w3.org/2000/svg", "path"); s.setAttribute("viewBox", "0 0 24 24"); p.setAttribute("d", Z[n]); s.append(p); return s; };
const knopf = (n, t, f) => { const b = el("button"); if (n) b.append(ic(n)); if (t) b.append(el("span", "", t)); b.onclick = f; return b; };
let T = null, ich = "", immer = false, offen = new Set(), bilder = new Set();
const hue = (s) => { let h = 0; for (const c of s || "") h = (h * 31 + c.charCodeAt(0)) % 360; return h; };
const wann = (t) => { const d = new Date(t * 1000), n = new Date(); return d.toDateString() === n.toDateString() ? d.toLocaleTimeString("de-DE", { hour: "2-digit", minute: "2-digit" }) : d.toLocaleString("de-DE", { day: "numeric", month: "short", ...(d.getFullYear() === n.getFullYear() ? {} : { year: "numeric" }), hour: "2-digit", minute: "2-digit" }); };
const namen = (l) => l.map(([n, a]) => (a.toLowerCase() === ich ? "mich" : n || a)).join(", ");
const gross = (n) => n > 1e6 ? (n / 1048576).toFixed(1).replace(".", ",") + " MB" : Math.max(1, Math.round(n / 1024)) + " KB";
/** Text mit anklickbaren Adressen */
const text = (e, t) => { let i = 0; for (const m of t.matchAll(/https?:\/\/[^\s<>"]+[^\s<>".,;:!?)]/g)) { e.append(t.slice(i, m.index)); const a = el("a", "", m[0]); a.href = m[0]; a.target = "_blank"; e.append(a); i = m.index + m[0].length; } e.append(t.slice(i)); };
/** Der Rahmen wird so hoch wie die Mail. */
const passe = (f) => { const go = () => { const d = f.contentDocument, h = d?.body ? Math.max(d.body.scrollHeight + 36, d.documentElement.offsetHeight) : 0; if (h > 40 && Math.abs(h - f.offsetHeight) > 1) f.style.height = Math.min(h, 60000) + "px"; if (d && d.documentElement.scrollWidth > f.clientWidth + 4) d.documentElement.style.overflowX = "auto"; };
  f.onload = () => { go(); for (const i of f.contentDocument?.images || []) i.addEventListener("load", go); for (const t of [200, 900, 2500]) setTimeout(go, t); let b = f.clientWidth; new ResizeObserver(() => { if (f.clientWidth !== b) { b = f.clientWidth; f.style.height = "60px"; go(); } }).observe(f.parentNode);
    f.contentDocument?.addEventListener("mousedown", () => raus({ hier: 1 })); }; };
const mail = (m, i, L) => { const auf = i === L.length - 1 || m.new || offen.has(m.id), a = el("article", auf ? "" : "zu"), h = el("header"), g = el("div"), n = m.from[0] || m.from[1];
  const k = el("i", "f", (n.replace(/^["' ]+/, "")[0] || "?").toUpperCase()); k.style.cssText = "--h:" + hue(m.from[1] || n) + ";font-style:normal"; a.dataset.id = m.id;
  g.append(el("b", "", n), el("small", auf ? "an" : "", auf ? m.from[1] + " an " + namen([...m.to, ...m.cc]) : (m.text || "").slice(0, 160))); const z = el("time", "", wann(m.at)); z.title = new Date(m.at * 1000).toLocaleString("de-DE"); h.append(k, g, z); a.append(h);
  h.onclick = () => { if (i === L.length - 1) return; auf ? offen.delete(m.id) : offen.add(m.id); m.new = false; zeig(); };
  if (!auf) return a;
  const zu = m.far && !immer && !bilder.has(m.id);
  if (zu) { const p = el("div", "h"); p.append(ic("aus"), el("span", "", "Bilder aus dem Internet sind ausgeblendet, sie verraten dem Absender, dass du liest."), knopf("", "Anzeigen", () => { bilder.add(m.id); zeig(); }), knopf("", "Immer", () => { immer = true; raus({ immer: 1 }); zeig(); })); a.append(p); }
  if (m.html) { const f = el("iframe"); f.setAttribute("sandbox", "allow-same-origin allow-popups allow-popups-to-escape-sandbox"); f.src = "/x/os/mit/mail/b?id=" + encodeURIComponent(m.id) + (m.far && !zu ? "&img=1" : ""); a.append(f); passe(f); } else { const t = el("div", "t"); text(t, m.text || ""); a.append(t); }
  if (m.files.length) { const d = el("div", "d"); for (const f of m.files) { const x = el("div"), q = { id: m.id, p: f.p, n: f.n, s: f.s, t: f.t }, l = knopf("laden", "", () => raus({ anhang: q, laden: true })); l.title = "Speichern"; x.append(knopf(/^image/.test(f.t) ? "bild" : /pdf/.test(f.t) ? "pdf" : "datei", f.n + ", " + gross(f.s), () => raus({ anhang: q })), l); d.append(x); } a.append(d); }
  return a; };
/** Nur was sich geändert hat, wird neu gebaut. Ein Rahmen, der stehen bleibt, lädt nicht noch einmal. */
const zeig = () => { const da = new Map([...E.children].map((e) => [e.dataset.id + e.dataset.k, e])), neu = (T?.list || []).map((m, i, L) => { const k = JSON.stringify([i === L.length - 1 || m.new || offen.has(m.id), !!(m.far && !immer && !bilder.has(m.id)), m.files.length, L.length]), alt = da.get(m.id + k); if (alt) return alt; const e = mail(m, i, L); e.dataset.k = k; return e; });
  if (neu.length !== E.children.length || neu.some((e, i) => E.children[i] !== e)) E.replaceChildren(...neu); };
const letzter = () => { const m = T?.list.at(-1); return !m ? "" : m.text || E.lastElementChild?.querySelector("iframe")?.contentDocument?.body?.innerText || ""; };
const auswahl = () => [getSelection(), ...[...E.querySelectorAll("iframe")].map((f) => f.contentDocument?.getSelection())].map((s) => String(s || "")).find(Boolean) || "";
window.rein = (d) => {
  if (d.ich !== undefined) ich = d.ich.toLowerCase();
  if (d.immer !== undefined) immer = d.immer;
  if (d.grund) document.documentElement.style.background = d.grund;
  if (d.akzent) document.documentElement.style.setProperty("--acc", d.akzent);
  if (d.t !== undefined) { const neu = T?.id !== d.t?.id; T = d.t; if (neu) { offen = new Set(); E.replaceChildren(); } zeig(); if (neu) { const e = E.children.length > 1 ? E.lastElementChild : null; e ? e.scrollIntoView() : scrollTo(0, 0); } }
  if (d.roll) scrollBy({ top: d.roll * innerHeight, behavior: "smooth" });
  if (d.antwort) raus({ antwort: d.antwort, text: letzter() });
  if (d.kopie) raus({ kopie: auswahl() });
};
addEventListener("mousedown", () => raus({ hier: 1 }));
raus({ da: 1 });
