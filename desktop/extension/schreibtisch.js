// Uhr, Datum, Suche und Hinweise auf dem Schreibtisch, gezeichnet von GNOME. Sie liegen direkt über der Startseite und unter allen Fenstern.
// Wo etwas steht und was die Hinweise sagen, kommt von der Startseite (web/nativ.js). Fehlt sie noch, gilt der letzte Stand.
import Cairo from "cairo";
import Clutter from "gi://Clutter";
import GLib from "gi://GLib";
import Pango from "gi://Pango";
import PangoCairo from "gi://PangoCairo";
import St from "gi://St";
import * as Main from "resource:///org/gnome/shell/ui/main.js";
import {Glas, shadow} from "./glas.js";
import {Tafel} from "./tafel.js";

const C = Clutter.ActorAlign.CENTER;
const css = (c, a = 1) => `rgba(${Math.round(c[0])},${Math.round(c[1])},${Math.round(c[2])},${(c[3] ?? 1) * a})`;

export class Schreibtisch {
    constructor(shell) {
        this._shell = shell;
        this._ids = [];
        this._chips = [];
        this.layer = new St.Widget({reactive: false, opacity: 0, visible: false, name: "raidpool-schreibtisch"});
        this._uhr = new St.DrawingArea({reactive: false});
        this._uhr.connect("repaint", a => this._safe(() => this._zeichne(a)));
        this._datum = new St.Label({reactive: false});
        this._feld = new St.Button({reactive: true, track_hover: true, can_focus: false, accessible_name: "Suchen"});
        this._schatten = new St.Widget({reactive: false});
        this._glas = new Glas(true);
        this._feld.connect("clicked", () => this._safe(() => this.suche()));
        for (const a of [this._uhr, this._datum, this._schatten, this._glas, this._feld])
            this.layer.add_child(a);
        global.window_group.add_child(this.layer);
        this._on(global.display, "restacked", () => this.ordne());
        this._tick = GLib.timeout_add_seconds(GLib.PRIORITY_DEFAULT, 1, () => {
            this._safe(() => this._zeit());
            return GLib.SOURCE_CONTINUE;
        });
    }

    destroy() {
        this._tot = true;
        GLib.source_remove(this._tick);
        for (const [o, id] of this._ids)
            o.disconnect(id);
        this.layer.destroy();
    }

    _safe(f) {
        if (this._tot)
            return;
        try {
            f();
        } catch (e) {   // dann zeigt die Startseite wieder ihre eigene Fassung
            logError(e, "Schreibtisch");
            this._shell.tischWeg();
        }
    }

    _on(o, s, f) {
        this._ids.push([o, o.connect(s, (...a) => this._safe(() => f(...a)))]);
    }

    /** Über die Startseite, unter alles andere. GNOME sortiert seine Fenster neu, danach muss der Platz wieder stimmen. */
    ordne() {
        const g = global.window_group, s = this._shell.startActor(), l = g.get_children();
        const unten = s?.get_parent() === g ? s : l.find(a => a === Main.layoutManager._backgroundGroup);
        if (!unten) {
            g.set_child_below_sibling(this.layer, null);
            return;
        }
        if (l[l.indexOf(unten) + 1] !== this.layer)
            g.set_child_above_sibling(this.layer, unten);
    }

    nimm(d, pics) {
        this._safe(() => {
            this._d = d.an ? d : {...this._d, an: 0};
            this._pics = pics;
            this.lege();
        });
    }

    get da() {
        return !!this._d?.an && !this._d.weg && !this._shell.verdeckt;
    }

