// Das Apps-Menü: Programme dieses Laptops, Apps vom Server und der Marktplatz an einer Stelle. Zu sehen ist nur, was angeheftet oder gerade
// benutzt ist, der Rest steht unter „Alle Apps“ und in der Suche. Als Menü über der Leiste oder als Vollbild.
import Clutter from "gi://Clutter";
import Gio from "gi://Gio";
import GLib from "gi://GLib";
import Shell from "gi://Shell";
import St from "gi://St";
import * as Main from "resource:///org/gnome/shell/ui/main.js";
import {Schnell, Tafel} from "./tafel.js";

const C = Clutter.ActorAlign.CENTER, SRV = "srv";
const css = (c, a = 1) => `rgba(${Math.round(c[0])},${Math.round(c[1])},${Math.round(c[2])},${(c[3] ?? 1) * a})`;
const DIR = GLib.build_filenamev([GLib.get_user_config_dir(), "raidpool-os"]), FILE = GLib.build_filenamev([DIR, "apps.json"]);
const RECENT = GLib.build_filenamev([GLib.get_user_data_dir(), "recently-used.xbel"]);
// Was die Suche an Einstellungen kennt: Name, Stichwörter, Zeichen und wohin es geht
const SET = [["WLAN und Netzwerk", "wlan wifi netz internet ip kabel", "wifi", "_netz"], ["Bluetooth", "bluetooth kopfhörer maus koppeln", "bluetooth", "_blue"], ["Ton", "ton lautstärke audio lautsprecher mikrofon kopfhörer", "volume-high", "_ton"], ["Bildschirme", "bildschirm monitor größe skalierung anzeige", "monitor", "_schirme"],
    ["Design", "design farben aussehen glas dunkel hell", "palette", "look"], ["Hintergrund", "hintergrund bild wallpaper", "image-outline", "paper"], ["Leiste", "leiste dock symbole", "dock-bottom", "dock"], ["Andocken", "andocken layout fenster aufteilen", "monitor", "lay"]];

/** Was sich das Menü merkt: Angeheftetes mit Gruppen, Vollbild und was zuletzt benutzt wurde. Alles bleibt auf diesem Gerät. */
export class Merk {
    constructor() {
        this.d = {v: 1, full: false, seen: {}};
        try {
            Object.assign(this.d, JSON.parse(new TextDecoder().decode(GLib.file_get_contents(FILE)[1])));
        } catch {   // beim ersten Mal gibt es noch nichts
        }
        if (this.d.pins && !Array.isArray(this.d.pins))
            delete this.d.pins;
        this._privacy = new Gio.Settings({schema_id: "org.gnome.desktop.privacy"});
    }

    get remember() {
        return this._privacy.get_boolean("remember-app-usage");
    }

    used(id) {
        if (!id || !id.endsWith(".desktop") || !this.remember)
            return;
        const s = this.d.seen;
        s[id] = Math.round(Date.now() / 1000);
        for (const k of Object.keys(s).sort((a, b) => s[b] - s[a]).slice(40))
            delete s[k];
        this.save();
    }

    save(now) {
        if (this._timer && !now)
            return;
        if (this._timer)
            GLib.source_remove(this._timer);
        this._timer = 0;
        const write = () => {
            this._timer = 0;
            try {
                GLib.mkdir_with_parents(DIR, 0o700);
                GLib.file_set_contents(FILE, JSON.stringify(this.d));
            } catch (e) {
                logError(e, "Apps merken");
            }
            return GLib.SOURCE_REMOVE;
        };
        now ? write() : this._timer = GLib.timeout_add_seconds(GLib.PRIORITY_LOW, 4, write);
    }

    destroy() {
        if (this._timer)
            this.save(true);
    }
}

const ago = t => {
    const m = Math.round((Date.now() / 1000 - t) / 60), d = new Date(t * 1000), n = new Date(), day = Math.round((new Date(n.getFullYear(), n.getMonth(), n.getDate()) - new Date(d.getFullYear(), d.getMonth(), d.getDate())) / 864e5);
    return m < 2 ? "gerade eben" : m < 60 ? `vor ${m} Minuten` : day < 1 ? `heute, ${d.toLocaleTimeString("de-DE", {hour: "2-digit", minute: "2-digit"})}` : day < 2 ? "gestern" : day < 7 ? `vor ${day} Tagen` : d.toLocaleDateString("de-DE", {day: "numeric", month: "long"});
};

export class Apps extends Tafel {
    constructor(dock, source) {
        super(dock);
        this.source = source;
        this.m = dock.merk;
        this.full = !!this.m.d.full;
        this.round = this.full ? 0 : 38;
        this._q = this._page = this._where = "";
        this._floats = [];
        this._cells = [];
    }

    // ---------- Platz: als Menü über der Leiste oder über den ganzen Bildschirm, dann steht der Inhalt als Spalte in der Mitte
    at() {
        const s = this.s, m = this.monitor;
        if (this.full)
            return {x: 0, y: 0, w: m.width, h: m.height};
        const w = Math.round(Math.min(680 * s, m.width - 24 * s)), h = Math.round(Math.min(640 * s, m.height - 130 * s)), a = this.from();
        return {x: Math.round(Math.max(12 * s, Math.min(m.width - w - 12 * s, (m.width - w) / 2, a.x + a.w / 2 + w * .2))), y: Math.round(m.height - 114 * s - h), w, h};
    }

    get col() {
        const s = this.s, m = this.monitor;
        if (!this.full)
            return {x: 0, y: 0, w: this.at().w, h: this.at().h};
        const w = Math.round(Math.min(1180 * s, m.width - 80 * s)), top = Math.round(Math.max(20 * s, Math.min(90 * s, m.height * .07)));
        return {x: Math.round((m.width - w) / 2), y: top, w, h: m.height - top - Math.round(124 * s)};
    }

    fit() {
        super.fit();
        const c = this.col;
        this.box.set({x: c.x, y: c.y, width: c.w, height: c.h});
        this._shade.visible = !this.full;
    }

    show() {
        super.show();
        global.focus_manager.add_group(this._p);
        if (this.full)   // die Leiste bleibt davor stehen
            Main.layoutManager.uiGroup.set_child_below_sibling(this._root, this.d._root);
    }

    shown() {
        this.d.tell({do: "apps"});
        global.stage.set_key_focus(this._find.clutter_text);
    }

    // Im Vollbild schließt ein Klick auf freie Fläche, und die Leiste davor bleibt bedienbar
    _in(x, y) {
        return this.full ? false : super._in(x, y);
    }

