// Vorschau über einem Symbol: alle Fenster dieses Programms als lebende Miniaturen. Klick holt eines nach vorn, X schließt es.
import Clutter from "gi://Clutter";
import Pango from "gi://Pango";
import St from "gi://St";
import * as Main from "resource:///org/gnome/shell/ui/main.js";
import {Glas, shadow} from "./glas.js";

const css = (c, a = 1) => `rgba(${Math.round(c[0])},${Math.round(c[1])},${Math.round(c[2])},${(c[3] ?? 1) * a})`;

export class Vorschau {
    constructor(dock, item) {
        this.d = dock;
        this.item = item;
        this._a = new St.Widget({reactive: true, track_hover: true, opacity: 0});
        this._shade = new St.Widget({reactive: false});
        this._glass = new Glas();
        this._box = new St.Widget({reactive: false});
        for (const x of [this._shade, this._glass, this._box])
            this._a.add_child(x);
        this._a.connect("notify::hover", () => this.d._safe(() => this._gone || this.d.held(this._a.hover)));
        Main.layoutManager.addChrome(this._a, {affectsStruts: false, trackFullscreen: true});
        this.update();
        this._a.set_pivot_point(.5, 1);
        if (!this.d.look.still)
            this._a.set({scale_x: .94, scale_y: .94, translation_y: 10 * this.d.scale});
        this._a.ease({opacity: 255, scale_x: 1, scale_y: 1, translation_y: 0, duration: 190, mode: Clutter.AnimationMode.EASE_OUT_CUBIC});
    }

    update() {
        const l = this.d.windowsOf(this.item);
        if (this._gone)
            return;
        if (!l.length)
            return this.close();
        const s = this.d.scale, L = this.d.look, m = Main.layoutManager.primaryMonitor, key = JSON.stringify([l.map(w => [w.w.get_id(), w.w.title, w.active, w.w.get_frame_rect().width, w.w.get_frame_rect().height]), L.wt, s, m.width]);
        if (key === this._key)
            return;
        this._key = key;
        const P = 12 * s, G = 8 * s, room = m.width - 24 * s - 2 * P, max = (m.height - 260 * s);
        // So groß wie möglich, bei vielen Fenstern kleiner und in mehreren Reihen
        let tw = 236 * s, n, rows, th;
        for (;; tw *= .88) {
            th = tw * .6 + 38 * s;
            n = Math.max(1, Math.min(l.length, Math.floor((room + G) / (tw + G))));
            rows = Math.ceil(l.length / n);
            if (rows === 1 || rows * (th + G) < max && rows < 3 || tw < 130 * s)
                break;
        }
        tw = Math.round(tw);
        th = Math.round(th);
        const W = Math.round(2 * P + n * tw + (n - 1) * G), H = Math.round(2 * P + rows * th + (rows - 1) * G);
        this._box.destroy_all_children();
        l.forEach((w, i) => this._box.add_child(this._one(w, P + (i % n) * (tw + G), P + Math.floor(i / n) * (th + G), tw, th, s, L)));
        const at = this.d.spotOf(this.item), x = Math.round(Math.max(m.x + 12 * s, Math.min(m.x + m.width - W - 12 * s, at.x - W / 2))), y = Math.round(at.y - H - 8 * s), r = 26 * s;
        this._a.set({x, y, width: W, height: H});
        this._box.set_size(W, H);
        shadow(this._shade, 0, 0, W, H, r, 18 * s, 55 * s, .45);
        this._glass.lay(x, y, W, H, {...L, tint: L.wt}, s);
        this._glass.form([0, 0, W, H], r);
    }

    _one(w, x, y, tw, th, s, L) {
        const base = `border-radius: ${17 * s}px;`, b = new St.Button({x, y, width: tw, height: th, track_hover: true, button_mask: St.ButtonMask.ONE | St.ButtonMask.TWO, accessible_name: w.w.title ?? ""}), all = new St.Widget({width: tw, height: th}), H = 32 * s;
        b.child = all;
        const t = new St.Label({text: this._name(w), x: 11 * s, y: 7 * s, width: tw - 46 * s, style: `font-family: Roboto, sans-serif; font-size: ${13 * s}px; font-weight: 500; color: ${css(L.ink)};`});
        t.clutter_text.ellipsize = Pango.EllipsizeMode.END;
        all.add_child(t);
        // Miniatur: nur das sichtbare Fenster, ohne den Schattenrand, den manche Programme selbst mitbringen
        const f = w.w.get_frame_rect(), o = w.w.get_buffer_rect(), src = w.w.get_compositor_private()?.get_first_child(), pw = tw - 12 * s, ph = th - H - 6 * s, z = Math.min(pw / f.width, ph / f.height, 1);
        const hold = new St.Widget({clip_to_allocation: true, x: Math.round((tw - f.width * z) / 2), y: Math.round(H + (ph - f.height * z) / 2), width: Math.round(f.width * z), height: Math.round(f.height * z)});
        if (src) {
            const c = new Clutter.Clone({source: src, x: (o.x - f.x) * z, y: (o.y - f.y) * z, scale_x: z, scale_y: z});
            c.set_pivot_point(0, 0);
            hold.add_child(c);
        }
        all.add_child(hold);
        const X = new St.Button({x: tw - 33 * s, y: 3 * s, width: 28 * s, height: 28 * s, track_hover: true, opacity: 0, accessible_name: "Schließen", child: this.d.glyph("close", 17), style: `border-radius: ${14 * s}px;`});
        X.connect("notify::hover", () => (X.style = `border-radius: ${14 * s}px;${X.hover ? " background-color: #e5484d;" : ""}`));
        X.connect("clicked", () => this.d._safe(() => w.w.delete(global.get_current_time())));
        all.add_child(X);
        const paint = () => {
            b.style = `${base} background-color: ${b.hover ? css(L.b) : w.active ? css(L.inn) : "transparent"};`;
            X.opacity = b.hover ? 255 : 0;
        };
        b.connect("notify::hover", paint);
        paint();
        b.connect("clicked", (_b, n) => this.d._safe(() => {
            if (n === 2)
                return w.w.delete(global.get_current_time());
            this.d.unpeek();
            w.w.activate(global.get_current_time());
        }));
        return b;
    }

    // „Seite - Google Chrome“ wird zu „Seite“: Was am Ende aller Titel gleich ist, sagt nichts über das einzelne Fenster
    _name(w) {
        const end = x => (x.w.title ?? "").split(/ [-–—|·] /).at(-1), t = w.w.title || this.item.e.t, e = end(w), l = this.d.windowsOf(this.item);
        return l.length > 1 && t.length > e.length + 3 && l.every(x => end(x) === e) ? t.slice(0, -e.length - 3) : t;
    }

    close(now) {
        if (this._gone)
            return;
        this._gone = true;
        this.d.unpeeked(this);
        const end = () => {
            Main.layoutManager.removeChrome(this._a);
            this._a.destroy();
        };
        this._a.reactive = false;
        this._a.remove_all_transitions();
        now ? end() : this._a.ease({opacity: 0, duration: 130, mode: Clutter.AnimationMode.EASE_OUT_QUAD, onStopped: end});
    }
}
