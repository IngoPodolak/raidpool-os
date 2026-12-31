// Zustand des Geräts, direkt vom System: Akku, Ton, Netz, Bluetooth, Helligkeit, Nachtlicht, Ruhe und Energie.
import Gio from "gi://Gio";
import GLib from "gi://GLib";

const MODES = {"power-saver": "Sparsam", "balanced": "Ausgewogen", "performance": "Leistung"};
const POWER = {lock: ["loginctl", "lock-session"], sleep: ["systemctl", "suspend"], logout: ["gnome-session-quit", "--logout", "--no-prompt"], restart: ["systemctl", "reboot"], off: ["systemctl", "poweroff"]};
const run = (...a) => Gio.Subprocess.new(a, Gio.SubprocessFlags.STDOUT_SILENCE | Gio.SubprocessFlags.STDERR_SILENCE);

export class System {
    constructor(changed) {
        this._ids = [];
        this._say = () => this._dead || changed();
        Object.assign(this, {bat: null, plug: false, vol: null, mute: false, net: "wifi-off", netName: "", bt: null, btName: "", light: null, night: null, quiet: null, mode: null, modes: []});
        this._battery();
        this._sound();
        this._network();
        this._bus(Gio.BusType.SESSION, "org.gnome.SettingsDaemon.Rfkill", "/org/gnome/SettingsDaemon/Rfkill", "org.gnome.SettingsDaemon.Rfkill", "_rf", g => {
            this.bt = g("BluetoothHasAirplaneMode") ? !g("BluetoothAirplaneMode") : null;
        });
        this._bus(Gio.BusType.SESSION, "org.gnome.SettingsDaemon.Power", "/org/gnome/SettingsDaemon/Power", "org.gnome.SettingsDaemon.Power.Screen", "_li", g => {
            const b = g("Brightness");
            this.light = typeof b === "number" && b >= 0 ? b : null;
        });
        this._bus(Gio.BusType.SYSTEM, "net.hadess.PowerProfiles", "/net/hadess/PowerProfiles", "net.hadess.PowerProfiles", "_pp", g => {
            const m = g("ActiveProfile");
            this.mode = m in MODES ? m : null;
            this.modes = (g("Profiles") ?? []).map(p => p.Profile?.deepUnpack?.() ?? p.Profile).filter(p => p in MODES);
        });
        this._night = this._setting("org.gnome.settings-daemon.plugins.color", "night-light-enabled", v => (this.night = v));
        this._banner = this._setting("org.gnome.desktop.notifications", "show-banners", v => (this.quiet = !v));
    }

    destroy() {
        this._dead = true;
        for (const [o, id] of this._ids)
            o.disconnect(id);
    }

    get modeName() {
        return MODES[this.mode] ?? "";
    }

    _on(o, s, f) {
        this._ids.push([o, o.connect(s, () => this._dead || f())]);
    }

    _setting(schema, key, f) {
        const s = Gio.SettingsSchemaSource.get_default().lookup(schema, true);
        if (!s?.has_key(key))
            return null;
        const g = new Gio.Settings({settings_schema: s}), take = () => {
            f(g.get_boolean(key));
            this._say();
        };
        this._on(g, `changed::${key}`, take);
        take();
        return [g, key];
    }

    _bus(type, name, path, face, at, f) {
        Gio.DBusProxy.new_for_bus(type, Gio.DBusProxyFlags.DO_NOT_AUTO_START_AT_CONSTRUCTION, null, name, path, face, null, (_o, r) => {
            if (this._dead)
                return;
            try {
                const p = this[at] = Gio.DBusProxy.new_for_bus_finish(r), take = () => {
                    f(k => p.get_cached_property(k)?.deepUnpack());
                    this._say();
                };
                this._on(p, "g-properties-changed", take);
                this._on(p, "notify::g-name-owner", take);
                take();
            } catch (e) {
                logError(e, name);
            }
        });
    }

    _set(p, key, v) {
        p?.call("org.freedesktop.DBus.Properties.Set", new GLib.Variant("(ssv)", [p.g_interface_name, key, v]), Gio.DBusCallFlags.NONE, 3000, null, (o, r) => {
            try {
                o.call_finish(r);
            } catch (e) {
                logError(e, key);
            }
        });
    }

