// Leiste und Status, gezeichnet von GNOME selbst. Sie liegen über allen Programmen. Fenster, Programme, Akku, Ton, Netz und Uhr kommen
// direkt vom System. Von der Startseite kommen nur Symbole, Reihenfolge und Farben (web/nativ.js).
import Clutter from "gi://Clutter";
import Cogl from "gi://Cogl";
import GdkPixbuf from "gi://GdkPixbuf";
import GLib from "gi://GLib";
import Mtk from "gi://Mtk";
import Shell from "gi://Shell";
import St from "gi://St";
import * as Main from "resource:///org/gnome/shell/ui/main.js";
import {Avatar} from "./avatar.js";
import {Quadcast, belongs} from "./quadcast.js";
import {Glas, shadow} from "./glas.js";
import {System} from "./system.js";
import {Apps, Merk} from "./apps.js";
import {Menue, Schnell} from "./tafel.js";
import {Suche} from "./schreibtisch.js";
import {Vorschau} from "./vorschau.js";
import {Zaehler} from "./zaehler.js";
import {FORM} from "./zeichen.js";

const B = 58, GAP = 12, PAD = 13, HIGH = 84, LOW = 16, UP = 34, REACH = 176, SIDE = 90, OVER = 110, SMALL = .68, MORE = "+mehr";
const css = (c, a = 1) => `rgba(${Math.round(c[0])},${Math.round(c[1])},${Math.round(c[2])},${(c[3] ?? 1) * a})`;

/** Bereiche der Startseite, die eigene Programme sind */
const NATIV = {files: "raidpool-dateien.desktop", photos: "raidpool-fotos.desktop", media: "raidpool-medien.desktop", market: "raidpool-markt.desktop", machines: "raidpool-maschinen.desktop", settings: "raidpool-einstellungen.desktop", youtube: "raidpool-youtube.desktop", cal: "raidpool-kalender.desktop", mail: "raidpool-mail.desktop", office: "raidpool-papiere.desktop", storage: "raidpool-speicher.desktop", load: "raidpool-auslastung.desktop", backup: "raidpool-sicherung.desktop"};

export class Leiste {
    constructor(shell) {
        this._shell = shell;
        this._ids = [];
        this.merk = new Merk();
        this._pics = new Map();
        this._items = new Map();
        this._row = [];
        this._k = this._z = 1;
        this._mx = null;
        this._m = this._mv = this._a = this._av = 0;
        this._root = new St.Widget({reactive: false, visible: true, opacity: 0});
        this._shade = new St.Widget({reactive: false});
        this._glass = new Glas();
        this._hot = new St.Widget({reactive: true});
        this._front = new St.Widget({reactive: false});
        this._tip = new St.Label({opacity: 0, reactive: false});
        for (const a of [this._shade, this._glass, this._hot, this._front, this._tip])
            this._root.add_child(a);
        this._feel(this._hot, null);
        this._stat = new St.Widget({reactive: false, opacity: 0});
        this._sShade = new St.Widget({reactive: false});
        this._sGlass = new Glas();
        this._sBox = new St.BoxLayout({reactive: true, track_hover: true, accessible_name: "Status und Ausschalten"});
        for (const a of [this._sShade, this._sGlass, this._sBox])
            this._stat.add_child(a);
        this._sBox.connect("button-release-event", () => {
            this._safe(() => this.toggle(Schnell, this._stat));
            return Clutter.EVENT_STOP;
        });
        for (const a of [this._root, this._stat])
            Main.layoutManager.addChrome(a, {affectsStruts: false, trackFullscreen: true});
        this._room();
        this._run = new Clutter.Timeline({actor: this._root, duration: 1000, repeat_count: -1});
        this._run.connect("new-frame", () => this._safe(() => this._step()));
        this._on(global.display, "notify::focus-window", () => {   // Klick in ein Programm schließt offene Menüs der Startseite
            const w = global.display.focus_window;
            this.merk.used(w && Shell.WindowTracker.get_default().get_window_app(w)?.get_id());
            if (w && this._shell.windows().some(x => x.w === w))
                this.tell({do: "close"});
        });
        this.sys = new System(() => this._safe(() => {
            this._status();
            this._panel?.refresh?.();
        }));
        this._face = this._knob("Avatar", b => this._avatar(b));
        this._mic = this._knob("QuadCastSync", b => this._quad(b));
        this.avatar = new Avatar(() => this._safe(() => this._status()));
        this._on(global.display, "window-created", (_d, w) => this._near(w));
        this.quad = new Quadcast(() => this._safe(() => this._status()));
        this.zahl = new Zaehler(() => this._safe(() => {
            for (const r of this._row)
                r.hr || this._count(r);
            this._shown && this._draw();
        }));
        this._tick = GLib.timeout_add_seconds(GLib.PRIORITY_DEFAULT, 1, () => {
            this._safe(() => this._status());
            return GLib.SOURCE_CONTINUE;
        });
    }

    destroy() {
        this._dead = true;
        this._panel?.close(true);
        this.unpeek(true);
        for (const x of [this.sys, this.avatar, this.quad, this.zahl, this.merk]) {   // ein Fehler hier darf die Leiste nicht halb stehen lassen
            try {
                x.destroy();
            } catch (e) {
                logError(e, "Leiste");
            }
        }
        for (const f of [this._face, this._mic])
            f.get_parent() || f.destroy();
        this._run.stop();
        GLib.source_remove(this._tick);
        this._grab?.dismiss();
        global.window_group.set_size(-1, -1);
        for (const [o, id] of this._ids)
            o.disconnect(id);
        for (const a of [this._root, this._stat]) {
            Main.layoutManager.removeChrome(a);
            a.destroy();
        }
    }

