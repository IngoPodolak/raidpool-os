// Echtes Glas: zeigt unscharf, was an dieser Stelle wirklich dahinterliegt, also Programme, Videos und das Hintergrundbild.
import Clutter from "gi://Clutter";
import Cogl from "gi://Cogl";
import GLib from "gi://GLib";
import GObject from "gi://GObject";
import Graphene from "gi://Graphene";
import Shell from "gi://Shell";
import St from "gi://St";

const E = 2;   // Luft ringsum, sonst fehlt am Rand die feine Linie

// GNOME macht das Zwischenbild links und oben um 2, rechts und unten um 1 Punkt größer (size + 3, - 2)
const Pane = GObject.registerClass(class RaidpoolPane extends Shell.GLSLEffect {
    vfunc_build_pipeline() {
        this.add_glsl_snippet(Shell.SnippetHook?.FRAGMENT ?? Cogl.SnippetHook.FRAGMENT,
            `uniform vec2 size; uniform vec4 box; uniform float r; uniform vec4 tint; uniform vec4 opt;
             float away(vec2 p) { vec2 q = abs(p - box.xy - box.zw * .5) - box.zw * .5 + r; return length(max(q, 0.)) + min(max(q.x, q.y), 0.) - r; }`,
            `vec2 p = cogl_tex_coord_in[0].xy * (size + 3.) - 2.; float d = away(p);
             float in_a = cogl_color_out.a; vec3 c = cogl_color_out.rgb / max(in_a, .004); c = clamp(mix(vec3(dot(c, vec3(.299, .587, .114))), c, 1.3), 0., 1.);
             c = mix(c, tint.rgb, tint.a);
             c = mix(c, vec3(1.), opt.x * smoothstep(-1.5 * opt.w, -.5 * opt.w, d));
             c = mix(c, vec3(1.), opt.y * smoothstep(-.5, .5, away(p - vec2(0., opt.w))));
             float a = max(opt.z > 1.5 ? in_a : opt.z, tint.a) * (1. - smoothstep(-.5, .5, d));
             cogl_color_out = vec4(c, 1.) * a;`, false);
    }

    set(size, box, r, look, k) {
        this._at ??= {};
        const put = (n, v) => this.set_uniform_float(this._at[n] ??= this.get_uniform_location(n), v.length, v);
        put("size", size);
        put("box", box);
        put("r", [Math.min(r, box[2] / 2, box[3] / 2)]);
        put("tint", [look.tint[0] / 255, look.tint[1] / 255, look.tint[2] / 255, look.tint[3]]);
        put("opt", [look.rim, look.edge, look.blur ? look.holes ? 2 : 1 : 0, k]);
        this.queue_repaint();
    }
});

// Ein Schatten wird einmal gerechnet und dann aus vier Ecken und vier Kanten zusammengesetzt, wie bei einem Bilderrahmen. GNOME rechnet seinen eigenen
// bei jeder neuen Größe auf dem Prozessor nach, das ruckelte über der Leiste, die mit der Maus ständig breiter und schmaler wird.
const made = new Map();
const image = (w, h, at) => {
    const d = new Uint8Array(w * h * 4);
    for (let y = 0; y < h; y++) {
        for (let x = 0; x < w; x++)
            d[(y * w + x) * 4 + 3] = Math.round(255 * at(x + .5, y + .5));
    }
    const c = St.ImageContent.new_with_preferred_size(w, h);
    c.set_bytes(new GLib.Bytes(d), Cogl.PixelFormat.RGBA_8888_PRE, w, h, w * 4);
    return c;
};
const frame = (r, blur, dark, far, deep) => {
    const key = [r, blur, dark, deep].join();
    if (!made.has(key)) {
        if (made.size > 24)
            made.clear();
        // Abstand zum Rand, daraus die weiche Kante
        const n = far + deep, soft = d => dark / (1 + Math.exp(3.4 * d / blur)) * Math.min(1, Math.max(0, (far - d) / (far * .3))), q = Math.max(r, Math.min(deep, blur * .7));
        const off = (x, y) => {
            const u = far + q - x, v = far + q - y;
            return Math.hypot(Math.max(u, 0), Math.max(v, 0)) + Math.min(Math.max(u, v), 0) - q;
        };
        made.set(key, [image(n, n, (x, y) => soft(off(x, y))), image(1, n, (_x, y) => soft(far - y)), image(n, 1, x => soft(far - x))]);
    }
    return made.get(key);
};

