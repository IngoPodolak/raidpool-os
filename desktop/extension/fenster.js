// Programmfenster und die Fenster der Startseite sind ein System. Die Startseite entscheidet, wohin ein Fenster kommt (wm.js).
// Hier steht nur, was der Schreibtisch dafür tun muss: Ziehen melden, Plätze setzen, Vorschau zeichnen und
// Programmfenster dort ausschneiden, wo ein Fenster der Startseite, die Leiste oder ein Menü darüberliegt.
import Clutter from "gi://Clutter";
import Cogl from "gi://Cogl";
import Gio from "gi://Gio";
import GLib from "gi://GLib";
import GObject from "gi://GObject";
import Meta from "gi://Meta";
import Shell from "gi://Shell";
import St from "gi://St";
import * as Main from "resource:///org/gnome/shell/ui/main.js";
import {behind, Glas, shadow, Stueck} from "./glas.js";

const MAX = 20, TILER = /tiling|tilingshell|gtile/i;
const KEYS = {"<Super>Left": "left", "<Super>Right": "right", "<Super>Up": "up", "<Super>Down": "down"};

// Zeichnet ein Fenster mit abgerundeten Löchern und weichem Schatten an deren Rand
const Holes = GObject.registerClass(class RaidpoolHoles extends Shell.GLSLEffect {
    vfunc_build_pipeline() {
        const holes = [...Array(MAX).keys()];
        this.add_glsl_snippet(Shell.SnippetHook?.FRAGMENT ?? Cogl.SnippetHook.FRAGMENT,
            `uniform vec2 size; uniform vec4 f; uniform float fr; ${holes.map(i => `uniform vec4 h${i}; uniform float r${i};`).join(" ")}
             float away(vec2 p, vec4 h, float r) { vec2 q = abs(p - h.xy - h.zw * .5) - h.zw * .5 + r; return length(max(q, 0.)) + min(max(q.x, q.y), 0.) - r; }`,
            `vec2 p = cogl_tex_coord_in[0].xy * (size + 3.) - 2.; float d = 1e5;
             ${holes.map(i => `if (h${i}.z > 0.) d = min(d, away(p, h${i}, r${i}));`).join("\n")}
             float e = away(p, f, fr);
             if (f.z > 0. && e > -1. && e <= 0.) cogl_color_out.rgb = mix(cogl_color_out.rgb, vec3(cogl_color_out.a), .13);
             float shade = 1. - .34 * exp(-max(d, 0.) / 16.);
             cogl_color_out = vec4(cogl_color_out.rgb * shade, cogl_color_out.a) * smoothstep(-.6, .6, d);`, false);
    }

    set(w, h, list, rim) {
        this._at ??= {};
        const loc = n => this._at[n] ??= this.get_uniform_location(n);
        this.set_uniform_float(loc("size"), 2, [w, h]);
        this.set_uniform_float(loc("f"), 4, rim ? rim.slice(0, 4) : [0, 0, 0, 0]);   // der feine Rand des Fensters bleibt auch mit Löchern stehen
        this.set_uniform_float(loc("fr"), 1, [rim?.[4] ?? 0]);
        for (let i = 0; i < MAX; i++) {
            const r = list[i];
            this.set_uniform_float(loc(`h${i}`), 4, r ? r.slice(0, 4) : [0, 0, 0, 0]);
            this.set_uniform_float(loc(`r${i}`), 1, [r ? Math.min(r[4], r[2] / 2, r[3] / 2) : 0]);
        }
        this.queue_repaint();
    }
});

// Ecke eines Fensters: Außerhalb des Bogens kommt zu sehen, was dahinter liegt
const Round = GObject.registerClass(class RaidpoolRound extends Shell.GLSLEffect {
    vfunc_build_pipeline() {
        this.add_glsl_snippet(Shell.SnippetHook?.FRAGMENT ?? Cogl.SnippetHook.FRAGMENT, "uniform float r; uniform vec2 c;",
            "float d = distance(cogl_tex_coord_in[0].xy * r, c); cogl_color_out *= smoothstep(r - .6, r + .6, d);", false);
    }

    set(r, x, y) {
        this.set_uniform_float(this.get_uniform_location("r"), 1, [r]);
        this.set_uniform_float(this.get_uniform_location("c"), 2, [x * r, y * r]);
        this.queue_repaint();
    }
});

