// Echtes Glas: zeigt unscharf, was an dieser Stelle wirklich dahinterliegt, also Programme, Videos und das Hintergrundbild.
import Clutter from "gi://Clutter";
import Cogl from "gi://Cogl";
import GObject from "gi://GObject";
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

/** Schatten rund um eine runde Fläche. GNOME spart ihn im ganzen Rechteck aus, in den Ecken blieben helle Dreiecke stehen.
    Darum ist das Rechteck etwas kleiner und liegt ganz unter der Fläche, der Schatten wächst um dasselbe Stück. */
export function shadow(a, x, y, w, h, r, down, blur, dark) {
    const d = Math.max(0, Math.min(Math.ceil(r * .3) + 1, w / 2 - 1, h / 2 - 1)), css = `border-radius: ${Math.max(0, r - d)}px; box-shadow: 0 ${down}px ${blur}px ${d}px rgba(0,0,0,${dark});`;
    a.set({x: x + d, y: y + d, width: w - 2 * d, height: h - 2 * d});
    if (a.style !== css)
        a.style = css;
}

/** Fläche aus Glas. Die äußere Größe bleibt stehen, box ist die sichtbare Form darin. */
export const Glas = GObject.registerClass(class RaidpoolGlas extends St.Widget {
    // inside: Das Glas steht selbst zwischen den Fenstern. Dann darf es nie die ganze Gruppe abbilden, das wäre ein Bild von sich selbst ohne Ende
    _init(inside = false) {
        super._init({reactive: false, clip_to_allocation: true});
        this._in = new St.Widget({reactive: false, clip_to_allocation: true});
        this._all = new Clutter.Clone(inside ? {visible: false} : {source: global.window_group});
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
        const m = Math.ceil(look.blur * 2 * k);
        x -= E;
        y -= E;
        w += 2 * E;
        h += 2 * E;
        if (!this.get_transition("translation-x"))
            this.set({translation_x: -E, translation_y: -E});
        this.set({width: w, height: h});
        this._in.set({x: -m, y: -m, width: w + 2 * m, height: h + 2 * m, visible: look.blur > 0});
        this._all.set({x: m - x, y: m - y});
        this._soft.radius = Math.max(1, Math.round(look.blur * 2 * k));
        this._size = [w, h];
        this._look = look;
        this._k = k;
    }

    /** Für Fenster: Statt aller Fenster nur die darunter abbilden, sonst sähe das Glas sich selbst. */
    scene(list, x, y) {
        const m = this._in.x * -1 - E;
        while (this._more.length > list.length)
            this._more.pop().destroy();
        list.forEach(([a, ax, ay], i) => {
            const c = this._more[i] ??= (() => {
                const n = new Clutter.Clone();
                this._in.add_child(n);
                return n;
            })();
            if (c.source !== a)
                c.source = a;
            c.set({x: m + E + E + ax - x, y: m + E + E + ay - y});
        });
    }

    form(box, r) {
        if (this._size)
            this._pane.set(this._size, [box[0] + E, box[1] + E, box[2], box[3]], r, this._look, this._k);
    }
});