    // Die Gruppe aller Fenster hat von sich aus keine Größe, ein Abbild davon bliebe leer
    _room() {
        global.window_group.set_size(global.stage.width, global.stage.height);
    }

    // Ein Fehler darf nie den Schreibtisch mitreißen: Dann verschwindet diese Leiste und die der Startseite erscheint wieder
    _safe(f) {
        if (this._dead)
            return;
        try {
            f();
        } catch (e) {
            logError(e, "Leiste");
            this._shell.dockGone();
        }
    }

    _on(o, s, f) {
        this._ids.push([o, o.connect(s, (...a) => this._safe(() => f(...a)))]);
    }

    tell(d) {
        this._shell.tell({k: "dock", ...d});
    }

    // Auftrag für die Startseite: Ihr Fenster bekommt dazu die Tastatur
    page(what, key) {
        this._shell.focusStart();
        this._shell.wish({k: "dock", do: what, key});
    }

    // ---------- Inhalt von der Startseite
    take(d, k) {
        this._safe(() => {
            if (d.hello)
                return this.tell({do: "here", neu: 3, avatar: 1, quad: 1, tisch: this._shell.tisch ? 1 : 0});
            for (const [n, b] of Object.entries(d.pics ?? {}))
                this._pics.set(n, this._picture(b));
            if (Object.keys(d.pics ?? {}).length)
                this._skey = "";   // neue Bilder, also auch das Statusfeld neu zeichnen
            if (d.desk)
                return this._shell.tisch?.nimm(d.desk, n => this._pics.get(n));
            if (d.suche) {
                if (d.suche.auf)
                    return this._shell.sucheAuf();
                return this._panel instanceof Suche ? this._panel.nimm(d.suche) : undefined;
            }
            if (d.apps)
                this.apps = d.apps;
            if (d.more)
                this.more = d.more;
            if (d.found)
                this.found = d.found;
            if (d.shop)
                this.shop = d.shop;
            if (d.apps || d.more || d.found || d.shop)
                return this._panel?.refresh?.();
            if (d.menu) {
                const i = this._items.get(d.menu.key);
                return this._open(new Menue(this, i?.a ?? this._hot, [...d.menu.l, ...this.zahl.menu(i?.e.app)]));
            }
            if (!d.l)
                return;
            this._scale = k;
            this._data = d;
            this._build();
            this.place();
            this.show();
            this._shell.repane();
            this._shell.tisch?.lege();
        });
    }

    show() {
        const on = !!this._data && !this._data.hide && this._shell.ready;
        if (on === this._shown)
            return;
        this._shown = on;
        this._front.visible = this._hot.visible = this._sBox.visible = on;
        for (const a of [this._root, this._stat])
            a.ease({opacity: on ? 255 : 0, duration: on ? 500 : 200, mode: Clutter.AnimationMode.EASE_OUT_QUAD});
    }

    /** Die Leiste macht der Suche Platz. */
    weiche(an) {
        if (this._shown)
            this._root.ease({opacity: an ? 0 : 255, duration: this.look?.still ? 0 : an ? 160 : 300, mode: Clutter.AnimationMode.EASE_OUT_QUAD});
    }

    _picture(b64) {
        const l = GdkPixbuf.PixbufLoader.new();
        l.write(GLib.base64_decode(b64));
        l.close();
        return this._content(l.get_pixbuf());
    }

    _content(p) {
        const c = St.ImageContent.new_with_preferred_size(p.width, p.height);
        c.set_bytes(p.read_pixel_bytes(), p.has_alpha ? Cogl.PixelFormat.RGBA_8888 : Cogl.PixelFormat.RGB_888, p.width, p.height, p.rowstride);
        return c;
    }

    _build() {
        const was = new Map(this._items), row = [];
        this._items.clear();
        if (was.has(MORE)) {   // gehört der Leiste selbst, nicht der Startseite
            this._items.set(MORE, was.get(MORE));
            was.delete(MORE);
        }
        // Eigene Programme haben schon ihr Symbol unter den Bereichen. Ihre Fenster bekommen nicht noch ein zweites
        const da = new Set(this._data.l.map(e => NATIV[e.k]).filter(Boolean)), l = this._data.l.filter(e => !(e.app && !NATIV[e.k] && da.has(e.app)));
        while (l.at(-1)?.hr)
            l.pop();
        for (const e of l) {
            if (e.hr) {
                row.push({hr: true, a: null});
                continue;
            }
            let i = was.get(e.k);
            if (i && !this._items.has(e.k))
                was.delete(e.k);
            else
                i = this._item(e.k);
            const nativ = NATIV[e.k];
            if (nativ && Shell.AppSystem.get_default().lookup_app(nativ))
                e.app = nativ;   // ein echtes Programm: startet und zeigt seine Fenster ohne die Startseite
            Object.assign(i, {e});
            this._items.set(e.k, i);
            row.push(i);
        }
        for (const i of was.values()) {
            if (this._hand?.i === i)
                this._let(false);
            i.dot.destroy();
            i.two.destroy();
            i.num.destroy();
            i.a.ease({opacity: 0, scale_x: .4, scale_y: .4, duration: 180, onStopped: () => i.a.destroy()});
        }
        for (const r of this._lines ?? [])
            r.destroy();
        this._lines = [];
        for (const r of row.filter(x => x.hr)) {
            r.a = new St.Widget({reactive: false});
            this._lines.push(r.a);
            this._front.insert_child_at_index(r.a, 0);
        }
        if (!this._hand)
            this._row = this._full = row;
        const L = this._data.look;
        this._tip.style = `background-color: rgba(22,24,28,.88); color: #fff; font-family: Roboto, sans-serif; font-weight: 600; font-size: ${13 * this._scale}px; padding: ${6 * this._scale}px ${13 * this._scale}px; border-radius: ${16 * this._scale}px;`;
        this._round = (L.square ? 30 : 42);
    }