/** Nach dem Ruhezustand sind Bilder in der Grafikkarte verloren. */
export function forget() {
    made.clear();
}

/** Schatten rund um eine runde Fläche. Die Mitte bleibt frei, dort liegt die Fläche selbst. */
export function shadow(a, x, y, w, h, r, down, blur, dark) {
    const X = Math.round(x), Y = Math.round(y), W = Math.round(x + w) - X, H = Math.round(y + h) - Y;
    if (W < 4 || H < 4)
        return;
    down = Math.round(down);
    blur = Math.round(blur);
    r = Math.round(Math.min(r, W / 2, H / 2));
    const far = Math.ceil(blur * 1.15), deep = Math.floor(Math.min(W / 2, H / 2, Math.max(r, down + 4, blur * .5))), n = far + deep, [corner, flat, tall] = frame(r, blur, dark, far, deep);
    a.set({x: X, y: Y, width: W, height: H});
    a._rim ??= [...Array(8).keys()].map(i => {
        const c = new Clutter.Actor();
        c.set_pivot_point(.5, .5);
        if (i < 4)
            c.set({scale_x: i % 2 ? -1 : 1, scale_y: i > 1 ? -1 : 1});
        else
            c.set({scale_x: i === 7 ? -1 : 1, scale_y: i === 5 ? -1 : 1});
        a.add_child(c);
        return c;
    });
    const L = -far, T = down - far, R = W - deep, B = H + down - deep, mw = W - 2 * deep, mh = H - 2 * deep;
    [[L, T, n, n], [R, T, n, n], [L, B, n, n], [R, B, n, n], [deep, T, mw, n], [deep, B, mw, n], [L, down + deep, n, mh], [R, down + deep, n, mh]].forEach(([cx, cy, cw, ch], i) => {
        const c = a._rim[i], what = i < 4 ? corner : i < 6 ? flat : tall;
        if (c.content !== what)
            c.content = what;
        c.set({x: cx, y: cy, width: cw, height: ch, visible: cw > 0 && ch > 0});
    });
}

/** Abbild, von dem nur ein Stück zu sehen ist. Ohne diese Angabe hält GNOME bei jeder Änderung des Vorbilds das ganze Abbild für neu und zeichnet den
    Bildschirm in voller Größe, bei einem Video in einem großen Fenster also mit jedem Bild. */
export const Stueck = GObject.registerClass(class RaidpoolStueck extends Clutter.Clone {
    nur(x, y, w, h) {
        const s = this._s;
        if (s && s[0] === x && s[1] === y && s[2] === w && s[3] === h)
            return;
        this._s = [x, y, w, h];
        this.queue_relayout();
    }

    vfunc_get_paint_volume(v) {
        if (!this._s)
            return super.vfunc_get_paint_volume(v);
        v.set_origin(new Graphene.Point3D({x: this._s[0], y: this._s[1], z: 0}));
        v.set_width(Math.max(1, this._s[2]));
        v.set_height(Math.max(1, this._s[3]));
        return true;
    }
});

/* Was hinter dem Glas liegt, wird nur neu weichgezeichnet, wenn sich genau dort etwas ändert. Meist ist das allein der Schreibtisch. Alle Fenster
   kommen erst dazu, wenn wirklich eines dahinter liegt: Ein Abbild der ganzen Gruppe würde sonst bei jedem Bild eines Videos irgendwo neu gerechnet. */
