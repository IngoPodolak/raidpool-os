// Bluetooth-Geräte direkt über BlueZ: verbinden, trennen, koppeln, entfernen und suchen. Gesucht wird nur, solange die Seite offen ist.
import Gio from "gi://Gio";
import GLib from "gi://GLib";

const BUS = "org.bluez", DEV = "org.bluez.Device1", AD = "org.bluez.Adapter1", AGENT = "/org/raidpool/Bluetooth";
const IFACE = `<node><interface name="org.bluez.Agent1">
<method name="Release"/><method name="Cancel"/>
<method name="RequestPinCode"><arg type="o" direction="in"/><arg type="s" direction="out"/></method>
<method name="DisplayPinCode"><arg type="o" direction="in"/><arg type="s" direction="in"/></method>
<method name="RequestPasskey"><arg type="o" direction="in"/><arg type="u" direction="out"/></method>
<method name="DisplayPasskey"><arg type="o" direction="in"/><arg type="u" direction="in"/><arg type="q" direction="in"/></method>
<method name="RequestConfirmation"><arg type="o" direction="in"/><arg type="u" direction="in"/></method>
<method name="RequestAuthorization"><arg type="o" direction="in"/></method>
<method name="AuthorizeService"><arg type="o" direction="in"/><arg type="s" direction="in"/></method>
</interface></node>`;
const WHY = [[/AuthenticationFailed|AuthenticationRejected|AuthenticationCanceled/, "Kopplung abgelehnt"], [/page-timeout|ConnectionAttemptFailed|Failed.*(timeout|Host is down|br-connection)|NotReady|NoReply|Timeout/i, "Nicht erreichbar. Ist das Gerät an und in der Nähe?"], [/profile-unavailable|NotAvailable/i, "Das Gerät bietet gerade nichts an"]];
const six = n => String(n).padStart(6, "0");

export class Bluetooth {
    constructor(changed) {
        this._say = changed;
        this._all = new Map();
        this._busy = new Map();
        this.ask = null;   // {path, code, yes} offene Rückfrage beim Koppeln
        this.note = "";
        const b = this._bus = Gio.DBus.system, N = Gio.DBusSignalFlags.NONE;
        this._subs = [
            b.signal_subscribe(BUS, "org.freedesktop.DBus.ObjectManager", null, "/", null, N, () => this._load()),
            b.signal_subscribe(BUS, "org.freedesktop.DBus.Properties", "PropertiesChanged", null, null, N, (_c, _s, path, _i, _n, v) => this._news(path, ...v.deepUnpack())),
        ];
        this._watch = Gio.bus_watch_name(Gio.BusType.SYSTEM, BUS, Gio.BusNameWatcherFlags.NONE, () => this._load(), () => this._load());
    }

    destroy() {
        this._dead = true;
        this.search(false);
        Gio.bus_unwatch_name(this._watch);
        for (const i of this._subs)
            this._bus.signal_unsubscribe(i);
        if (this._soon)
            GLib.source_remove(this._soon);
    }

    _call(path, face, name, args, ms = 30000) {
        return new Promise((yes, no) => this._bus.call(BUS, path, face, name, args, null, Gio.DBusCallFlags.NO_AUTO_START, ms, null, (o, r) => {
            try {
                yes(o.call_finish(r));
            } catch (e) {
                no(e);
            }
        }));
    }

    // Ohne Umweg gleich in der Antwort auswerten: Meldungen, die direkt danach kommen, gälten sonst der alten Liste
    _load() {
        this._bus.call(BUS, "/", "org.freedesktop.DBus.ObjectManager", "GetManagedObjects", null, null, Gio.DBusCallFlags.NO_AUTO_START, 4000, null, (o, r) => {
            if (this._dead)
                return;
            this._all.clear();
            this.adapter = null;
            try {
                const [all] = o.call_finish(r).deepUnpack(), plain = x => Object.fromEntries(Object.entries(x).map(([k, v]) => [k, v.deepUnpack()]));
                for (const [p, x] of Object.entries(all)) {
                    if (x[AD])
                        this.adapter ??= p;
                    if (x[DEV])
                        this._all.set(p, {path: p, ...plain(x[DEV]), Percentage: x["org.bluez.Battery1"]?.Percentage?.deepUnpack()});
                }
            } catch { /* ohne Bluetooth-Dienst bleibt die Liste leer */ }
            this._changed();
        });
    }

    _news(path, face, set) {
        const d = this._all.get(path);
        if (!d || face !== DEV && face !== "org.bluez.Battery1")
            return;
        for (const [k, v] of Object.entries(set))
            d[k] = v.deepUnpack();
        this._changed();
    }

    // Beim Suchen ändert sich die Signalstärke ständig, darum gesammelt melden
    _changed() {
        if (this._dead || this._soon)
            return;
        this._soon = GLib.timeout_add(GLib.PRIORITY_DEFAULT, 150, () => {
            this._soon = 0;
            this._say();
            return GLib.SOURCE_REMOVE;
        });
    }

