// Tafeln über allem: Schnellmenü, Programme und Rechtsklick-Menüs. Gezeichnet von GNOME, mit echtem Glas.
import Clutter from "gi://Clutter";
import GLib from "gi://GLib";
import Shell from "gi://Shell";
import St from "gi://St";
import * as Main from "resource:///org/gnome/shell/ui/main.js";
import {Glas} from "./glas.js";

const C = Clutter.ActorAlign.CENTER;
const css = (c, a = 1) => `rgba(${Math.round(c[0])},${Math.round(c[1])},${Math.round(c[2])},${(c[3] ?? 1) * a})`;
const mix = (a, b, t) => {   // wie color-mix im CSS, also mit der Deckkraft gewichtet
    const p = (a[3] ?? 1) * t, q = (b[3] ?? 1) * (1 - t);
    return [0, 1, 2].map(i => (a[i] * p + b[i] * q) / (p + q || 1)).concat([p + q]);
};

/** Bewegung wie an einer Feder: f bekommt 0 bis 1 und schwingt ein wenig darüber hinaus. */
const spring = (actor, ms, f, end) => {
    const t = new Clutter.Timeline({actor, duration: ms}), z = .8, w = 9.5, q = w * Math.sqrt(1 - z * z);
    t.connect("new-frame", () => {
        const x = t.get_progress();
        f(x >= 1 ? 1 : 1 - Math.exp(-z * w * x) * (Math.cos(q * x) + z * w / q * Math.sin(q * x)));
    });
    t.connect("completed", () => {
        f(1);
        end?.();
    });
    t.start();
    return t;
};

class Tafel {
    constructor(dock) {
        this.d = dock;
        this.L = dock.look;
        this.s = dock.scale;
        this.S = dock.sys;
        this._root = new St.Widget({reactive: true});
        this._p = new St.Widget({reactive: true});
        this._shade = new St.Widget({reactive: false});
        this._glass = new Glas();
        this.box = new St.BoxLayout({vertical: true, reactive: true});
        for (const a of [this._shade, this._glass, this.box])
            this._p.add_child(a);
        this._root.add_child(this._p);
        this._root.connect("button-press-event", (_a, ev) => {
            const [x, y] = ev.get_coords();
            if (this._in(x, y))
                return Clutter.EVENT_STOP;
            this.close();
            this.d._safe(() => this.d.pass(x, y, this));
            return Clutter.EVENT_STOP;
        });
        this._root.connect("key-press-event", (_a, ev) => this.key(ev.get_key_symbol(), ev));
    }

    key(k) {
        if (k !== Clutter.KEY_Escape)
            return Clutter.EVENT_PROPAGATE;
        this.close();
        return Clutter.EVENT_STOP;
    }

    _in(x, y) {
        const [X, Y] = this._p.get_transformed_position();
        return x >= X && y >= Y && x < X + this._p.width && y < Y + this._p.height;
    }

    font(size, weight = 400, c = this.L.ink) {
        return `font-family: Roboto, sans-serif; font-size: ${size * this.s}px; font-weight: ${weight}; color: ${css(c)};`;
    }

    text(t, size, weight, c, o = {}) {
        return new St.Label({text: t, y_align: C, style: this.font(size, weight, c), ...o});
    }

    /** Fläche zum Klicken, wird unter der Maus heller. */
    press(style, f, o = {}) {
        if (o.x_align === Clutter.ActorAlign.FILL && o.child)
            o.child.x_expand = true;
        const b = new St.Button({style, can_focus: true, track_hover: true, ...o});
        b.connect("notify::hover", () => b.child?.ease({opacity: b.hover ? 255 : 235, duration: 100}));
        b.connect("clicked", () => this.d._safe(() => f(b)));
        return b;
    }

    get monitor() {
        return Main.layoutManager.primaryMonitor;
    }

    show() {
        const m = this.monitor;
        this._root.set({x: m.x, y: m.y, width: m.width, height: m.height});
        Main.layoutManager.uiGroup.add_child(this._root);
        this.fill();
        this.fit();
        this._modal = Main.pushModal(this._root, {actionMode: Shell.ActionMode.SYSTEM_MODAL});
        this.move(false);
        this.shown?.();
    }

