// Videobild hinter einem Programm: Das Programm (etwa YouTube) hat eine Öffnung, dahinter liegt genau passend das Fenster eines Helfers
// (lib/bildfenster.py). Beide bewegen sich wie eines. Der Helfer taucht in keiner Liste auf und bekommt nie die Tastatur.
import Clutter from "gi://Clutter";
import Cogl from "gi://Cogl";
import GLib from "gi://GLib";
import GObject from "gi://GObject";
import Meta from "gi://Meta";
import Shell from "gi://Shell";
import * as Main from "resource:///org/gnome/shell/ui/main.js";

/** Tut selbst nichts. Aber GNOME hält ein Vollbild sonst für deckend und zeichnet nicht, was dahinter liegt. Mit einer Wirkung darauf rechnet es nicht damit. */
const Offen = GObject.registerClass(class RaidpoolOffen extends Clutter.Effect {});
const ART = "raidpool-bild";
// Chrome benennt sein Fenster nach der Adresse: chrome-localhost__bild-1234-Default
const pidVon = w => +((w?.get_wm_class() === ART && /^bild:(\d+)$/.exec(w.get_title() ?? "") || /^[\w.]+-localhost__bild-(\d+)-/.exec(w?.get_wm_class() ?? ""))?.[1] ?? 0);
export const istBild = w => pidVon(w) > 0;

/** Rundet das Bild aus Chrome, dessen Fenster selbst deckend und eckig ist. */
const Rund = GObject.registerClass(class RaidpoolBildRund extends Shell.GLSLEffect {
    vfunc_build_pipeline() {
        this.add_glsl_snippet(Shell.SnippetHook?.FRAGMENT ?? Cogl.SnippetHook.FRAGMENT,
            "uniform vec4 box; uniform vec2 gros; uniform float r;",
            "vec2 p=cogl_tex_coord_in[0].xy*gros-box.xy,h=box.zw*.5,q=abs(p-h)-h+r;cogl_color_out*=clamp(.5-(length(max(q,0.))+min(max(q.x,q.y),0.)-r),0.,1.);", false);
    }

    form(box, gros, r) {
        this.set_uniform_float(this.get_uniform_location("box"), 4, box);
        this.set_uniform_float(this.get_uniform_location("gros"), 2, gros);
        this.set_uniform_float(this.get_uniform_location("r"), 1, [r]);
        this.queue_repaint();
    }
});
const FOLGT = ["scale-x", "scale-y"], WEG = ["translation-x", "translation-y"];   // WEG kommt noch zusammen mit dem, was am Platz fehlt (_rueck)
const MIN = [520, 420];   // kleiner macht Chrome sein Fenster nicht und rührt sich dann gar nicht mehr

export class Bilder {
    constructor(shell) {
        this._shell = shell;
        this._p = new Map();   // Prozess des Programms → {d, haupt, bild, ids, bind}
        this._ids = [global.display.connect("restacked", () => this.ordne())];
    }

    destroy() {
        for (const id of this._ids)
            global.display.disconnect(id);
        for (const p of this._p.values())
            this._los(p);
        this._p.clear();
    }

    _paar(pid) {
        if (!this._p.has(pid))
            this._p.set(pid, {pid, ids: [], bind: []});
        return this._p.get(pid);
    }

    /** Neues Fenster: gehört es zu einem Paar? */
    kenne(w) {
        if (istBild(w)) {
            const p = this._paar(pidVon(w));
            if (p.bild === w)
                return true;
            p.bild = w;
            try {   // Fensterwechsel mit Alt und Tab fragt danach
                Object.defineProperty(w, "skip_taskbar", {get: () => true, configurable: true});
            } catch (e) {
                logError(e, "Bildfenster");
            }
            w.is_skip_taskbar = () => true;   // sonst meldet GNOME „… ist bereit“
            w.stick();
            Main.wm.skipNextEffect(w.get_compositor_private());
            p.ids.push([w, w.connect("unmanaging", () => {
                this._los(p);
                p.bild = null;
            })], [w, w.connect("focus", () => p.haupt?.activate(global.get_current_time()))], [w, w.connect("size-changed", () => this._lege(p))], [w, w.connect("position-changed", () => this._rueck(p))]);
            this._binde(p);
            return true;
        }
        return false;
    }

    /** Das Programm sagt, wo seine Öffnung ist. */
    lage(d) {
        const p = this._paar(d.pid);
        if (d.klick !== undefined)
            return this._frisch(p);
        if (d.rand) {
            p.rand = d;
            return this._lege(p);
        }
        p.d = d;
        this._binde(p);
    }