    _row(d) {
        const i = `${d.Icon ?? ""}`, sign = /headphone/.test(i) ? "headphones" : /headset/.test(i) ? "headset" : /audio/.test(i) ? "speaker" : /keyboard/.test(i) ? "keyboard" : /mouse|tablet/.test(i) ? "mouse" : /gaming/.test(i) ? "gamepad-variant" : /phone/.test(i) ? "cellphone" : /computer/.test(i) ? "laptop" : /printer/.test(i) ? "printer" : /video|display/.test(i) ? "television" : /watch|wearable/.test(i) ? "watch" : "bluetooth";
        return {path: d.path, name: d.Alias || d.Name || d.Address, sign, on: !!d.Connected, paired: !!d.Paired, bat: d.Percentage ?? null, busy: this._busy.get(d.path) ?? "", err: d.err ?? ""};
    }

    /** Gekoppelte Geräte, verbundene zuerst. */
    get mine() {
        return [...this._all.values()].filter(d => d.Paired).map(d => this._row(d)).sort((a, b) => b.on - a.on || a.name.localeCompare(b.name));
    }

    /** Gerade in der Nähe, nur mit Namen. */
    get near() {
        return [...this._all.values()].filter(d => !d.Paired && d.Name && (d.RSSI !== undefined || this._busy.has(d.path))).map(d => this._row(d)).sort((a, b) => a.name.localeCompare(b.name));
    }

    async _do(path, word, f) {
        const d = this._all.get(path);
        if (!d || this._busy.has(path))
            return;
        d.err = "";
        this._busy.set(path, word);
        this._changed();
        try {
            await f();
        } catch (e) {
            if (!/AlreadyConnected|AlreadyExists|InProgress/.test(e.message))
                d.err = WHY.find(([x]) => x.test(e.message))?.[1] ?? "Das hat nicht geklappt";
        }
        this._busy.delete(path);
        if (this.ask?.path === path)
            this.ask = null;
        this._changed();
    }

    click(path) {
        const d = this._all.get(path);
        if (!d)
            return;
        if (d.Connected)
            return this._do(path, "Trennt …", () => this._call(path, DEV, "Disconnect", null));
        if (d.Paired)
            return this._do(path, "Verbindet …", () => this._call(path, DEV, "Connect", null));
        this._want = path;
        return this._do(path, "Koppelt …", async () => {
            await this._call(path, DEV, "Pair", null, 90000);
            // vertraut: Das Gerät darf sich später von selbst verbinden
            await this._call(path, "org.freedesktop.DBus.Properties", "Set", new GLib.Variant("(ssv)", [DEV, "Trusted", new GLib.Variant("b", true)]));
            await this._call(path, DEV, "Connect", null);
        }).finally(() => (this._want = null));
    }

    forget(path) {
        if (this.adapter)
            this._do(path, "Entfernt …", () => this._call(this.adapter, AD, "RemoveDevice", new GLib.Variant("(o)", [path])));
    }

    /** Suchen und Rückfragen beim Koppeln annehmen, solange die Seite offen ist. */
    async search(on) {
        if (!!this._on === on)
            return;
        this._on = on;
        try {
            if (on) {
                this._agent = Gio.DBusExportedObject.wrapJSObject(IFACE, this);
                this._agent.export(this._bus, AGENT);
                const M = "org.bluez.AgentManager1";
                await this._call("/org/bluez", M, "RegisterAgent", new GLib.Variant("(os)", [AGENT, "KeyboardDisplay"]), 4000);
                await this._call("/org/bluez", M, "RequestDefaultAgent", new GLib.Variant("(o)", [AGENT]), 4000);
            } else {
                this.Cancel();
                this._call("/org/bluez", "org.bluez.AgentManager1", "UnregisterAgent", new GLib.Variant("(o)", [AGENT]), 4000).catch(() => {});
                this._agent?.unexport();
                this._agent = null;
            }
        } catch (e) {
            logError(e, "Bluetooth");
        }
        if (this.adapter)
            this._call(this.adapter, AD, on ? "StartDiscovery" : "StopDiscovery", null, 5000).catch(() => {});
    }

    answer(yes) {
        const a = this.ask;
        this.ask = null;
        a?.done?.(yes);
        this._changed();
    }

    _show(path, code, text, done) {
        this.ask = {path, code, text, done, name: this._all.get(path)?.Alias ?? "Gerät"};
        this._changed();
    }

    // ---------- Rückfragen von BlueZ. Ohne Zutun des Benutzers wird nichts Fremdes gekoppelt
    Release() {}

    Cancel() {
        this.ask?.done?.(false);
        this.ask = null;
        this._changed();
    }

    RequestPinCodeAsync([path], call) {
        path === this._want ? call.return_value(new GLib.Variant("(s)", ["0000"])) : this._no(call);
    }

    RequestPasskeyAsync(_a, call) {
        this._no(call);
    }

    DisplayPinCode(path, pin) {
        this._show(path, pin, "Tippe diesen Code auf dem Gerät und drücke Enter");
    }

    DisplayPasskey(path, n) {
        this._show(path, six(n), "Tippe diesen Code auf dem Gerät und drücke Enter");
    }

    RequestConfirmationAsync([path, n], call) {
        this._show(path, six(n), "Zeigt das Gerät denselben Code?", yes => yes ? call.return_value(null) : this._no(call));
    }

    RequestAuthorizationAsync([path], call) {
        path === this._want ? call.return_value(null) : this._no(call);
    }

    AuthorizeServiceAsync([path], call) {
        path === this._want || this._all.get(path)?.Paired ? call.return_value(null) : this._no(call);
    }

    _no(call) {
        call.return_dbus_error("org.bluez.Error.Rejected", "Abgelehnt");
    }
}
