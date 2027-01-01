// Das Mikrofon im Statusfeld. Das Programm „QuadCastSync“ meldet seinen Zustand über einen Anschluss im Laufzeitordner des Benutzers
// und nimmt dort Aufträge an, je eine Zeile JSON. Ohne installiertes QuadCastSync bleibt alles aus.
import Gio from "gi://Gio";
import GLib from "gi://GLib";
import Shell from "gi://Shell";

export const ID = "quadcast-sync.desktop";
const FILE = GLib.build_filenamev([GLib.get_user_runtime_dir(), "quadcast-sync-status.sock"]);

/** Fenster von QuadCastSync, sie gehören zum Symbol im Statusfeld und nicht in die Leiste. */
export const belongs = w => /^quadcast-sync$/i.test(w.get_wm_class() ?? "");

export class Quadcast {
    constructor(changed) {
        this._tell = changed;
        this._stop = new Gio.Cancellable();
        this._look();
        this._timer = GLib.timeout_add_seconds(GLib.PRIORITY_LOW, 3, () => {
            this._look();
            return GLib.SOURCE_CONTINUE;
        });
    }

    destroy() {
        this._dead = true;
        GLib.source_remove(this._timer);
        this._stop.cancel();
        this._hang(true);
    }

    /** Zustand des laufenden Programms, sonst null. */
    get state() {
        return this._state ?? null;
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
                if (d.v === 1) {
                    this._state = d;
                    this._tell();
                }
            } catch (e) {
                logError(e, "QuadCastSync");
            }
            this._read();
        });
    }

    _hang(quiet) {
        try {
            this._con?.close(null);
        } catch {
        }
        this._con = this._in = this._state = null;
        if (!quiet)
            this._tell();
    }

    /** Auftrag geben. Läuft das Programm nicht, startet es und öffnet seine Einstellungen. */
    run(what) {
        if (!this._con)
            return Shell.AppSystem.get_default().lookup_app(ID)?.launch(0, -1, Shell.AppLaunchGpu.APP_PREF);
        try {
            this._con.get_output_stream().write_all(new TextEncoder().encode(JSON.stringify({do: what}) + "\n"), null);
        } catch (e) {
            logError(e, "QuadCastSync");
            this._hang();
        }
    }

    /** Farbe des Lichts für das Symbol. Ist es aus oder zu dunkel, gilt die Schriftfarbe. */
    get color() {
        const n = parseInt(this._state?.color ?? "0", 16), c = [n >> 16 & 255, n >> 8 & 255, n & 255];
        return this._state?.connected && Math.max(...c) > 60 ? c : null;
    }

    /** Einträge für das Menü des Symbols. */
    menu() {
        const s = this._state, go = d => () => this.run(d);
        if (!s)
            return [{t: "QuadCastSync starten", p: "microphone", f: go("settings")}];
        return [
            {t: s.muted ? "Mikrofon einschalten" : "Mikrofon stummschalten", s: s.connected ? s.state : "Mikrofon nicht verbunden", p: s.muted ? "microphone" : "microphone-off", f: go("mute")},
            {t: "Schnellmenü", p: "white-balance-sunny", f: go("menu")},
            {t: "Neu verbinden", p: "autorenew", f: go("reconnect")},
            {hr: 1},
            {t: "Einstellungen", p: "cog", f: go("settings")},
            {t: "Beenden", p: "power", f: go("quit")},
        ];
    }
}
