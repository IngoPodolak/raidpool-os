// Tonausgang und Mikrofon wählen. Kopfhörer werden beim Verbinden von selbst genommen, danach gilt wieder der vorige Ausgang.
import Gio from "gi://Gio";
import GLib from "gi://GLib";

const FILE = GLib.build_filenamev([GLib.get_user_config_dir(), "raidpool-os", "ton.json"]);

export class Ton {
    constructor(changed) {
        this._say = changed;
        this._out = new Map();
        this._in = new Map();
        this.out = this.in = null;
        this.auto = true;
        try {
            this.auto = JSON.parse(new TextDecoder().decode(GLib.file_get_contents(FILE)[1])).auto !== false;
        } catch { /* noch nichts eingestellt */ }
        import("gi://Gvc").then(({default: G}) => {
            if (this._dead)
                return;
            const c = this._mix = new G.MixerControl({name: "RAIDPool"}), on = (s, f) => c.connect(s, (_c, id) => this._dead || f(id));
            on("output-added", id => this._add(this._out, c.lookup_output_id(id), id));
            on("output-removed", id => this._gone(id));
            on("active-output-update", id => this._now("out", id));
            on("input-added", id => this._add(this._in, c.lookup_input_id(id), id));
            on("input-removed", id => {
                this._in.delete(id);
                this._say();
            });
            on("active-input-update", id => this._now("in", id));
            c.open();
            this._from = GLib.get_monotonic_time();
        }).catch(e => logError(e, "Ton"));
    }

    destroy() {
        this._dead = true;
        this._mix?.close();
        if (this._later)
            GLib.source_remove(this._later);
    }

    _add(list, d, id) {
        if (!d)
            return;
        let blue = false;
        try {   // d.card lässt sich aus JavaScript nicht lesen, sobald es eine echte Karte ist. Der Strom verrät Bluetooth genauso
            blue = /^bluez/.test(this._mix.lookup_stream_id(d.stream_id)?.name ?? "") || /bluetooth/i.test(d.icon_name ?? "");
        } catch { /* dann gilt, was Anschluss und Name sagen */ }
        const port = d.port_name ?? "", all = `${port} ${d.description} ${d.origin}`;
        const ear = blue || /head(phone|set)|handsfree|kopfh/i.test(all);
        const sign = list === this._in ? ear ? "headset" : "microphone" : /headset|handsfree/i.test(all) ? "headset" : ear ? "headphones" : /hdmi|displayport/i.test(all) ? "television" : "speaker";
        const own = d.description || "", from = d.origin || "";
        list.set(id, {id, d, ear, sign, name: blue ? from || own : own || from, sub: blue ? "Bluetooth" : from});
        // Was erst nach dem Anmelden dazukommt und auf die Ohren gehört, wird gleich benutzt
        if (list === this._out && ear && this.auto && GLib.get_monotonic_time() - this._from > 5e6) {
            if (this.out !== id)
                this._before = this.out;
            this._soon(id);
        }
        this._say();
    }

    _gone(id) {
        const was = this._out.get(id), back = this._out.get(this._before);
        this._out.delete(id);
        if (was && this.auto && this._last === id && back) {
            this._soon(back.id);
            this._before = null;
        }
        this._say();
    }

    // Der Tondienst braucht einen Moment, bis ein neues Gerät wirklich bereit ist
    _soon(id) {
        if (this._later)
            GLib.source_remove(this._later);
        this._later = GLib.timeout_add(GLib.PRIORITY_DEFAULT, 400, () => {
            this._later = 0;
            this.use(id);
            return GLib.SOURCE_REMOVE;
        });
    }

    _now(k, id) {
        this[k] = id;
        if (k === "out")
            this._last = id;
        this._say();
    }

    get outs() {
        return [...this._out.values()].map(x => ({...x, on: x.id === this.out}));
    }

    get ins() {
        return [...this._in.values()].map(x => ({...x, on: x.id === this.in}));
    }

    get current() {
        return this._out.get(this.out);
    }

    use(id) {
        const o = this._out.get(id), i = this._in.get(id);
        if (o)
            this._mix.change_output(o.d);
        else if (i)
            this._mix.change_input(i.d);
    }

    setAuto(v) {
        this.auto = v;
        try {
            GLib.mkdir_with_parents(GLib.path_get_dirname(FILE), 0o700);
            Gio.File.new_for_path(FILE).replace_contents(new TextEncoder().encode(JSON.stringify({auto: v})), null, false, Gio.FileCreateFlags.PRIVATE, null);
        } catch (e) {
            logError(e, "Ton");
        }
        this._say();
    }
}
