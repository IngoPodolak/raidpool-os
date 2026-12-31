// Bildschirmfoto und Video: die Auswahl von GNOME, erweitert um Videos von einem Fenster und um einen Knopf zum Beenden.
// GNOME zeigt diesen Knopf in der oberen Leiste, die es hier nicht gibt.
import Clutter from "gi://Clutter";
import Gio from "gi://Gio";
import GLib from "gi://GLib";
import St from "gi://St";
import * as Main from "resource:///org/gnome/shell/ui/main.js";
import {InjectionManager} from "resource:///org/gnome/shell/extensions/extension.js";

const KEYS = {"show-screenshot-ui": "<Shift><Super>s", "show-screen-recording-ui": "<Shift><Super>r"};

export class Aufnahme {
    constructor() {
        const ui = this._ui = Main.screenshotUI;
        this._in = new InjectionManager();
        this._in.overrideMethod(ui, "_syncWindowButtonSensitivity", () => function () {
            this._windowButton.reactive = Main.sessionMode.hasWindows && this._windowSelectors.flatMap(s => s.windows()).length > 0;
        });
        this._in.overrideMethod(ui, "_onCastButtonToggled", old => function () {
            old.call(this);
            this._syncWindowButtonSensitivity();
        });
        // GNOME kann nur Bereiche filmen. Ein Fenster wird also zu dem Bereich, in dem es steht
        this._in.overrideMethod(ui, "_startScreencast", old => async function (n = 0) {
            if (this._windowButton.checked) {
                const pick = this._windowSelectors.flatMap(s => s.windows()).find(w => w.checked);
                const w = pick && global.get_window_actors().map(a => a.meta_window).find(m => m.get_id() === pick._raidpoolId);
                if (!w)
                    return;
                const r = w.get_frame_rect(), a = this._areaSelector;
                w.activate(global.get_current_time());
                Object.assign(a, {_startX: r.x, _startY: r.y, _lastX: r.x + r.width - 1, _lastY: r.y + r.height - 1});
                a._updateSelectionRect();
                this._selectionButton.checked = true;
            }
            await old.call(this, n);
        });
        this._in.overrideMethod(ui, "open", old => async function (...x) {
            await old.call(this, ...x);
            // Welches Vorschaubild zu welchem Fenster gehört, verrät GNOME nicht. Die Lage auf dem Bildschirm schon
            const all = global.get_window_actors().map(a => a.meta_window);
            for (const p of this._windowSelectors.flatMap(s => s.windows())) {
                const b = p.boundingBox;
                p._raidpoolId = all.filter(m => !m.minimized).sort((m, o) => off(m, b) - off(o, b))[0]?.get_id();
            }
        });
        const off = (m, b) => {
            const r = m.get_frame_rect();
            return Math.abs(r.x - b.x) + Math.abs(r.y - b.y) + Math.abs(r.width - b.width) + Math.abs(r.height - b.height);
        };
        this._id = ui.connect("notify::screencast-in-progress", () => this._sync());
        try {
            const s = new Gio.Settings({schema_id: "org.gnome.shell.keybindings"});
            for (const [k, v] of Object.entries(KEYS)) {
                if (!s.get_strv(k).includes(v))
                    s.set_strv(k, [...s.get_strv(k), v]);
            }
        } catch (e) {
            logError(e, "Tasten für Bildschirmfotos");
        }
    }

    open(film) {
        this._wait = GLib.timeout_add(GLib.PRIORITY_DEFAULT, 320, () => {
            this._wait = 0;
            this._ui.open(film ? 1 : 0).catch(logError);
            return GLib.SOURCE_REMOVE;
        });
    }

    _sync() {
        const on = this._ui.screencast_in_progress;
        if (this._tick)
            GLib.source_remove(this._tick);
        this._tick = 0;
        this._stop?.destroy();
        this._stop = null;
        if (!on)
            return;
        const t0 = GLib.get_monotonic_time(), text = new St.Label({text: "0:00", y_align: Clutter.ActorAlign.CENTER, style: "font-weight: 600; font-feature-settings: 'tnum';"});
        const row = new St.BoxLayout({style: "spacing: 11px;"});
        row.add_child(new St.Widget({style: "width: 13px; height: 13px; border-radius: 7px; background-color: #ff4d4d;", y_align: Clutter.ActorAlign.CENTER}));
        row.add_child(text);
        row.add_child(new St.Label({text: "Aufnahme beenden", y_align: Clutter.ActorAlign.CENTER}));
        this._stop = new St.Button({child: row, reactive: true, track_hover: true, can_focus: true,
            style: "background-color: rgba(18,21,28,.94); color: #fff; border-radius: 24px; padding: 12px 20px; font-size: 15px; border: 1px solid rgba(255,255,255,.16);"});
        this._stop.connect("clicked", () => this._ui.stopScreencast().catch(logError));
        Main.layoutManager.addTopChrome(this._stop);
        const m = Main.layoutManager.primaryMonitor;
        this._stop.set_position(Math.round(m.x + (m.width - this._stop.width) / 2), m.y + 14);
        this._tick = GLib.timeout_add_seconds(GLib.PRIORITY_DEFAULT, 1, () => {
            const s = Math.floor((GLib.get_monotonic_time() - t0) / 1e6);
            text.text = `${Math.floor(s / 60)}:${String(s % 60).padStart(2, "0")}`;
            return GLib.SOURCE_CONTINUE;
        });
    }

    destroy() {
        this._in.clear();
        this._ui.disconnect(this._id);
        if (this._wait)
            GLib.source_remove(this._wait);
        if (this._tick)
            GLib.source_remove(this._tick);
        this._stop?.destroy();
    }
}