    move(back, end) {
        if (!this.full || this.L.still)
            return super.move(back, end);
        this._p.ease({opacity: back ? 0 : 255, duration: back ? 170 : 240, mode: Clutter.AnimationMode.EASE_OUT_QUAD, onStopped: end});
        this.box.set_pivot_point(.5, 1);
        if (!back) {
            this._p.opacity = 0;
            this._p.ease({opacity: 255, duration: 240, mode: Clutter.AnimationMode.EASE_OUT_QUAD});
            this.box.set({scale_x: .94, scale_y: .94});
        }
        this.box.ease({scale_x: back ? .96 : 1, scale_y: back ? .96 : 1, duration: back ? 170 : 420, mode: Clutter.AnimationMode.EASE_OUT_EXPO});
    }

    close(now) {
        if (this._gone)
            return;
        for (const t of ["_wait", "_poll"]) {
            if (this[t])
                GLib.source_remove(this[t]);
            this[t] = 0;
        }
        this._letGo();
        while (this._floats.length)
            this._unfloat(true);
        global.focus_manager.remove_group(this._p);
        super.close(now);
    }

    key(k, ev) {
        if (k === Clutter.KEY_Escape) {
            if (this._floats.length)
                this._unfloat();
            else if (this._q)
                this._find.text = "";
            else if (this._page)
                this.go("");
            else
                this.close();
            return Clutter.EVENT_STOP;
        }
        const on = global.stage.key_focus === this._find.clutter_text;
        if (on && (k === Clutter.KEY_Down || k === Clutter.KEY_Tab)) {
            this._all.navigate_focus(null, St.DirectionType.TAB_FORWARD, false);
            return Clutter.EVENT_STOP;
        }
        // Lostippen sucht, egal wo der Fokus gerade steht
        const c = ev?.get_key_unicode?.(), t = typeof c === "number" ? String.fromCodePoint(c) : c;
        if (!on && !this._floats.length && t && /[\p{L}\p{N}]/u.test(t) && !(ev.get_state() & (Clutter.ModifierType.CONTROL_MASK | Clutter.ModifierType.MOD1_MASK))) {
            this._find.text += t;
            global.stage.set_key_focus(this._find.clutter_text);
            this._find.clutter_text.set_cursor_position(-1);
            return Clutter.EVENT_STOP;
        }
        return Clutter.EVENT_PROPAGATE;
    }

    // ---------- Was es gibt
    get A() {
        return this.d.apps ?? {l: [], srv: [], pins: []};
    }

    _get(id) {
        return id.startsWith("srv:") ? this._far(this.A.srv?.find(a => a.id === id)) : this.A.l.find(a => a.id === id);
    }

    _far(a) {
        return a && {...a, srv: true, off: !a.on, s: a.on ? "Server" : "Server, angehalten"};
    }

    /** Beim ersten Mal steht da, was in der Leiste liegt und was die meisten brauchen. Die eigenen Büroprogramme kommen in eine Gruppe. */
    get pins() {
        if (this.m.d.pins)
            return this.m.d.pins;
        const l = this.A.l, craft = l.filter(a => a.g === "ArtCraft").map(a => a.id), want = [/chrome|firefox/i, /whatsapp/i, /claude/i, /thunderbird/i, /vlc/i, /^vm$/, /calculator|rechner/i], out = [...this.A.pins.filter(id => !craft.includes(id) && this._get(id))];
        for (const r of want) {
            const a = l.find(x => r.test(x.id));
            if (a && !out.includes(a.id))
                out.push(a.id);
        }
        if (craft.length > 2)
            out.splice(2, 0, {k: "gcraft", n: "Büro", l: craft});
        else
            out.push(...craft);
        for (const a of Shell.AppUsage.get_default().get_most_used()) {
            if (out.length > 10)
                break;
            if (!out.includes(a.get_id()) && !craft.includes(a.get_id()) && l.some(x => x.id === a.get_id()))
                out.push(a.get_id());
        }
        out.push(SRV);
        return out;
    }

    set pins(l) {
        this.m.d.pins = l.filter(x => typeof x === "string" || x.l.length).map(x => x.l?.length === 1 ? x.l[0] : x);   // eine Gruppe mit nur einer App ist keine
        this.m.save(true);
    }

    _pinned(id) {
        return this.pins.some(x => x === id || x.l?.includes(id));
    }

    _without(id) {
        return this.pins.filter(x => x !== id).map(x => x.l?.includes(id) ? {...x, l: x.l.filter(y => y !== id)} : x);
    }

    pin(id, on) {
        const l = this._without(id);
        if (on) {
            const at = l.indexOf(SRV);
            l.splice(at < 0 ? l.length : at, 0, id);
        }
        this.pins = l;
        this.refresh(true);
    }

    /** Was im Menü steht, samt Gruppen. Nicht mehr Installiertes wird übergangen, bleibt aber gemerkt. */
    _shelf() {
        return this.pins.map(x => {
            if (x === SRV) {
                const l = (this.A.srv ?? []).filter(a => a.on).map(a => this._far(a));
                return l.length ? {id: SRV, n: "Server", l, srv: true, ref: x} : null;
            }
            if (typeof x === "string")
                return this._get(x);
            const l = x.l.map(y => this._get(y)).filter(Boolean);
            return l.length ? {id: `g:${x.k}`, n: x.n, l, ref: x} : null;
        }).filter(Boolean);
    }

    // ---------- Zuletzt benutzt: Programme und die Dateien, die man damit geöffnet hat
    _recent(most) {
        if (!this._docs) {
            this._docs = [];
            try {
                const f = new GLib.BookmarkFile(), set = new Gio.Settings({schema_id: "org.gnome.desktop.privacy"}), size = Gio.File.new_for_path(RECENT).query_info("standard::size", 0, null).get_size();
                if (set.get_boolean("remember-recent-files") && size < 3e6) {
                    f.load_from_file(RECENT);
                    const l = f.get_uris().filter(u => u.startsWith("file://") && !f.get_is_private(u)).map(u => ({u, t: f.get_modified_date_time(u).to_unix(), m: f.get_mime_type(u)}));
                    for (const x of l.sort((a, b) => b.t - a.t)) {
                        if (this._docs.length > 11)
                            break;
                        const path = Gio.File.new_for_uri(x.u);
                        if (!path.query_exists(null))
                            continue;
                        const a = Gio.AppInfo.get_default_for_type(x.m, false);
                        this._docs.push({...x, n: path.get_basename(), id: a?.get_id() ?? "", by: a?.get_name() ?? "Datei"});
                    }
                }
            } catch {   // noch nichts geöffnet
            }
        }
        const apps = this.m.remember ? Object.entries(this.m.d.seen).map(([id, t]) => ({a: this._get(id), t})).filter(x => x.a) : [];
        return [...this._docs.slice(0, Math.ceil(most / 2)), ...apps.map(x => ({app: x.a, n: x.a.n, t: x.t}))].sort((a, b) => b.t - a.t).slice(0, most);
    }