    _item(key) {
        const i = {key, neu: true, a: new St.Widget({reactive: true, accessible_role: 43}), face: new Clutter.Actor(), dot: new St.Widget({reactive: false}), two: new St.Widget({reactive: false, opacity: 0}), num: new St.Label({reactive: false, visible: false}), u: 0, shift: 0};
        i.a.set_pivot_point(.5, 1);
        i.face.set_content_scaling_filters(Clutter.ScalingFilter.TRILINEAR, Clutter.ScalingFilter.LINEAR);
        i.a.add_child(i.face);
        for (const x of [i.a, i.dot, i.two, i.num])
            this._front.add_child(x);
        this._feel(i.a, i);
        return i;
    }

    // ---------- Plätze. Alle Maße in den Einheiten der Startseite, k macht daraus Bildpunkte
    place() {
        const m = Main.layoutManager.primaryMonitor, L = this._data?.look;
        if (!m || !L)
            return;
        this._room();
        this._status(true);
        // Neben dem Statusfeld ist Schluss: Erst werden die Symbole kleiner, dann wandern überzählige ins Menü „Weitere“. Das Statusfeld
        // schrumpft im selben Maß mit, beide sind immer gleich hoch und stehen auf einer Linie
        const s = this._scale, mw = m.width / s, free = mw - 44, wide = this._fold(free - SMALL * this._sw), z = Math.min(1, Math.floor(free / (wide + this._sw) * 200) / 200);
        if (z !== this._z) {
            this._z = z;
            this._status(true);
        }
        const room = free - this._sw * z, k = this._k = s * z, W = wide * z, side = Math.min(1.26 * UP * z, Math.max(0, room - W) / 2);
        this._up = Math.max(9, Math.min(UP, side / 1.26 / z));
        this._w = wide;
        const x = Math.round(m.x + Math.max(10 + side, Math.min((mw - W) / 2, 10 + room - W - side)) * s - SIDE * k), h = Math.round((OVER + HIGH + LOW) * k), y = m.y + m.height - h;
        this._root.set({x, y, width: Math.round((wide + 2 * SIDE) * k), height: h});
        this._x = x;
        const gy = Math.round(OVER * k), gw = Math.round((wide + 2 * SIDE) * k), gh = Math.round(HIGH * k);
        this._glass.set_position(0, gy);
        this._glass.lay(x, y + gy, gw, gh, L, k);
        this._front.set_size(gw, h);
        let c = SIDE + PAD;
        for (const r of this._row) {
            const w = r.hr ? 1 : B;
            r.c = c + w / 2;
            c += w + GAP;
            r.hr ? this._line(r) : this._dress(r);
        }
        this._draw();
        this.mark();
    }

    // Was in die Leiste passt. Offene Programme bleiben so lange wie möglich, zurück kommt die Breite
    _fold(room) {
        const size = l => l.reduce((n, r) => n + (r.hr ? 1 : B), 0) + GAP * (l.length - 1) + 2 * PAD, more = this._items.get(MORE);
        if (this._hand)
            return size(this._row);
        const l = [...this._full], out = [], open = new Set(this._shell.windows().map(w => w.app));
        const free = r => !r.hr && !r.e.fix && !r.e.act && !r.e.open && !(r.e.app && open.has(r.e.app)) && !["programs", "settings"].includes(r.key);
        while (size(l) + (out.length ? B + GAP : 0) > room / SMALL) {
            const i = l.findLastIndex(free), n = i >= 0 ? i : l.findLastIndex(r => !r.hr && !r.e.fix);
            if (n < 0)
                break;
            out.unshift(...l.splice(n, 1));
        }
        while (l.at(-1)?.hr)
            l.pop();
        this._out = out;
        if (out.length) {
            const i = more ?? this._item(MORE);
            i.e = {k: MORE, t: "Weitere", p: this._data.dots, fix: 1};
            this._items.set(MORE, i);
            l.push(i);
        } else if (more) {
            this._items.delete(MORE);
            for (const a of [more.a, more.dot, more.two, more.num])
                a.destroy();
        }
        this._row = l;
        for (const r of this._full) {
            const on = l.includes(r);
            r.a.visible = on;
            if (!r.hr) {
                r.dot.visible = r.two.visible = on;
                r.num.visible &&= on;
            }
        }
        return size(l);
    }

    _line(r) {
        const k = this._k;
        r.a.style = "background-color: rgba(255,255,255,.17);";
        r.a.set({x: Math.round(r.c * k), y: Math.round((OVER + (HIGH - 34) / 2) * k), width: Math.max(1, Math.round(k)), height: Math.round(34 * k)});
    }

    _dress(i) {
        const {e} = i, k = this._k, p = this._data.look.pad, x = (i.c - B / 2) * k, y = (OVER + (HIGH - B) / 2) * k, S = B * k;
        i.a.accessible_name = e.t;
        if (this._pics.has(e.p) && i.face.content !== this._pics.get(e.p))
            i.face.content = this._pics.get(e.p);
        i.face.set({x: -p * k, y: -p * k, width: S + 2 * p * k, height: S + 2 * p * k, opacity: e.gap ? 0 : Math.round(255 * (e.o ?? 1))});
        i.a.set({y, width: S, height: S, reactive: !e.gap});
        if (i === this._hand?.i)
            return;
        if (i.neu) {
            i.neu = false;
            i.x = x;
            if (this._shown) {
                i.a.opacity = 0;
                i.a.ease({opacity: 255, duration: 260, mode: Clutter.AnimationMode.EASE_OUT_QUAD});
            }
        }
        if (i.a.x !== x && this._shown && i.a.x && !this._data.look.still)
            i.a.ease({x, duration: 230, mode: Clutter.AnimationMode.EASE_OUT_QUINT});
        else
            i.a.x = x;
        this._count(i);
    }

