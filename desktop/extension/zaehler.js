// Zahlen an den Symbolen der Leiste. Programme melden sie über den üblichen Weg von Ubuntu und KDE, das Signal
// com.canonical.Unity.LauncherEntry.Update. Beendet sich ein Programm, verschwindet seine Zahl.
import Gio from "gi://Gio";
import Shell from "gi://Shell";

export class Zaehler {
    constructor(changed) {
        this._tell = changed;
        this._l = new Map();
        this._bus = Gio.DBus.session;
        this._id = this._bus.signal_subscribe(null, "com.canonical.Unity.LauncherEntry", "Update", null, null, Gio.DBusSignalFlags.NONE,
            (_b, from, _p, _i, _s, v) => {
                try {
                    this._take(from, v);
                } catch (e) {
                    logError(e, "Zähler");
                }
            });
    }

    destroy() {
        this._bus.signal_unsubscribe(this._id);
        for (const x of this._l.values())
            Gio.bus_unwatch_name(x.watch);
        this._l.clear();
    }

    _take(from, v) {
        if (v.get_type_string() !== "(sa{sv})")
            return;
        const [uri, p] = v.recursiveUnpack(), app = uri.replace(/^application:\/\//, "");
        let x = this._l.get(app);
        if (x?.from !== from) {
            if (x)
                Gio.bus_unwatch_name(x.watch);
            x = {from, n: 0, on: false};
            x.watch = Gio.bus_watch_name_on_connection(this._bus, from, Gio.BusNameWatcherFlags.NONE, null, () => {
                if (this._l.get(app) !== x)
                    return;
                Gio.bus_unwatch_name(x.watch);
                this._l.delete(app);
                this._tell();
            });
            this._l.set(app, x);
        }
        const was = this.text(app);
        if (Number.isFinite(p["count"]))   // es kommt immer nur, was sich geändert hat
            x.n = Math.max(0, Math.round(p["count"]));
        if (typeof p["count-visible"] === "boolean")
            x.on = p["count-visible"];
        if (this.text(app) !== was)
            this._tell();
    }

    /** Was am Symbol steht, leer ohne Zahl. */
    text(app) {
        const x = this._l.get(app);
        return !x?.on || !x.n ? "" : x.n > 99 ? "99+" : String(x.n);
    }

    /** „Beenden“ für Programme, die ohne Fenster weiterlaufen und das selbst anbieten. */
    menu(app) {
        const info = this._l.has(app) ? Shell.AppSystem.get_default().lookup_app(app)?.app_info : null;
        return info?.list_actions().includes("quit") ? [{hr: 1}, {t: "Beenden", p: "power", f: () => info.launch_action("quit", null)}] : [];
    }
}
