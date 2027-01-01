// WLAN wählen und IP-Einstellungen ändern, direkt über den NetworkManager.
import Gio from "gi://Gio";
import GLib from "gi://GLib";
import GObject from "gi://GObject";

const FILE = GLib.build_filenamev([GLib.get_user_config_dir(), "raidpool-os", "netz.json"]), V4 = /^(\d{1,3})\.(\d{1,3})\.(\d{1,3})\.(\d{1,3})$/;
const num = a => a.match(V4).slice(1).reduce((n, x) => n * 256 + +x, 0);
export const ip = t => V4.test(t) && t.split(".").every(x => +x < 256);
/** „24“, „/24“ oder „255.255.255.0“ → 24 */
export const bits = t => {
    t = String(t).trim().replace(/^\//, "");
    if (/^\d{1,2}$/.test(t))
        return +t >= 1 && +t <= 32 ? +t : 0;
    if (!ip(t))
        return 0;
    const b = num(t).toString(2).padStart(32, "0");
    return /^1+0*$/.test(b) ? b.lastIndexOf("1") + 1 : 0;
};
export const mask = n => [0, 8, 16, 24].map(x => Math.max(0, Math.min(255, 256 - 2 ** (8 - Math.max(0, Math.min(8, n - x)))))).join(".");
/** Was an der Eingabe nicht stimmt, sonst leer. */
export const wrong = d => {
    const n = bits(d.mask);
    if (!ip(d.ip))
        return "Die IP-Adresse stimmt nicht, zum Beispiel 192.168.1.50";
    if (!n)
        return "Die Subnetzmaske stimmt nicht, zum Beispiel 24 oder 255.255.255.0";
    if (d.gate && !ip(d.gate))
        return "Das Gateway stimmt nicht";
    const size = 2 ** (32 - n);
    if (d.gate && Math.floor(num(d.gate) / size) !== Math.floor(num(d.ip) / size))
        return "Gateway und IP-Adresse liegen nicht im selben Netz";
    if (n < 31 && [0, size - 1].includes(num(d.ip) % size))
        return "Diese IP-Adresse ist für das Netz selbst reserviert";
    return d.dns.split(/[\s,;]+/).filter(Boolean).every(ip) ? "" : "Ein DNS-Server stimmt nicht";
};

export class Netz {
    constructor(changed) {
        this._say = () => this._dead || this._soon || (this._soon = GLib.timeout_add(GLib.PRIORITY_DEFAULT, 120, () => {
            this._soon = 0;
            changed();
            return GLib.SOURCE_REMOVE;
        }));
        this.kind = "wifi-off";
        this.name = this.note = "";
        this.busy = "";
        this._ids = [];
        this._seen = new Set();
        import("gi://NM").then(({default: N}) => N.Client.new_async(null, (_o, r) => {
            if (this._dead)
                return;
            try {
                this.N = N;
                const c = this.c = N.Client.new_finish(r);
                for (const s of ["notify::primary-connection", "notify::active-connections", "notify::wireless-enabled", "notify::connections", "device-added", "device-removed"])
                    this._on(c, s, () => this._look());
                this._look();
            } catch (e) {
                logError(e, "Netz");
            }
        })).catch(e => logError(e, "Netz"));
    }

    destroy() {
        this._dead = true;
        if (this._soon)
            GLib.source_remove(this._soon);
        for (const [o, id] of this._ids)
            GObject.signal_handler_disconnect(o, id);   // Netzwerkgeräte haben ein eigenes disconnect, das die Verbindung trennt
    }

    _on(o, s, f) {
        this._ids.push([o, o.connect(s, (...a) => this._dead || f(...a))]);
    }

    _look() {
        const a = this.c.primary_connection, N = this.N;
        this.kind = !a ? "wifi-off" : /wireless/.test(a.type) ? "wifi" : "ethernet";
        this.name = a?.id ?? "";
        for (const d of this.c.get_devices()) {
            if (this._seen.has(d))
                continue;
            this._seen.add(d);
            this._on(d, "state-changed", (_d, now, _old, why) => {
                if (now === N.DeviceState.FAILED && this.busy)
                    this._fail([N.DeviceStateReason.NO_SECRETS, N.DeviceStateReason.SUPPLICANT_DISCONNECT, N.DeviceStateReason.SUPPLICANT_FAILED, N.DeviceStateReason.SUPPLICANT_TIMEOUT].includes(why) ? "Das Passwort stimmt wohl nicht" : "Verbindung nicht möglich");
                if (now === N.DeviceState.ACTIVATED) {
                    this.busy = this.note = "";
                    this._new = null;
                }
                this._say();
            });
            this._on(d, "notify::ip4-config", this._say);
            if (d.device_type === N.DeviceType.WIFI) {
                for (const s of ["access-point-added", "access-point-removed", "notify::active-access-point"])
                    this._on(d, s, this._say);
            }
        }
        this._say();
    }

    _fail(t) {
        this.note = t;
        this.bad = this.busy;
        this.busy = "";
        // Ein neues Netz mit falschem Passwort nicht behalten
        this._new?.delete_async(null, null);
        this._new = null;
        this._say();
    }

    get _wifi() {
        return this.c?.get_devices().find(d => d.device_type === this.N.DeviceType.WIFI);
    }

    get hasWifi() {
        return !!this._wifi;
    }

    get on() {
        return !!this.c?.wireless_enabled;
    }

    flip() {
        this.c.wireless_enabled = !this.c.wireless_enabled;
    }

    scan() {
        if (this.on)
            this._wifi?.request_scan_async(null, (d, r) => {
                try {
                    d.request_scan_finish(r);
                } catch { /* zu kurz nach der letzten Suche */ }
            });
    }

    _ssid(b) {
        return b ? this.N.utils_ssid_to_utf8(b.get_data()) ?? "" : "";
    }

    _known(name) {
        return this.c.get_connections().find(c => this._ssid(c.get_setting_wireless()?.get_ssid()) === name);
    }

    /** Netze in der Nähe, je Name nur das stärkste. */
    get nets() {
        const d = this._wifi, A = this.N?.["80211ApSecurityFlags"];
        if (!d || !this.on)
            return [];
        const l = new Map(), now = this._ssid(d.active_access_point?.ssid);
        for (const a of d.get_access_points()) {
            const name = this._ssid(a.ssid);
            if (!name || (l.get(name)?.power ?? -1) >= a.strength)
                continue;
            const f = a.wpa_flags | a.rsn_flags;
            l.set(name, {name, ap: a, power: a.strength, on: name === now, lock: !!(f || a.flags & this.N["80211ApFlags"].PRIVACY), firm: !!(f & A.KEY_MGMT_802_1X), sae: !!(f & A.KEY_MGMT_SAE) && !(f & A.KEY_MGMT_PSK)});
        }
        for (const x of l.values())
            x.known = !!this._known(x.name);
        return [...l.values()].sort((a, b) => b.on - a.on || b.known - a.known || Math.round(b.power / 20) - Math.round(a.power / 20) || a.name.localeCompare(b.name));
    }

    /** Verbinden. Zurück kommt „passwort“, wenn erst eines gebraucht wird, „firma“ bei Netzen mit Benutzerkonto. */
    join(x, pass) {
        const d = this._wifi, N = this.N, old = this._known(x.name), end = (o, r, f) => {
            try {
                return o[f](r);
            } catch (e) {
                this._fail(/auth|not authorized/i.test(e.message) ? "Dafür fehlt die Berechtigung" : "Verbindung nicht möglich");
                return null;
            }
        };
        if (!old && x.firm)
            return "firma";
        if (!old && x.lock && !pass)
            return "passwort";
        this.note = this.bad = "";
        this.busy = x.name;
        this._say();
        if (old && !pass) {
            this.c.activate_connection_async(old, d, x.ap.get_path(), null, (o, r) => end(o, r, "activate_connection_finish"));
            return "";
        }
        const c = N.SimpleConnection.new();
        if (x.lock) {
            const s = new N.SettingWirelessSecurity({key_mgmt: x.sae ? "sae" : "wpa-psk", psk: pass});
            c.add_setting(s);
        }
        const go = () => this.c.add_and_activate_connection_async(c, d, x.ap.get_path(), null, (o, r) => (this._new = end(o, r, "add_and_activate_connection_finish")?.connection ?? null));
        old ? old.delete_async(null, go) : go();
        return "";
    }

    leave() {
        this._wifi?.disconnect_async(null, null);
    }

    forget(name) {
        this._known(name)?.delete_async(null, null);
    }

    // ---------- Eigenschaften
    /** Alle Anschlüsse, die man kennt: Kabel und WLAN, verbundene zuerst. */
    get ports() {
        const N = this.N;
        return (this.c?.get_devices() ?? []).filter(d => [N.DeviceType.WIFI, N.DeviceType.ETHERNET, N.DeviceType.VETH].includes(d.device_type) && d.managed).map(d => {
            const i = d.ip4_config, a = i?.get_addresses()[0], on = d.state === N.DeviceState.ACTIVATED, wifi = d.device_type === N.DeviceType.WIFI;
            return {id: d.get_iface(), wifi, on, name: d.active_connection?.id ?? (wifi ? "WLAN" : "Kabel"), ip: a?.get_address() ?? "", mask: a ? String(a.get_prefix()) : "", gate: i?.get_gateway() ?? "", dns: (i?.get_nameservers() ?? []).join(", "), mac: d.get_hw_address() ?? "", plug: wifi || d.carrier, speed: wifi ? Math.round(d.bitrate / 1000) : d.speed};
        }).filter(d => d.plug || d.on).sort((a, b) => b.on - a.on);
    }

    _con(id) {
        const d = this.c.get_device_by_iface(id);
        return [d, d?.active_connection?.connection ?? d?.get_available_connections()[0]];
    }

    /** Was in der Verbindung eingestellt ist. Ohne feste Werte kommen die zuletzt benutzten, sonst die jetzigen. */
    setup(id) {
        const [, c] = this._con(id), s = c?.get_setting_ip4_config(), p = this.ports.find(x => x.id === id), man = s?.method === "manual";
        if (!c)
            return null;
        if (man)
            return {man, ip: s.get_address(0)?.get_address() ?? "", mask: mask(s.get_address(0)?.get_prefix() ?? 24), gate: s.gateway ?? "", dns: [...Array(s.get_num_dns()).keys()].map(i => s.get_dns(i)).join(", ")};
        const old = this._read()[c.get_uuid()];
        return old ? {...old, man} : {man, ip: p?.ip ?? "", mask: p?.mask ? mask(+p.mask) : "255.255.255.0", gate: p?.gate ?? "", dns: p?.dns ?? ""};
    }

    _read() {
        try {
            return JSON.parse(new TextDecoder().decode(GLib.file_get_contents(FILE)[1]));
        } catch {
            return {};
        }
    }

    _keep(id, d) {
        GLib.mkdir_with_parents(GLib.path_get_dirname(FILE), 0o700);
        Gio.File.new_for_path(FILE).replace_contents(new TextEncoder().encode(JSON.stringify({...this._read(), [id]: {ip: d.ip, mask: d.mask, gate: d.gate, dns: d.dns}})), null, false, Gio.FileCreateFlags.PRIVATE, null);
    }

    /** Übernehmen. d = null heißt automatisch. done bekommt den Fehlertext oder nichts. */
    apply(id, d, done) {
        const [dev, c] = this._con(id), N = this.N, s = c?.get_setting_ip4_config() ?? null;
        if (!c)
            return done("Diese Verbindung gibt es nicht mehr");
        const t = s ?? new N.SettingIP4Config(), was = this.setup(id);
        try {
            if (was.man)
                this._keep(c.get_uuid(), was);
            t.method = "auto";
            t.gateway = null;
            t.clear_addresses();
            t.clear_dns();
            t.ignore_auto_dns = false;
            if (d) {
                t.add_address(N.IPAddress.new(2, d.ip, bits(d.mask)));
                t.method = "manual";
                if (d.gate)
                    t.gateway = d.gate;
                for (const x of d.dns.split(/[\s,;]+/).filter(Boolean))
                    t.add_dns(x);
                this._keep(c.get_uuid(), d);
            }
            if (!s)
                c.add_setting(t);
        } catch (e) {
            logError(e, "Netz");
            return done("Diese Werte nimmt das System nicht an");
        }
        c.commit_changes_async(true, null, (o, r) => {
            try {
                o.commit_changes_finish(r);
            } catch (e) {
                logError(e, "Netz");
                return done(/auth|privile/i.test(e.message) ? "Dafür fehlt die Berechtigung" : "Das ließ sich nicht speichern");
            }
            this.c.activate_connection_async(c, dev, null, null, (q, z) => {
                try {
                    q.activate_connection_finish(z);
                    done("");
                } catch (e) {
                    logError(e, "Netz");
                    done("Gespeichert, aber die Verbindung startet nicht neu");
                }
            });
        });
    }
}