    _binde(p) {
        p.haupt ??= global.get_window_actors().map(a => a.meta_window).find(w => w.get_pid() === p.pid && !istBild(w));
        if (!p.haupt || !p.bild || !p.d)
            return;
        if (!p.fest) {
            p.fest = true;
            const h = p.haupt, a = h.get_compositor_private(), b = p.bild.get_compositor_private();
            for (const s of ["position-changed", "size-changed"])
                p.ids.push([h, h.connect(s, () => this._lege(p))]);
            p.ids.push([h, h.connect("notify::fullscreen", () => this._lege(p))]);
            p.ids.push([h, h.connect("notify::minimized", () => this._klein(p))]);
            p.ids.push([h, h.connect("unmanaging", () => {
                this._los(p);
                this._p.delete(p.pid);
            })]);
            p.ids.push([a, a.connect("notify::pivot-point", () => this._dreh(p))]);
            p.bind = FOLGT.map(n => a.bind_property(n, b, n, GObject.BindingFlags.SYNC_CREATE));
            for (const n of WEG)
                p.ids.push([a, a.connect(`notify::${n}`, () => this._rueck(p))]);
            p.ids.push([a, a.connect("notify::opacity", () => this._deck(p))]);
            a.add_effect_with_name("raidpooloffen", new Offen());
            if (p.bild.has_focus())
                h.activate(global.get_current_time());
        }
        this._lege(p);
        this.ordne();
    }

    // Die Klickfläche des Programms hat sich geändert. GNOME merkt sich, was unter dem ruhenden Zeiger liegt, und sieht sonst nicht neu nach
    _frisch(p) {
        if (p.nach)
            GLib.source_remove(p.nach);
        let n = 0;
        p.nach = GLib.timeout_add(GLib.PRIORITY_DEFAULT, 120, () => {
            const a = global.stage.get_device_actor(Clutter.get_default_backend().get_default_seat().get_pointer(), null), h = p.haupt?.get_compositor_private(), b = p.bild?.get_compositor_private();
            if (a && (h?.contains(a) || b?.contains(a)) && a !== h && a !== b) {
                a.reactive = false;
                a.reactive = true;
            }
            if (++n < 4)
                return GLib.SOURCE_CONTINUE;
            p.nach = 0;
            return GLib.SOURCE_REMOVE;
        });
    }

    _los(p) {
        if (p.nach)
            GLib.source_remove(p.nach);
        p.nach = 0;
        if (p.zeit)
            GLib.source_remove(p.zeit);
        p.zeit = 0;
        if (p.fest)
            p.haupt?.get_compositor_private()?.remove_effect_by_name("raidpooloffen");
        for (const [o, id] of p.ids)
            GObject.signal_handler_disconnect(o, id);
        for (const b of p.bind)
            b.unbind();
        p.ids = [];
        p.bind = [];
        p.fest = false;
    }

    _klein(p) {
        const a = p.bild?.get_compositor_private();
        if (!a)
            return;
        Main.wm.skipNextEffect(a);
        p.haupt.minimized ? p.bild.minimize() : p.bild.unminimize();
        this._lege(p);
    }

    _deck(p) {
        const a = p.haupt?.get_compositor_private(), b = p.bild?.get_compositor_private();
        if (a && b)
            b.opacity = p.d?.an ? a.opacity : 0;
    }

    _dreh(p) {
        const a = p.haupt?.get_compositor_private(), b = p.bild?.get_compositor_private();
        if (!a || !b || !b.width || !b.height)
            return;
        const [x, y] = a.get_pivot_point();
        b.set_pivot_point((a.x + x * a.width - b.x) / b.width, (a.y + y * a.height - b.y) / b.height);
    }

    _lege(p) {
        if (!p.haupt || !p.bild || !p.d)
            return;
        const f = p.haupt.get_frame_rect(), k = p.d.breit ? f.width / p.d.breit : 1, [x, y, w, h] = p.d.r;
        if (!p.rand && p.haupt.is_fullscreen() !== !!p.voll) {   // sonst endet das Bild über der Leiste
            p.voll = p.haupt.is_fullscreen();
            Main.wm.skipNextEffect(p.bild.get_compositor_private());
            p.voll ? p.bild.make_fullscreen() : p.bild.unmake_fullscreen();
        }
        if (p.d.an && !p.voll && w > 1 && h > 1) {
            const [l, o, re, u] = this._rand(p), X = Math.floor(f.x + x * k) - l, Y = Math.floor(f.y + y * k) - o, [mw, mh] = p.rand ? MIN : [0, 0],
                W = Math.max(mw, Math.ceil(f.x + (x + w) * k) - X + re), H = Math.max(mh, Math.ceil(f.y + (y + h) * k) - Y + u), r = p.bild.get_frame_rect();
            if (p.bild.get_maximized())
                p.bild.unmaximize(Meta.MaximizeFlags.BOTH);
            if (r.x !== X || r.y !== Y || r.width !== W || r.height !== H)
                p.bild.move_resize_frame(!!p.rand, X, Y, W, H);   // als Wunsch des Benutzers darf es über den Rand des Bildschirms ragen
        }
        this._schnitt(p, w * k, h * k);
        this._rueck(p);
        this._dreh(p);
        this._deck(p);
        if (p.haupt.is_fullscreen() && !p.zeit) {
            let n = 0;
            p.zeit = GLib.timeout_add(GLib.PRIORITY_DEFAULT, 60, () => {
                this._klar(p);
                if (++n < 20)
                    return GLib.SOURCE_CONTINUE;
                p.zeit = 0;
                return GLib.SOURCE_REMOVE;
            });
            this._klar(p);
        }
    }