    // ---------- Aufbau
    fill() {
        const s = this.s, L = this.L, b = this.box, pad = 22 * s;
        this._w = Math.round(this.col.w - 2 * pad);
        b.style = `padding: ${pad}px; spacing: ${14 * s}px;`;
        const top = new St.BoxLayout({style: `spacing: ${10 * s}px;`}), e = this._find = new St.Entry({hint_text: "Apps, Dateien und Einstellungen suchen", can_focus: true, x_expand: true, height: 56 * s, style: `${this.font(17)} background-color: ${css(L.inn)}; border: none; box-shadow: none; border-radius: ${28 * s}px; padding: 0 ${20 * s}px; selection-background-color: ${css(L.acc)}; caret-color: ${css(L.ink)};`});
        e.primary_icon = this.d.glyph("magnify", 22);
        e.clutter_text.connect("text-changed", () => this.d._safe(() => this._seek(e.text.trim())));
        e.clutter_text.connect("activate", () => this.d._safe(() => this._first?.()));
        top.add_child(e);
        top.add_child(this._round(this.full ? "fullscreen-exit" : "fullscreen", this.full ? "Als Menü zeigen" : "Als Vollbild zeigen", () => {
            this.m.d.full = !this.full;
            this.m.save(true);
            this.close(true);
            this.d._open(new Apps(this.d, this.source));
        }, 56));
        b.add_child(top);
        this._view = new St.ScrollView({y_expand: true, hscrollbar_policy: St.PolicyType.NEVER, vscrollbar_policy: St.PolicyType.EXTERNAL, overlay_scrollbars: true, style: "border: none;"});
        this._all = new St.BoxLayout({vertical: true, width: this._w, style: `spacing: ${8 * s}px;`});
        this._view.set_child ? this._view.set_child(this._all) : this._view.add_child(this._all);
        b.add_child(this._view);
        this._foot = new St.BoxLayout({style: `spacing: ${10 * s}px; background-color: rgba(0,0,0,.16); border-radius: ${30 * s}px; padding: ${9 * s}px;`});
        b.add_child(this._foot);
        this._footer();
        this._draw();
    }

    _round(icon, name, f, size = 42) {
        const s = this.s, plain = `background-color: ${css(this.L.inn)}; border-radius: ${size / 2 * s}px;`, b = this.press(plain, f, {width: size * s, height: size * s, accessible_name: name, y_align: C, child: this.d.glyph(icon, size > 50 ? 24 : 21)});
        b.connect("notify::hover", () => (b.style = b.hover ? plain.replace(css(this.L.inn), css(this.L.b)) : plain));
        return b;
    }

    _pill(t, icon, f, on, o = {}) {
        const s = this.s, L = this.L, x = new St.BoxLayout({style: `spacing: ${7 * s}px;`, y_align: C});
        const sign = icon && this.d.glyph(icon, 18, on ? L.on : false);
        if (t)
            x.add_child(this.text(t, 14, 500, on ? L.on : L.ink));
        if (sign)
            icon === "chevron-right" ? x.add_child(sign) : x.insert_child_at_index(sign, 0);
        if (o.n)
            x.add_child(new St.Label({text: o.n, y_align: C, style: `${this.font(12, 700, [21, 22, 26])} background-color: #ffa64d; border-radius: ${10 * s}px; padding: ${2 * s}px ${7 * s}px;`}));
        return this.press(`background-color: ${css(on ? L.acc : L.b)}; border-radius: ${(o.h ?? 38) / 2 * s}px; padding: 0 ${15 * s}px;`, f, {height: (o.h ?? 38) * s, y_align: C, child: x, accessible_name: t});
    }

    _footer() {
        const s = this.s, L = this.L, f = this._foot, N = GLib.get_real_name(), n = N && N !== "Unknown" ? N : GLib.get_user_name();
        f.destroy_all_children();
        f.add_child(new St.Bin({width: 42 * s, height: 42 * s, style: `background-color: ${css(L.acc)}; border-radius: ${21 * s}px;`, child: this.text(n[0].toUpperCase(), 17, 700, L.on, {x_align: C})}));
        f.add_child(this.text(n, 15, 600, L.ink, {x_expand: true}));
        f.add_child(this._pill("Marktplatz", "store", () => this.go(this._page === "shop" ? "" : "shop"), this._page === "shop", {h: 42, n: this.A.upd ? String(this.A.upd) : ""}));
        f.add_child(this._round("cog", "Einstellungen", () => this._page1("settings")));
        f.add_child(this._round("power", "Ausschalten", () => this.done(() => {
            this.d.toggle(Schnell, this.d._stat);
            const p = this.d._panel;
            p._sure = "off";
            p.refresh();
        })));
    }

    /** Bereich der Startseite öffnen. */
    _page1(go) {
        this.done(() => this.d.page("act", {a: "go", go}));
    }

    go(page) {
        this._page = page;
        if (this._find.text)
            this._find.text = "";
        if (this._poll)
            GLib.source_remove(this._poll);
        this._poll = 0;
        if (page === "shop") {
            this.d.tell({do: "shop"});
            this._poll = GLib.timeout_add(GLib.PRIORITY_DEFAULT, 2500, () => {
                this.d.tell({do: "shop"});
                return GLib.SOURCE_CONTINUE;
            });
        }
        this._footer();
        this._draw(true);
        this._view.vadjustment.value = 0;
        if (!this.L.still) {
            this._all.opacity = 0;
            this._all.ease({opacity: 255, duration: 180, mode: Clutter.AnimationMode.EASE_OUT_QUAD});
        }
    }

    refresh(now) {
        if (this._gone || this._drag || this._floats.some(f => f.hold))
            return;
        if (this.d.apps?.upd !== this._upd) {
            this._upd = this.d.apps?.upd;
            this._footer();
        }
        this._draw(now);
    }

    _seek(q) {
        if (q === this._q)
            return;
        this._q = q;
        if (this._wait)
            GLib.source_remove(this._wait);
        this._wait = 0;
        if (q.length > 1)
            this._wait = GLib.timeout_add(GLib.PRIORITY_DEFAULT, 180, () => {
                this._wait = 0;
                this.d.tell({do: "seek", key: q});
                return GLib.SOURCE_REMOVE;
            });
        this._draw(true);
        this._view.vadjustment.value = 0;
    }

    _draw(now) {
        const key = JSON.stringify([this._q, this._page, this._where, this.A.l.map(a => [a.id, a.p, a.t]), this.A.srv, this._q && this.d.found, this._page === "shop" && this.d.shop, this.m.d.pins ?? 0]);
        if (key === this._key && !now)
            return;
        this._key = key;
        this._cells = [];
        this._first = null;
        this._all.destroy_all_children();
        if (this._q)
            this._hits(this._q.toLowerCase());
        else if (this._page === "all")
            this._every();
        else if (this._page === "shop")
            this._shop();
        else
            this._home();
    }