    fit() {
        const {x, y, w, h} = this.at(), r = this.round * this.s, m = this.monitor, L = {...this.L, tint: this.L.wt};
        this._p.set({x, y, width: w, height: h});
        this.box.set({x: 0, y: 0, width: w, height: h});
        this._shade.set({x: 0, y: 0, width: w, height: h, style: `border-radius: ${r}px; box-shadow: 0 ${26 * this.s}px ${70 * this.s}px rgba(0,0,0,.5);`});
        this._glass.lay(m.x + x, m.y + y, w, h, L, this.s);
        this._glass.form([0, 0, w, h], r);
    }

    size(a) {
        for (const c of [a, ...a.get_children()])
            c.ensure_style?.();
    }

    from() {
        const m = this.monitor, a = this.source, [x, y] = a.get_transformed_position(), [w, h] = a.get_transformed_size();
        return {x: x - m.x, y: y - m.y, w, h};
    }

    move(back, end) {
        const p = this._p, a = this.from(), sx = Math.max(.04, a.w / p.width), sy = Math.max(.04, a.h / p.height), dx = a.x + a.w / 2 - p.x - p.width / 2, dy = a.y + a.h / 2 - p.y - p.height / 2;
        p.set_pivot_point(.5, .5);
        const f = v => p.set({scale_x: sx + (1 - sx) * v, scale_y: sy + (1 - sy) * v, translation_x: dx * (1 - v), translation_y: dy * (1 - v), opacity: Math.max(0, Math.min(255, Math.round(v * 2 * 255)))});
        this._move?.stop();
        if (this.L.still) {
            f(back ? 0 : 1);
            return end?.();
        }
        if (!back) {
            f(0);
            this._move = spring(p, 620, f);
            return;
        }
        p.ease({scale_x: sx, scale_y: sy, translation_x: dx, translation_y: dy, opacity: 0, duration: 210, mode: Clutter.AnimationMode.EASE_IN_CUBIC, onStopped: end});
    }

    close(now) {
        if (this._gone)
            return;
        this._gone = true;
        if (this._timer)
            GLib.source_remove(this._timer);
        if (this._modal)
            Main.popModal(this._modal);
        this._modal = null;
        this._root.reactive = this._p.reactive = false;
        this.d.closed(this);
        const end = () => {
            this._move?.stop();
            this._root.destroy();
        };
        now ? end() : this.move(true, end);
    }

    /** Etwas tun und zumachen. */
    done(f) {
        this.close();
        f();
    }
}

// ---------- Schnellmenü
export class Schnell extends Tafel {
    constructor(dock, source) {
        super(dock);
        this.source = source;
        this.round = 38;
    }

    at() {
        const s = this.s, m = this.monitor, w = Math.min(420 * s, m.width - 24 * s);
        this.box.set_height(-1);
        this.box.set_width(w);
        const h = Math.min(Math.ceil(this.box.get_preferred_height(w)[1]), m.height - 140 * s);
        return {x: Math.round(m.width - 20 * s - w), y: Math.round(m.height - 114 * s - h), w: Math.round(w), h: Math.round(h)};
    }

    shown() {
        this.S.ask();
        this.d.tell({do: "more"});
        this._timer = GLib.timeout_add(GLib.PRIORITY_DEFAULT, 2500, () => {
            this.d.tell({do: "more"});
            return GLib.SOURCE_CONTINUE;
        });
    }

    refresh() {
        if (this._gone || this._drag)
            return;
        const S = this.S, sig = JSON.stringify([S.net, S.netName, S.bt, S.btName, S.mode, S.night, S.quiet, S.bat, S.plug, S.light === null, S.vol === null, this.d.more, this._sure, Main.layoutManager.monitors.length, this.d.look.wt]);
        if (sig === this._sig) {   // nur die Regler nachziehen
            this._vol?.put(S.vol);
            this._light?.put(S.light);
            return;
        }
        this.L = this.d.look;
        this.fill();
        this.fit();
    }