    zeige() {
        const an = this.da;
        if (an === this._an)
            return;
        this._an = an;
        const l = this.layer, sanft = !this._L?.still;
        l.remove_all_transitions();
        if (an) {   // aus dem Nichts: erst durchsichtig und eine Spur kleiner, dann weich an seinen Platz
            l.visible = true;
            const [x, y] = this._mitte ?? [.5, .4];
            l.set_pivot_point(x, y);
            if (l.opacity < 20 && sanft)
                l.set({scale_x: .965, scale_y: .965});
        }
        const ruhe = an && this._ruhe ? this._ruhe : 0;
        this._ruhe = 0;
        l.ease({opacity: an ? 255 : 0, scale_x: 1, scale_y: 1, delay: sanft ? ruhe : 0, duration: !sanft ? 0 : an ? 620 : 170, mode: an ? Clutter.AnimationMode.EASE_OUT_CUBIC : Clutter.AnimationMode.EASE_OUT_QUAD, onComplete: () => {
            l.visible = an;
        }});
    }

    lege() {
        const d = this._d, m = Main.layoutManager.primaryMonitor, L = this._shell.look, k = this._k = this._shell.massstab;
        if (!d?.uhr || !m || !L)
            return this.zeige();
        this._L = L;
        // Liegt ein Fenster daneben, weicht alles weich aus und wird schmaler. Ändert sich an den Stellen nichts, passiert auch nichts
        const ort = JSON.stringify([d.uhr, d.ug, d.datum, d.feld].flat().map(v => Math.round(v))), alt = this._steht && {...this._steht, feld: this._steht.feld && this._liegt || this._steht.feld};
        const gleiten = this._an && alt && this._ort !== ort && !L.still && this.da && this.layer.opacity > 200;
        this._ort = ort;
        this._steht = {uhr: d.uhr, ug: d.ug, datum: d.datum, dg: d.dg, feld: d.feld};
        const setze = (a, x, y, w, h) => {
            a.set({x: Math.round(m.x + x * k), y: Math.round(m.y + y * k)});
            if (w)
                a.set_size(Math.round(w * k), Math.round(h * k));
        };
        this._mitte = [(m.x + (d.uhr[0] + d.uhr[2] / 2) * k) / global.stage.width, (m.y + (d.uhr[1] + d.uhr[3]) * k) / global.stage.height];
        this.layer.set_size(global.stage.width, global.stage.height);
        const [x, y, w, h] = d.uhr, rand = 40;   // Rand für den weichen Schatten
        setze(this._uhr, x - rand, y - rand, w + 2 * rand, h + 2 * rand);
        this._uhr.queue_repaint();
        this._datum.style = `font-family: Roboto, sans-serif; font-size: ${d.dg * k}px; font-weight: 500; color: ${css(L.ink)};${d.hell ? "" : ` text-shadow: 0 ${k}px ${8 * k}px rgba(0,0,0,.45);`}`;
        this._text = null;
        this._zeit();
        if (d.feld) {
            this._inhalt(d, k, L);
            this._lauf?.stop();
            this._lauf = null;
            if (!gleiten || !alt.feld)
                this._lege(d.feld);
        }
        for (const c of this._chips.splice(0))
            c.destroy();
        const reihen = new Map();
        for (const c of d.chips ?? []) {
            const ch = c.r[3], b = new St.Button({reactive: !!c.go, track_hover: true, accessible_name: c.t, height: Math.round(ch * k)});
            const r = new St.BoxLayout({style: `spacing: ${8 * k}px;`, x_align: C, y_align: C}), bild = this._pics?.(c.p);
            b.style = `background-color: ${css(c.bg)}; border-radius: ${ch * k / 2}px; padding: 0 ${15 * k}px;`;
            if (bild)
                r.add_child(new St.Widget({content: bild, width: 19 * k, height: 19 * k, y_align: C}));
            const t = new St.Label({text: c.t, y_align: C, style: `font-family: Roboto, sans-serif; font-size: ${14 * k}px; font-weight: 600; color: ${css(c.ink)};`});
            t.clutter_text.ellipsize = Pango.EllipsizeMode.NONE;
            r.add_child(t);
            b.set_child(r);
            b.connect("clicked", () => this._shell.tell({k: "dock", do: "hinweis", i: c.i}));
            b.connect("notify::hover", () => this._such || b.ease({opacity: b.hover ? 235 : 255, duration: 100}));
            b.opacity = this._such ? 0 : 255;
            this.layer.add_child(b);
            this._chips.push(b);
            const y = Math.round(c.r[1]);
            reihen.set(y, [...reihen.get(y) ?? [], [b, c.r]]);
        }
        for (const [y, l] of reihen) {   // jede Reihe so breit, wie ihre Schrift es braucht, und mittig wie auf der Startseite
            const w = l.map(([b]) => {
                b.ensure_style();
                return Math.ceil(b.get_preferred_width(-1)[1]) + 1;
            }), lu = 9 * k, voll = w.reduce((a, b) => a + b, 0) + lu * (l.length - 1), mitte = m.x + (l[0][1][0] + l.at(-1)[1][0] + l.at(-1)[1][2]) / 2 * k;
            let x = Math.round(mitte - voll / 2);
            l.forEach(([b], i) => {
                b.set({x, y: Math.round(m.y + y * k), width: w[i]});
                x += w[i] + lu;
            });
        }
        if (gleiten)
            this._gleite(alt, d);
        this.ordne();
        this.zeige();
    }