// Browser zeichnen ihren Kopf selbst und immer deckend. Hier wird genau dessen Grundfarbe durchsichtig: Sie wird bei jedem Bild oben im Fenster
// abgelesen, stimmt also bei jedem Design des Browsers. Schrift, Zeichen und die Webseite darunter bleiben, wie sie sind
const KOPF = 87, LESEZEICHEN = 33, KNOEPFE = 100, TABS = 41;   // Maße des Browsers
const Klar = GObject.registerClass(class RaidpoolKlar extends Shell.GLSLEffect {
    vfunc_build_pipeline() {
        this.add_glsl_snippet(Shell.SnippetHook?.FRAGMENT ?? Cogl.SnippetHook.FRAGMENT,
            `uniform vec2 size; uniform vec4 f; uniform vec4 opt; uniform vec4 tint;
             vec3 at(vec2 p) { return texture2D(cogl_sampler0, (f.xy + p + 2.) / (size + 3.)).rgb; }`,
            `vec2 q = cogl_tex_coord_in[0].xy * (size + 3.) - 2. - f.xy;
             if (q.x >= 0. && q.y >= 0. && q.x < f.z && q.y < opt.x) {
                 float k = opt.y; vec3 c = cogl_color_out.rgb;
                 vec3 a = at(vec2(f.z - ${KNOEPFE + 5}. * k, 6. * k)), b = at(vec2(2.5 * k, 54. * k));
                 float da = distance(c, a), db = distance(c, b), t = clamp(min(da, db) * 4. - .04, 0., 1.);
                 // Ein heller Browser bekommt helles Glas, sonst wäre seine dunkle Schrift nicht zu lesen
                 vec4 w = dot(a, vec3(.299, .587, .114)) > .55 ? vec4(1., 1., 1., .72) : vec4(.086, .094, .11, .65);
                 if (opt.z > 0. && q.x > f.z - ${KNOEPFE}. * k && q.y < ${TABS - 2}. * k) { t = 0.; da = 0.; db = 1.; w = tint; }
                 vec4 g = vec4(w.rgb * w.a, w.a);
                 if (db < da) g = mix(g, vec4(1.), .085);
                 cogl_color_out = mix(g, cogl_color_out, t) * cogl_color_out.a;
             }`, false);
    }

    set(size, f, high, k, buttons, hell) {
        this._at ??= {};
        const put = (n, v) => this.set_uniform_float(this._at[n] ??= this.get_uniform_location(n), v.length, v);
        put("size", size);
        put("f", f);
        put("opt", [high, k, buttons ? 1 : 0, 0]);
        put("tint", hell ? [1, 1, 1, .72] : [22 / 255, 24 / 255, 28 / 255, .65]);
        this.queue_repaint();
    }
});

/** Knopf zum Ablegen, Vergrößern oder Schließen, gezeichnet wie in den eigenen Programmen. */
const knopf = (art, d, ink, f) => {
    const c = `rgba(${ink.slice(0, 3).map(Math.round).join(",")},`, look = on => `border-radius: ${d}px; padding: 0; background-color: ${c}${on ? .22 : .12});`;
    const b = new St.Button({width: d, height: d, style: look(false)}), z = new St.DrawingArea({x_expand: true, y_expand: true});
    z.connect("repaint", () => {
        const g = z.get_context(), [w, h] = z.get_surface_size(), m = Math.round(Math.min(w, h) * .18), x = w / 2, y = h / 2;
        g.setSourceRGBA(ink[0] / 255, ink[1] / 255, ink[2] / 255, 1);
        g.setLineWidth(Math.max(1.4, d * .062));
        if (art === "minus") {
            g.moveTo(x - m, y);
            g.lineTo(x + m, y);
        } else if (art === "auf") {
            g.rectangle(x - m, y - m, 2 * m, 2 * m);
        } else {
            g.moveTo(x - m, y - m);
            g.lineTo(x + m, y + m);
            g.moveTo(x + m, y - m);
            g.lineTo(x - m, y + m);
        }
        g.stroke();
        g.$dispose();
    });
    b.set_child(z);
    b.connect("notify::hover", () => b.set_style(look(b.hover)));
    b.connect("clicked", f);
    return b;
};

// Tut nichts. Aber was unter einem Fenster mit Effekt liegt, zeichnet der Schreibtisch immer mit, auch dort, wo er es für verdeckt hält
const Open = GObject.registerClass(class RaidpoolOpen extends Clutter.Effect {});

// Was von einem Rechteck übrig bleibt, wenn man ein anderes herausnimmt
const minus = (a, b) => {
    const x = Math.max(a[0], b[0]), y = Math.max(a[1], b[1]), X = Math.min(a[0] + a[2], b[0] + b[2]), Y = Math.min(a[1] + a[3], b[1] + b[3]);
    if (X - x < 1 || Y - y < 1)
        return null;
    return [[a[0], a[1], a[2], y - a[1]], [a[0], Y, a[2], a[1] + a[3] - Y], [a[0], y, x - a[0], Y - y], [X, y, a[0] + a[2] - X, Y - y]].filter(r => r[2] > 1 && r[3] > 1);
};

export class Fenster {
    constructor(shell) {
        this._shell = shell;
        this._ids = [];
        this._cuts = new Map();   // Fenster -> {over, box, effect, strips}
        this._watch = new Map();
        this._keys = new Map();
        this._skins = new Map();
        this._panes = new Map();   // Fenster mit Glas -> {glass, shade, teile}. Bei Browsern dazu bild: der durchsichtige Kopf, der über dem Fenster liegt
        // Eigene Fenster wachsen aus ihrem Symbol, die übliche Bewegung von GNOME entfällt dafür
        const wm = Main.wm, own = w => this._shell.own(w), was = this._was = wm._shouldAnimateActor;
        wm._shouldAnimateActor = function (a, types) {
            if (a.meta_window && shell.istStart(a.meta_window))   // sie kommt verborgen und blendet erst ein, wenn sie fertig ist
                return false;
            return a.meta_window && !a.meta_window._raidpoolBorn && own(a.meta_window) ? false : was.call(this, a, types);
        };
        this._r = 20;
        this._px = 1;
        this._grab = null;
        this._on(global.display, "grab-op-begin", (...a) => this._begin(...a));
        this._on(global.display, "grab-op-end", (...a) => this._end(...a));
        this._on(Main.extensionManager, "extension-state-changed", (_m, e) => this._noTiler(e));
        this._on(global.display, "restacked", () => {
            for (const [w, k] of this._skins) {
                this._above(w, k);
                this._fit(w);
            }
            this.panes();
        });
        this._idle = GLib.idle_add(GLib.PRIORITY_DEFAULT_IDLE, () => {
            this._idle = 0;
            for (const e of Main.extensionManager._extensions?.values?.() ?? [])
                this._noTiler(e);
            return GLib.SOURCE_REMOVE;
        });
        // Andocken von GNOME aus, sonst mischen sich zwei Systeme ein
        const set = (schema, f) => {
            try {
                if (Gio.SettingsSchemaSource.get_default().lookup(schema, true))
                    f(new Gio.Settings({schema_id: schema}));
            } catch (e) {
                logError(e, schema);
            }
        };
        set("org.gnome.mutter", s => ["edge-tiling", "auto-maximize"].forEach(k => s.get_boolean(k) && s.set_boolean(k, false)));   // große neue Fenster nicht von allein maximieren
        set("org.gnome.mutter.keybindings", s => ["toggle-tiled-left", "toggle-tiled-right"].forEach(k => s.set_strv(k, [])));
        set("org.gnome.desktop.wm.keybindings", s => {
            for (const k of ["maximize", "unmaximize"])
                s.set_strv(k, s.get_strv(k).filter(x => !(x in KEYS)));
        });
        for (const [k, v] of Object.entries(KEYS)) {
            const a = global.display.grab_accelerator(k, Meta.KeyBindingFlags.NONE);
            if (a !== Meta.KeyBindingAction.NONE) {
                Main.wm.allowKeybinding(Meta.external_binding_name_for_action(a), Shell.ActionMode.NORMAL);
                this._keys.set(a, v);
            }
        }
        this._on(global.display, "accelerator-activated", (_d, a) => this._keys.has(a) && this._tell({k: "key", key: this._keys.get(a)}));
        this._lay = new St.Widget({visible: false, reactive: false});
        this._ghost = new St.Widget({visible: false, reactive: false});
        Main.layoutManager.uiGroup.add_child(this._ghost);
        Main.layoutManager.uiGroup.add_child(this._lay);
    }