    fill() {
        const S = this.S, s = this.s, L = this.L, M = this.d.more ?? {}, b = this.box;
        this._sig = JSON.stringify([S.net, S.netName, S.bt, S.btName, S.mode, S.night, S.quiet, S.bat, S.plug, S.light === null, S.vol === null, this.d.more, this._sure, Main.layoutManager.monitors.length, L.wt]);
        b.destroy_all_children();
        b.style = `padding: ${16 * s}px; spacing: ${10 * s}px;`;
        const act = a => this.done(() => this.d.page("act", a));
        for (const t of M.tiles ?? [])
            b.add_child(this._tile(t, act));
        const two = [], pill = (...a) => two.push(this._pill(...a)), n = Main.layoutManager.monitors.length;
        pill(S.net, S.net === "ethernet" ? "Kabel" : "WLAN", S.netName || "Nicht verbunden", S.net !== "wifi-off", () => this.done(() => S.settings("wifi")));
        if (S.bt !== null)
            pill("bluetooth", "Bluetooth", S.bt ? S.btName || "An" : "Aus", S.bt, () => S.toggle("bt"));
        pill("monitor", "Bildschirme", `${n} verbunden`, n > 1, () => this.done(() => S.settings("display")));
        if (S.mode)
            pill(S.mode === "performance" ? "speedometer" : "leaf", "Energie", S.modeName, S.mode !== "balanced", () => S.toggle("mode"));
        this._grid(two, 2);
        this._light = S.light === null ? null : this._slider("white-balance-sunny", "Helligkeit", L.sun, S.light, v => S.setLight(v));
        this._vol = S.vol === null ? null : this._slider(S.mute ? "volume-off" : "volume-high", "Lautstärke", L.blue, Math.min(100, S.vol), v => S.setVolume(v));
        const four = [], sq = (...a) => four.push(this._square(...a)), dark = L.ink[0] > 128;
        if (S.quiet !== null)
            sq(S.quiet ? "bell-off" : "bell-outline", "Ruhe", S.quiet, () => S.toggle("quiet"));
        if (M.flip)
            sq("weather-night", "Dunkel", dark, () => this.d.tell({do: "act", key: {a: "osdark"}}));
        sq("monitor-screenshot", "Bild", false, () => {
            this.close(true);
            this.d.shell.Photo();
        });
        sq("record-circle-outline", "Video", false, () => {
            this.close(true);
            this.d.shell.Film();
        });
        if (S.night !== null)
            sq("moon-waning-crescent", "Nachtlicht", S.night, () => S.toggle("night"));
        sq("fingerprint", "Anmelden", false, () => act({a: "ossignin"}));
        sq("update", "Updates", false, () => act({a: "osup"}));
        sq("cog", "Gerät", false, () => this.done(() => S.settings()));
        this._grid(four, 4);
        for (const m of M.screens ?? [])
            this._screen(m);
        this._foot();
    }

    _grid(l, n) {
        const s = this.s, w = (Math.min(420 * s, this.monitor.width - 24 * s) - 32 * s - (n - 1) * 10 * s) / n;
        for (let i = 0; i < l.length; i += n) {
            const r = new St.BoxLayout({style: `spacing: ${10 * s}px;`});
            for (const x of l.slice(i, i + n)) {
                x.set_width(Math.floor(w));
                r.add_child(x);
            }
            this.box.add_child(r);
        }
    }

    _disc(n, on, size, bg, r) {
        const s = this.s, d = new St.Bin({width: size * s, height: size * s, y_align: C, style: `background-color: ${css(bg)}; border-radius: ${(r ?? size / 2) * s}px;`});
        d.child = this.d.glyph(n, 22, on);
        return d;
    }

    _lines(a, b, w = 600) {
        const x = new St.BoxLayout({vertical: true, y_align: C, x_expand: true});
        x.add_child(this.text(a, 15, w));
        if (b)
            x.add_child(this.text(b, 13, 400, this.L.soft));
        return x;
    }

