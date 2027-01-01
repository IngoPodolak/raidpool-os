// Videobild hinter einem Programm: Das Programm (etwa YouTube) hat eine Öffnung, dahinter liegt genau passend das Fenster eines Helfers
// (lib/bildfenster.py). Beide bewegen sich wie eines. Der Helfer taucht in keiner Liste auf und bekommt nie die Tastatur.
import Clutter from "gi://Clutter";
import GLib from "gi://GLib";
import GObject from "gi://GObject";
import Meta from "gi://Meta";
import * as Main from "resource:///org/gnome/shell/ui/main.js";

/** Tut selbst nichts. Aber GNOME hält ein Vollbild sonst für deckend und zeichnet nicht, was dahinter liegt. Mit einer Wirkung darauf rechnet es nicht damit. */
const Offen = GObject.registerClass(class RaidpoolOffen extends Clutter.Effect {});
const ART = "raidpool-bild";
export const istBild = w => w?.get_wm_class() === ART && /^bild:\d+$/.test(w.get_title() ?? "");
const FOLGT = ["scale-x", "scale-y", "translation-x", "translation-y"];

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
            const p = this._paar(+w.get_title().slice(5));
            if (p.bild === w)
                return true;
            p.bild = w;
            try {   // Fensterwechsel mit Alt und Tab fragt danach
                Object.defineProperty(w, "skip_taskbar", {get: () => true, configurable: true});
            } catch (e) {
                logError(e, "Bildfenster");
            }
            w.stick();
            Main.wm.skipNextEffect(w.get_compositor_private());
            p.ids.push([w, w.connect("unmanaging", () => {
                this._los(p);
                p.bild = null;
            })], [w, w.connect("focus", () => p.haupt?.activate(global.get_current_time()))], [w, w.connect("size-changed", () => this._lege(p))]);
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
        if (p.haupt.is_fullscreen() !== !!p.voll) {   // sonst endet das Bild über der Leiste
            p.voll = p.haupt.is_fullscreen();
            Main.wm.skipNextEffect(p.bild.get_compositor_private());
            p.voll ? p.bild.make_fullscreen() : p.bild.unmake_fullscreen();
        }
        if (p.d.an && !p.voll && w > 1 && h > 1) {
            const X = Math.floor(f.x + x * k), Y = Math.floor(f.y + y * k), W = Math.ceil(f.x + (x + w) * k) - X, H = Math.ceil(f.y + (y + h) * k) - Y, r = p.bild.get_frame_rect();
            if (p.bild.get_maximized())
                p.bild.unmaximize(Meta.MaximizeFlags.BOTH);
            if (r.x !== X || r.y !== Y || r.width !== W || r.height !== H)
                p.bild.move_resize_frame(false, X, Y, W, H);
        }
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