    _head(t, r, back) {
        const s = this.s, h = new St.BoxLayout({height: 38 * s, style: `spacing: ${8 * s}px; padding: 0 ${6 * s}px;`});
        if (back)
            h.add_child(this._round("chevron-left", "Zurück", () => this.go(""), 34));
        h.add_child(this.text(t, 15, 600, this.L.ink, {x_expand: true}));
        for (const x of [r].flat())
            x && h.add_child(x);
        this._all.add_child(h);
    }

    // ---------- Startansicht
    _home() {
        const s = this.s, n = this.full ? Math.max(4, Math.floor(this._w / (138 * s))) : Math.max(3, Math.floor(this._w / (104 * s)));
        this._head("Angeheftet", this._pill("Alle Apps", "chevron-right", () => this.go("all"), false, {h: 34}));
        this._grid(this._shelf(), n, this._all, this._w, this.full ? 78 : 58, true);
        const l = this._recent(this.full ? 6 : 4);
        if (!l.length)
            return;
        this._head("Zuletzt benutzt");
        this._lines(l.map(x => x.app ? {...this._as(x.app), s: ago(x.t)} : {face: this._get(x.id), icon: "file-document-outline", t: x.n, s: `${x.by}, ${ago(x.t)}`, f: () => this._open(x.u)}), this.full ? 3 : 2);
    }

    _open(u) {
        this.done(() => Gio.AppInfo.launch_default_for_uri_async(u, global.create_app_launch_context(0, -1), null, (_a, r) => {
            try {
                Gio.AppInfo.launch_default_for_uri_finish(r);
            } catch (e) {
                Main.notifyError("Das ließ sich nicht öffnen", e.message);
            }
        }));
    }

    _grid(l, n, box, width, size, live) {
        const s = this.s, w = Math.floor(width / n);
        for (let i = 0; i < l.length; i += n) {
            const r = new St.BoxLayout();
            for (const a of l.slice(i, i + n)) {
                const c = this._cell(a, w, size);
                r.add_child(c);
                if (live)
                    this._cells.push({a, c});
            }
            box.add_child(r);
        }
        this._live = live ? size * s : this._live;
    }

    // ---------- Symbole
    _face(a, px) {
        px = Math.round(px);
        const s = this.s, x = new St.Widget({width: px, height: px, x_align: C, y_align: C});
        let f;
        if (a?.l) {
            f = new St.Widget({width: px, height: px, style: `background-color: ${css(this.L.b)}; border-radius: ${this.L.square ? px * .31 : px / 2}px;`});
            const q = Math.round(px * .31), gap = Math.round(px * .06), o = Math.round((px - 2 * q - gap) / 2);
            a.l.slice(0, 4).forEach((y, i) => {
                const m = this._face({...y, srv: false}, q);
                m.set_position(o + i % 2 * (q + gap), o + (i >> 1) * (q + gap));
                f.add_child(m);
            });
        } else if (a?.p) {
            f = this.d.face(a.p, px);
        } else {
            f = a && Shell.AppSystem.get_default().lookup_app(a.id)?.create_icon_texture(px);
            f ??= new St.Bin({width: px, height: px, style: `background-color: ${css(this.L.b)}; border-radius: ${px / 2}px;`, child: this.d.glyph(a?.i ?? "apps", px / s * .5)});
        }
        if (a?.off)
            f.opacity = 105;
        x.add_child(f);
        if (a?.srv) {
            const z = Math.round(Math.max(15 * s, px * .36)), m = new St.Bin({width: z, height: z, style: `background-color: ${css(this.L.menu)}; border-radius: ${z / 2}px;`, child: this.d.glyph("server", z / s * .58)});
            m.set_position(px - Math.round(z * .8), px - Math.round(z * .85));
            x.add_child(m);
        }
        return x;
    }

    /** Fläche, die man anklicken, mit Rechtsklick öffnen und ziehen kann. */
    _feel(w, plain, {f, menu, a}) {
        const look = () => (w.style = plain + (w.hover || w.has_key_focus() ? ` background-color: ${css(this.L.inn)};` : ""));
        look();
        w.connect("notify::hover", look);
        w.connect("key-focus-in", () => {
            look();
            this._show(w);
        });
        w.connect("key-focus-out", look);
        w.connect("key-press-event", (_w, ev) => {
            const k = ev.get_key_symbol();
            if (k === Clutter.KEY_Return || k === Clutter.KEY_KP_Enter || k === Clutter.KEY_space) {
                this.d._safe(() => f(w));
                return Clutter.EVENT_STOP;
            }
            if (k === Clutter.KEY_Menu && menu) {
                const [x, y] = w.get_transformed_position();
                this.d._safe(() => menu(x + w.width / 2, y + w.height / 2, w));
                return Clutter.EVENT_STOP;
            }
            return Clutter.EVENT_PROPAGATE;
        });
        w.connect("button-press-event", (_w, ev) => {
            const [x, y] = ev.get_coords();
            if (ev.get_button() === 1)
                this._drag = {x, y, w, a, grab: global.stage.grab(w)};
            return Clutter.EVENT_STOP;
        });
        w.connect("motion-event", (_w, ev) => {
            if (this._drag?.w === w && a)
                this.d._safe(() => this._pull(...ev.get_coords()));
            return Clutter.EVENT_PROPAGATE;
        });
        w.connect("button-release-event", (_w, ev) => {
            const [x, y] = ev.get_coords(), b = ev.get_button();
            this.d._safe(() => {
                if (b === 3)
                    return menu?.(x, y, w);
                const d = this._drag;
                if (b !== 1 || d?.w !== w)
                    return;
                if (d.ghost)
                    return this._drop();
                this._letGo();
                if (Math.hypot(x - d.x, y - d.y) < 14 * this.s)
                    f(w);
            });
            return Clutter.EVENT_STOP;
        });
        w.connect("touch-event", (_w, ev) => {
            if (ev.type() === Clutter.EventType.TOUCH_END)
                this.d._safe(() => f(w));
            return Clutter.EVENT_STOP;
        });
        w.connect("destroy", () => this._drag?.w === w && this._letGo());
    }

    /** Was im Blick der Tastatur ist, rollt ins Bild. */
    _show(w) {
        if (!this._all.contains(w))
            return;
        const v = this._view.vadjustment, y = w.get_transformed_position()[1] - this._all.get_transformed_position()[1];
        if (y < v.value)
            v.value = y;
        else if (y + w.height > v.value + v.page_size)
            v.value = y + w.height - v.page_size;
    }