    _pill(i, a, b, on, f) {
        const s = this.s, L = this.L, r = L.square ? 20 : 31, x = new St.BoxLayout({style: `spacing: ${11 * s}px;`});
        x.add_child(this._disc(i, on, 48, on ? L.acc : L.b, L.square ? 15 : 24));
        x.add_child(this._lines(a, b));
        return this.press(`background-color: ${css(on ? mix(L.acc, L.inn, .3) : L.inn)}; border-radius: ${r * s}px; padding: ${7 * s}px ${14 * s}px ${7 * s}px ${7 * s}px;`, f, {child: x, height: 62 * s, x_align: Clutter.ActorAlign.FILL});
    }

    _square(i, t, on, f) {
        const s = this.s, L = this.L, x = new St.BoxLayout({vertical: true, y_align: C, style: `spacing: ${7 * s}px;`});
        x.add_child(this.d.glyph(i, 22, on));
        x.add_child(this.text(t, 13, 400, on ? L.on : L.ink, {x_align: C}));
        return this.press(`background-color: ${css(on ? L.acc : L.inn)}; border-radius: ${(L.square ? 20 : 26) * s}px;`, f, {child: x, height: 78 * s});
    }

    _tile(t, act) {
        const s = this.s, L = this.L, x = new St.BoxLayout({style: `spacing: ${12 * s}px;`});
        x.add_child(this._disc(t.p, false, 42, [...t.c.slice(0, 3), .24]));
        x.add_child(this._lines(t.n, t.s));
        if (t.sub) {
            const b = this.press(`background-color: ${css(L.b)}; border-radius: ${21 * s}px;`, () => t.sub.keep ? this.d.tell({do: "act", key: t.sub.a}) : act(t.sub.a), {width: 42 * s, height: 42 * s, y_align: C, child: this.d.glyph(t.sub.p)});
            x.add_child(b);
        }
        return this.press(`background-color: ${css(L.inn)}; border-radius: ${28 * s}px; padding: ${7 * s}px;`, () => t.a && act(t.a), {child: x, height: 56 * s, x_align: Clutter.ActorAlign.FILL});
    }

    // Regler: ziehen oder tippen, die Fläche füllt sich
    _slider(i, name, c, v, f) {
        const s = this.s, L = this.L, H = 56 * s, W = Math.min(420 * s, this.monitor.width - 24 * s) - 32 * s, r = 28 * s;
        const a = new St.Widget({reactive: true, height: H, width: W, style: `background-color: ${css(L.inn)}; border-radius: ${r}px;`, accessible_name: name}), fill = new St.Widget({height: H}), row = new St.BoxLayout({width: W, height: H, style: `spacing: ${12 * s}px; padding: 0 ${14 * s}px 0 ${7 * s}px;`}), num = this.text("", 15, 600);
        row.add_child(this._disc(i, false, 42, [...c.slice(0, 3), .24]));
        const t = this.text(name, 15, 600);
        t.x_expand = true;
        row.add_child(t);
        row.add_child(num);
        a.add_child(fill);
        a.add_child(row);
        const put = p => {
            if (p === null || p === undefined)
                return;
            p = Math.max(0, Math.min(100, Math.round(p)));
            const w = W * p / 100, right = Math.max(0, r - (W - w));
            fill.width = w;
            fill.style = `background-color: ${css([...c.slice(0, 3), .38])}; border-radius: ${Math.min(r, w)}px ${right}px ${right}px ${Math.min(r, w)}px;`;
            num.text = `${p} %`;
        }, at = ev => {
            const p = (ev.get_coords()[0] - a.get_transformed_position()[0]) / W * 100;
            put(p);
            f(Math.max(0, Math.min(100, p)));
        };
        put(v);
        a.connect("button-press-event", (_a, ev) => {
            this._drag = global.stage.grab(a);
            at(ev);
            return Clutter.EVENT_STOP;
        });
        a.connect("motion-event", (_a, ev) => {
            if (this._drag)
                at(ev);
            return Clutter.EVENT_STOP;
        });
        a.connect("button-release-event", () => {
            this._drag?.dismiss();
            this._drag = null;
            return Clutter.EVENT_STOP;
        });
        a.connect("scroll-event", (_a, ev) => {
            const d = ev.get_scroll_direction(), step = d === Clutter.ScrollDirection.UP ? 4 : d === Clutter.ScrollDirection.DOWN ? -4 : 0;
            if (step) {
                const p = parseInt(num.text) + step;
                put(p);
                f(Math.max(0, Math.min(100, p)));
            }
            return Clutter.EVENT_STOP;
        });
        this.box.add_child(a);
        return {put};
    }