    destroy() {
        if (this._idle)
            GLib.source_remove(this._idle);
        Main.wm._shouldAnimateActor = this._was;
        this._stop();
        for (const a of this._keys.keys())
            global.display.ungrab_accelerator(a);
        for (const [o, id] of this._ids)
            o.disconnect(id);
        for (const w of [...this._watch.keys()])
            this.drop(w);
        this._lay.destroy();
        this._ghost.destroy();
    }

    keep() {
        return {r: this._r, px: this._px, cut: this._cutNow ?? {}};
    }

    recall(k) {
        this._r = k.r;
        this._px = k.px;
    }

    // Bildpunkte je Maß der Startseite
    get scale() {
        return this._px;
    }

    _on(o, s, f) {
        this._ids.push([o, o.connect(s, f)]);
    }

    _tell(d) {
        this._shell.tell(d);
    }

    _noTiler(e) {
        if (!e?.uuid || !TILER.test(e.uuid) || e.uuid === this._shell.uuid || e.state !== 1)
            return;
        try {
            Main.extensionManager.disableExtension(e.uuid);
        } catch (x) {
            logError(x, e.uuid);
        }
    }

    // ---------- Fenster kennenlernen
    add(w) {
        if (this._watch.has(w))
            return;
        const ids = ["position-changed", "size-changed"].map(s => w.connect(s, () => this._moved(w)));
        for (const s of ["notify::minimized", "notify::maximized-horizontally", "notify::fullscreen", "notify::title"])
            ids.push(w.connect(s, () => {
                this._shell.changed();
                if (s === "notify::minimized")
                    this._sink(w);
                if (s === "notify::fullscreen")
                    this._pane(w);
                if (s !== "notify::title")
                    this._dress(w, 280);
            }));
        ids.push(w.connect("unmanaging", () => this.drop(w)));
        this._watch.set(w, ids);
        this._pane(w);
        this._dress(w, 280);
        if (this._shell.own(w)?.key === "wahl")   // ein Dateidialog kommt über das Portal, für GNOME ein fremdes Programm. Er läge sonst dahinter
            w.activate(global.get_current_time());
    }

    drop(w) {
        this._unpane(w);
        this._undress(w);
        this._uncut(w);
        for (const id of this._watch.get(w) ?? [])
            w.disconnect(id);
        this._watch.delete(w);
        this._cuts.delete(w);
    }

    info(w) {
        const r = w.get_frame_rect(), k = this._px, m = Main.layoutManager.primaryMonitor ?? {x: 0, y: 0};
        return {out: w.get_monitor() !== global.display.get_primary_monitor(), x: (r.x - m.x) / k, y: (r.y - m.y) / k, w: r.width / k, h: r.height / k, max: w.get_maximized() === Meta.MaximizeFlags.BOTH, full: w.is_fullscreen(), fix: !w.resizeable};
    }

    _moved(w) {
        const g = w._raidpoolGlide;
        if (g) {
            w._raidpoolGlide = null;
            this._glide(w, g);
        }
        this._cut(w);
        for (const o of this._skins.keys())   // auch die Ecken der Fenster darüber zeigen dieses hier
            this._fit(o);
        this.panes();
        behind();
    }

    // Zeiger in den Maßen der Startseite
    _spot(x, y) {
        const m = Main.layoutManager.primaryMonitor ?? {x: 0, y: 0};
        return {px: (x - m.x) / this._px, py: (y - m.y) / this._px};
    }

    // ---------- Ziehen: Der Zeiger geht an die Startseite, sie sagt, was zu zeichnen ist
    _begin(_d, w, op) {
        const kind = op & ~1024;   // „frei verschieben“ ist nur ein Zusatz
        if (!w || !this._watch.has(w))
            return;
        const move = kind === Meta.GrabOp.MOVING || kind === Meta.GrabOp.KEYBOARD_MOVING;
        this._stop();
        this._grab = {w, move, at: "", timer: 0};
        if (!move)
            return;
        const step = k => {
            const [x, y] = global.get_pointer(), at = `${x},${y}`;
            if (k === "move" && at === this._grab.at)
                return;
            this._grab.at = at;
            this._tell({k, id: w.get_id(), ...this._spot(x, y), ...this.info(w)});
        };
        step("grab");
        this._grab.timer = GLib.timeout_add(GLib.PRIORITY_DEFAULT, 16, () => {
            step("move");
            return GLib.SOURCE_CONTINUE;
        });
    }