    _cell(a, w, size) {
        const s = this.s, x = new St.BoxLayout({vertical: true, reactive: true, track_hover: true, can_focus: true, width: w, accessible_name: a.n, accessible_role: 43});
        x.add_child(this._face(a, size * s));
        const t = this.text(a.n, size > 70 ? 14.5 : 13.5, 500, this.L.ink, {x_align: C, style: `${this.font(size > 70 ? 14.5 : 13.5, 500)} text-align: center; max-width: ${w - 8 * s}px;`});
        t.clutter_text.ellipsize = 3;
        x.add_child(t);
        this._feel(x, `border-radius: ${22 * s}px; padding: ${9 * s}px ${4 * s}px; spacing: ${9 * s}px;`, {f: () => this._run(a, x), menu: (X, Y) => this._menu(a, X, Y, x), a});
        return x;
    }

    _run(a, from) {
        if (a.l)
            return this._group(a, from);
        this.done(() => {
            if (a.srv)
                return this.d.page("act", {a: "app", slug: a.id.slice(4)});
            a.act ? this.d.page("act", a.act) : this.d.launch(a.id) || this.d.page("launch", a.id);
        });
    }

    // ---------- Zeilen: kleines Bild, Name, darunter eine Erklärung
    _as(a) {
        return {face: a, t: a.n, s: a.s, f: from => this._run(a, from), menu: (x, y, w) => this._menu(a, x, y, w), a};
    }

    _line(e, w) {
        const s = this.s, L = this.L, x = new St.BoxLayout({reactive: true, track_hover: !!e.f, can_focus: !!e.f, width: w, accessible_name: e.t}), t = new St.BoxLayout({vertical: true, y_align: C, x_expand: true});
        x.add_child(e.face ? this._face(e.face, 40 * s) : new St.Bin({width: 40 * s, height: 40 * s, y_align: C, style: `background-color: ${css(L.b)}; border-radius: ${20 * s}px;`, child: this.d.glyph(e.icon ?? "apps", 21)}));
        for (const [v, a, b, c] of [[e.t, 14.5, 500, L.ink], [e.s, 12.5, 400, L.soft]]) {
            if (!v)
                continue;
            const l = this.text(v, a, b, c);
            l.clutter_text.ellipsize = 3;
            t.add_child(l);
        }
        if (e.pct !== undefined && e.pct !== null) {
            const full = Math.round(w - 190 * s), bar = new St.Widget({width: full, height: Math.round(5 * s), style: `background-color: ${css(L.b)}; border-radius: ${3 * s}px; margin-top: ${6 * s}px;`});
            bar.add_child(new St.Widget({width: Math.round(full * Math.max(.03, Math.min(1, e.pct / 100))), height: Math.round(5 * s), style: `background-color: ${css(L.acc)}; border-radius: ${3 * s}px;`}));
            t.add_child(bar);
        }
        x.add_child(t);
        for (const r of [e.r].flat())
            r && x.add_child(r);
        const plain = `border-radius: ${24 * s}px; padding: ${7 * s}px ${10 * s}px; spacing: ${13 * s}px;`;
        e.f ? this._feel(x, plain, e) : x.style = plain;
        return x;
    }

    _lines(l, n = 1) {
        const w = Math.floor(this._w / n);
        for (let i = 0; i < l.length; i += n) {
            const r = new St.BoxLayout();
            for (const e of l.slice(i, i + n))
                r.add_child(this._line(e, w));
            this._all.add_child(r);
        }
    }

    // ---------- Alle Apps von A bis Z
    _every() {
        const W = this._where, l = [...(W === "srv" ? [] : this.A.l), ...(W === "pc" ? [] : (this.A.srv ?? []).map(a => this._far(a)))].sort((a, b) => a.n.localeCompare(b.n, "de")), by = new Map();
        this._head("Alle Apps", this.A.srv?.length ? [["", "Alle"], ["pc", "Laptop", "laptop"], ["srv", "Server", "server"]].map(([k, t, i]) => this._pill(t, i, () => {
            this._where = k;
            this._draw(true);
            this._view.vadjustment.value = 0;
        }, W === k, {h: 34})) : null, true);
        for (const a of l) {
            const c = a.n[0].normalize("NFD")[0].toUpperCase(), k = /[A-Z]/.test(c) ? c : "#";
            by.set(k, [...by.get(k) ?? [], a]);
        }
        for (const [k, v] of by) {
            this._all.add_child(this.text(k, 14, 700, this.L.acc, {style: `${this.font(14, 700, this.L.acc)} padding: ${6 * this.s}px ${14 * this.s}px 0;`}));
            this._lines(v.map(a => ({...this._as(a), s: a.srv ? a.s : a.t ?? ""})), this.full ? 3 : 2);
        }
    }

    // ---------- Suche
    _hits(q) {
        const s = this.s, words = q.split(/\s+/), fits = t => words.every(w => t.toLowerCase().includes(w)), rank = a => {
            const n = a.n.toLowerCase();
            return (n === q ? 0 : n.startsWith(q) ? 1 : n.split(/\s+/).some(w => w.startsWith(q)) ? 2 : n.includes(q) ? 3 : 4) + (a.srv ? .5 : 0);
        };
        const l = [...this.A.l, ...(this.A.srv ?? []).map(a => this._far(a))].filter(a => fits(`${a.n} ${a.srv ? "" : a.s}`)).sort((a, b) => rank(a) - rank(b) || a.n.localeCompare(b.n, "de")), sets = SET.filter(x => q.length > 1 && fits(`${x[0]} ${x[1]}`)).slice(0, 3), F = this.d.found?.q.toLowerCase() === q ? this.d.found : null;
        this._recent(1);
        const docs = this._docs.filter(x => fits(x.n)).slice(0, 3), files = (F?.files ?? []).filter(x => !docs.some(y => y.u === x.u)).slice(0, 6 - docs.length), [top, ...more] = l;
        if (top) {
            this._first = () => this._run(top, this._all);
            this._head("Bester Treffer");
            const b = new St.BoxLayout({width: this._w, reactive: true, style: `background-color: ${css(this.L.inn)}; border-radius: ${28 * s}px; padding: ${18 * s}px; spacing: ${18 * s}px;`}), t = new St.BoxLayout({vertical: true, y_align: C, x_expand: true, style: `spacing: ${3 * s}px;`});
            b.add_child(this._face(top, 72 * s));
            t.add_child(this.text(top.n, 20, 600));
            const sub = this.text(top.srv ? top.s : top.s || "App auf diesem Laptop", 13.5, 400, this.L.soft);
            sub.clutter_text.ellipsize = 3;
            t.add_child(sub);
            b.add_child(t);
            b.add_child(this._pill("Öffnen", "", () => this._first(), true));
            this._all.add_child(b);
        }
        if (more.length) {
            this._head("Weitere Apps");
            this._lines(more.slice(0, this.full ? 9 : 6).map(a => this._as(a)), this.full ? 3 : 2);
        }
        if (docs.length + files.length) {
            this._head("Dateien");
            this._lines([...docs.map(x => ({face: this._get(x.id), icon: "file-document-outline", t: x.n, s: `${x.by}, ${ago(x.t)}`, f: () => this._open(x.u)})), ...files.map(x => ({icon: x.dir ? "open-in-app" : "file-document-outline", t: x.n, s: x.d || "Persönlicher Ordner", f: () => this._open(x.u)}))], this.full ? 3 : 2);
        }
        if (sets.length) {
            this._head("Einstellungen");
            this._lines(sets.map(([t, , icon, to]) => ({icon, t, f: () => this._set(to)})), this.full ? 3 : 2);
        }
        if (F?.l.length) {
            this._head("Im Marktplatz");
            this._lines(F.l.map(x => this._ware(x)));
        }
        if (!this._all.get_n_children())
            this._all.add_child(this.text(q.length > 1 && !F ? "Suche …" : "Nichts gefunden", 15, 400, this.L.soft, {x_align: C, style: `${this.font(15, 400, this.L.soft)} padding: ${60 * s}px;`}));
        if (!this._first) {
            const f = [...docs, ...files][0];
            this._first = f ? () => this._open(f.u) : sets[0] ? () => this._set(sets[0][3]) : null;
        }
    }