    // Größe der Anzeige: rastet auf den erlaubten Stufen ein, geändert wird beim Loslassen
    _screen(m) {
        const s = this.s, L = this.L, W = Math.min(420 * s, this.monitor.width - 24 * s) - 48 * s, N = m.steps.length - 1, K = 24 * s;
        const all = new St.BoxLayout({vertical: true, style: `spacing: ${5 * s}px; padding: 0 ${8 * s}px;`}), head = new St.BoxLayout({style: `spacing: ${8 * s}px;`}), num = this.text("", 13, 600);
        head.add_child(this.d.glyph(m.inside ? "laptop" : "monitor", 18));
        const t = this.text(m.t, 13, 400, L.soft);
        t.x_expand = true;
        head.add_child(t);
        head.add_child(num);
        const a = new St.Widget({reactive: true, width: W, height: 26 * s}), line = new St.Widget({x: 0, y: 9 * s, width: W, height: 8 * s, style: `background-color: ${css(L.ink, .14)}; border-radius: ${4 * s}px;`}), fill = new St.Widget({x: 0, y: 9 * s, height: 8 * s, style: `background-color: ${css(L.acc)}; border-radius: ${4 * s}px;`}), knob = new St.Widget({y: s, width: K, height: K, style: `background-color: #fff; border-radius: ${K / 2}px; box-shadow: 0 2px 6px rgba(0,0,0,.4);`});
        for (const x of [line, fill, knob])
            a.add_child(x);
        let now = Math.max(0, m.steps.indexOf(m.now));
        const put = i => {
            now = i;
            knob.x = (W - K) * i / N;
            fill.width = knob.x + K / 2;
            num.text = `${m.steps[i]} %`;
        }, at = ev => put(Math.max(0, Math.min(N, Math.round((ev.get_coords()[0] - a.get_transformed_position()[0] - K / 2) / (W - K) * N))));
        put(now);
        const send = () => m.steps[now] !== m.now && this.d.tell({do: "screen", id: m.id, pct: m.steps[now]});
        a.connect("button-press-event", (_a, ev) => {
            this._drag = global.stage.grab(a);
            at(ev);
            return Clutter.EVENT_STOP;
        });
        a.connect("motion-event", (_a, ev) => {
            if (this._drag)
                at(ev);
            return Clutter.EVENT_STOP;
        });
        a.connect("button-release-event", () => {
            this._drag?.dismiss();
            this._drag = null;
            send();
            return Clutter.EVENT_STOP;
        });
        const marks = new St.Widget({width: W, height: 18 * s});
        m.steps.forEach((p, i) => {
            const b = this.press("", () => {
                put(i);
                send();
            }, {child: this.text(String(p), 12, 400, L.soft, {x_align: C}), width: 40 * s, height: 18 * s, x: K / 2 + (W - K) * i / N - 20 * s});
            marks.add_child(b);
        });
        for (const x of [head, a, marks])
            all.add_child(x);
        this.box.add_child(all);
    }