    // Die Zahl am Symbol kommt von der Startseite oder vom Programm selbst
    _count(i) {
        const k = this._k, n = i.e.n || this.zahl.text(i.e.app);
        i.num.visible = !!n && i.a.visible && i !== this._hand?.i;
        if (n) {
            i.num.text = String(n);
            i.num.style = `background-color: #e5484d; color: #fff; font-family: Roboto, sans-serif; font-size: ${12 * k}px; font-weight: 700; padding: ${3 * k}px ${6 * k}px; border-radius: ${11 * k}px; min-width: ${9 * k}px; text-align: center;`;
        }
    }

    // Welche Programme offen sind, weiß GNOME selbst und sofort
    mark() {
        if (!this._data || this._dead)
            return;
        const k = this._k, wins = this._shell.windows();
        for (const {w} of wins) {   // GNOME lässt Fenster beim Ablegen dorthin gleiten
            const s = this._shell.spot(w);
            if (s)
                w.set_icon_geometry(new Mtk.Rectangle(s));
        }
        for (const r of this._row) {
            if (r.hr)
                continue;
            const l = r.e.app ? wins.filter(w => w.app === r.e.app) : null, act = l ? l.some(w => w.active && !w.min) : r.e.act, open = l ? l.length > 0 : r.e.open;
            const many = l?.length > 1, w = (act ? 16 : 14) * k * (many ? .62 : 1), h = 3 * k, y = (OVER + (HIGH + B) / 2 + 6) * k, x = r.c * k - w / 2 - (many ? w * .66 : 0), o = act ? 255 : open && r.key !== "home" ? 115 : 0;
            for (const [a, X, O] of [[r.dot, x, o], [r.two, x + w * 1.32, many ? 115 : 0]]) {   // zwei Striche: mehrere Fenster
                a.style = `background-color: ${css(this._data.look.ink)}; border-radius: ${2 * k}px;`;
                a.set({width: w, height: h, x: X, y});
                a.ease({opacity: O, duration: 200});
            }
        }
        this._show?.update();
    }

    // ---------- Vergrößern unter der Maus, dieselbe Formel wie auf der Startseite
    _grow(d) {
        return Math.abs(d) >= REACH ? 0 : (this._up ?? UP) * (Math.cos(d / REACH * Math.PI) + 1) / 2;
    }

    _push(d) {
        const c = Math.max(-REACH, Math.min(REACH, d));
        return (this._up ?? UP) / (B + GAP) * (c / 2 + REACH / (2 * Math.PI) * Math.sin(c / REACH * Math.PI));
    }

    _kick() {
        if (this._run.is_playing())
            return;
        this._last = GLib.get_monotonic_time();
        this._run.start();
    }

    _step() {
        const now = GLib.get_monotonic_time(), dt = Math.min(.032, (now - this._last) / 1e6 || .016), goal = this._mx === null ? 0 : 1, h = dt / 4;
        this._last = now;
        for (let n = 0; n < 4; n++) {
            this._av += ((goal - this._a) * 340 - this._av * 30) * h;
            this._a += this._av * h;
            if (this._mx !== null) {
                this._mv += ((this._mx - this._m) * 1600 - this._mv * 80) * h;
                this._m += this._mv * h;
            }
        }
        if (Math.abs(goal - this._a) < .001 && Math.abs(this._av) < .01 && (this._mx === null || Math.abs(this._mx - this._m) < .05 && Math.abs(this._mv) < 1)) {
            this._a = goal;
            this._av = this._mv = 0;
            if (this._mx !== null)
                this._m = this._mx;
            this._run.stop();
        }
        this._draw();
    }

    _draw() {
        const k = this._k, a = this._a, low = OVER + (HIGH + B) / 2;
        let l = 0, r = 0;
        this._row.forEach((i, n) => {
            const d = i.c - this._m, u = i.hr ? 0 : Math.max(0, this._grow(d) * a), x = this._push(d) * a;
            if (!n)
                l = u / 2 - x;
            if (n === this._row.length - 1)
                r = u / 2 + x;
            if (i.hr) {
                i.a.translation_x = x * k;
                return;
            }
            i.dot.translation_x = i.two.translation_x = x * k;
            i.u = u;
            i.shift = x;
            if (i !== this._hand?.i)
                i.a.set({scale_x: 1 + u / B, scale_y: 1 + u / B, translation_x: x * k});
            if (i.num.visible) {
                i.num.ensure_style();
                const w = i.num.get_preferred_width(-1)[1], h = i.num.get_preferred_height(-1)[1];
                i.num.set_position(Math.round((i.c + B / 2 + 5 + x + u / 2) * k - w), Math.round((low - 43 - u) * k - h));
            }
        });
        const box = [(SIDE - Math.max(0, l)) * k, 0, (this._w + Math.max(0, l) + Math.max(0, r)) * k, HIGH * k];
        this._glass.form(box, this._round * k);
        this._hot.set({x: box[0], y: OVER * k, width: box[2], height: box[3]});
        shadow(this._shade, box[0], OVER * k, box[2], box[3], this._round * k, 18 * k, 50 * k, .35);
        this._label();
    }