    _set(to) {
        if (to[0] !== "_") {
            this.done(() => {
                this.d.page("act", {a: "go", go: "settings"});
                this.d.page("act", {a: "stab", v: to});
            });
            return;
        }
        this.done(() => {
            this.d.toggle(Schnell, this.d._stat);
            this.d._panel?.go(to);
        });
    }

    // ---------- Marktplatz in Kurzform: was lädt, welche Updates es gibt und ein paar Vorschläge
    _ware(x) {
        const busy = x.job === "run" || this._asked?.has(x.id), far = x.id.startsWith("srv:");
        return {face: {p: x.p, id: x.id, i: "store"}, t: x.n, s: `${x.q} · ${x.job === "bad" ? "Das hat nicht geklappt" : x.s}`, r: this._pill(busy ? "Lädt …" : far ? "Ansehen" : "Laden", busy ? "" : far ? "open-in-app" : "cloud-download", () => {
            if (busy)
                return;
            if (far)
                return this.done(() => this.d.page("act", {a: "mto", v: "srv"}));
            this._work({w: "store", id: x.id, on: true});
        })};
    }

    _work(d) {
        if (d.id)
            (this._asked ??= new Set()).add(d.id);
        this.d.tell({do: "work", key: d});
        this._draw(true);
    }

    _shop() {
        const S = this.d.shop;
        this._head("Marktplatz", this._pill("Ganzer Marktplatz", "open-in-new", () => this._page1("market"), false, {h: 34}), true);
        if (!S)
            return this._all.add_child(this.text("Einen Moment …", 15, 400, this.L.soft, {x_align: C}));
        for (const x of S.neu)
            if (x.job === "run" || x.job === "bad")
                this._asked?.delete(x.id);
        const run = S.job?.state === "run", up = [];
        if (run)
            up.push({icon: "update", t: "Updates werden installiert", s: `${S.job.text}, du kannst weiterarbeiten`, pct: S.job.pct, r: this.text(`${S.job.pct} %`, 14, 600)});
        else if (S.pc)
            up.push({icon: "update", t: S.pc === 1 ? "1 Update für den Laptop" : `${S.pc} Updates für den Laptop`, s: S.names, r: this._pill("Installieren", "", b => this._ask("Alle Updates installieren?", "Das läuft im Hintergrund. Schalte den Laptop dabei nicht aus.", "Installieren", () => this._work({w: "updates"}), b), true)});
        if (S.reboot)
            up.push({icon: "restart", t: "Neustart nötig", s: "Damit alle Updates wirken"});
        for (const x of S.srv.slice(0, 5))
            up.push({face: {p: x.p, id: x.id, i: "server", srv: true}, t: x.n, s: x.s, pct: x.busy ? x.pct ?? 8 : undefined, r: x.busy ? this.text("Läuft …", 14, 500, this.L.soft) : this._pill(x.big ? "Ansehen" : "Laden", "", () => {
                if (x.big)   // Home Assistant selbst startet dabei neu, das bestätigt man im Marktplatz
                    return this.done(() => this.d.page("act", {a: "mto", v: "srv"}));
                this.d.tell({do: "act", key: {a: "mupd", id: x.id}});
            })});
        if (S.srv.length > 5)
            up.push({icon: "server", t: `${S.srv.length - 5} weitere Updates auf dem Server`, f: () => this.done(() => this.d.page("act", {a: "mto", v: "srv"}))});
        this._head("Updates");
        this._lines(up.length ? up : [{icon: "check", t: "Alles aktuell"}]);
        if (S.neu.length) {
            this._head("Beliebte Programme");
            this._lines(S.neu.slice(0, this.full ? 8 : 5).map(x => this._ware(x)), this.full ? 2 : 1);
        }
    }

    // ---------- Kleine Flächen über dem Menü: Gruppe, Rechtsklick, Nachfrage. Sie wachsen aus dem, was man angeklickt hat
    _float(w, from, fill, {hold = false, round = 30, place} = {}) {
        const s = this.s, m = this.monitor, shield = new St.Widget({reactive: true, width: m.width, height: m.height}), b = new St.BoxLayout({vertical: true, reactive: true, width: Math.round(w)});
        b.style = `background-color: ${css(this.L.menu)}; border-radius: ${round * s}px; box-shadow: 0 ${14 * s}px ${44 * s}px rgba(0,0,0,.5); padding: ${(round > 26 ? 16 : 8) * s}px; spacing: ${4 * s}px;`;
        shield.add_child(b);
        shield.connect("button-press-event", () => {
            this.d._safe(() => this._unfloat());
            return Clutter.EVENT_STOP;
        });
        b.connect("button-press-event", () => Clutter.EVENT_STOP);
        this._root.add_child(shield);
        const f = {shield, b, hold};
        this._floats.push(f);
        global.focus_manager.add_group(b);
        fill(b, f);
        const deep = a => {
            a.ensure_style?.();
            a.get_children().forEach(deep);
        };
        deep(b);
        const h = Math.min(Math.ceil(b.get_preferred_height(w)[1]), m.height - 20 * s), [fx, fy] = from, pad = 10 * s;
        const [x, y] = place ? place(w, h) : [fx, fy];
        const X = Math.round(Math.max(pad, Math.min(m.width - w - pad, x))), Y = Math.round(Math.max(pad, Math.min(m.height - h - pad, y)));
        b.set({x: X, y: Y, height: h});
        b.set_pivot_point(Math.max(0, Math.min(1, (fx - X) / w)), Math.max(0, Math.min(1, (fy - Y) / h)));
        if (!this.L.still) {
            b.set({scale_x: .3, scale_y: .3, opacity: 0});
            b.ease({scale_x: 1, scale_y: 1, duration: 300, mode: Clutter.AnimationMode.EASE_OUT_EXPO});
            b.ease({opacity: 255, duration: 130});
        }
        return f;
    }