    _stop() {
        if (this._grab?.timer)
            GLib.source_remove(this._grab.timer);
        this._grab = null;
    }

    _end(_d, w) {
        const g = this._grab;
        if (!g || g.w !== w)
            return;
        this._stop();
        const [x, y] = global.get_pointer();
        this._tell({k: g.move ? "drop" : "sized", id: w.get_id(), ...this._spot(x, y), ...this.info(w)});
        if (!g.move)
            return;
        this._draw(null);
        this._shadow(null);
    }

    // ---------- Aufträge der Startseite
    run(d, find) {
        const s = this._shell.frame();
        if (s && d.iw > 0)
            this._px = s.width / d.iw;
        for (const p of d.place ?? []) {
            const w = find(p.id);
            if (w)
                this._place(w, p);
        }
        if (d.cut) {
            this._cutNow = d.cut;
            const m = Main.layoutManager.primaryMonitor;
            for (const w of this._watch.keys()) {
                const l = d.cut[w.get_id()] ?? [];
                this._cuts.set(w, {...this._cuts.get(w), over: l.map(r => [m.x + r[0] * this._px, m.y + r[1] * this._px, r[2] * this._px, r[3] * this._px, r[4] * this._px])});
                this._cut(w);
            }
            for (const w of this._skins.keys())
                this._fit(w);
            this.panes();
        }
        if (d.look > 0 && d.look * this._px !== this._r) {
            this._r = d.look * this._px;
            for (const w of this._watch.keys())
                this._dress(w, 0);
        }
        if (d.pin) {
            const w = [...this._watch.keys()].find(x => this._shell.own(x)?.key === d.pin.key);
            if (w)
                this._mini(w, d.pin);
        }
        if ("lay" in d)
            this._draw(d.lay);
        if ("ghost" in d)
            this._shadow(d.ghost);
        find(d.act)?.activate(global.get_current_time());
        find(d.min)?.minimize();
        find(d.close)?.delete(global.get_current_time());
    }

    _place(w, p) {
        const k = this._px, m = Main.layoutManager.primaryMonitor, [x, y, W, H] = [m.x + p.x * k, m.y + p.y * k, p.w * k, p.h * k].map(Math.round), a = w.get_frame_rect();
        if (w.is_fullscreen())
            return;
        if (w.get_maximized())
            w.unmaximize(Meta.MaximizeFlags.BOTH);
        if (a.x === x && a.y === y && a.width === W && a.height === H)
            return;
        w._raidpoolGlide = p.glide && !w.minimized && St.Settings.get().enable_animations ? a : null;
        w.move_resize_frame(true, x, y, W, H);
    }

    _glide(w, a) {
        const act = w.get_compositor_private(), b = w.get_frame_rect();
        if (!act || !b.width || !b.height)
            return;
        this._dress(w, 400);
        const pane = this._panes.get(w);
        for (const p of pane?.teile ?? []) {   // Glas und Schatten machen dieselbe Bewegung
            p.remove_all_transitions();
            p.set_pivot_point(0, 0);
            const e = p === pane.glass ? 2 : 0;   // das Glas steht ringsum 2 Punkte über
            p.set({scale_x: a.width / b.width, scale_y: a.height / b.height, translation_x: a.x - b.x - e * a.width / b.width, translation_y: a.y - b.y - e * a.height / b.height});
            p.ease({scale_x: 1, scale_y: 1, translation_x: -e, translation_y: -e, duration: 380, mode: Clutter.AnimationMode.EASE_OUT_QUINT});
        }
        act.remove_all_transitions();
        act.set_pivot_point(0, 0);
        act.set({scale_x: a.width / b.width, scale_y: a.height / b.height, translation_x: a.x - b.x, translation_y: a.y - b.y});
        act.ease({scale_x: 1, scale_y: 1, translation_x: 0, translation_y: 0, duration: 380, mode: Clutter.AnimationMode.EASE_OUT_QUINT, onStopped: () => {
            act.set({scale_x: 1, scale_y: 1, translation_x: 0, translation_y: 0});
            this._cut(w);
        }});
    }

    // Auswahl der Aufteilungen, genau dort und so, wie die Startseite sie zeigt, aber über den Programmen
    _draw(l) {
        const L = this._lay, m = Main.layoutManager.primaryMonitor, k = this._px;
        if (!l) {
            if (L.visible)
                L.ease({opacity: 0, translation_y: -30 * k, duration: 160, mode: Clutter.AnimationMode.EASE_OUT_QUAD, onComplete: () => L.hide()});
            this._cells = "";
            return;
        }
        const key = JSON.stringify(l.cells.map(c => c.slice(0, 4)));
        if (key !== this._cells) {
            this._cells = key;
            L.destroy_all_children();
            for (const c of l.cells)
                L.add_child(new St.Widget({x: Math.round(c[0] * k), y: Math.round(c[1] * k), width: Math.round(c[2] * k), height: Math.round(c[3] * k)}));
            L.style = `background-color: ${l.bg}; border-radius: ${l.r * k}px; border: 1px solid rgba(255,255,255,.14); box-shadow: 0 ${12 * k}px ${40 * k}px rgba(0,0,0,.5);`;
        }
        L.get_children().forEach((c, i) => c.style = `border-radius: ${8 * k}px; background-color: ${l.cells[i][4] ? l.accent : l.cell};`);
        L.set_size(Math.round(l.w * k), Math.round(l.h * k));
        const x = Math.round(m.x + l.x * k), y = Math.round(m.y + l.y * k);
        if (!L.visible || L.opacity < 20) {
            L.remove_all_transitions();
            L.set({visible: true, opacity: 0, x, y, translation_y: -30 * k});
        }
        Main.layoutManager.uiGroup.set_child_above_sibling(L, null);
        L.x = x;
        L.ease({y, opacity: 255, translation_y: 0, duration: 260, mode: Clutter.AnimationMode.EASE_OUT_QUINT});
    }