    _battery() {
        import("gi://UPowerGlib").then(({default: U}) => {
            if (this._dead)
                return;
            const c = this._up = U.Client.new(), d = c.get_display_device(), f = () => {
                this.bat = d.is_present && d.percentage > 0 ? Math.round(d.percentage) : null;
                this.plug = [U.DeviceState.CHARGING, U.DeviceState.FULLY_CHARGED, U.DeviceState.PENDING_CHARGE].includes(d.state);
                this._say();
            };
            this._on(d, "notify", f);
            f();
        }).catch(e => logError(e, "Akku"));
    }

    _sound() {
        import("resource:///org/gnome/shell/ui/status/volume.js").then(V => {
            if (this._dead)
                return;
            const c = this._mix = V.getMixerControl(), f = () => {
                const s = this._sink;
                this.vol = s ? Math.round(s.volume / c.get_vol_max_norm() * 100) : null;
                this.mute = !!s?.is_muted;
                this._say();
            }, take = () => {
                const i = this._ids.findIndex(([o]) => o === this._sink && o);
                if (i >= 0)
                    this._ids[i][0].disconnect(this._ids.splice(i, 1)[0][1]);
                this._sink = c.get_default_sink();
                if (this._sink)
                    this._on(this._sink, "notify", f);
                f();
            };
            this._on(c, "state-changed", take);
            this._on(c, "default-sink-changed", take);
            take();
        }).catch(e => logError(e, "Ton"));
    }

    _network() {
        import("gi://NM").then(({default: N}) => N.Client.new_async(null, (_o, r) => {
            if (this._dead)
                return;
            try {
                const c = this._nm = N.Client.new_finish(r), f = () => {
                    const a = c.primary_connection;
                    this.net = !a ? "wifi-off" : /wireless/.test(a.type) ? "wifi" : "ethernet";
                    this.netName = a?.id ?? "";
                    this._say();
                };
                this._on(c, "notify::primary-connection", f);
                f();
            } catch (e) {
                logError(e, "Netz");
            }
        })).catch(e => logError(e, "Netz"));
    }

    /** Name des verbundenen Geräts, nur auf Nachfrage. */
    ask() {
        if (!this.bt)
            return;
        Gio.DBus.system.call("org.bluez", "/", "org.freedesktop.DBus.ObjectManager", "GetManagedObjects", null, null, Gio.DBusCallFlags.NO_AUTO_START, 3000, null, (o, r) => {
            try {
                const [all] = o.call_finish(r).deepUnpack(), d = Object.values(all).map(x => x["org.bluez.Device1"]).find(x => x?.Connected?.deepUnpack());
                this.btName = d?.Alias?.deepUnpack() ?? "";
                this._say();
            } catch { /* ohne Bluetooth bleibt der Name leer */ }
        });
    }

    setVolume(p) {
        if (!this._sink)
            return;
        this._sink.volume = Math.round(p / 100 * this._mix.get_vol_max_norm());
        this._sink.push_volume();
        if (this._sink.is_muted && p > 0)
            this._sink.change_is_muted(false);
    }

    setLight(p) {
        this._set(this._li, "Brightness", new GLib.Variant("i", Math.max(4, Math.round(p))));
    }

    toggle(k) {
        if (k === "bt")
            this._set(this._rf, "BluetoothAirplaneMode", new GLib.Variant("b", !!this.bt));
        else if (k === "mode")
            this._set(this._pp, "ActiveProfile", new GLib.Variant("s", this.modes[(this.modes.indexOf(this.mode) + 1) % this.modes.length] ?? "balanced"));
        else if (k === "night")
            this._night?.[0].set_boolean(this._night[1], !this.night);
        else if (k === "quiet")
            this._banner?.[0].set_boolean(this._banner[1], this.quiet);
    }

    settings(page) {
        run("systemd-run", "--user", "--collect", "gnome-control-center", ...page ? [page] : []);
    }

    power(k) {
        run(...POWER[k]);
    }
}