    /** Was im Suchfeld steht. */
    _inhalt(d, k, L) {
        const H = Math.round(d.feld[3] * k);
        this._feld.visible = true;
        this._feld.style = `padding: 0 ${14 * k}px 0 ${22 * k}px; border-radius: ${H / 2}px;`;
        const r = new St.BoxLayout({style: `spacing: ${14 * k}px;`, x_expand: true}), t = new St.Label({text: d.hint ?? "", y_align: C, x_expand: true, style: `font-family: Roboto, sans-serif; font-size: ${18 * k}px; color: ${css(L.soft)};`});
        t.clutter_text.ellipsize = Pango.EllipsizeMode.END;
        const lupe = this._shell.glyph?.("magnify", 24);
        if (lupe)
            r.add_child(lupe);
        r.add_child(t);
        r.add_child(new St.Label({text: "Strg K", y_align: C, style: `font-family: Roboto, sans-serif; font-size: ${13 * k}px; font-weight: 600; color: ${css(L.ink)}; background-color: ${css(L.b)}; padding: ${7 * k}px ${13 * k}px; border-radius: ${17 * k}px;`}));
        this._feld.set_child(r);
        r.x_align = Clutter.ActorAlign.FILL;
    }

    /** Feld mit Glas und Schatten an eine Stelle legen. */
    _lege([fx, fy, fw, fh]) {
        this._liegt = [fx, fy, fw, fh];
        const m = Main.layoutManager.primaryMonitor, k = this._k, L = this._L, X = Math.round(m.x + fx * k), Y = Math.round(m.y + fy * k), W = Math.round(fw * k), H = Math.round(fh * k), s = this._shell.startActor()?.get_first_child();
        this._feld.set({x: X, y: Y, width: W, height: H});
        shadow(this._schatten, X, Y, W, H, H / 2, 8 * k, 30 * k, .25);
        this._glas.set_position(X, Y);
        this._glas.lay(X, Y, W, H, {...L, tint: L.tint}, k);
        const [sx, sy] = s?.get_transformed_position() ?? [0, 0];
        this._glas.scene(s ? [[s, sx, sy]] : [[Main.layoutManager._backgroundGroup, 0, 0]], X, Y);
        this._glas.form([0, 0, W, H], H / 2);
    }