    _unfloat(now) {
        const f = this._floats.pop();
        if (!f)
            return;
        f.end?.();
        global.focus_manager.remove_group(f.b);
        f.shield.reactive = f.b.reactive = false;
        if (now || this.L.still)
            return f.shield.destroy();
        f.b.ease({scale_x: .5, scale_y: .5, opacity: 0, duration: 130, mode: Clutter.AnimationMode.EASE_IN_QUAD, onStopped: () => f.shield.destroy()});
        if (!this._floats.length && !this._gone)
            global.stage.set_key_focus(this._find.clutter_text);
    }

    _spot(a) {
        const m = this.monitor, [x, y] = a.get_transformed_position();
        return [x - m.x + a.width / 2, y - m.y + a.height / 2];
    }

    _choices(l, x, y) {
        const s = this.s, m = this.monitor;
        this._float(276 * s, [x - m.x, y - m.y], b => {
            for (const e of l.filter(Boolean)) {
                if (e === "-") {
                    b.add_child(new St.Widget({height: Math.max(1, Math.round(s)), style: `background-color: ${css(this.L.ink, .15)}; margin: ${3 * s}px ${12 * s}px;`}));
                    continue;
                }
                const [icon, t, f, c] = e, r = new St.BoxLayout({reactive: true, track_hover: true, can_focus: true, height: 42 * s, accessible_name: t});
                r.add_child(this.d.glyph(icon, 20, c ?? false));
                r.add_child(this.text(t, 14.5, 500, c ?? this.L.ink));
                this._feel(r, `border-radius: ${16 * s}px; padding: 0 ${12 * s}px; spacing: ${13 * s}px;`, {f: () => {
                    this._unfloat();
                    f();
                }});
                b.add_child(r);
            }
        }, {round: 24});
    }

    _ask(t, sub, yes, f, from, bad) {
        const s = this.s, w = 380 * s, m = this.monitor;
        this._float(w, this._spot(from?.get_stage?.() ? from : this._foot), b => {
            const a = this.text(t, 17, 600, this.L.ink, {style: `${this.font(17, 600)} padding: ${6 * s}px ${8 * s}px;`}), c = this.text(sub, 14, 400, this.L.soft, {style: `${this.font(14, 400, this.L.soft)} padding: 0 ${8 * s}px ${12 * s}px;`});
            for (const x of [a, c])
                x.clutter_text.set({line_wrap: true, ellipsize: 0});
            b.add_child(a);
            b.add_child(c);
            const r = new St.BoxLayout({style: `spacing: ${10 * s}px;`, x_align: Clutter.ActorAlign.END});
            r.add_child(this._pill("Abbrechen", "", () => this._unfloat()));
            const go = this._pill(yes, "", () => {
                this._unfloat();
                f();
            }, true);
            if (bad)
                go.style += " background-color: #e5686d;";
            r.add_child(go);
            b.add_child(r);
        }, {hold: true, place: (W, H) => [(m.width - W) / 2, this.full ? (m.height - H) / 2 : this.at().y + (this.at().h - H) / 2]});
    }

    // ---------- Gruppe: geht als kleine Tafel über ihrem Symbol auf
    _group(a, from, rename) {
        const s = this.s, n = Math.min(4, Math.max(3, a.l.length)), size = this.full ? 66 : 56, w = Math.round(n * (this.full ? 116 : 98) * s + 32 * s), spot = this._spot(from);
        this._float(w, spot, (b, f) => {
            const h = new St.BoxLayout({style: `spacing: ${8 * s}px; padding: ${2 * s}px ${6 * s}px ${6 * s}px;`});
            if (a.id === SRV) {
                h.add_child(this.text("Läuft auf dem Server", 16, 600, this.L.ink, {x_expand: true}));
                h.add_child(this._pill("Alle", "chevron-right", () => {
                    this._unfloat();
                    this._where = "srv";
                    this.go("all");
                }, false, {h: 34}));
            } else {
                const e = new St.Entry({text: a.n, can_focus: true, x_expand: true, style: `${this.font(16, 600)} background-color: ${rename ? css(this.L.inn) : "transparent"}; border: none; box-shadow: none; border-radius: ${17 * s}px; padding: ${6 * s}px ${10 * s}px; selection-background-color: ${css(this.L.acc)}; caret-color: ${css(this.L.ink)};`});
                f.end = () => {
                    const t = e.text.trim();
                    if (t && t !== a.n) {
                        this.pins = this.pins.map(x => x.k === a.ref.k ? {...x, n: t} : x);
                        this._draw(true);
                    }
                };
                e.clutter_text.connect("activate", () => this.d._safe(() => this._unfloat()));
                h.add_child(e);
                f.name = e;
            }
            b.add_child(h);
            const v = a.l.length > 16 ? new St.ScrollView({height: 4 * (size + 50) * s, hscrollbar_policy: St.PolicyType.NEVER, overlay_scrollbars: true}) : null, g = new St.BoxLayout({vertical: true});
            this._grid(a.l, n, g, w - 32 * s, size);
            if (v) {
                v.set_child ? v.set_child(g) : v.add_child(g);
                b.add_child(v);
            } else {
                b.add_child(g);
            }
        }, {hold: true, place: (W, H) => {
            const p = this.at(), e = 12 * s;   // bleibt im Menü, solange sie hineinpasst
            return [W < p.w - 2 * e ? Math.max(p.x + e, Math.min(p.x + p.w - W - e, spot[0] - W / 2)) : spot[0] - W / 2, spot[1] - H / 2];
        }});
        const e = this._floats.at(-1).name;
        if (rename && e) {
            global.stage.set_key_focus(e.clutter_text);
            e.clutter_text.set_selection(0, -1);
        }
    }

    _make(l, n = "Gruppe") {
        return {k: Date.now().toString(36), n, l};
    }