    _label() {
        const i = this._over, t = this._tip, k = this._k;
        if (!i?.e || i.e.gap || this._hand || this._hush === i || this._show) {
            if (t.opacity && !t._off) {
                t._off = true;
                t.ease({opacity: 0, duration: 120});
            }
            return;
        }
        if (t.text !== i.e.t)
            t.text = i.e.t;
        t.ensure_style();
        const w = t.get_preferred_width(-1)[1], h = t.get_preferred_height(-1)[1];
        t.set_position(Math.round((i.c + i.shift) * k - w / 2), Math.round((OVER + (HIGH + B) / 2 - 70 - i.u) * k - h));
        if (t._off !== false) {
            t._off = false;
            t.ease({opacity: 255, duration: 160});
        }
    }

    // ---------- Maus und Finger
    _feel(a, i) {
        const at = ev => ev.get_coords();
        a.connect("enter-event", (_a, ev) => this._safe(() => this._hover(at(ev)[0], i, at(ev)[1])));
        a.connect("motion-event", (_a, ev) => {
            this._safe(() => this._press ? this._pull(...at(ev)) : this._hover(at(ev)[0], i, at(ev)[1]));
            return Clutter.EVENT_STOP;
        });
        a.connect("leave-event", (_a, ev) => this._safe(() => {
            const to = ev.get_related();
            if (this._press || to && this._root.contains(to))
                return;
            this._leave();
        }));
        a.connect("button-press-event", (_a, ev) => {
            this._safe(() => {
                const t = i ?? this._over;   // zwischen zwei Symbolen gilt das, dessen Name gerade dasteht
                if (!t || t.e.gap || ev.get_button() !== 1)
                    return;
                const [x, y] = at(ev);
                this._press = {i: t, x, y};
                t.face.ease({opacity: Math.round(200 * (t.e.o ?? 1)), duration: 60});
                this._grab = global.stage.grab(t.a);
            });
            return Clutter.EVENT_STOP;
        });
        a.connect("button-release-event", (_a, ev) => {
            this._safe(() => {
                const p = this._press, b = ev.get_button(), t = i ?? this._over;
                if (b === 3 && t && !p)
                    return this._menu(t);
                if (b === 2 && t?.e.app)
                    return this._launch(t);
                if (b !== 1 || !p)
                    return;
                const [x, y] = at(ev);
                this._free();
                if (this._hand)
                    return this._let(true);
                if (Math.hypot(x - p.x, y - p.y) < 12 * this._k)
                    this._click(p.i);
                if (!this._inside(x, y))
                    this._leave();
            });
            return Clutter.EVENT_STOP;
        });
        a.connect("scroll-event", (_a, ev) => {   // Mausrad über dem Symbol: durch die Fenster blättern
            this._safe(() => {
                const d = ev.get_scroll_direction(), n = d === Clutter.ScrollDirection.UP ? -1 : d === Clutter.ScrollDirection.DOWN ? 1 : 0, l = this.windowsOf(i ?? this._over);
                if (n && l.length > 1)
                    l[(l.findIndex(w => w.active) + n + l.length) % l.length].w.activate(global.get_current_time());
            });
            return Clutter.EVENT_STOP;
        });
        a.connect("touch-event", (_a, ev) => {
            if (ev.type() === Clutter.EventType.TOUCH_END && i)
                this._safe(() => this._click(i));
            return Clutter.EVENT_STOP;
        });
    }

    _free() {
        const p = this._press;
        this._press = null;
        this._grab?.dismiss();
        this._grab = null;
        p?.i.face.ease({opacity: Math.round(255 * (p.i.e.o ?? 1)), duration: 120});
    }

    _inside(x, y) {
        const [X, Y] = this._hot.get_transformed_position();
        return x >= X && y >= Y - UP * this._k && x < X + this._hot.width && y < Y + this._hot.height;
    }

    _hover(x, i, y) {
        const c = (x - this._x) / this._k;
        if (this._mx === null && this._a < .05) {
            this._m = c;
            this._mv = 0;
        }
        this._mx = c;
        this._over = i ?? this._row.find(r => !r.hr && Math.abs(r.c + r.shift - c) < (B + r.u + GAP) / 2) ?? null;
        this._kick();
        this._label();
        const up = y < this._y - .5;   // unterwegs nach oben zur Vorschau, dann zählen Symbole am Weg nicht
        this._y = y;
        this._peek(this._over, up);
    }

    _leave() {
        this._mx = this._over = this._hush = null;
        this._kick();
        this._label();
        this._peek(null);
    }

    // ---------- Vorschau der Fenster: kurz verweilen öffnet sie, Klick sofort
    windowsOf(i) {
        const l = i?.e?.app ? this._shell.windows().filter(w => w.app === i.e.app) : [];
        return l.sort((a, b) => a.w.get_stable_sequence() - b.w.get_stable_sequence());
    }

    /** Mitte des Symbols und Oberkante über dem vergrößerten Symbol. */
    spotOf(i) {
        return {x: this._x + i.c * this._k, y: this._root.y + (OVER + (HIGH - B) / 2 - (this._up ?? UP)) * this._k};
    }

    _later(ms, f) {
        if (this._wait)
            GLib.source_remove(this._wait);
        this._wait = f ? GLib.timeout_add(GLib.PRIORITY_DEFAULT, ms, () => {
            this._wait = 0;
            this._safe(f);
            return GLib.SOURCE_REMOVE;
        }) : 0;
        this._next = null;
    }

    _peek(i, up) {
        if (this._press || this._hand || this._panel || this._hush && this._hush === i)
            return;
        const many = this.windowsOf(i).length > 1;
        if (this._show?.item === i && i)
            return this._later(0, null);
        if (many) {
            if (this._next === i && !(up && this._show))
                return;
            this._later(this._show ? 220 : 340, () => this.peek(i));
            this._next = i;
        } else if (this._show && (this._next !== false || up)) {
            this._later(480, () => this.unpeek());
            this._next = false;
        } else if (!this._show) {
            this._later(0, null);
        }
    }

