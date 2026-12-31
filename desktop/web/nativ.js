// Leiste und Status zeichnet GNOME selbst (extension/leiste.js). Von hier bekommt sie Symbole, Reihenfolge und Farben, und hierher
// kommen Klicks auf eigene Bereiche zurück. Programme, Fenster, Akku, Ton und Netz erledigt GNOME ohne diese Seite.
import { $, $$, set, bus, ic } from "./core.js";
import { keyOf, setLine, takeOut, canGo } from "./sortieren.js";
const D = $("#dock"), post = window.webkit?.messageHandlers?.fenster, B = 58, PAD = 24, TOP = 92;
const say = (d) => post?.postMessage(JSON.stringify({ token: window.__rp, iw: innerWidth, ...d }));
const col = (t) => t.match(/(?:rgba?|color|hsla?|oklab|oklch|lab|lch)\([^()]*\)|#[0-9a-f]{3,8}/gi) || [];
const pics = new Map(), sent = new Set(), waits = new Map();

// ---------- Symbol als Bild, genau wie das CSS es zeichnet, samt Glanz und Schatten
const shape = (g, x, y, s, r) => { g.beginPath(); g.roundRect(x, y, s, s, r); };
const slope = (g, x, y, s, c) => { const a = (150 * Math.PI) / 180, l = (Math.abs(Math.sin(a)) + Math.abs(Math.cos(a))) * s / 2, m = s / 2, q = g.createLinearGradient(x + m - Math.sin(a) * l, y + m + Math.cos(a) * l, x + m + Math.sin(a) * l, y + m - Math.cos(a) * l); c.forEach((v, i) => q.addColorStop(c.length > 1 ? i / (c.length - 1) : 0, v)); return q; };
const inner = (g, x, y, s, r, dy, blur, c, k) => { g.save(); shape(g, x, y, s, r); g.clip(); g.shadowColor = c; g.shadowBlur = blur * k; g.shadowOffsetY = dy * k; g.fillStyle = "#000"; g.beginPath(); g.rect(x - 60, y - 60, s + 120, s + 120); g.roundRect(x, y, s, s, r); g.fill("evenodd"); g.restore(); };
const glyph = (g, svg, x, y, s, c) => { const p = $("path", svg); if (!p?.getAttribute("d")) return false; const f = p.getAttribute("fill"); g.save(); g.translate(x, y); g.scale(s / 24, s / 24); g.fillStyle = f && f !== "currentColor" ? f : c; g.fill(new Path2D(p.getAttribute("d"))); g.restore(); return true; };
const load = (u) => { if (!waits.has(u)) waits.set(u, new Promise((yes, no) => { const i = new Image(); i.onload = () => yes(i); i.onerror = no; i.src = u; })); return waits.get(u); };
const paint = async (b, key, k) => { const i = $("i", b), c = document.createElement("canvas"), g = c.getContext("2d"); c.width = c.height = Math.round((B + 2 * PAD) * k); g.scale(k, k); g.imageSmoothingQuality = "high";
  const img = $("img.oi", b), own = $("i.oi", b), el = own || i, r = set.shape === "eckig" ? B * 0.31 : B / 2;
  if (img) { const u = img.getAttribute("src"), p = await load(u).catch(() => null); if (!p) return false; g.save(); g.shadowColor = "#0006"; g.shadowBlur = 14 * k; g.shadowOffsetY = 5 * k; g.fillStyle = "#222"; shape(g, PAD, PAD, B, r); g.fill(); g.restore(); g.save(); shape(g, PAD, PAD, B, r); g.clip(); g.drawImage(p, PAD, PAD, B, B); g.restore(); }
  else { const s = getComputedStyle(el), grad = col(s.backgroundImage), flat = s.backgroundColor, fill = grad.length ? slope(g, PAD, PAD, B, grad) : flat;
    if (grad.length || !/, 0\)$|transparent/.test(flat)) { g.save(); g.shadowColor = "#0000004d"; g.shadowBlur = 16 * k; g.shadowOffsetY = 6 * k; g.fillStyle = fill; shape(g, PAD, PAD, B, r); g.fill(); g.restore(); if (grad.length) { inner(g, PAD, PAD, B, r, -7, 14, "#0000002b", k); inner(g, PAD, PAD, B, r, 1.5, 0, "#ffffff66", k); } }
    const us = $$("u", i); if (us.length) { const z = B * 0.7, gap = B * 0.09, q = (z - gap) / 2, o = PAD + B * 0.15, top = PAD + (B - (us.length > 2 ? z : q)) / 2; let ok = true; us.forEach((u, n) => { const x = o + (n % 2) * (q + gap), y = top + (n >> 1) * (q + gap); g.fillStyle = slope(g, x, y, q, col(getComputedStyle(u).backgroundImage)); shape(g, x, y, q, set.shape === "eckig" ? q * 0.32 : q / 2); g.fill(); ok = glyph(g, u, x + q * 0.17, y + q * 0.17, q * 0.66, "#fff") && ok; }); if (!ok) return false; }
    else { const z = B * (own ? 0.54 : 0.52); if (!glyph(g, el, PAD + (B - z) / 2, PAD + (B - z) / 2, z, s.color)) return false; } }
  pics.set(key, c.toDataURL("image/png").split(",")[1]); return true; };