const live = new Set();
export const scenery = {desk: () => null, hit: () => true, busy: false};
export function behind() {
    for (const g of live)
        g.look();
}

/** Fläche aus Glas. Die äußere Größe bleibt stehen, box ist die sichtbare Form darin. */
export const Glas = GObject.registerClass(class RaidpoolGlas extends St.Widget {
    // inside: Das Glas steht selbst zwischen den Fenstern. Dann darf es nie die ganze Gruppe abbilden, das wäre ein Bild von sich selbst ohne Ende
    _init(inside = false) {
        super._init({reactive: false, clip_to_allocation: true});
        this._in = new St.Widget({reactive: false, clip_to_allocation: true});
        this._in.set_pivot_point(0, 0);
        this._inside = inside;
        this._all = new Stueck({visible: !inside});
        this._soft = new Shell.BlurEffect({mode: Shell.BlurMode.ACTOR, radius: 40, brightness: 1});
        this._in.add_child(this._all);
        this._more = [];
        this._in.add_effect(this._soft);
        this.add_child(this._in);
        this._pane = new Pane();
        this.add_effect(this._pane);
    }

    // x, y sind die Lage auf dem ganzen Bildschirm, damit das Bild dahinter genau passt
    lay(x, y, w, h, look, k) {
        const soft = look.blur * 2 * k, n = this._n = soft >= 24 ? 4 : soft >= 10 ? 2 : 1, m = this._m = Math.ceil(soft / n) * n;   // verkleinert weichzeichnen: sieht gleich aus, kostet einen Bruchteil
        x -= E;
        y -= E;
        w += 2 * E;
        h += 2 * E;
        if (!this.get_transition("translation-x"))
            this.set({translation_x: -E, translation_y: -E});
        this.set({width: w, height: h});
        this._in.set({x: -m, y: -m, width: Math.ceil((w + 2 * m) / n), height: Math.ceil((h + 2 * m) / n), scale_x: n, scale_y: n, visible: look.blur > 0});
        const r = Math.max(1, Math.round(soft / n));
        if (this._soft.radius !== r)
            this._soft.radius = r;
        this._size = [w, h];
        this._look = look;
        this._k = k;
        if (this._inside)
            return;
        this._box = [x, y, w, h];
        if (!live.has(this)) {
            live.add(this);
            this.connect("destroy", () => live.delete(this));
        }
        this.look();
    }

    _put(c, x, y) {
        const n = this._n;
        c.set({scale_x: 1 / n, scale_y: 1 / n, x: (this._m + x) / n, y: (this._m + y) / n});
        c.nur(-this._m - x, -this._m - y, this._size[0] + 2 * this._m, this._size[1] + 2 * this._m);
    }

    /** Liegt ein Fenster dahinter? Dann alle abbilden, sonst nur den Schreibtisch. */
    look() {
        const [x, y, w, h] = this._box, desk = scenery.busy || scenery.hit(x, y, w, h) ? null : scenery.desk(), from = desk?.a ?? global.window_group;
        if (this._all.source !== from)
            this._all.source = from;
        this._put(this._all, (desk?.x ?? 0) - x, (desk?.y ?? 0) - y);
    }

    /** Für Fenster: Statt aller Fenster nur die darunter abbilden, sonst sähe das Glas sich selbst. */
    scene(list, x, y) {
        while (this._more.length > list.length)
            this._more.pop().destroy();
        list.forEach(([a, ax, ay], i) => {
            const c = this._more[i] ??= (() => {
                const n = new Stueck();
                this._in.add_child(n);
                return n;
            })();
            if (c.source !== a)
                c.source = a;
            this._put(c, E + ax - x, E + ay - y);
        });
    }

    form(box, r) {
        const key = JSON.stringify([this._size, box, r, this._look, this._k]);
        if (!this._size || key === this._was)
            return;
        this._was = key;
        this._pane.set(this._size, [box[0] + E, box[1] + E, box[2], box[3]], r, this._look, this._k);
    }
});