    /** Von der alten Stelle an die neue: Uhr, Datum und Hinweise wandern als Ganzes, das Feld ändert dabei wirklich seine Breite. */
    _gleite(alt, d) {
        const k = this._k, mitte = r => [r[0] + r[2] / 2, r[1] + r[3] / 2], dauer = 420, mode = Clutter.AnimationMode.EASE_OUT_CUBIC;
        const zieh = (a, von, nach, z = 1) => {
            const [ax, ay] = mitte(von), [bx, by] = mitte(nach);
            a.remove_all_transitions();
            a.set_pivot_point(.5, .5);
            a.set({translation_x: (ax - bx) * k, translation_y: (ay - by) * k, scale_x: z, scale_y: z});
            a.ease({translation_x: 0, translation_y: 0, scale_x: 1, scale_y: 1, duration: dauer, mode});
        };
        zieh(this._uhr, alt.uhr, d.uhr, alt.ug / d.ug);
        if (alt.datum && d.datum)
            zieh(this._datum, alt.datum, d.datum);
        if (!alt.feld || !d.feld)
            return;
        for (const c of this._chips)
            zieh(c, alt.feld, d.feld);
        const t = this._lauf = new Clutter.Timeline({actor: this.layer, duration: dauer});
        t.connect("new-frame", () => this._safe(() => {
            const v = 1 - (1 - t.get_progress()) ** 3;
            this._lege(d.feld.map((n, i) => alt.feld[i] + (n - alt.feld[i]) * v));
        }));
        t.connect("completed", () => this._safe(() => {
            this._lauf = null;
            this._lege(d.feld);
        }));
        this._lege(alt.feld);
        t.start();
    }

    _zeit() {
        const d = GLib.DateTime.new_now_local(), jetzt = d.format("%H:%M"), D = new Date();
        if (jetzt !== this._jetzt) {
            this._jetzt = jetzt;
            this._uhr.queue_repaint();
        }
        const tag = D.toLocaleDateString("de-DE", {weekday: "long", day: "numeric", month: "long"});
        if (tag === this._text || !this._d?.datum)
            return;
        this._text = tag;
        const m = Main.layoutManager.primaryMonitor, k = this._k ?? 1, [x, y, w, h] = this._d.datum;
        this._datum.set_size(-1, -1);   // sonst meldet GNOME die zuletzt gesetzte Breite zurück, und ein längerer Tag wird abgeschnitten
        this._datum.text = tag;
        this._datum.ensure_style();
        const [, b] = this._datum.get_preferred_width(-1), [, H] = this._datum.get_preferred_height(-1);
        this._datum.set({x: Math.round(m.x + (x + w / 2) * k - b / 2), y: Math.round(m.y + (y + h / 2) * k - H / 2), width: Math.ceil(b), height: Math.ceil(H)});
    }

    _zeichne(a) {
        const d = this._d, c = a.get_context(), [W, H] = a.get_surface_size();
        try {
            if (!d?.ug || !a.width)
                return;
            const q = W / a.width, g = d.ug * (this._k ?? 1) * q, l = PangoCairo.create_layout(c), f = Pango.FontDescription.from_string("Roboto, sans-serif");
            f.set_weight(d.uw || 600);
            f.set_absolute_size(g * Pango.SCALE);
            l.set_font_description(f);
            l.set_text(this._jetzt ?? "", -1);
            const t = Pango.AttrList.new();
            t.insert(Pango.attr_letter_spacing_new(Math.round(-.05 * g * Pango.SCALE)));
            l.set_attributes(t);
            const [, r] = l.get_pixel_extents(), x = (W - r.width) / 2 - r.x + .025 * g, y = (H - r.height) / 2 - r.y, ink = this._L?.ink ?? [255, 255, 255, 1];
            c.setLineJoin(1);
            if (!d.hell) {
                for (const b of [34, 26, 18, 11, 5]) {
                    c.moveTo(x, y + 6 * q * this._k);
                    PangoCairo.layout_path(c, l);
                    c.setLineWidth(b * q * this._k);
                    c.setSourceRGBA(0, 0, 0, .028);
                    c.stroke();
                }
            }
            c.moveTo(x, y);
            PangoCairo.layout_path(c, l);
            const v = new Cairo.LinearGradient(0, (H - g) / 2, 0, (H + g) / 2), n = ink.slice(0, 3).map(z => z / 255);
            v.addColorStopRGBA(0, ...n, 1);
            v.addColorStopRGBA(1, ...n, .72);
            c.setSource(v);
            c.fill();
        } finally {
            c.$dispose();
        }
    }

    /** Die offene Suche liegt genau auf dem Feld. Uhr und Datum bleiben stehen, nur die Hinweise darunter machen Platz. */
    offen(an) {
        this._such = an;
        for (const c of this._chips)
            c.ease({opacity: an ? 0 : 255, delay: an ? 0 : 120, duration: this._L?.still ? 0 : an ? 120 : 260, mode: Clutter.AnimationMode.EASE_OUT_QUAD});
        if (an)
            this._teile(0);
    }