    peek(i) {
        this._later(0, null);
        if (this._show?.item === i)
            return;
        this._show?.close(true);
        this._show = new Vorschau(this, i);
        this._label();
    }

    unpeek(now) {
        this._later(0, null);
        this._show?.close(now);
    }

    unpeeked(v) {
        if (this._show === v)
            this._show = null;
    }

    /** Maus steht auf der Vorschau oder hat sie verlassen. */
    held(on) {
        on ? this._later(0, null) : this._later(400, () => this.unpeek());
    }

    // Offene Programme: vorn wird abgelegt, dahinter kommt nach vorn, bei mehreren Fenstern öffnet sich die Vorschau
    _menu(i) {
        this.unpeek(true);
        this._hush = i;   // der Name würde das Menü verdecken
        if (i.key === MORE)
            return;
        this._label();
        this.page("menu", i.key);
    }

    _click(i) {
        const t = global.get_current_time();
        if (i.key === MORE)
            return this._open(new Menue(this, i.a, this._out.map(o => ({t: o.e.t, face: o.e.p, f: () => this._click(o)}))));
        if (i.key === "programs")
            return this.toggle(Apps, i.a);
        if (!i.e.app)
            return this.page("click", i.key);
        this.tell({do: "close"});
        const l = this.windowsOf(i);
        if (!l.length)
            return this._launch(i);
        if (l.length > 1)   // mehrere Fenster: zeigen und wählen lassen
            return this.peek(i);
        l[0].active && !l[0].min ? l[0].w.minimize() : l[0].w.activate(t);
    }

    _launch(i) {
        if (!this.launch(i.e.app))
            return this.page("click", i.key);
        // Kurzes Hüpfen als Antwort, bis das Fenster da ist
        if (!this._data.look.still)
            i.face.ease({translation_y: -16 * this._k, duration: 170, mode: Clutter.AnimationMode.EASE_OUT_QUAD, onComplete: () => i.face.ease({translation_y: 0, duration: 420, mode: Clutter.AnimationMode.EASE_OUT_BOUNCE})});
    }

    /** Wo liegt das Symbol dieses Fensters? */
    spot(key, app) {
        const i = this._row.find(r => !r.hr && (key ? r.key === key : r.e.app && r.e.app === app)) ?? this._row[0], k = this._k;
        return i?.a && this._shown ? {x: Math.round(this._x + (i.c - B / 2) * k), y: Math.round(this._root.y + (OVER + (HIGH - B) / 2) * k), width: Math.round(B * k), height: Math.round(B * k)} : null;
    }

    launch(id) {
        const app = /chrome/i.test(id) ? null : Shell.AppSystem.get_default().lookup_app(id);   // Chrome startet über die Startseite, die ihm vorher die Farben gibt
        if (!app)
            return false;
        app.state === Shell.AppState.RUNNING && app.can_open_new_window() ? app.open_new_window(-1) : app.activate();
        return true;
    }

    // ---------- Tafeln: Schnellmenü, Programme und Menüs, immer nur eine zugleich
    toggle(Kind, from) {
        const was = this._panel;
        if (was) {
            was.close();
            if (was instanceof Kind)
                return;
        }
        this.tell({do: "close"});
        this._open(new Kind(this, from));
    }

    _open(p) {
        this.unpeek(true);
        this._panel?.close(true);
        this._panel = p;
        p.show();
    }

    closed(p) {
        if (this._panel === p)
            this._panel = null;
    }

    /** Klick neben eine Tafel. Trifft er die Leiste, gilt er gleich ihr. */
    pass(x, y, p) {
        const [X, Y] = this._stat.get_transformed_position();
        if (x >= X && y >= Y && x < X + this._stat.width && y < Y + this._stat.height)
            return this._on1(this._face, x) ? p.source === this._face || this._avatar(1) : this._on1(this._mic, x) ? p.source === this._mic || this._quad(1) : p instanceof Schnell || this.toggle(Schnell, this._stat);
        if (!this._inside(x, y))
            return;
        const c = (x - this._x) / this._k, i = this._row.find(r => !r.hr && Math.abs(r.c - c) < B / 2);
        if (i && !(p instanceof Apps && i.key === "programs"))
            this._click(i);
    }

    get look() {
        return this._data?.look;
    }

    get scale() {
        return this._scale;
    }

    picture(n) {
        return this._pics.get(n);
    }

    get shell() {
        return this._shell;
    }

    /** Kleines Zeichen, on = in der Farbe für eingeschaltete Flächen oder in einer eigenen. */
    glyph(n, size = 22, on = false) {
        const s = Math.round(size * this._scale), form = FORM[n];
        if (form) {
            const L = this._data.look, c = n === "update" ? [255, 166, 77] : n === "download" ? [90, 162, 255] : Array.isArray(on) ? on : on ? L.on : L.ink;
            const w = new St.DrawingArea({width: s, height: s, x_align: Clutter.ActorAlign.CENTER, y_align: Clutter.ActorAlign.CENTER});
            w.connect("repaint", () => {
                const x = w.get_context(), f = w.get_surface_size()[0] / 24, t = form.split(" ");
                x.scale(f, f);
                x.setSourceRGBA(c[0] / 255, c[1] / 255, c[2] / 255, 1);
                const q = (i, m) => t.slice(i + 1, i + 1 + m).map(Number);
                for (let i = 0; i < t.length;) {
                    if (t[i] === "M")
                        x.moveTo(...q(i, 2));
                    else if (t[i] === "L")
                        x.lineTo(...q(i, 2));
                    else if (t[i] === "C")
                        x.curveTo(...q(i, 6));
                    else
                        x.closePath();
                    i += {M: 3, L: 3, C: 7}[t[i]] ?? 1;
                }
                x.fill();
                x.$dispose();
            });
            return w;
        }
        const g = this._data?.glyphs, c = this._pics.get(g?.[on ? `${n}:on` : n] ?? n);
        return new St.Widget({content: c ?? null, width: s, height: s, x_align: Clutter.ActorAlign.CENTER, y_align: Clutter.ActorAlign.CENTER});
    }