    _foot() {
        const S = this.S, s = this.s, L = this.L, f = new St.BoxLayout({style: `spacing: ${6 * s}px; padding-top: ${4 * s}px;`}), ask = {logout: "Abmelden?", restart: "Neu starten?", off: "Ausschalten?"}[this._sure];
        if (ask) {
            const n = this.d.shell.windows().length, x = this._lines(ask, n ? `${n === 1 ? "1 Fenster ist" : `${n} Fenster sind`} noch offen` : "");
            x.style = `padding-left: ${8 * s}px;`;
            f.add_child(x);
            for (const [t, on, g] of [["Nein", false, () => {
                this._sure = "";
                this.refresh();
            }], ["Ja", true, () => {
                const k = this._sure;
                this.done(() => S.power(k));
            }]])
                f.add_child(this.press(`background-color: ${css(on ? L.acc : L.b)}; border-radius: ${20 * s}px; padding: 0 ${22 * s}px;`, g, {height: 40 * s, y_align: C, child: this.text(t, 14, 600, on ? L.on : L.ink)}));
            return this.box.add_child(f);
        }
        const left = new St.BoxLayout({x_expand: true, y_align: C, style: `spacing: ${7 * s}px; padding-left: ${8 * s}px;`});
        if (S.bat !== null) {
            const step = Math.min(90, Math.max(10, Math.round(S.bat / 10) * 10));
            left.add_child(this.d.glyph(S.plug ? "battery-charging" : S.bat > 95 ? "battery" : S.bat < 8 ? "battery-alert" : `battery-${step}`, 20));
            left.add_child(this.text(`${S.bat} %, ${S.plug ? "am Netzteil" : "entlädt"}`, 14, 400, L.soft));
        }
        f.add_child(left);
        for (const [k, i, t] of [["lock", "lock", "Sperren"], ["sleep", "power-sleep", "Standby"], ["logout", "logout", "Abmelden"], ["restart", "restart", "Neu starten"], ["off", "power", "Ausschalten"]])
            f.add_child(this.press(`background-color: ${css(L.b)}; border-radius: ${20 * s}px;`, () => {
                if (k === "lock" || k === "sleep")
                    return this.done(() => S.power(k));
                this._sure = k;
                this.refresh();
            }, {width: 40 * s, height: 40 * s, accessible_name: t, child: this.d.glyph(i, 21)}));
        this.box.add_child(f);
    }
}

// ---------- Programme
export class Programme extends Tafel {
    constructor(dock, source) {
        super(dock);
        this.source = source;
        this.round = 40;
        this._q = this._g = "";
    }

    at() {
        const s = this.s, m = this.monitor, w = Math.round(Math.min(1060 * s, m.width - 32 * s)), h = Math.round(Math.min(760 * s, m.height - 140 * s));
        return {x: Math.round((m.width - w) / 2), y: Math.round(m.height - 114 * s - h), w, h};
    }

    shown() {
        this.d.tell({do: "apps"});
        global.stage.set_key_focus(this._find.clutter_text);
    }

    refresh() {
        if (this._gone)
            return;
        this._groups();
        this._list();
    }

    fill() {
        const s = this.s, L = this.L, b = this.box, w = this.at().w - 40 * s;
        b.style = `padding: ${20 * s}px; spacing: ${14 * s}px;`;
        const e = this._find = new St.Entry({hint_text: "Programme suchen", can_focus: true, height: 56 * s, style: `${this.font(17)} background-color: ${css(L.inn)}; border: none; box-shadow: none; border-radius: ${28 * s}px; padding: 0 ${20 * s}px; selection-background-color: ${css(L.acc)}; caret-color: ${css(L.ink)};`});
        e.primary_icon = this.d.glyph("magnify", 22);
        e.clutter_text.connect("text-changed", () => {
            this._q = e.text.trim().toLowerCase();
            this._list();
        });
        e.clutter_text.connect("activate", () => this._first?.());
        b.add_child(e);
        this._seg = new St.BoxLayout({height: 44 * s, style: `background-color: ${css(L.inn)}; border-radius: ${22 * s}px; padding: ${4 * s}px; spacing: ${2 * s}px;`});
        b.add_child(this._seg);
        this._view = new St.ScrollView({y_expand: true, hscrollbar_policy: St.PolicyType.NEVER, vscrollbar_policy: St.PolicyType.AUTOMATIC, overlay_scrollbars: true, style: "border: none;"});
        this._all = new St.BoxLayout({vertical: true, width: w, style: `spacing: ${6 * s}px;`});
        this._view.set_child ? this._view.set_child(this._all) : this._view.add_child(this._all);
        b.add_child(this._view);
        this._w = w;
        const f = new St.BoxLayout({style: `spacing: ${10 * s}px; padding: 0 ${4 * s}px;`}), n = GLib.get_real_name() && GLib.get_real_name() !== "Unknown" ? GLib.get_real_name() : GLib.get_user_name();
        f.add_child(new St.Bin({width: 42 * s, height: 42 * s, style: `background-color: ${css(L.acc)}; border-radius: ${21 * s}px;`, child: this.text(n[0].toUpperCase(), 16, 700, L.on, {x_align: C})}));
        const name = this.text(n, 15, 600);
        name.x_expand = true;
        f.add_child(name);
        for (const [i, t, g] of [["cog", "Einstellungen", () => this.d.page("click", "settings")], ["lock", "Sperren", () => this.S.power("lock")], ["power", "Ausschalten", () => {
            this.d.toggle(Schnell, this.d._stat);
            const p = this.d._panel;
            p._sure = "off";
            p.refresh();
        }]])
            f.add_child(this.press(`background-color: ${css(L.b)}; border-radius: ${21 * s}px;`, () => this.done(g), {width: 42 * s, height: 42 * s, accessible_name: t, child: this.d.glyph(i, 22)}));
        b.add_child(f);
        this._groups();
        this._list();
    }

