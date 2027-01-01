// Nur das Videobild für das Programm YouTube (programme/qml/Tube.qml). Hier läuft der offizielle Player, bedient wird er vom Programm aus.
// Aufträge kommen über window.rein, Meldungen des Players gehen als JSON hinaus
const H = "https://www.youtube.com", F = document.getElementById("f"), raus = (d) => window.webkit?.messageHandlers?.bild?.postMessage(JSON.stringify(d));
let letzte = 0, offen = {}, zeit = 0;
let i = null, v = "", r = 0, frei = false, hoert = false, warte = 0;
const sag = (d) => i?.contentWindow?.postMessage(JSON.stringify({ id: 1, channel: "widget", ...d }), H);
const tu = (func, ...args) => sag({ event: "command", func, args });
/** Der Player darf höher sein als das Bild: Titel, Logo und „Weitere Videos“ hängen an seinen Rändern und liegen dann außerhalb. Das Bild selbst bleibt gleich groß.
    Bei Werbung, Rückfragen und Untertiteln ist immer der ganze Player zu sehen. */
const passe = () => { if (!i) return; const W = F.clientWidth, B = F.clientHeight; if (frei || !r || !W || !B) { i.style.cssText = ""; return; } const w = Math.min(W, B * r), h = w / r, E = Math.max(0, B - h) / 2 + Math.max(220, Math.round(h * .3)); i.style.cssText = `inset:auto;left:${Math.round((W - w) / 2)}px;top:${Math.round((B - h) / 2 - E)}px;width:${Math.ceil(w)}px;height:${Math.ceil(h) + 2 * E}px`; };
new ResizeObserver(passe).observe(F);
window.rein = (d) => {
  if (d.r !== undefined) { r = d.r; passe(); }
  if (d.frei !== undefined) { frei = d.frei; passe(); }
  if (d.ecke !== undefined) F.style.setProperty("--r", d.ecke + "px");
  if (d.halt) { i?.remove(); i = null; v = ""; }
  if (d.v) {
    clearTimeout(zeit); zeit = 0; offen = {}; schick.s = undefined;   // was das vorige Video noch zu sagen hatte, gilt nicht für dieses
    v = d.v; hoert = false; i?.remove(); i = document.createElement("iframe"); i.allow = "autoplay; encrypted-media; picture-in-picture; fullscreen"; i.allowFullscreen = true; i.referrerPolicy = "strict-origin-when-cross-origin";
    i.src = `${H}/embed/${encodeURIComponent(v)}?${new URLSearchParams({ ...(d.zahnrad ? {} : { controls: 0, disablekb: 1, fs: 0 }), iv_load_policy: 3, autoplay: 1, playsinline: 1, rel: 0, enablejsapi: 1, hl: "de", ...(d.cc ? { cc_load_policy: 1, cc_lang_pref: d.cc } : {}), ...(d.ab > 0 ? { start: Math.floor(d.ab) } : {}), ...(d.stumm ? { mute: 1 } : {}), origin: location.origin })}`;
    F.append(i); passe(); clearInterval(warte); let n = 0; const ich = i;   // der Player hört manchmal erst etwas später zu
    i.onload = () => { sag({ event: "listening" }); warte = setInterval(() => { if (ich !== i || hoert || ++n > 60) return clearInterval(warte); sag({ event: "listening" }); }, 300); };
  }
  for (const [f, ...a] of d.tu || []) tu(f, ...a);
};
const schick = () => { zeit = 0; letzte = Date.now(); raus({ v, ...offen }); offen = {}; };
addEventListener("message", (m) => { if (m.origin !== H || !i || m.source !== i.contentWindow || typeof m.data !== "string") return; let d; try { d = JSON.parse(m.data); } catch { return; }
  if (d.event === "onError") return raus({ v, fehler: d.info ?? 1 }); const n = d.info; if (!n || typeof n !== "object") return; if (!hoert) { hoert = true; tu("addEventListener", "onError"); }
  const o = {}; if (typeof n.playerState === "number") o.s = n.playerState; if (typeof n.currentTime === "number") o.t = n.currentTime; if (n.duration) o.d = n.duration; if (typeof n.videoLoadedFraction === "number") o.b = n.videoLoadedFraction; if (n.playbackQuality) o.q = n.playbackQuality; if (n.playbackRate) o.rate = n.playbackRate;
  if (n.videoData?.title) Object.assign(o, { titel: n.videoData.title, von: n.videoData.author, live: !!n.videoData.isLive }); const wichtig = "s" in o && o.s !== schick.s; if ("s" in o) schick.s = o.s; Object.assign(offen, o);
  if (wichtig || Date.now() - letzte > 220) { clearTimeout(zeit); schick(); } else if (!zeit) zeit = setTimeout(schick, 220); });
raus({ da: 1 });