    _shadow(r) {
        const g = this._ghost, m = Main.layoutManager.primaryMonitor, k = this._px;
        if (!r) {
            if (g.visible)
                g.ease({opacity: 0, duration: 140, mode: Clutter.AnimationMode.EASE_OUT_QUAD, onComplete: () => g.hide()});
            return;
        }
        const b = {x: Math.round(m.x + r.x * k), y: Math.round(m.y + r.y * k), width: Math.round(r.w * k), height: Math.round(r.h * k)};
        if (!g.visible || g.opacity < 20) {
            g.remove_all_transitions();
            g.style = `background-color: ${r.fill}; border: ${Math.max(2, Math.round(3 * k))}px solid ${r.accent}; border-radius: ${r.r * k}px;`;
            g.set({visible: true, opacity: 0, x: b.x + b.width * .06, y: b.y + b.height * .06, width: b.width * .88, height: b.height * .88});
        }
        g.ease({...b, opacity: 255, duration: 240, mode: Clutter.AnimationMode.EASE_OUT_QUINT});
    }

    // Miniatur: klein in der Ecke und über allem, zurück an den alten Platz
    _mini(w, p) {
        const k = this._px, m = Main.layoutManager.primaryMonitor, f = w.get_frame_rect();
        if (!p.on) {
            const o = w._raidpoolPin;
            w._raidpoolPin = null;
            w.unmake_above();
            w.unstick();
            if (o)
                w.move_resize_frame(true, o.x, o.y, o.width, o.height);
            return this._shell.changed();
        }
        w._raidpoolPin ??= f;
        const W = Math.round((p.ratio < 1 ? 250 : 440) * k), H = Math.round(W / p.ratio + 32 * k);
        w.make_above();
        w.stick();
        w.move_resize_frame(true, Math.round(m.x + m.width - W - 22 * k), Math.round(m.y + m.height - H - 122 * k), W, H);
        this._shell.changed();
    }

    /** Neues eigenes Fenster: gleich an seinen Platz, dann wächst es aus dem Symbol in der Leiste. */
    birth(w) {
        const o = this._shell.own(w), a = w.get_compositor_private();
        if (!o?.r || w._raidpoolBirth || !a)
            return;
        w._raidpoolBirth = true;
        a.opacity = 1;
        const go = () => {
            const m = Main.layoutManager.primaryMonitor, k = this._px, [x, y, W, H] = o.r.map(v => Math.round(v * k)), s = this._shell.spot(w);
            w.move_resize_frame(true, m.x + x, m.y + y, W, H);
            this.add(w);
            this._pane(w);
            const p = this._panes.get(w), soft = St.Settings.get().enable_animations && s;
            for (const q of [a, ...p?.teile ?? []]) {
                const e = q === p?.glass ? 2 : 0;
                q.remove_all_transitions();
                q.set_pivot_point(0, 0);
                q.set({opacity: 1, scale_x: soft ? s.width / W : 1, scale_y: soft ? s.height / H : 1, translation_x: (soft ? s.x - m.x - x : 0) - e, translation_y: (soft ? s.y - m.y - y : 0) - e});
                q.ease({opacity: 255, duration: soft ? 220 : 120, mode: Clutter.AnimationMode.EASE_OUT_QUAD});
                q.ease({scale_x: 1, scale_y: 1, translation_x: -e, translation_y: -e, duration: soft ? 460 : 1, mode: Clutter.AnimationMode.EASE_OUT_QUINT, onStopped: () => {
                    q.set({scale_x: 1, scale_y: 1, translation_x: -e, translation_y: -e, opacity: 255});
                    w._raidpoolBorn = true;
                    this._cut(w);
                }});
            }
        };
        const id = a.connect("first-frame", () => {
            a.disconnect(id);
            go();
        });
    }

    // ---------- Glas hinter eigenen Fenstern
    _unpane(w) {
        const p = this._panes.get(w);
        this._panes.delete(w);
        for (const q of p?.teile ?? [])
            q.destroy();
    }

    _pane(w) {
        this._unpane(w);
        const a = w.get_compositor_private();
        if (w.window_type !== Meta.WindowType.NORMAL && !this._shell.own(w) || !this._glasig(w) || w.minimized || w.is_fullscreen() || !a?.get_parent())
            return;
        const p = {glass: new Glas(true), shade: new St.Widget({reactive: false}), kopf: this._glasig(w) === "kopf"};
        p.teile = [p.glass, p.shade];
        if (p.kopf) {   // nur der Kopf wird durchsichtig gerechnet. Läge die Wirkung auf dem Fenster, müsste es bei jedem Bild eines Videos ganz neu entstehen
            p.bild = new St.Widget({reactive: false, clip_to_allocation: true});
            p.ab = new Stueck();
            p.klar = new Klar();
            p.bild.add_child(p.ab);
            p.bild.add_effect(p.klar);
            p.teile.push(p.bild);
        }
        this._panes.set(w, p);
        for (const x of p.teile) {
            a.get_parent().add_child(x);
            x.opacity = 0;
            x.ease({opacity: 255, duration: 260, mode: Clutter.AnimationMode.EASE_OUT_QUAD});
        }
        this.panes();
    }