    _groups() {
        const s = this.s, L = this.L, A = this.d.apps?.l ?? [], names = ["", ...(this.d.apps?.groups ?? []).filter(g => A.some(a => a.g === g))], key = [names.join(), this._g].join("|");
        if (key === this._gk)
            return;
        this._gk = key;
        this._seg.destroy_all_children();
        for (const g of names) {
            const on = g === this._g;
            this._seg.add_child(this.press(`background-color: ${on ? css(L.acc) : "transparent"}; border-radius: ${18 * s}px; padding: 0 ${12 * s}px;`, () => {
                this._g = g;
                this._groups();
                this._list();
            }, {x_expand: true, child: this.text(g || "Alle", 14, 500, on ? L.on : L.soft, {x_align: C})}));
        }
    }

    _list() {
        const s = this.s, A = this.d.apps, q = this._q, box = this._all;
        if (!A)
            return;
        const l = A.l.filter(a => (!q || `${a.n} ${a.s}`.toLowerCase().includes(q)) && (q || !this._g || a.g === this._g)), key = JSON.stringify([l.map(a => [a.id, a.p, a.t]), q || this._g ? 0 : A.pins]);
        if (key === this._lk)
            return;
        this._lk = key;
        box.destroy_all_children();
        this._first = l.length ? () => this._run(l[0]) : null;
        const P = q || this._g ? [] : A.pins.map(id => A.l.find(a => a.id === id)).filter(Boolean);
        if (P.length)
            this._part("Angeheftet", P);
        if (l.length)
            this._part(q ? "" : this._g || "Alle Programme", l);
        else
            box.add_child(this.text("Nichts gefunden", 15, 400, this.L.soft, {x_align: C, style: `${this.font(15, 400, this.L.soft)} padding: ${60 * s}px;`}));
    }

    _part(t, l) {
        const s = this.s, n = Math.max(3, Math.floor((this._w + 8 * s) / (120 * s))), w = Math.floor((this._w - (n - 1) * 8 * s) / n);
        if (t)
            this._all.add_child(this.text(t, 14, 500, this.L.soft, {style: `${this.font(14, 500, this.L.soft)} padding: ${8 * s}px ${10 * s}px ${2 * s}px;`}));
        for (let i = 0; i < l.length; i += n) {
            const r = new St.BoxLayout({style: `spacing: ${8 * s}px;`});
            for (const a of l.slice(i, i + n))
                r.add_child(this._app(a, w));
            this._all.add_child(r);
        }
    }