    fertig() {
        this._teile(255);
    }

    _teile(o) {
        for (const a of [this._feld, this._glas, this._schatten])
            a.opacity = o;
    }

    suche() {
        this._shell.sucheAuf(this._feld);
    }
}

/** Die Suche, aufgeklappt. Gesucht wird in der Startseite, hier stehen Feld und Treffer. */
export class Suche extends Tafel {
    constructor(dock, source) {
        super(dock);
        this.source = source;
        this._n = 0;
        this._alt = new Map();
    }

    /** Immer an derselben Stelle und gleich breit wie das Feld auf dem Schreibtisch. Nach unten klappen die Treffer aus, sonst bewegt sich nichts. */
    at() {
        const s = this.s, m = this.monitor;
        if (!this._ort) {
            if (this.source) {
                const q = this.from();
                this._ort = {x: Math.round(q.x), y: Math.round(q.y), w: Math.round(q.w), H: Math.round(q.h)};
            } else {   // Fenster verdecken den Schreibtisch
                const w = Math.round(Math.min(720 * s, m.width - 24 * s));
                this._ort = {x: Math.round((m.width - w) / 2), y: Math.round(m.height * .2), w, H: Math.round(68 * s)};
            }
        }
        const {x, y, w, H} = this._ort;
        return {x, y, w, h: H + Math.round(this._hoch ?? 0)};
    }

    /** Platz unter dem Feld: bis über die Leiste, oder bis ganz unten. */
    _platz(ganz) {
        const {y, H} = this._ort;
        return this.monitor.height - y - H - (ganz ? 20 : 126) * this.s;
    }

    fit() {
        const {x, y, w, h} = this.at(), r = Math.min(this._ort.H / 2, 34 * this.s), m = this.monitor, v = Math.min(1, (this._hoch ?? 0) / (80 * this.s));
        this._p.set({x, y, width: w, height: h});
        this.box.set({x: 0, y: 0, width: w, height: h});
        shadow(this._shade, 0, 0, w, h, r, (8 + 14 * v) * this.s, (30 + 30 * v) * this.s, .25 + .2 * v);
        const a = this.L.tint, b = this.L.wt;
        this._glass.lay(m.x + x, m.y + y, w, h, {...this.L, tint: a.map((c, i) => c + (b[i] - c) * v)}, this.s);
        this._glass.form([0, 0, w, h], r);
    }

    move(back, end) {
        const tisch = this.d.shell.tisch, still = this.L.still, mode = Clutter.AnimationMode.EASE_OUT_QUAD;
        if (!back) {
            if (!this.source && !still) {
                this._p.opacity = 0;
                this._p.ease({opacity: 255, duration: 160, mode});
            }
            return this._kurz.ease({opacity: 0, duration: still ? 0 : 120, mode});
        }
        this._still = true;
        this._e.text = "";
        this._sicht.remove_all_transitions();
        this._sicht.ease({opacity: 0, duration: 90, mode});
        this._kurz.ease({opacity: 255, duration: 200, mode});
        if (!this.source)
            return void this._p.ease({opacity: 0, duration: still ? 0 : 140, mode, onStopped: () => end?.()});
        this._wachse(0, 210, () => {
            tisch?.fertig();
            end?.();
        });
    }