    // ---------- Rechtsklick
    _menu(a, x, y, from) {
        const P = this.pins, red = [255, 125, 118], id = a.id;
        if (a.l)
            return this._choices([["open-in-app", "Öffnen", () => this._group(a, from)], id !== SRV && ["pencil", "Umbenennen", () => this._group(a, from, true)], "-", id === SRV ? ["pin-off", "Nicht mehr anheften", () => this.pin(SRV, false)] : ["folder-remove", "Gruppe auflösen", () => {
                this.pins = P.flatMap(p => p.k === a.ref.k ? p.l : [p]);
                this._draw(true);
            }]], x, y);
        const on = this._pinned(id), G = P.filter(p => p.l && !p.l.includes(id)), mine = P.find(p => p.l?.includes(id)), app = a.srv || a.act ? null : Shell.AppSystem.get_default().lookup_app(id), open = app?.state === Shell.AppState.RUNNING, file = app?.get_app_info()?.get_filename() ?? "", dock = !a.srv && !a.act, docked = this.A.pins.includes(id);
        const redraw = () => {
            while (this._floats.length)
                this._unfloat(true);
            this._draw(true);
        };
        this._choices([
            ["open-in-app", open ? "Neues Fenster" : "Öffnen", () => this._run(a, from)],
            open && ["close", "Beenden", () => app.request_quit()],
            "-",
            on ? ["pin-off", "Nicht mehr anheften", () => {
                redraw();
                this.pin(id, false);
            }] : ["pin", "Anheften", () => this.pin(id, true)],
            dock && (docked ? ["dock-bottom", "Aus der Leiste nehmen", () => this.d.tell({do: "pin", key: id, on: false})] : ["dock-bottom", "In die Leiste legen", () => this.d.tell({do: "pin", key: id, on: true})]),
            ...G.slice(0, 4).map(g => ["folder-plus", `In „${g.n}“ legen`, () => {
                this.pins = this._without(id).map(p => p.k === g.k ? {...p, l: [...p.l, id]} : p);
                redraw();
            }]),
            mine && ["folder-remove", "Aus der Gruppe nehmen", () => {
                const l = this._without(id), at = l.findIndex(p => p.k === mine.k);
                l.splice(at + 1, 0, id);
                this.pins = l;
                redraw();
            }],
            a.srv && "-",
            a.srv && a.on && ["restart", "Neu starten", () => this._work({w: "srv", id, verb: "restart"})],
            a.srv && (a.on ? ["stop", "Anhalten", () => this._ask(`${a.n} anhalten?`, "Bis zum nächsten Start ist die App für alle Geräte nicht erreichbar.", "Anhalten", () => this._work({w: "srv", id, verb: "stop"}), from, true)] : ["play", "Starten", () => this._work({w: "srv", id, verb: "start"})]),
            file.includes("/flatpak/") && "-",
            file.includes("/flatpak/") && ["delete", "Entfernen", () => this._ask(`${a.n} entfernen?`, "Deine eigenen Dateien bleiben erhalten.", "Entfernen", () => this._work({w: "store", id: id.replace(/\.desktop$/, ""), on: false}), from, true), red]
        ], x, y);
    }

    // ---------- Ziehen: umsortieren, auf ein anderes Symbol legen ergibt eine Gruppe, in die Leiste legen heftet dort an
    _letGo() {
        const d = this._drag;
        this._drag = null;
        d?.grab?.dismiss();
        d?.ghost?.destroy();
        d?.mark?.destroy();
        d?.ring?.destroy();
        if (d?.ghost && d.w.get_stage())
            d.w.opacity = 255;
    }

    _pull(x, y) {
        const d = this._drag, s = this.s, m = this.monitor, X = x - m.x, Y = y - m.y;
        if (!d.ghost) {
            if (Math.hypot(x - d.x, y - d.y) < 10 * s)
                return;
            d.size = Math.round(Math.max(44 * s, Math.min(this._live ?? 58 * s, 78 * s)));
            d.ghost = this._face(d.a, d.size);
            d.ghost.opacity = 230;
            d.mark = new St.Widget({visible: false, width: Math.round(4 * s), style: `background-color: ${css(this.L.acc)}; border-radius: ${2 * s}px;`});
            d.ring = new St.Widget({visible: false, style: `border: ${Math.max(2, Math.round(3 * s))}px solid ${css(this.L.acc)}; border-radius: 999px;`});
            for (const a of [d.mark, d.ring, d.ghost])
                this._root.add_child(a);
            d.w.opacity = 90;
        }
        const f = this._floats.at(-1);
        if (f && !f.away) {   // aus einer Gruppe herausziehen: Sie macht Platz, sobald man sie verlässt
            const b = f.b;
            if (X > b.x && X < b.x + b.width && Y > b.y && Y < b.y + b.height)
                return d.ghost.set_position(X - d.size / 2, Y - d.size / 2);
            f.away = true;
            f.b.ease({opacity: 0, duration: 140});
        }
        d.ghost.set_position(X - d.size / 2, Y - d.size / 2);
        d.to = null;
        d.mark.visible = d.ring.visible = false;
        if (this.d._inside(x, y)) {
            if (!d.a.l && !d.a.srv && !d.a.act)
                d.to = {dock: true};
            d.ghost.opacity = d.to ? 255 : 120;
            return;
        }
        d.ghost.opacity = 230;
        if (!this._cells.length)
            return;
        const l = this._cells.map(c => {
            const [cx, cy] = c.c.get_transformed_position();
            return {...c, cx: cx - m.x, cy: cy - m.y, w: c.c.width, h: c.c.height};
        }), row = l.filter(c => Y > c.cy - 8 * s && Y < c.cy + c.h + 8 * s);
        const c = row.sort((a, b) => Math.abs(a.cx + a.w / 2 - X) - Math.abs(b.cx + b.w / 2 - X))[0];
        if (!c || Math.abs(c.cx + c.w / 2 - X) > c.w * 1.6)
            return;
        const off = X - c.cx - c.w / 2;
        if (Math.abs(off) < c.w * .24 && c.a.id !== d.a.id && !d.a.l && c.a.id !== SRV) {
            const z = this._live + 14 * s;
            d.to = {into: c.a};
            d.ring.set({visible: true, width: z, height: z, x: c.cx + (c.w - z) / 2, y: c.cy + 9 * s - 7 * s});
        } else {
            d.to = {by: c.a, after: off > 0};
            d.mark.set({visible: true, x: Math.round(c.cx + (off > 0 ? c.w : 0) - 2 * s), y: Math.round(c.cy + 12 * s), height: Math.round(this._live)});
        }
    }

    _drop() {
        const {a, to} = this._drag, key = x => x.ref ? x.ref.k ?? x.ref : x.id, same = (p, x) => (p.k ?? p) === key(x), id = a.id;
        this._letGo();
        while (this._floats.length)
            this._unfloat(true);
        if (to?.dock)
            this.d.tell({do: "pin", key: id, on: true});
        else if (to?.into) {
            const l = this._without(id), i = l.findIndex(p => same(p, to.into));
            if (i >= 0) {
                l[i] = l[i].l ? {...l[i], l: [...l[i].l, id]} : this._make([l[i], id]);
                this.pins = l;
            }
        } else if (to?.by && to.by.id !== id) {
            const me = a.ref ?? id, l = a.ref ? this.pins.filter(p => !same(p, a)) : this._without(id), i = l.findIndex(p => same(p, to.by));
            l.splice(i < 0 ? l.length : i + (to.after ? 1 : 0), 0, me);
            this.pins = l;
        }
        this._draw(true);
    }
}