    _app(a, w) {
        const s = this.s, x = new St.BoxLayout({vertical: true, style: `spacing: ${9 * s}px;`});
        if (a.p)
            x.add_child(this.d.face(a.p, 60 * s));
        else
            x.add_child(Shell.AppSystem.get_default().lookup_app(a.id)?.create_icon_texture(60 * s) ?? new St.Widget({width: 60 * s, height: 60 * s}));
        const t = this.text(a.n, 14, 500, this.L.ink, {x_align: C, style: `${this.font(14, 500)} text-align: center;`});
        t.clutter_text.line_wrap = a.n.includes(" ");
        t.clutter_text.set({ellipsize: 3, x_align: C});
        t.style += `max-height: ${36 * s}px;`;
        x.add_child(t);
        if (a.t)
            x.add_child(this.text(a.t, 12, 400, this.L.soft, {x_align: C}));
        const b = this.press(`border-radius: ${22 * s}px; padding: ${8 * s}px ${4 * s}px;`, () => this._run(a), {child: x, width: w, accessible_name: a.n, button_mask: St.ButtonMask.ONE});
        b.connect("notify::hover", () => (b.style = `border-radius: ${22 * s}px; padding: ${8 * s}px ${4 * s}px;${b.hover ? ` background-color: ${css(this.L.inn)};` : ""}`));
        b.connect("button-press-event", (_b, ev) => {
            if (ev.get_button() !== 3 || a.act)
                return Clutter.EVENT_PROPAGATE;
            const pin = this.d.apps.pins.includes(a.id);
            this._small?.destroy();
            const m = this._small = this.press(`background-color: ${css(this.L.menu)}; border-radius: ${20 * s}px; padding: 0 ${18 * s}px; box-shadow: 0 8px 24px rgba(0,0,0,.4);`, () => {
                this.d.tell({do: "pin", key: a.id, on: !pin});
                m.destroy();
                this._small = null;
            }, {height: 44 * s, child: this.text(pin ? "Von der Leiste lösen" : "An die Leiste anheften", 14.5, 500)}), [X, Y] = ev.get_coords(), [px, py] = this._p.get_transformed_position();
            this._p.add_child(m);
            m.set_position(Math.min(X - px, this._p.width - 230 * s), Math.min(Y - py, this._p.height - 60 * s));
            return Clutter.EVENT_STOP;
        });
        return b;
    }

    _run(a) {
        this.done(() => a.act ? this.d.page("act", a.act) : this.d.launch(a.id) || this.d.page("launch", a.id));
    }
}

// ---------- Rechtsklick-Menü über einem Symbol
export class Menue extends Tafel {
    constructor(dock, source, l) {
        super(dock);
        this.source = source;
        this.round = 24;
        this._l = l;
    }

    at() {
        const s = this.s, m = this.monitor, w = Math.round(320 * s), a = this.from();
        this.box.set_height(-1);
        this.box.set_width(w);
        const h = Math.min(Math.ceil(this.box.get_preferred_height(w)[1]), m.height - 140 * s);
        return {x: Math.round(Math.max(8 * s, Math.min(m.width - w - 8 * s, a.x + a.w / 2 - w / 2))), y: Math.round(m.height - 128 * s - h), w, h: Math.round(h)};
    }

    fill() {
        const s = this.s, L = this.L;
        this.box.style = `padding: ${8 * s}px;`;
        for (const e of this._l) {
            if (e.hr) {
                this.box.add_child(new St.Widget({height: Math.max(1, Math.round(s)), style: `background-color: ${css(L.ink, .15)}; margin: ${6 * s}px ${12 * s}px;`}));
                continue;
            }
            const x = new St.BoxLayout({style: `spacing: ${13 * s}px;`}), t = this._lines(e);
            x.add_child(e.p ? this.d.glyph(e.p, 20) : new St.Widget({width: 20 * s}));
            x.add_child(t);
            const plain = `border-radius: ${16 * s}px; padding: ${(e.s ? 7 : 0) * s}px ${12 * s}px;`, b = this.press(plain, () => this.done(() => this.d.page("pick", e.i)), {child: x, x_align: Clutter.ActorAlign.FILL});
            if (!e.s)
                b.height = 40 * s;
            b.connect("notify::hover", () => (b.style = plain + (b.hover ? ` background-color: ${css(L.inn)};` : "")));
            this.box.add_child(b);
        }
    }

    _lines(e) {
        const x = new St.BoxLayout({vertical: true, y_align: C, x_expand: true});
        x.add_child(this.text(e.t, 14.5, e.bold ? 700 : 500));
        if (e.s)
            x.add_child(this.text(e.s, 12.5, 400, this.L.soft));
        return x;
    }
}