    face(p, size) {
        const o = this._data.look.pad, a = new Clutter.Actor({width: size, height: size, x_align: Clutter.ActorAlign.CENTER}), k = size / B, f = new Clutter.Actor({content: this._pics.get(p) ?? null, x: -o * k, y: -o * k, width: size + 2 * o * k, height: size + 2 * o * k});
        f.set_content_scaling_filters(Clutter.ScalingFilter.TRILINEAR, Clutter.ScalingFilter.LINEAR);
        a.add_child(f);
        return a;
    }

    // ---------- Verschieben und Herausziehen
    _pull(x, y) {
        const p = this._press, k = this._k;
        if (!this._hand) {
            if (p.i.e.fix || Math.hypot(x - p.x, y - p.y) < 8 * k)
                return;
            this.unpeek(true);
            this._hand = {i: p.i, first: this._row.map(r => r.key)};
            this._mx = this._over = null;
            this._kick();
            this._label();
            this._front.set_child_above_sibling(p.i.a, null);
            p.i.num.visible = false;
            p.i.dot.opacity = 0;
        }
        const h = this._hand, i = h.i, Y = this._root.y + OVER * k;
        h.out = y < Y - 90 * k && !!i.e.go;
        i.a.set({translation_x: x - this._x - i.a.x - B * k / 2, translation_y: y - Y - HIGH * k / 2});
        i.a.set({scale_x: h.out ? .85 : 1.12, scale_y: h.out ? .85 : 1.12, opacity: h.out ? 115 : 255});
        if (y < Y - 90 * k)
            return;
        const c = (x - this._x) / k, from = this._row.indexOf(i), rest = this._row.filter(r => r !== i), can = rest.map((r, n) => [r, n]).filter(([r]) => !r.hr && !r.e.fix);
        const next = can.find(([r]) => c < r.c), last = can[can.length - 1], to = next ? next[1] : last ? last[1] + 1 : from;
        if (to === from)
            return;
        const at = i.a.x + i.a.translation_x;
        rest.splice(to, 0, i);
        this._row = rest;
        this.place();
        i.a.x = (i.c - B / 2) * k;
        i.a.translation_x = at - i.a.x;
    }

    _let(ok) {
        const h = this._hand, i = h.i;
        this._hand = null;
        this._full = [...this._row.filter(r => r.key !== MORE), ...this._out ?? []];
        if (ok && h.out) {
            this._full = this._full.filter(r => r !== i);
            this._row = this._row.filter(r => r !== i);
            this._items.delete(i.key);
            i.dot.destroy();
            i.two.destroy();
            i.num.destroy();
            i.a.ease({opacity: 0, scale_x: .5, scale_y: .5, duration: 200, onStopped: () => i.a.destroy()});
            this.tell({do: "out", key: i.key});
        } else {
            i.a.ease({translation_x: 0, translation_y: 0, scale_x: 1, scale_y: 1, opacity: 255, duration: 240, mode: Clutter.AnimationMode.EASE_OUT_BACK});
            if (ok && this._row.map(r => r.key).join() !== h.first.join())
                this.tell({do: "order", l: this._full.filter(r => !r.hr && !r.e.fix).map(r => r.key)});
        }
        this.place();
    }

    // ---------- Status: Netz, Ton, Akku und Uhr kommen direkt vom System
    _icon(n) {
        return this.glyph(n, 21 * this._z);
    }

    // Der Avatar hat im Statusfeld ein eigenes Symbol: Klick beginnt und beendet das Gespräch, Rechtsklick öffnet sein Menü
    _avatar(button) {
        if (button === 3)
            return this._open(new Menue(this, this._face, this.avatar.menu()));
        this._panel?.close();
        this.avatar.run(this.avatar.state?.open ? "close" : "toggle");
    }

    // QuadCastSync ebenso: Klick öffnet die Einstellungen, Rechtsklick das Menü
    _quad(button) {
        if (button === 3)
            return this._open(new Menue(this, this._mic, this.quad.menu()));
        this._panel?.close();
        this.quad.run("settings");
    }

    // Unter Wayland darf sich ein Programm nicht selbst hinsetzen. Das Schnellmenü von QuadCastSync kommt darum hier über das Statusfeld
    _near(w) {
        const id = w.connect("shown", () => {
            w.disconnect(id);
            this._safe(() => {
                if (!belongs(w) || !/Schnellmenü/.test(w.get_title() ?? ""))
                    return;
                const r = w.get_frame_rect(), m = Main.layoutManager.primaryMonitor;
                w.move_frame(true, Math.max(m.x, Math.round(this._stat.x + this._stat.width - r.width)), Math.max(m.y, Math.round(this._stat.y - 12 * this._scale - r.height)));
            });
        });
    }

    /** Eigenes Symbol im Statusfeld. */
    _knob(name, f) {
        const a = new St.Widget({reactive: true, track_hover: true, layout_manager: new Clutter.BinLayout(), y_align: Clutter.ActorAlign.CENTER, accessible_name: name, accessible_role: 43});
        a.connect("button-press-event", () => Clutter.EVENT_STOP);
        a.connect("button-release-event", (_a, ev) => {
            this._safe(() => f(ev.get_button()));
            return Clutter.EVENT_STOP;
        });
        a.connect("touch-event", (_a, ev) => {
            if (ev.type() === Clutter.EventType.TOUCH_END)
                this._safe(() => f(1));
            return Clutter.EVENT_STOP;
        });
        a.connect("notify::hover", () => this._safe(() => this._faceBack(a)));
        return a;
    }

