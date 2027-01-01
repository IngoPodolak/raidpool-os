// Der Avatar im Statusfeld. Das Programm „Avatar“ meldet seinen Zustand über einen Anschluss im Laufzeitordner des Benutzers
// und nimmt dort Aufträge an, je eine Zeile JSON. Ohne installierten Avatar bleibt alles aus.
import Gio from "gi://Gio";
import GLib from "gi://GLib";
import Meta from "gi://Meta";
import Shell from "gi://Shell";
import * as Main from "resource:///org/gnome/shell/ui/main.js";

export const ID = "avatar-desktop.desktop";
const FILE = GLib.build_filenamev([GLib.get_user_runtime_dir(), "avatar-desktop.sock"]);

/** Einstellungsfenster des Avatars, es gehört zum Symbol im Statusfeld und nicht in die Leiste. */
export const belongs = w => /^avatar(-desktop)?$/i.test(w.get_wm_class() ?? "");

export class Avatar {
    constructor(changed) {
        this._tell = changed;
        this._stop = new Gio.Cancellable();
        this._keys = new Map();
        this._press = global.display.connect("accelerator-activated", (_d, a) => this._keys.has(a) && this.run(this._keys.get(a)));
        this._look();
        this._timer = GLib.timeout_add_seconds(GLib.PRIORITY_LOW, 3, () => {
            this._look();
            return GLib.SOURCE_CONTINUE;
        });
    }

    destroy() {
        this._dead = true;
        GLib.source_remove(this._timer);
        if (this._late)
            GLib.source_remove(this._late);
        this._stop.cancel();
        this._hang(true);
        global.display.disconnect(this._press);
    }

    /** Zustand des laufenden Avatars, sonst null. */
    get state() {
        return this._state ?? null;
    }

    get starting() {
        return !this._state && GLib.get_monotonic_time() < (this._until ?? 0);
    }

    _look() {
        const there = !!Shell.AppSystem.get_default().lookup_app(ID);
        if (there !== this.there) {
            this.there = there;
            this._tell();
        }
        if (!there || this._con || this._busy || !GLib.file_test(FILE, GLib.FileTest.EXISTS))
            return;
        this._busy = true;
        new Gio.SocketClient().connect_async(Gio.UnixSocketAddress.new(FILE), this._stop, (c, r) => {
            this._busy = false;
            try {
                this._con = c.connect_finish(r);
            } catch {   // übrig geblieben oder noch nicht bereit, gleich noch einmal
                return;
            }
            this._in = new Gio.DataInputStream({base_stream: this._con.get_input_stream()});
            this._read();
        });
    }

    _read() {
        this._in.read_line_async(GLib.PRIORITY_DEFAULT, this._stop, (s, r) => {
            let line = null;
            try {
                [line] = s.read_line_finish_utf8(r);
            } catch {
            }
            if (this._dead)
                return;
            if (line === null)
                return this._hang();
            try {
                const d = JSON.parse(line);
                if (d.v === 1)
                    this._take(d);
            } catch (e) {
                logError(e, "Avatar");
            }
            this._read();
        });
    }

    _take(d) {
        if (d.open && !this._state?.open)
            this._check();
        this._state = d;
        if (this._want && d.link === "up" || this._want && d.link === "auth") {
            if (GLib.get_monotonic_time() < this._until)
                this.run(this._want);
            this._want = null;
        }
        this._bind(d.keys);
        this._tell();
    }

    /** Dem Programm sagen, was von seinen Fenstern auf dem Bildschirm angekommen ist. */
    _check() {
        if (this._late)
            GLib.source_remove(this._late);
        this._late = GLib.timeout_add(GLib.PRIORITY_LOW, 2500, () => {
            this._late = 0;
            const list = global.get_window_actors().filter(a => belongs(a.meta_window)).map(a => {
                const r = a.meta_window.get_frame_rect();
                return {art: a.meta_window.window_type, mapped: a.mapped, visible: a.visible, opacity: a.get_paint_opacity(), rect: [r.x, r.y, r.width, r.height], bild: a.get_first_child()?.get_size() ?? null, schirm: a.meta_window.get_monitor()};
            });
            this._send({do: "seen", list});
            return GLib.SOURCE_REMOVE;
        });
    }

    _send(d) {
        try {
            this._con?.get_output_stream().write_all(new TextEncoder().encode(JSON.stringify(d) + "\n"), null);
        } catch (e) {
            logError(e, "Avatar");
            this._hang();
        }
    }

    _hang(quiet) {
        try {
            this._con?.close(null);
        } catch {
        }
        this._con = this._in = this._state = null;
        this._bind({});
        if (!quiet)
            this._tell();
    }

    // Unter Wayland sieht ein Programm Tasten nur, wenn es selbst vorn ist. Darum hört der Schreibtisch für den Avatar auf sein Kürzel
    _bind(k = {}) {
        const t = JSON.stringify(k);
        if (t === this._bound)
            return;
        this._bound = t;
        for (const a of this._keys.keys())
            global.display.ungrab_accelerator(a);
        this._keys.clear();
        for (const [what, key] of Object.entries(k)) {
            if (!key)
                continue;
            const l = key.split("+"), last = l.pop(), name = l.map(x => `<${{CommandOrControl: "Control", Ctrl: "Control", Option: "Alt", Meta: "Super"}[x] ?? x}>`).join("") + (last.length === 1 ? last.toLowerCase() : last);
            const a = global.display.grab_accelerator(name, Meta.KeyBindingFlags.NONE);
            if (a === Meta.KeyBindingAction.NONE)
                continue;
            Main.wm.allowKeybinding(Meta.external_binding_name_for_action(a), Shell.ActionMode.NORMAL);
            this._keys.set(a, what);
        }
    }

    /** Auftrag geben. Läuft der Avatar nicht, startet er und führt ihn aus, sobald er verbunden ist. */
    run(what) {
        if (this._con) {
            this._send({do: what});
            if (what === "settings")
                this._check();
            return;
        }
        if (this.starting)
            return;
        this._want = what;
        this._until = GLib.get_monotonic_time() + 40e6;
        Shell.AppSystem.get_default().lookup_app(ID)?.launch(0, -1, Shell.AppLaunchGpu.APP_PREF);
        this._tell();
    }

    /** Einträge für das Menü des Symbols. */
    menu() {
        const s = this._state, go = d => () => this.run(d);
        if (!s)
            return [{t: this.starting ? "Avatar startet …" : "Avatar starten", p: "avatar", f: go("toggle")}];
        const up = s.link === "up";
        return [
            s.open ? {t: "Gespräch beenden", p: "close", f: go("close")} : {t: up ? `Mit ${s.name} sprechen` : "Avatar verbinden", s: up ? "" : s.status, p: "microphone", f: go("toggle")},
            ...up ? [{t: "Schreiben", p: "keyboard", f: go("type")}] : [],
            {hr: 1},
            {t: "Auf Aktivierungswort hören", s: s.ear, p: s.wake ? "check" : "", f: go("wake")},
            {t: "Meldungen pausieren", p: s.quiet ? "check" : "", f: go("quiet")},
            {hr: 1},
            {t: "Einstellungen", p: "cog", f: go("settings")},
            {t: "Beenden", p: "power", f: go("quit")},
        ];
    }
}