    /** Ablegen und Zurückholen: Glas und Schatten gleiten mit dem Fenster zum Symbol, gleich lang und gleich schnell wie bei GNOME. */
    _sink(w) {
        const s = this._shell.spot(w), f = w.get_frame_rect(), low = w.minimized, soft = s && f.width && St.Settings.get().enable_animations;
        const old = this._panes.get(w);
        if (!soft || low && !old)
            return this._pane(w);
        if (low)
            this._panes.delete(w);
        else
            this._pane(w);
        const p = low ? old : this._panes.get(w), a = w.get_compositor_private();
        if (low) {   // genau der Bewegung folgen, die GNOME dem Fenster gibt
            const x0 = a.x, y0 = a.y, ids = [], go = () => {
                for (const q of p.teile) {
                    const e = q === p.glass ? 2 : 0;
                    q.set({scale_x: a.scale_x, scale_y: a.scale_y, translation_x: a.x - x0 + a.translation_x - e * a.scale_x, translation_y: a.y - y0 + a.translation_y - e * a.scale_y, opacity: a.opacity});
                }
            }, end = () => {
                for (const id of ids.splice(0))
                    a.disconnect(id);
                for (const q of p.teile)
                    q.destroy();
            };
            for (const q of p.teile) {
                q.remove_all_transitions();
                q.set_pivot_point(0, 0);
            }
            for (const n of ["scale-x", "x", "y", "opacity"])
                ids.push(a.connect(`notify::${n}`, go));
            ids.push(a.connect("hide", end), a.connect("destroy", end));
            return;
        }
        for (const q of p?.teile ?? []) {
            const e = q === p.glass ? 2 : 0;
            q.remove_all_transitions();
            q.set_pivot_point(0, 0);
            q.set({scale_x: s.width / f.width, scale_y: s.height / f.height, translation_x: s.x - f.x, translation_y: s.y - f.y, opacity: 255});
            q.ease({scale_x: 1, scale_y: 1, translation_x: -e, translation_y: -e, duration: 400, mode: Clutter.AnimationMode.EASE_OUT_EXPO});
        }
    }

    panes() {
        const L = this._shell.look;
        if (!this._panes.size || !L)
            return;
        const start = this._shell.actor(), all = global.display.sort_windows_by_stacking([...this._watch.keys()].filter(q => !q.minimized)), look = {...L, tint: [0, 0, 0, 0], rim: 0, edge: 0, holes: true};
        for (const [w, p] of this._panes) {
            const a = w.get_compositor_private(), f = w.get_frame_rect(), r = Math.round(this._r), h = p.kopf ? Math.round(Math.min(f.height, this._high())) : f.height;
            if (!a?.get_parent() || !start || !f.width)
                continue;
            const parent = a.get_parent();
            if (p.kopf) {
                const s = a.get_first_child(), b = w.get_buffer_rect(), k = this._skins.get(w);
                parent.set_child_above_sibling(p.glass, a);
                parent.set_child_above_sibling(p.bild, p.glass);
                if (p.ab.source !== s)
                    p.ab.source = s;
                p.bild.set({x: f.x, y: f.y, width: f.width, height: h});
                p.ab.set({x: b.x - f.x, y: b.y - f.y});
                p.ab.nur(f.x - b.x, f.y - b.y, f.width, h);
                p.klar.set([f.width, h], [0, 0, f.width, h], h, this._px, k?.knoepfe?.length, k?.hell);
                p.bild.visible = L.blur > 0 && !this._cuts.get(w)?.cut;
                if (k)
                    this._above(w, k);
            } else
                parent.set_child_below_sibling(p.glass, this._shell.bilder?.von(w) ?? a);   // ein Videobild gehört zum Fenster, das Glas kommt darunter
            parent.set_child_below_sibling(p.shade, p.kopf ? a : p.glass);
            if (this._shell.own(w))   // andere Programme bringen ihren Schatten selbst mit
                shadow(p.shade, f.x, f.y, f.width, f.height, r, 18 * this._px, 55 * this._px, .42);
            p.glass.visible = L.blur > 0 && !(p.kopf && this._cuts.get(w)?.cut);
            if (!p.glass.visible)
                continue;
            p.glass.set_position(f.x, f.y);
            p.glass.lay(f.x, f.y, f.width, p.kopf ? h - 2 : h, look, this._px);   // es steht ringsum 2 Punkte über
            const [sx, sy] = start.get_transformed_position(), under = all.slice(0, Math.max(0, all.indexOf(w))).filter(q => {
                const b = q.get_frame_rect();
                return b.x < f.x + f.width && b.x + b.width > f.x && b.y < f.y + h && b.y + b.height > f.y;
            }).map(q => [q.get_compositor_private()?.get_first_child(), q.get_buffer_rect()]).filter(([x]) => x).map(([x, b]) => [x, b.x, b.y]);
            const tisch = this._shell.tisch?.da ? [[this._shell.tisch.layer, 0, 0]] : [];   // Uhr und Suche scheinen durch das Glas wie der Hintergrund
            p.glass.scene([[start, sx, sy], ...tisch, ...under], f.x, f.y);
            p.glass.form([0, 0, f.width, p.kopf ? h + 2 * r : h], p.kopf && this._skins.get(w)?.box ? 0 : r);   // dort runden die Ecken darüber ab, sonst blitzte der Browser am Bogen durch
            p.shade.visible = !this._cuts.get(w)?.cut;   // sonst läge der Schatten auch über dem, was durch das Loch zu sehen ist
            const over = this._cuts.get(w)?.cut ? this._cuts.get(w).over : null;
            if (over && !p.holes)
                p.glass.add_effect(p.holes = new Holes());
            if (!over && p.holes) {
                p.glass.remove_effect(p.holes);
                p.holes = null;
            }
            p.holes?.set(f.width + 4, h + 4, over.map(o => [o[0] - f.x + 2, o[1] - f.y + 2, o[2], o[3], o[4] ?? 0]), null);
        }
    }