    fill() {
        const s = this.s, L = this.L, e = this._e = new St.Entry({hint_text: this.d.shell.suchtext ?? "Suchen", can_focus: true, x_expand: true, height: this.at().h, style: `${this.font(18)} background-color: transparent; border: none; box-shadow: none; padding: 0 ${22 * s}px; selection-background-color: ${css(L.acc)}; caret-color: ${css(L.ink)};`});
        const lupe = new St.Widget({width: 36 * s - 6, height: 24 * s});   // die Schrift beginnt genau dort, wo sie auch im Feld steht
        lupe.add_child(this.d.glyph("magnify", 24));
        e.primary_icon = lupe;
        e.clutter_text.connect("text-changed", () => this.d._safe(() => this._tipp()));
        e.clutter_text.connect("key-press-event", (_a, ev) => this._taste(ev));
        this.box.add_child(e);
        this._linie = new St.Widget({height: Math.max(1, Math.round(s)), visible: false, style: `background-color: ${css(L.ink, .15)}; margin: 0 ${14 * s}px;`});
        this.box.add_child(this._linie);
        this._sicht = new St.ScrollView({y_expand: true, hscrollbar_policy: St.PolicyType.NEVER, vscrollbar_policy: St.PolicyType.EXTERNAL, overlay_scrollbars: true, style: `border: none; -st-vfade-offset: ${26 * s}px;`});
        this._alle = new St.BoxLayout({vertical: true, style: `padding: ${4 * s}px ${20 * s}px ${14 * s}px ${20 * s}px;`});
        this._sicht.set_child ? this._sicht.set_child(this._alle) : this._sicht.add_child(this._alle);
        this.box.add_child(this._sicht);
        this.box.clip_to_allocation = true;
        this._sicht.opacity = 0;
        this._sicht.add_style_class_name("vfade");
        const k = this._kurz = new St.Label({text: "Strg K", style: `font-family: Roboto, sans-serif; font-size: ${13 * s}px; font-weight: 600; color: ${css(L.ink)}; background-color: ${css(L.b)}; padding: ${7 * s}px ${13 * s}px; border-radius: ${17 * s}px;`});
        this._p.add_child(k);
        k.ensure_style();
        const [, kw] = k.get_preferred_width(-1), [, kh] = k.get_preferred_height(-1), o = this._ort;
        k.set({x: Math.round(o.w - 14 * s - kw), y: Math.round((o.H - kh) / 2), opacity: this.source ? 255 : 0});
    }

    shown() {
        global.stage.set_key_focus(this._e.clutter_text);
        this._sage("suche", {n: this._n});
    }

    _sage(was, mehr = {}) {
        this.d.tell({do: was, ...mehr});
    }

    _tipp() {
        if (this._still)
            return;
        this._eigen = this._e.text;
        this._sage("text", {t: this._eigen, n: ++this._n});
    }

    _taste(ev) {
        const k = ev.get_key_symbol(), z = ev.get_state(), um = !!(z & Clutter.ModifierType.SHIFT_MASK), strg = !!(z & Clutter.ModifierType.CONTROL_MASK), t = this._e.clutter_text;
        const wie = {[Clutter.KEY_Up]: "ArrowUp", [Clutter.KEY_Down]: "ArrowDown", [Clutter.KEY_Return]: "Enter", [Clutter.KEY_KP_Enter]: "Enter", [Clutter.KEY_Tab]: "Tab"}[k] ?? (k === Clutter.KEY_Delete && um ? "Delete" : k === Clutter.KEY_Right && this._rest ? "ArrowRight" : "");
        if (k === Clutter.KEY_Escape) {
            this.close();
            return Clutter.EVENT_STOP;
        }
        if (!wie)
            return Clutter.EVENT_PROPAGATE;
        if (wie === "Tab" || wie === "ArrowRight") {
            if (!this._rest)
                return Clutter.EVENT_STOP;
            t.set_selection(-1, -1);
            this._rest = false;
        }
        this._sage("taste", {key: wie, um, strg});
        return Clutter.EVENT_STOP;
    }

    /** Antwort der Startseite. */
    nimm(d) {
        if (d.zu)
            return this.close();
        if (d.n !== this._n || !d.l)
            return;
        // Adresse zu Ende geschrieben: Der ergänzte Teil ist markiert, weitertippen ersetzt ihn
        const mein = this._eigen ?? "";
        this._rest = d.b > d.a && d.v !== mein && d.v.startsWith(mein);
        if (this._rest && this._e.text !== d.v) {
            this._still = true;
            this._e.text = d.v;
            this._still = false;
            this._e.clutter_text.set_selection(d.a, d.b);
        }
        this._zeige(d.l);
    }