    /** GNOME schiebt Fenster, die über den Bildschirm ragen, zurück, und Chrome folgt erst mit dem nächsten Bild. Das Bild sitzt trotzdem sofort richtig. */
    _rueck(p) {
        const a = p.haupt?.get_compositor_private(), b = p.bild?.get_compositor_private();
        if (!a || !b)
            return;
        let x = a.translation_x, y = a.translation_y;
        if (p.rand && p.d?.an) {
            const f = p.haupt.get_frame_rect(), r = p.bild.get_frame_rect(), k = p.d.breit ? f.width / p.d.breit : 1, [l, o] = this._rand(p);
            x += Math.floor(f.x + p.d.r[0] * k) - l - r.x;
            y += Math.floor(f.y + p.d.r[1] * k) - o - r.y;
        }
        if (b.translation_x !== x || b.translation_y !== y)
            b.set({translation_x: x, translation_y: y});
    }

    /** Was Chrome um die Seite malt, in Punkten des Bildschirms. */
    _rand(p) {
        if (!p.rand)
            return [0, 0, 0, 0];
        // Je nach Fassung zählt Chrome den Schatten um sein Fenster mit, hier geht es immer ab dem Fenster selbst
        const f = p.bild.get_frame_rect(), a = p.bild.get_buffer_rect(), [l, o, r, u] = p.rand.rand, mit = Math.abs(p.rand.weit - a.width) < Math.abs(p.rand.weit - f.width);
        return mit ? [l - (f.x - a.x), o - (f.y - a.y), r - (a.x + a.width - f.x - f.width), u - (a.y + a.height - f.y - f.height)].map(n => Math.max(0, n)) : [l, o, r, u];
    }

    /** Nur die Seite zeigen, nicht den Kopf von Chrome, und an den Ecken abrunden. */
    _schnitt(p, w, h) {
        const b = p.bild.get_compositor_private();
        if (!p.rand || !b)
            return;
        const f = p.bild.get_frame_rect(), a = p.bild.get_buffer_rect(), [l, o] = this._rand(p), box = [f.x - a.x + l, f.y - a.y + o, Math.ceil(w), Math.ceil(h)], r = p.haupt.is_fullscreen() ? 0 : p.rand.ecke;
        const t = [...box, r, a.width, a.height].join();
        if (p.form === t)
            return;
        p.form = t;
        b.set_clip(...box);
        let e = b.get_effect("rund");
        if (!r)
            return void (e && b.remove_effect(e));
        if (!e)
            b.add_effect_with_name("rund", e = new Rund());
        e.form([0, 0, box[2], box[3]], [box[2], box[3]], r);
    }

    // GNOME legt hinter ein durchsichtiges Vollbild eine schwarze Fläche. Hier ist dahinter das Video, also muss sie weg
    _klar(p) {
        const geh = a => {
            for (const c of a.get_children()) {
                if (c.constructor.$gtype.name === "ClutterActor" && !c.get_n_children() && c.background_color?.alpha === 255 && c.opacity)
                    c.opacity = 0;
                else
                    geh(c);
            }
        };
        const a = p.haupt?.get_compositor_private();
        if (a)
            geh(a);
    }

    /** Fenster, dessen Glas und Schatten unter dem Bild liegen müssen. */
    von(w) {
        for (const p of this._p.values()) {
            if (p.haupt === w && p.bild && p.d?.an)
                return p.bild.get_compositor_private();
        }
        return null;
    }

    ordne() {
        let neu = false;
        for (const p of this._p.values()) {
            const a = p.haupt?.get_compositor_private(), b = p.bild?.get_compositor_private(), g = a?.get_parent();
            if (!g || b?.get_parent() !== g)
                continue;
            const l = g.get_children();
            if (l[l.indexOf(a) - 1] !== b) {
                g.set_child_below_sibling(b, a);
                neu = true;
            }
        }
        if (neu)
            this._shell.repane();   // das Glas muss wieder darunter
    }
}