    // ---------- Gleiche Form für alle: runde Ecken und ein feiner Rand, egal was das Programm selbst zeichnet
    _undress(w) {
        const k = this._skins.get(w);
        if (!k)
            return;
        if (k.wait)
            GLib.source_remove(k.wait);
        k.box?.destroy();
        w.get_compositor_private()?.remove_effect_by_name("raidpoolform");
        this._skins.delete(w);
    }

    _dress(w, ms) {
        this._undress(w);
        if (w.window_type !== Meta.WindowType.NORMAL || w.minimized || w.is_fullscreen())
            return;
        const k = {box: null, wait: 0};
        this._skins.set(w, k);
        if (!ms)
            return this._sew(w, k);
        k.wait = GLib.timeout_add(GLib.PRIORITY_DEFAULT, ms, () => {   // erst, wenn das Fenster nach einer Bewegung steht
            k.wait = 0;
            this._sew(w, k);
            return GLib.SOURCE_REMOVE;
        });
    }

    /** Fenster eines Browsers mit Tabs. Eingerichtete Web-Apps haben einen anderen Namen und einen anderen Kopf. */
    _tabs(w) {
        return /^(google-chrome|chromium(-browser)?|brave-browser|microsoft-edge)(-(stable|beta|unstable))?$/i.test(w.wm_class ?? "") && !w.get_transient_for();
    }

    /** Welches Fenster bekommt Glas dahinter? „ganz“: das Programm ist selbst durchsichtig. „kopf“: nur der Kopf eines Browsers. */
    _glasig(w) {
        if (this._shell.own(w))
            return "ganz";
        if (!(this._shell.look?.blur > 0))
            return "";
        return this._tabs(w) ? "kopf" : w.get_gtk_application_id() ? "ganz" : "";
    }

    /** Höhe des Kopfes. Ob die Lesezeichenleiste zu sehen ist, steht in den Einstellungen des Browsers. */
    _high() {
        if (!this._marks || Date.now() - this._marks.at > 20000) {
            this._marks = {at: Date.now(), on: this._marks?.on ?? false};
            const f = Gio.File.new_for_path(GLib.build_filenamev([GLib.get_user_config_dir(), "google-chrome", "Default", "Preferences"]));
            f.load_contents_async(null, (_f, r) => {
                let on = false;
                try {
                    on = !!JSON.parse(new TextDecoder().decode(f.load_contents_finish(r)[1])).bookmark_bar?.show_on_all_tabs;
                } catch {}   // noch nie gestartet
                if (this._ids.length && on !== this._marks.on) {
                    this._marks.on = on;
                    for (const w of this._skins.keys())
                        this._fit(w);
                    this.panes();
                }
            });
        }
        return (KOPF + (this._marks.on ? LESEZEICHEN : 0)) * this._px;
    }

    _sew(w, k) {
        const a = w.get_compositor_private(), s = this._shell.actor(), r = Math.round(this._r);
        if (!a?.get_parent() || !s)
            return;
        if (!this._shell.own(w))   // eigene Fenster sind von sich aus rund und durchsichtig
            a.add_effect_with_name("raidpoolform", new Open());
        k.box = new St.Widget({reactive: false});
        k.rim = new St.Widget({reactive: false, style: `border: 1px solid rgba(255,255,255,.13); border-radius: ${r}px;`});
        k.box.add_child(k.rim);
        // Eigene Fenster sind schon rund und durchsichtig, dort gehört der Schatten in die Ecke
        k.ends = (this._shell.own(w) ? [] : [[0, 0], [1, 0], [0, 1], [1, 1]]).map(([x, y]) => {
            const c = new St.Widget({reactive: false, clip_to_allocation: true, width: r, height: r}), g = new Stueck({source: s}), e = new Round();
            c.add_child(g);
            c.add_effect(e);
            e.set(r, 1 - x, 1 - y);
            k.box.add_child(c);
            return {c, g, x, y};
        });
        if (this._tabs(w) && this._glasig(w)) {
            const ink = this._shell.look.ink ?? [255, 255, 255, 1], d = Math.round(26 * this._px);
            k.hell = ink[0] < 128;
            k.knoepfe = [["minus", () => w.minimize()], ["auf", () => w.get_maximized() ? w.unmaximize(Meta.MaximizeFlags.BOTH) : w.maximize(Meta.MaximizeFlags.BOTH)], ["zu", () => w.delete(global.get_current_time())]].map(([art, f]) => knopf(art, d, ink, f));
            for (const b of k.knoepfe)
                k.box.add_child(b);
        }
        a.get_parent().add_child(k.box);
        this._above(w, k);
        this._fit(w);
        if (k.knoepfe)
            this.panes();
    }

    _above(w, k) {
        const a = w.get_compositor_private();
        if (k.box && a?.get_parent() === k.box.get_parent())
            k.box.get_parent().set_child_above_sibling(k.box, this._cuts.get(w)?.box ?? this._panes.get(w)?.bild ?? a);
    }

    // Liegt an dieser Stelle etwas von der Startseite über dem Programm?
    _hid(w, [x, y]) {
        return !!this._cuts.get(w)?.over?.some(r => x >= r[0] && x < r[0] + r[2] && y >= r[1] && y < r[1] + r[3]);
    }