    _on1(a, x) {
        if (!a.get_parent())
            return false;
        const X = a.get_transformed_position()[0];
        return x >= X && x < X + a.width;
    }

    _faceBack(a) {
        const s = this._scale * this._z;
        a.style = `border-radius: ${21 * s}px; width: ${42 * s}px; height: ${42 * s}px;${a.hover ? ` background-color: ${css(this._data.look.inn)};` : ""}`;
    }

    _micIn(b) {
        const s = this.quad.state, g = this.glyph(s?.muted ? "microphone-off" : "microphone", 24 * this._z, this.quad.color ?? false);
        this._mic.destroy_all_children();
        g.x_expand = g.y_expand = true;
        g.opacity = s?.connected ? 255 : 100;
        this._mic.add_child(g);
        this._mic.accessible_name = s ? `QuadCastSync, ${s.connected ? s.state : "Mikrofon nicht verbunden"}` : "QuadCastSync, nicht gestartet";
        this._faceBack(this._mic);
        b.add_child(this._mic);
    }

    _faceIn(b) {
        const s = this.avatar.state, on = !!s?.open, g = this.glyph("avatar", 24 * this._z, on && [90, 162, 255]);
        this._face.destroy_all_children();
        g.x_expand = g.y_expand = true;
        g.opacity = s?.link === "up" ? s.quiet ? 150 : 255 : this.avatar.starting ? 170 : 100;
        this._face.add_child(g);
        this._face.accessible_name = s ? `${s.name}, ${s.status}` : "Avatar, nicht gestartet";
        this._faceBack(this._face);
        b.add_child(this._face);
    }

    _status(all) {
        const L = this._data?.look, m = Main.layoutManager.primaryMonitor, S = this.sys, X = this._data?.extra;
        if (!L || !m)
            return;
        const now = new Date(), time = now.toLocaleTimeString("de-DE", {hour: "2-digit", minute: "2-digit"}), day = now.toLocaleDateString("de-DE", {weekday: "short", day: "numeric", month: "short"});
        const step = Math.round((S.bat ?? 0) / 10) * 10, bat = S.plug ? "battery-charging" : S.bat > 95 ? "battery" : S.bat < 8 ? "battery-alert" : `battery-${Math.min(90, Math.max(10, step))}`;
        const key = JSON.stringify([time, day, S.net, S.vol > 0, S.mute, S.bat, S.plug, this.avatar.there, this.avatar.starting, this.avatar.state, this.quad.there, this.quad.state, X, L, this._scale, this._z, m.width, m.height, m.x, m.y, Object.keys(this._data.glyphs ?? {}).length]);
        if (key === this._skey)
            return;
        this._skey = key;
        const s = this._scale * this._z, b = this._sBox;
        for (const f of [this._face, this._mic])
            f.get_parent() && b.remove_child(f);
        b.destroy_all_children();
        b.style = `padding: 0 ${26 * s}px; spacing: ${20 * s}px;`;
        const st = new St.BoxLayout({style: `spacing: ${12 * s}px;`, y_align: Clutter.ActorAlign.CENTER});
        const add = n => {
            const i = this._icon(n);
            if (i)
                st.add_child(i);
        };
        add(S.net ?? "wifi-off");
        if (S.vol !== null && S.vol !== undefined)
            add(S.mute || !S.vol ? "volume-off" : "volume-high");
        if (S.bat !== null && S.bat !== undefined) {
            add(bat);
            st.add_child(new St.Label({text: `${S.bat} %`, y_align: Clutter.ActorAlign.CENTER, style: `font-family: Roboto, sans-serif; font-size: ${15 * s}px; font-weight: 700; color: ${css(L.ink)};`}));
        }
        if (X.load)
            add("download");
        if (X.updates)
            add("update");
        if (this.avatar.there)
            this._faceIn(b);
        if (this.quad.there)
            this._micIn(b);
        b.add_child(st);
        const uh = new St.BoxLayout({vertical: true, y_align: Clutter.ActorAlign.CENTER});
        uh.add_child(new St.Label({text: time, x_align: Clutter.ActorAlign.END, style: `font-family: Roboto, sans-serif; font-size: ${20 * s}px; font-weight: 600; color: ${css(L.ink)};`}));
        uh.add_child(new St.Label({text: day, x_align: Clutter.ActorAlign.END, style: `font-family: Roboto, sans-serif; font-size: ${13 * s}px; color: ${css(L.soft)};`}));
        b.add_child(uh);
        b.set_width(-1);
        for (const t of [b, ...b.get_children(), ...st.get_children(), ...uh.get_children()])   // sonst misst GNOME noch mit der Standardschrift
            t.ensure_style?.();
        const w = Math.ceil(b.get_preferred_width(-1)[1]), h = Math.round(HIGH * s), x = Math.round(m.x + m.width - 20 * s - w), y = Math.round(m.y + m.height - (HIGH + LOW) * s), r = this._round * s;
        const moved = this._sw !== w / s;
        this._sw = w / s;
        this._stat.set({x, y, width: w, height: h});
        b.set({x: 0, y: 0, width: w, height: h});
        shadow(this._sShade, 0, 0, w, h, r, 18 * s, 50 * s, .35);
        this._sGlass.lay(x, y, w, h, L, s);
        this._sGlass.form([0, 0, w, h], r);
        if (moved && !all)
            this.place();
    }
}
