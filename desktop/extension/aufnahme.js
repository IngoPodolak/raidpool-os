// Bildschirmfoto und Video wie im Snipping Tool: Das Bild friert ein, man zieht einen Rahmen, beim Loslassen ist das Foto fertig.
// Aufnehmen, Speichern und Zwischenablage übernimmt GNOME, die Bedienung oben im Bild kommt von hier. Videos starten und enden mit einem Knopf.
// GNOME zeigt diesen Knopf in der oberen Leiste, die es hier nicht gibt.
import Clutter from "gi://Clutter";
import Gio from "gi://Gio";
import GLib from "gi://GLib";
import Meta from "gi://Meta";
import St from "gi://St";
import * as Main from "resource:///org/gnome/shell/ui/main.js";
import {InjectionManager} from "resource:///org/gnome/shell/extensions/extension.js";

const KEYS = {"show-screenshot-ui": "<Shift><Super>s", "show-screen-recording-ui": "<Shift><Super>r"};

export class Aufnahme {
    constructor() {
        const ui = this._ui = Main.screenshotUI;
        this._in = new InjectionManager();
        this._what = "rect";
        this._bar();
        const a = ui._areaSelector, me = this, film = () => !ui._shotButton.checked;
        this._in.overrideMethod(ui, "open", old => async function (...x) {
            if (this.visible || this._screencastInProgress)
                return old.call(this, ...x);
            me._list = global.display.sort_windows_by_stacking(global.get_window_actors().map(q => q.meta_window)).filter(w => !w.minimized && w.showing_on_its_workspace() &&
                [Meta.WindowType.NORMAL, Meta.WindowType.DIALOG, Meta.WindowType.MODAL_DIALOG].includes(w.window_type)).reverse();
            this._selectionButton.checked = true;
            me._what = "rect";
            me._clear();
            await old.call(this, ...x);
            me._sync2();
        });
        this._in.overrideMethod(ui, "_startScreencast", old => async function (n = 0) {
            if (!me._set)
                return;
            me._pick?.activate?.(global.get_current_time());
            await old.call(this, n);
        });
        // Beim Foto gibt es keinen Rahmen zum Nachstellen: ziehen, loslassen, fertig. Beim Video bleibt er bis zum Start verstellbar
        this._in.overrideMethod(a, "_computeCursorType", old => function (...x) {
            return !me._set || !film() || me._what !== "rect" ? Meta.Cursor.CROSSHAIR : old.call(this, ...x);
        });
        this._in.overrideMethod(a, "_onPress", old => function (event, button, sequence) {
            if (me._what === "rect") {
                me._handles(film());
                me._go.hide();
                return old.call(this, event, button, sequence);
            }
            me._aim(...event.get_coords());
            if (me._set)
                film() ? (me._held = true, me._sync2()) : me._shoot();
            return Clutter.EVENT_STOP;
        });
        this._in.overrideMethod(a, "_onMotion", old => function (event, sequence) {
            if (me._what === "rect")
                return old.call(this, event, sequence);
            if (!film() || !me._held)
                me._aim(...event.get_coords());
            this._updateCursor(...event.get_coords());
            return Clutter.EVENT_PROPAGATE;
        });
        this._in.overrideMethod(a, "_onRelease", old => function (event, button, sequence) {
            if (!this._dragButton)
                return Clutter.EVENT_PROPAGATE;
            const tiny = Math.abs(this._lastX - this._startX) < 5 && Math.abs(this._lastY - this._startY) < 5, r = old.call(this, event, button, sequence);
            if (this._dragButton)
                return r;
            if (tiny) {
                me._clear();
            } else {
                me._set = true;
                if (!film())
                    me._shoot();
            }
            me._sync2();
            return r;
        });
        this._drag = [a.connect("drag-started", () => this._fade(0)), a.connect("drag-ended", () => this._fade(255))];
        this._keys = ui.connect("key-press-event", (_a, ev) => {
            const k = ev.get_key_symbol();
            if (k === Clutter.KEY_Escape)
                return Clutter.EVENT_PROPAGATE;
            if ([Clutter.KEY_Return, Clutter.KEY_KP_Enter, Clutter.KEY_space].includes(k) && film() && this._set)
                ui._startScreencast().catch(logError);
            return Clutter.EVENT_STOP;
        });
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

    // ---------- Bedienung oben im Bild
    _bar() {
        const ui = this._ui;
        ui._panel.hide();
        ui._closeButton.hide();
        const row = this._top = new St.BoxLayout({reactive: true, x_align: Clutter.ActorAlign.CENTER, y_align: Clutter.ActorAlign.START, x_expand: true, y_expand: true,
            style: "background-color: rgba(18,21,28,.96); border: 1px solid rgba(255,255,255,.16); border-radius: 30px; padding: 7px; margin-top: 18px; spacing: 4px; color: #fff; font-size: 14px; box-shadow: 0 10px 34px rgba(0,0,0,.45);"});
        const btn = (icon, text, f) => {
            const l = new St.BoxLayout({style: "spacing: 9px;"}), b = new St.Button({child: l, can_focus: true, track_hover: true, reactive: true, accessible_name: text});
            if (icon)
                l.add_child(new St.Icon({icon_name: icon, icon_size: 18, y_align: Clutter.ActorAlign.CENTER}));
            l.add_child(new St.Label({text: icon ? text : "✕", y_align: Clutter.ActorAlign.CENTER}));
            b.paint = on => b.style = `border-radius: 22px; padding: 11px 16px; font-weight: 500; ${on ? `background-color: ${on}; color: #15161a;` : b.hover ? "background-color: rgba(255,255,255,.13);" : ""}`;
            b.connect("notify::hover", () => b.paint(b._on));
            b.connect("clicked", f);
            b.paint();
            row.add_child(b);
            return b;
        }, line = () => row.add_child(new St.Widget({style: "width: 1px; margin: 9px 5px; background-color: rgba(255,255,255,.18);"}));
        this._photo = btn("camera-photo-symbolic", "Foto", () => this._mode(false));
        this._film = btn("camera-web-symbolic", "Video", () => this._mode(true));
        line();
        this._kinds = {rect: btn("screenshot-ui-area-symbolic", "Rechteck", () => this._kind("rect")), win: btn("screenshot-ui-window-symbolic", "Fenster", () => this._kind("win")), all: btn("screenshot-ui-display-symbolic", "Vollbild", () => this._kind("all"))};
        line();
        this._go = btn("media-record-symbolic", "Aufnahme starten", () => ui._startScreencast().catch(logError));
        btn("", "Schließen", () => ui.close());
        ui._primaryMonitorBin.add_child(row);
    }

    _mode(film) {
        this._ui._castButton.checked = film;
        this._clear();
        this._what === "all" ? this._kind("all") : this._sync2();
    }

    _kind(k) {
        this._what = k;
        this._clear();
        if (k === "all" && Main.layoutManager.monitors.length === 1) {   // Ein Bildschirm: Da gibt es nichts mehr auszusuchen
            const m = Main.layoutManager.primaryMonitor;
            this._aim(m.x + 1, m.y + 1);
            if (this._ui._shotButton.checked)
                return this._shoot();
        }
        this._sync2();
    }

    _sync2() {
        const film = !this._ui._shotButton.checked, show = (b, on) => b.paint(b._on = on);
        show(this._photo, film ? "" : "#fff");
        show(this._film, film ? "#fff" : "");
        for (const [k, b] of Object.entries(this._kinds))
            show(b, k === this._what ? "#7cc4ff" : "");
        this._go.visible = film && this._set;
        show(this._go, "#ff5a5a");
        this._handles(film && this._set && this._what === "rect");
    }

    _handles(on) {
        const a = this._ui._areaSelector;
        for (const h of [a._topLeftHandle, a._topRightHandle, a._bottomLeftHandle, a._bottomRightHandle])
            h.opacity = on ? 255 : 0;
    }

    /** Noch nichts gewählt: alles ist gleichmäßig abgedunkelt. */
    _clear() {
        this._set = false;
        this._pick = null;
        this._held = false;
        Object.assign(this._ui._areaSelector, {_startX: 0, _startY: 0, _lastX: 0, _lastY: 0});
        this._ui._areaSelector._updateSelectionRect();
        this._handles(false);
    }

    /** Fenster oder Bildschirm unter dem Zeiger wählen. */
    _aim(x, y) {
        const all = this._what === "win" ? this._list.map(w => [w, w.get_frame_rect()]) : Main.layoutManager.monitors.map(m => [m, m]);
        const [w, r] = all.find(([, q]) => x >= q.x && x < q.x + q.width && y >= q.y && y < q.y + q.height) ?? [];
        if (!r)
            return this._clear();
        const g = global.stage, l = Math.max(0, r.x), t = Math.max(0, r.y);
        this._pick = w;
        this._set = true;
        Object.assign(this._ui._areaSelector, {_startX: l, _startY: t, _lastX: Math.min(g.width, r.x + r.width) - 1, _lastY: Math.min(g.height, r.y + r.height) - 1});
        this._ui._areaSelector._updateSelectionRect();
    }

    _shoot() {
        this._ui._saveScreenshot().catch(logError);
        this._ui.close();
    }

    _fade(opacity) {
        this._top.ease({opacity, duration: 140, mode: Clutter.AnimationMode.EASE_OUT_QUAD});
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
        this._drag.forEach(i => this._ui._areaSelector.disconnect(i));
        this._ui.disconnect(this._keys);
        this._top.destroy();
        this._ui._panel.show();
        this._ui._closeButton.show();
        this._ui.disconnect(this._id);
        if (this._wait)
            GLib.source_remove(this._wait);
        if (this._tick)
            GLib.source_remove(this._tick);
        this._stop?.destroy();
    }
}