    _fit(w) {
        const k = this._skins.get(w), s = this._shell.actor();
        if (!k?.box || !s)
            return;
        const all = global.display.sort_windows_by_stacking([...this._watch.keys()].filter(q => !q.minimized)), under = all.slice(0, Math.max(0, all.indexOf(w))).reverse();
        const f = w.get_frame_rect(), r = Math.round(this._r), [sx, sy] = s.get_transformed_position();
        k.box.set({x: f.x, y: f.y, width: f.width, height: f.height});
        if (k.knoepfe) {
            const p = this._px;
            k.knoepfe.forEach((x, i) => x.set({x: Math.round(f.width - (18 + 32 * (2 - i)) * p - x.width / 2), y: Math.round(20 * p - x.height / 2), visible: !this._hid(w, [f.x + f.width - 20 * p, f.y + 20 * p])}));
        }
        k.rim.set({width: f.width, height: f.height, visible: !this._cuts.get(w)?.cut});
        for (const {c, g, x, y} of k.ends) {
            const px = x ? f.width - r : 0, py = y ? f.height - r : 0;
            // Liegt an dieser Ecke ein anderes Programm darunter, scheint dieses durch, sonst der Schreibtisch
            const at = [f.x + (x ? f.width - 2 : 2), f.y + (y ? f.height - 2 : 2)], o = under.find(q => {
                if (this._hid(q, at))
                    return false;
                const b = q.get_frame_rect();
                return at[0] >= b.x && at[0] < b.x + b.width && at[1] >= b.y && at[1] < b.y + b.height;
            }), from = o?.get_compositor_private()?.get_first_child() ?? s, b = o?.get_buffer_rect();
            c.set({x: px, y: py, visible: !this._hid(w, at)});   // unter einem Fenster der Startseite gibt es keine Ecke zu zeigen
            if (g.source !== from)
                g.source = from;
            const gx = b ? b.x - f.x - px : sx - f.x - px, gy = b ? b.y - f.y - py : sy - f.y - py;
            g.set({x: gx, y: gy});
            g.nur(-gx, -gy, r, r);
        }
    }

    // ---------- Ausschneiden
    _uncut(w) {
        const c = this._cuts.get(w), a = w.get_compositor_private();
        if (!c?.cut)
            return;
        a?.remove_clip();
        if (a && this._shell.own(w))
            a.opacity = 255;
        a?.remove_effect_by_name("raidpool");
        c.box?.destroy();
        for (const s of c.strips ?? [])
            s.destroy();
        Object.assign(c, {cut: false, box: null, effect: null, strips: []});
        this._fit(w);
    }

    _cut(w) {
        const c = this._cuts.get(w), a = w.get_compositor_private();
        if (!a || !c)
            return;
        const b = w.get_buffer_rect(), f = w.get_frame_rect(), full = [f.x, f.y, f.width, f.height];
        const over = w.is_fullscreen() || w.minimized ? [] : c.over.filter(r => minus(full, r)).slice(0, MAX);
        if (!over.length)
            return this._uncut(w);
        let rest = [full];
        for (const r of over)
            rest = rest.flatMap(x => minus(x, r) ?? [x]);
        rest.sort((x, y) => y[2] * y[3] - x[2] * x[3]);
        // Das größte freie Stück bleibt das echte Fenster und bekommt die Maus. Der Rest ist ein Abbild; ein Klick darauf holt das Fenster nach vorn
        const main = rest[0] ?? [f.x, f.y, 0, 0];
        a.set_clip(main[0] - b.x, main[1] - b.y, main[2], main[3]);
        if (!c.box) {
            const from = a.get_first_child();
            a.add_effect_with_name("raidpool", new Open());
            c.box = new St.Widget({reactive: false, clip_to_allocation: true});
            c.clone = new Clutter.Clone({source: from});
            c.effect = new Holes();
            c.clone.add_effect(c.effect);
            c.box.add_child(c.clone);
            a.get_parent().add_child(c.box);
            c.strips = [];
        }
        a.get_parent().set_child_above_sibling(c.box, a);
        const s = a.get_first_child();
        c.box.set({x: f.x, y: f.y, width: f.width, height: f.height, scale_x: a.scale_x, scale_y: a.scale_y, translation_x: a.translation_x, translation_y: a.translation_y});
        c.clone.set({x: b.x - f.x, y: b.y - f.y, width: s.width || b.width, height: s.height || b.height});
        c.effect.set(s.width || b.width, s.height || b.height, over.map(r => [r[0] - b.x, r[1] - b.y, r[2], r[3], r[4] ?? 0]),
            this._skins.get(w)?.box ? [f.x - b.x, f.y - b.y, f.width, f.height, Math.round(this._r)] : null);
        const more = rest.slice(1);
        while (c.strips.length > more.length)
            c.strips.pop().destroy();
        while (c.strips.length < more.length) {
            const t = new St.Widget({reactive: true});
            t.connect("button-press-event", () => {
                w.activate(global.get_current_time());
                return Clutter.EVENT_STOP;
            });
            a.get_parent().add_child(t);
            c.strips.push(t);
        }
        more.forEach((r, i) => {
            c.strips[i].set({x: r[0], y: r[1], width: r[2], height: r[3]});
            a.get_parent().set_child_above_sibling(c.strips[i], a);
        });
        c.cut = true;
        if (this._shell.own(w))   // durchsichtige Fenster nicht doppelt zeichnen, das Abbild genügt
            a.opacity = 1;
        const k = this._skins.get(w);
        if (k?.box) {
            this._above(w, k);
            this._fit(w);
        }
    }
}