// ---------- Inhalt der Leiste
const NAMES = ["wifi", "wifi-off", "ethernet", "volume-high", "volume-off", "battery", "battery-alert", "battery-charging", "download", "update", ...[10, 20, 30, 40, 50, 60, 70, 80, 90].map((n) => "battery-" + n)];
/** Kleine Zeichen für den Status, in der Farbe der Schrift. */
const glyphs = (fresh, k) => { const o = {}, ink = getComputedStyle(document.body).color; for (const n of NAMES) { const d = /\bd="([^"]+)"/.exec(ic(n))?.[1]; if (!d) continue; const c = n === "download" ? "#5aa2ff" : n === "update" ? "#ffa64d" : ink, h = ["g", n, c, k.toFixed(2)].join(); if (!pics.has(h)) { const e = document.createElement("canvas"), g = e.getContext("2d"); e.width = e.height = Math.round(21 * k); g.scale(e.width / 24, e.width / 24); g.fillStyle = c; g.fill(new Path2D(d)); pics.set(h, e.toDataURL("image/png").split(",")[1]); } if (!sent.has(h)) fresh[h] = pics.get(h); o[n] = h; } return o; };
const rgba = (v) => { const e = document.createElement("i"); e.style.cssText = `display:none;color:${v}`; document.body.append(e); const c = getComputedStyle(e).color; e.remove(); const a = +(/[,/]\s*([\d.]+)\)$/.exec(/rgba|\//.test(c) ? c : "")?.[1] ?? 1), n = c.match(/[\d.]+/g).map(Number); return [n[0], n[1], n[2], a]; };
let was = "", busy = false, again = false, ctx; const send = async () => { if (!post) return; if (busy) { again = true; return; } busy = true; try {
  const H = document.documentElement, k = Math.max(1, devicePixelRatio) * (TOP / B), l = [], fresh = {};
  for (const b of [...D.children].filter((e) => e.getClientRects().length).sort((x, y) => x.style.order - y.style.order)) {
    if (b.tagName === "HR") { l.push({ hr: 1 }); continue; } if (!b.matches(".di")) continue; const key = keyOf(b) || b.dataset.a || "", i = $("i", b); if (!i) { l.push({ k: key, gap: 1 }); continue; }
    const id = [set.design, set.shape, k.toFixed(2), b.getAttribute("style")?.replace(/(translate|order|--[sg]):[^;]*;?/g, "").replace(/\s+/g, ""), i.innerHTML.length > 3000 ? i.innerHTML.length + i.innerHTML.slice(-900, -500) + i.innerHTML.slice(2000, 2400) : i.innerHTML].join("|"), h = [...id].reduce((n, c) => (Math.imul(n, 31) + c.charCodeAt(0)) | 0, 7).toString(36) + id.length;
    if (!pics.has(h) && !(await paint(b, h, k))) setTimeout(soon, 600); if (pics.has(h) && !sent.has(h)) fresh[h] = pics.get(h);
    const bd = $(".bdg", b), app = b.dataset.app || ""; l.push({ k: key, t: $("em", b)?.textContent || "", p: h, app: app.startsWith("vm:") || /^w\d+$/.test(app) ? "" : app, own: app ? 0 : 1, act: b.classList.contains("act") ? 1 : 0, open: b.classList.contains("open") || b.dataset.on ? 1 : 0, o: +getComputedStyle(b).opacity || 1, n: bd?.textContent || "", fix: key === "home" || !key ? 1 : 0, go: canGo(key) ? 1 : 0 }); }
  if (!l.length) return; const plain = ["dark", "light", "oled", "mirror"].includes(set.design), hell = ["frosted_light", "light"].includes(set.design), hide = document.body.matches(".locked") || !$("#login")?.hidden || matchMedia("(max-width:860px)").matches;
  const look = { tint: set.design === "dark" ? [38, 39, 44, 1] : set.design === "oled" ? [17, 18, 22, 1] : rgba(plain ? "var(--t)" : "var(--it)"), blur: plain ? 0 : set.blur, ink: rgba("var(--ink)"), soft: rgba("var(--m)"), rim: hell ? 0.56 : 0.122, edge: hell ? 0 : 0.22, square: set.shape === "eckig" ? 1 : 0, still: H.classList.contains("still") ? 1 : 0, top: TOP / B, pad: PAD };
  const s = ctx.state(), d = { l, look, hide, glyphs: glyphs(fresh, Math.max(1, devicePixelRatio)), extra: { load: s.loads?.some((x) => x.state === "run") ? 1 : 0, updates: s.updates ? 1 : 0 } }, t = JSON.stringify(d); if (t === was) return; was = t; for (const h of Object.keys(fresh)) sent.add(h); say({ dock: { ...d, pics: fresh } });
  } finally { busy = false; if (again) { again = false; soon(); } } };
let due = 0; const soon = () => { clearTimeout(due); due = setTimeout(send, 40); };

// ---------- Aufträge der Leiste
const find = (k) => $$(".di", D).find((b) => keyOf(b) === k && b.getClientRects().length);
const touch = (el) => { for (const t of ["pointerdown", "pointerup"]) el.dispatchEvent(new PointerEvent(t, { bubbles: true, cancelable: true, button: 0, pointerType: "mouse" })); };
const hear = (d) => { if (d.do === "here") { sent.clear(); was = ""; document.body.classList.add("nativ"); return soon(); } if (d.do === "gone") return document.body.classList.remove("nativ");
  if (d.do === "status") { const o = $("#oss"); touch(o); return o.click(); } if (d.do === "order") return setLine(d.l); if (d.do === "out") return takeOut(d.key); if (d.do === "close") return touch($("#home"));
  const b = find(d.key); if (!b) return; touch(b); if (d.do === "click") b.click(); if (d.do === "menu") { const r = b.getBoundingClientRect(); b.dispatchEvent(new MouseEvent("contextmenu", { bubbles: true, cancelable: true, button: 2, clientX: r.left + r.width / 2 - 20, clientY: r.top })); } };
export const nativ = (o) => { ctx = o; if (!post) return; const old = window.rpWin; let t; window.rpWin = (d) => { if (d.k === "dock") return hear(d); old?.(d); if (d.k === "list") { clearTimeout(t); t = setTimeout(() => o.fresh().catch(() => {}), 60); } };
  new MutationObserver(soon).observe(D, { childList: true, subtree: true, characterData: true, attributes: true, attributeFilter: ["class", "src", "data-on", "d"] }); new MutationObserver(soon).observe(document.body, { attributes: true, attributeFilter: ["class"] });
  bus.addEventListener("set", soon); addEventListener("farbe", soon); addEventListener("resize", soon); setInterval(send, 2500); say({ dock: { hello: 1 } }); addEventListener("load", () => say({ dock: { hello: 1 } })); };