    _zeige(l) {
        const s = this.s, L = this.L, w = this._ort.w - 40 * s, alle = this._alle;
        // Kurze Namen ohne zweite Zeile, etwa „Schnell öffnen“, stehen zu viert nebeneinander, dann passt alles über die Leiste
        const paare = l.filter(e => e.two && !e.foto), n = paare.length > 6 && paare.length === l.filter(e => !e.h).length && paare.every(e => !e.s && e.t.length < 16) ? 4 : 2, lu = (n > 2 ? 6 : 18) * s, halb = Math.floor((w - (n - 1) * lu) / n);
        this._eng = n > 2;
        const alt = this._alt, neu = this._alt = new Map();   // was schon da steht, bleibt: Mit jeder Quelle kommt die ganze Liste noch einmal
        for (const c of alt.values())
            c.get_parent()?.remove_child(c);
        alle.destroy_all_children();
        const hole = (e, breit, mach) => {
            const k = JSON.stringify([e.t, e.s, e.p, e.pk, e.x, e.foto, breit, this._eng]), da = alt.get(k), a = da && !neu.has(k) ? da : mach();
            alt.delete(k);
            a._e = e;
            neu.set(neu.has(k) ? k + neu.size : k, a);
            return a;
        };
        let zeile = null, fotos = null, wahl = null;
        for (const e of l) {
            if (e.h) {
                zeile = fotos = null;
                const t = this.text(e.h, 14, 500, L.soft);
                t.style += ` margin: ${10 * s}px ${8 * s}px ${4 * s}px ${8 * s}px;`;
                alle.add_child(t);
                continue;
            }
            if (e.foto) {
                if (!fotos || fotos.get_n_children() > 7)
                    alle.add_child(fotos = new St.BoxLayout({style: `spacing: ${8 * s}px; margin: ${4 * s}px;`}));
                const g = Math.floor((w - 64 * s) / 8), b = hole(e, g, () => this._foto(e, g));
                fotos.add_child(b);
                wahl = e.pk ? b : wahl;
                continue;
            }
            const breit = e.two ? halb : Math.floor(w), b = hole(e, breit, () => this._treff(e, breit));
            if (e.pk)
                wahl = b;
            fotos = null;
            if (e.two) {
                if (!zeile || zeile.get_n_children() >= n)
                    alle.add_child(zeile = new St.BoxLayout({style: `spacing: ${lu}px;`}));
                zeile.add_child(b);
            } else {
                zeile = null;
                alle.add_child(b);
            }
        }
        for (const c of alt.values())
            c.destroy();
        this._linie.visible = l.length > 0;
        if (l.length && this._sicht.opacity < 255 && !this._gone)
            this._sicht.ease({opacity: 255, duration: 240, mode: Clutter.AnimationMode.EASE_OUT_QUAD});
        const [, h] = alle.get_preferred_height(this._ort.w), soll = l.length ? h + 2 * s : 0;
        if (soll > this._platz(false) && !this._weit) {   // viele Treffer: Die Leiste macht so lange Platz
            this._weit = true;
            this.d.weiche(true);
        }
        this._wachse(Math.min(soll, this._platz(this._weit)));
        if (wahl)
            this._hin(wahl);
    }

    _hin(a) {
        GLib.idle_add(GLib.PRIORITY_DEFAULT, () => {
            if (this._gone || !a.get_stage())
                return GLib.SOURCE_REMOVE;
            const v = this._sicht.vadjustment, [, Y] = a.get_transformed_position(), [, O] = this._alle.get_transformed_position(), y = Y - O;
            if (y < v.value)
                v.value = y;
            else if (y + a.height > v.value + v.page_size)
                v.value = y + a.height - v.page_size;
            return GLib.SOURCE_REMOVE;
        });
    }

