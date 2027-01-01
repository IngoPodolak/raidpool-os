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
        // Rückt etwas an eine andere Stelle, etwa weil ein Fenster am Rand fixiert wird, blendet alles kurz aus und am neuen Platz wieder ein.
        // Glas, Schrift und Schatten einzeln zu schieben sähe aus, als fiele das Feld auseinander
        const ort = JSON.stringify([d.uhr?.slice(0, 2), d.feld]);
        if (this._an && this._ort && ort !== this._ort && !L.still && this.da) {
            this._ort = ort;
            this.layer.remove_all_transitions();
            this.layer.ease({opacity: 0, duration: 150, mode: Clutter.AnimationMode.EASE_OUT_QUAD, onComplete: () => this._safe(() => {
                this._an = false;
                this.lege();
            })});
            return;
        }
        this._ort = ort;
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
            const [fx, fy, fw, fh] = d.feld, X = Math.round(m.x + fx * k), Y = Math.round(m.y + fy * k), W = Math.round(fw * k), H = Math.round(fh * k), s = this._shell.startActor()?.get_first_child();
            this._feld.visible = true;
            setze(this._feld, fx, fy, fw, fh);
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
            shadow(this._schatten, X, Y, W, H, H / 2, 8 * k, 30 * k, .25);
            this._glas.set_position(X, Y);
            this._glas.lay(X, Y, W, H, {...L, tint: L.tint}, k);
            const [sx, sy] = s?.get_transformed_position() ?? [0, 0];
            this._glas.scene(s ? [[s, sx, sy]] : [[Main.layoutManager._backgroundGroup, 0, 0]], X, Y);
            this._glas.form([0, 0, W, H], H / 2);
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
            b.connect("notify::hover", () => b.ease({opacity: b.hover ? 255 : 235, duration: 100}));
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
        this.ordne();
        this.zeige();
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

    /** Solange die Suche offen ist, fehlt auf dem Schreibtisch alles. Beim Schließen schrumpft sie genau in das Feld zurück. */
    fertig() {
        if (this._an)
            for (const a of [this._feld, this._glas, this._schatten])
                a.opacity = 255;
    }

    zurueck() {
        for (const a of [this._feld, this._glas, this._schatten])
            a.opacity = 0;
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
        this.round = 32;   // wie das Feld auf dem Schreibtisch, dann ändert sich unterwegs nur die Größe
        this._n = 0;
        this._auf = 0;
        this._alt = new Map();
    }

    at() {
        const s = this.s, m = this.monitor, w = Math.round(Math.min(1040 * s, m.width - 24 * s)), y = Math.round(Math.max(20 * s, m.height * .05));
        const platz = m.height - y - 140 * s;
        const h = Math.min(platz, 68 * s + (this._hoch ?? 0)), v = this._auf, q = this._quelle ??= this.from(), g = (a, b) => Math.round(a + (b - a) * v);
        return {x: g(q.x, (m.width - w) / 2), y: g(q.y, y), w: g(q.w, w), h: g(q.h, h)};
    }

    fit() {
        const {x, y, w, h} = this.at(), r = this.round * this.s, m = this.monitor;
        this._p.set({x, y, width: w, height: h});
        this.box.set({x: 0, y: 0, width: w, height: h});
        shadow(this._shade, 0, 0, w, h, r, 22 * this.s, 60 * this.s, .25 + .25 * this._auf);
        const a = this.L.tint, b = this.L.wt, v = this._auf;
        this._glass.lay(m.x + x, m.y + y, w, h, {...this.L, tint: a.map((c, i) => c + (b[i] - c) * v)}, this.s);
        this._glass.form([0, 0, w, h], r);
    }

    /** Statt zu zoomen ändert die Fläche wirklich ihre Größe. Schrift und Zeichen bleiben dabei scharf und immer im Rahmen. */
    move(back, end) {
        this._lauf?.stop();
        const von = this._auf, nach = back ? 0 : 1, weg = this.d.shell.tisch;
        this._sicht.remove_all_transitions();
        if (back) {
            this._sicht.ease({opacity: 0, duration: 110, mode: Clutter.AnimationMode.EASE_OUT_QUAD});
            this._root.ease({background_color: new Clutter.Color({red: 0, green: 0, blue: 0, alpha: 0}), duration: 240});
            this._e.text && (this._still = true, this._e.text = "", this._still = false);
        }
        const fertig = () => {
            this._auf = nach;
            this.fit();
            if (back)
                weg?.fertig();
            end?.();
        };
        if (this.L.still)
            return fertig();
        const t = this._lauf = new Clutter.Timeline({actor: this._p, duration: back ? 300 : 380});
        t.connect("new-frame", () => {
            const p = t.get_progress();
            this._auf = von + (nach - von) * (1 - (1 - p) ** 4);
            this.fit();
        });
        t.connect("completed", fertig);
        t.start();
        this.fit();
    }

    fill() {
        const s = this.s, L = this.L, e = this._e = new St.Entry({hint_text: this.d.shell.suchtext ?? "Suchen", can_focus: true, x_expand: true, height: 68 * s, style: `${this.font(18)} background-color: transparent; border: none; box-shadow: none; padding: 0 ${22 * s}px; selection-background-color: ${css(L.acc)}; caret-color: ${css(L.ink)};`});
        e.primary_icon = this.d.glyph("magnify", 24);
        e.clutter_text.connect("text-changed", () => this.d._safe(() => this._tipp()));
        e.clutter_text.connect("key-press-event", (_a, ev) => this._taste(ev));
        this.box.add_child(e);
        this._linie = new St.Widget({height: Math.max(1, Math.round(s)), visible: false, style: `background-color: ${css(L.ink, .15)}; margin: 0 ${14 * s}px;`});
        this.box.add_child(this._linie);
        this._sicht = new St.ScrollView({y_expand: true, hscrollbar_policy: St.PolicyType.NEVER, vscrollbar_policy: St.PolicyType.EXTERNAL, overlay_scrollbars: true, style: "border: none;"});
        this._alle = new St.BoxLayout({vertical: true, style: `padding: ${4 * s}px ${20 * s}px ${14 * s}px ${20 * s}px;`});
        this._sicht.set_child ? this._sicht.set_child(this._alle) : this._sicht.add_child(this._alle);
        this.box.add_child(this._sicht);
        this.box.clip_to_allocation = true;
        this._sicht.opacity = 0;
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
        const s = this.s, L = this.L, w = Math.round(Math.min(1040 * s, this.monitor.width - 24 * s)) - 40 * s, halb = Math.floor((w - 18 * s) / 2), alle = this._alle;
        const alt = this._alt, neu = this._alt = new Map();   // was schon da steht, bleibt: Mit jeder Quelle kommt die ganze Liste noch einmal
        for (const c of alt.values())
            c.get_parent()?.remove_child(c);
        alle.destroy_all_children();
        const hole = (e, breit, mach) => {
            const k = JSON.stringify([e.t, e.s, e.p, e.pk, e.x, e.foto, breit]), da = alt.get(k), a = da && !neu.has(k) ? da : mach();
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
                if (!zeile || zeile.get_n_children() > 1)
                    alle.add_child(zeile = new St.BoxLayout({style: `spacing: ${18 * s}px;`}));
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
            this._sicht.ease({opacity: 255, duration: 260, delay: this._auf < 1 ? 90 : 0, mode: Clutter.AnimationMode.EASE_OUT_QUAD});
        const [, h] = alle.get_preferred_height(Math.round(Math.min(1040 * s, this.monitor.width - 24 * s)));
        this._wachse(l.length ? h + 2 * s : 0);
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

    _wachse(h) {
        const von = this._hoch ?? 0;
        if (Math.abs(von - h) < 1)
            return;
        this._zeit?.stop();
        if (this.L.still) {
            this._hoch = h;
            return this.fit();
        }
        const t = this._zeit = new Clutter.Timeline({actor: this._p, duration: 260});
        t.connect("new-frame", () => this.d._safe(() => {
            const x = 1 - (1 - t.get_progress()) ** 4;
            this._hoch = von + (h - von) * x;
            this._gone || this.fit();
        }));
        t.connect("completed", () => this.d._safe(() => {
            this._hoch = h;
            this._gone || this.fit();
        }));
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
        const s = this.s, L = this.L, x = new St.BoxLayout({style: `spacing: ${14 * s}px;`, x_expand: true}), ink = e.pk ? L.on : L.ink, g = 40 * s;
        x.add_child(e.bild ? this._rundbild(e, g, (e.rund ? 20 : 11) * s) : new St.Bin({width: g, height: g, y_align: C, style: `background-color: ${e.pk ? "rgba(255,255,255,.3)" : css(L.b)}; border-radius: ${20 * s}px;`, child: new St.Widget({content: this.d.picture(e.p) ?? null, width: 20 * s, height: 20 * s, x_align: C, y_align: C})}));
        const t = new St.BoxLayout({vertical: true, y_align: C, x_expand: true});
        for (const [v, a, b, c] of [[e.t, 15, 400, ink], [e.s, 13, 400, e.pk ? [...L.on.slice(0, 3), .72] : L.soft]]) {
            if (!v)
                continue;
            const l = this.text(v, a, b, c);
            l.clutter_text.ellipsize = Pango.EllipsizeMode.END;
            t.add_child(l);
        }
        x.add_child(t);
        const stil = an => `border-radius: ${26 * s}px; padding: ${6 * s}px ${16 * s}px ${6 * s}px ${7 * s}px;${an ? ` background-color: ${css(an)};` : ""}`;
        if (e.x) {
            const weg = new St.Button({y_align: C, accessible_name: "Aus dem Verlauf löschen", child: this.d.glyph("close", 17), opacity: 150, style: `padding: ${5 * s}px; border-radius: ${14 * s}px;`});
            weg.connect("clicked", () => this._sage("weg", {i: b._e.i}));
            x.add_child(weg);
        }
        const b = new St.Button({width: w, height: 52 * s, track_hover: true, child: x, x_align: Clutter.ActorAlign.FILL, accessible_name: e.t, style: stil(e.pk ? L.acc : null)});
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
        super.close(jetzt);
        this.d.shell.sucheZu();
    }
}