    _wachse(h, dauer = 300, ende) {
        const von = this._hoch ?? 0;
        if (Math.abs(h - (this._soll ?? 0)) < 1 && !ende)
            return;
        this._soll = h;
        this._zeit?.stop();
        const fertig = () => {
            this._hoch = h;
            this.fit();
            ende?.();
        };
        if (this.L.still || Math.abs(von - h) < 1)
            return fertig();
        const t = this._zeit = new Clutter.Timeline({actor: this._p, duration: dauer});
        t.connect("new-frame", () => this.d._safe(() => {
            this._hoch = von + (h - von) * (1 - (1 - t.get_progress()) ** 3);
            this.fit();
        }));
        t.connect("completed", () => this.d._safe(fertig));
        t.start();
    }

    _rundbild(e, g, r) {
        const c = this.d.picture(e.p);
        const a = new St.Widget({width: g, height: g, x_align: C, y_align: C, clip_to_allocation: true, style: `border-radius: ${r}px;`});
        a.add_child(new Clutter.Actor({content: c ?? null, width: g, height: g}));
        return a;
    }

    _foto(e, g) {
        const s = this.s, b = new St.Button({width: g, height: g, accessible_name: e.t, style: `border-radius: ${20 * s}px; ${e.pk ? `border: ${3 * s}px solid ${css(this.L.acc)};` : ""} background-color: ${css(this.L.b)};`, child: this._rundbild(e, g - 6 * s, 18 * s)});
        b.connect("clicked", () => this._treffer(b._e));
        return b;
    }

    _treff(e, w) {
        const s = this.s, L = this.L, x = new St.BoxLayout({style: `spacing: ${(this._eng ? 10 : 14) * s}px;`, x_expand: true}), ink = e.pk ? L.on : L.ink, eng = this._eng, g = (eng ? 32 : 40) * s;
        x.add_child(e.bild ? this._rundbild(e, g, (e.rund ? 20 : 11) * s) : new St.Bin({width: g, height: g, y_align: C, style: `background-color: ${e.pk ? "rgba(255,255,255,.3)" : css(L.b)}; border-radius: ${20 * s}px;`, child: new St.Widget({content: this.d.picture(e.p) ?? null, width: 20 * s, height: 20 * s, x_align: C, y_align: C})}));
        const t = new St.BoxLayout({vertical: true, y_align: C, x_expand: true});
        for (const [v, a, b, c] of [[e.t, eng ? 14 : 15, 400, ink], [e.s, 13, 400, e.pk ? [...L.on.slice(0, 3), .72] : L.soft]]) {
            if (!v)
                continue;
            const l = this.text(v, a, b, c);
            l.clutter_text.ellipsize = Pango.EllipsizeMode.END;
            t.add_child(l);
        }
        x.add_child(t);
        const stil = an => `border-radius: ${26 * s}px; padding: ${6 * s}px ${(eng ? 8 : 16) * s}px ${6 * s}px ${7 * s}px;${an ? ` background-color: ${css(an)};` : ""}`;
        if (e.x) {
            const weg = new St.Button({y_align: C, accessible_name: "Aus dem Verlauf löschen", child: this.d.glyph("close", 17), opacity: 150, style: `padding: ${5 * s}px; border-radius: ${14 * s}px;`});
            weg.connect("clicked", () => this._sage("weg", {i: b._e.i}));
            x.add_child(weg);
        }
        const b = new St.Button({width: w, height: (e.s ? 52 : 46) * s, track_hover: true, child: x, x_align: Clutter.ActorAlign.FILL, accessible_name: e.t, style: stil(e.pk ? L.acc : null)});
        b.connect("notify::hover", () => e.pk || (b.style = stil(b.hover ? L.inn : null)));
        b.connect("clicked", () => this._treffer(b._e));
        return b;
    }

    _treffer(e) {
        const [, , z] = global.get_pointer();
        this._sage("treffer", {i: e.i, strg: !!(z & Clutter.ModifierType.CONTROL_MASK)});
    }

    close(jetzt) {
        if (this._gone)
            return;
        this._zeit?.stop();
        this._sage("suchezu");
        if (this._weit)
            this.d.weiche(false);
        this.d.shell.sucheZu();
        super.close(jetzt);
        if (jetzt)
            this.d.shell.tisch?.fertig();
    }
}
