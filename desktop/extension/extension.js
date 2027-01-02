// Macht die Startseite zum Schreibtisch: Sie liegt immer ganz unten und füllt den Bildschirm. Unten bleibt Platz für ihre Leiste.
import Clutter from "gi://Clutter";
import Gio from "gi://Gio";
import GLib from "gi://GLib";
import GObject from "gi://GObject";
import Meta from "gi://Meta";
import Shell from "gi://Shell";
import St from "gi://St";
import * as Keyboard from "resource:///org/gnome/shell/ui/status/keyboard.js";
import * as LoginManager from "resource:///org/gnome/shell/misc/loginManager.js";
import * as Background from "resource:///org/gnome/shell/ui/background.js";
import * as Main from "resource:///org/gnome/shell/ui/main.js";
import {Extension} from "resource:///org/gnome/shell/extensions/extension.js";
import {Aufnahme} from "./aufnahme.js";
import {belongs} from "./avatar.js";
import {belongs as quad} from "./quadcast.js";
import {Fenster} from "./fenster.js";
import {Bilder, istBild} from "./bild.js";
import {behind, forget, scenery} from "./glas.js";
import {Schreibtisch, Suche} from "./schreibtisch.js";
import {Leiste} from "./leiste.js";

const START = "raidpool-start", BAR = 116, STORE = GLib.build_filenamev([GLib.get_user_cache_dir(), "raidpool-os", "leiste.json"]);
// Programme, die ganz ohne Startseite laufen. Ihr Fenster ist ebenso rund und durchsichtig
const NATIV = {"raidpool-dateien": {key: "files", nativ: true}, "raidpool-dokumente": {key: "dokumente", nativ: true}, "raidpool-wahl": {key: "wahl", nativ: true},
    "raidpool-fotos": {key: "photos", nativ: true}, "raidpool-medien": {key: "media", nativ: true},
    "raidpool-markt": {key: "market", nativ: true}, "raidpool-maschinen": {key: "machines", nativ: true}, "raidpool-einstellungen": {key: "settings", nativ: true}, "raidpool-youtube": {key: "youtube", nativ: true},
    "raidpool-kalender": {key: "cal", nativ: true}, "raidpool-mail": {key: "mail", nativ: true}, "raidpool-papiere": {key: "office", nativ: true},
    "raidpool-speicher": {key: "storage", nativ: true}, "raidpool-auslastung": {key: "load", nativ: true}, "raidpool-sicherung": {key: "backup", nativ: true}};
const IFACE = `<node><interface name="org.raidpool.Shell">
<method name="List"><arg type="s" direction="out"/></method>
<method name="Activate"><arg type="t" direction="in"/></method>
<method name="Minimize"><arg type="t" direction="in"/></method>
<method name="Close"><arg type="t" direction="in"/></method>
<method name="Home"/>
<method name="Ready"/>
<method name="Photo"/>
<method name="Film"/>
<method name="Keys"><arg type="u" direction="out"/></method>
<method name="Look"><arg type="b" direction="out"/></method>
<method name="Do"><arg type="s" direction="in"/></method>
<method name="Open"><arg type="s" direction="in"/></method>
<signal name="Changed"/>
<signal name="Say"><arg type="s"/></signal>
</interface></node>`;

export default class RaidpoolShell extends Extension {
    enable() {
        this._ids = [];
        this._own ??= new Map();
        this._start = null;
        this._wait = 0;
        this._tries = 0;
        // Beim Sperren des Bildschirms schaltet GNOME Erweiterungen ab und danach wieder ein. Die Startseite läuft dabei weiter und merkt nichts davon.
        // Was vorher galt, wird darum hier aufgehoben und beim Einschalten wieder eingesetzt
        const keep = this._keep;
        this._keep = null;
        this._ready = this._klar = !!keep?.ready;
        this._calm = 0;
        this._late = 0;
        // Die obere Leiste verschwindet ganz, auch der Platz, den sie freihält
        Main.layoutManager.removeChrome(Main.layoutManager.panelBox);
        Main.layoutManager.addChrome(Main.layoutManager.panelBox, {affectsStruts: false, trackFullscreen: false});
        Main.layoutManager.panelBox.hide();
        // Unsichtbarer Streifen: maximierte Fenster enden darüber
        this._bar = new St.Widget({reactive: false, opacity: 0});
        Main.layoutManager.addChrome(this._bar, {affectsStruts: true, affectsInputRegion: false, trackFullscreen: true});
        this._on(Main.layoutManager, "monitors-changed", () => {
            this._tries = 0;
            this._place();
            this._dock?._safe(() => this._dock.place());
            this._later();
            this._outer();
        });
        this._outer();
        this._on(global.display, "window-created", (_d, w) => this._adopt(w));
        this._on(global.display, "notify::focus-window", () => this._changed());
        this._on(global.window_manager, "destroy", () => this._changed());
        this._on(global.window_manager, "minimize", () => this._changed());
        scenery.desk = () => {
            const a = this._klar || this._ready && !this._start ? this.actor() : null, [x, y] = a?.get_transformed_position() ?? [];   // solange sie verborgen ist, zeigt Glas den Hintergrund
            return a && Number.isFinite(x) ? {a, x, y} : null;
        };
        scenery.hit = (x, y, w, h) => global.get_window_actors().some(a => {
            const q = a.meta_window;
            if (!a.visible || !q || q === this._start || q.minimized)
                return false;
            const b = q.get_frame_rect();
            return b.x < x + w && b.x + b.width > x && b.y < y + h && b.y + b.height > y;
        });
        scenery.busy = false;
        for (const s of ["minimize", "unminimize", "map", "destroy"])
            this._on(global.window_manager, s, () => this._stir());
        this._on(global.display, "restacked", () => behind());
        this._on(global.display, "in-fullscreen-changed", () => this._direct());
        this._direct();
        this._watch();
        this._wins = new Fenster(this);
        if (keep)
            this._wins.recall(keep.wins);
        this._shots = new Aufnahme();
        try {
            this._dock = new Leiste(this);
        } catch (e) {   // dann bleibt die Leiste der Startseite
            logError(e, "Leiste");
            this._dock = null;
        }
        this._tischAn();
        this.bilder = new Bilder(this);
        for (const a of global.get_window_actors())
            this._adopt(a.meta_window);
        this._bus = Gio.DBusExportedObject.wrapJSObject(IFACE, this);
        this._bus.export(Gio.DBus.session, "/org/raidpool/Shell");
        this._name = Gio.bus_own_name(Gio.BusType.SESSION, "org.raidpool.Shell", Gio.BusNameOwnerFlags.NONE, null, null, null);
        if (Main.layoutManager._startingUp)
            this._on(Main.layoutManager, "startup-complete", () => Main.overview.hide());
        // Schaltet eine andere Erweiterung (Leisten von Zorin und Ubuntu) beim Start die Übersicht ab, beginnt GNOME unsichtbar und verkleinert und
        // blendet dann ein. Dieses Einblenden entfällt hier, also muss die Oberfläche auf jeden Fall wieder sichtbar werden
        const E = this, show = () => {
            const u = Main.layoutManager.uiGroup;
            u.remove_all_transitions();
            u.set_scale(1, 1);
            u.opacity = 255;
        };
        this._seen = show;
        if (Main.layoutManager._startingUp)
            this._on(Main.layoutManager, "startup-complete", show);
        else
            show();
        if (Main.layoutManager._startingUp)   // GNOME zeigt sonst zuerst seine Übersicht, darin steht das Hintergrundbild kurz verkleinert da
            Main.layoutManager._startupAnimationSession = function () {
                delete this._startupAnimationSession;
                show();
                try {
                    E._weich(St.Settings.get().enable_animations);
                } catch (e) {   // nur Zierde, der Start darf daran nicht hängen bleiben
                    logError(e, "Übergang");
                }
                this._startupAnimationComplete();
            };
        if (!keep)
            this._keys();
        if (!keep && !this._last)
            this._recall();
        this._on(global.display, "gl-video-memory-purged", () => this._woke());
        this._on(LoginManager.getLoginManager(), "prepare-for-sleep", (_m, down) => down || this._woke());
        this._place();
        if (keep) {
            if (this._last)
                this._feed({...this._last, pics: this._pics});
            if (this._apps)
                this._feed({apps: this._apps});
            this._wins.run({cut: keep.wins.cut}, () => null);
            let n = 0;   // und die Startseite schickt alles noch einmal frisch, sobald sie wieder zuhört
            this._back = GLib.timeout_add(GLib.PRIORITY_DEFAULT, 700, () => {
                this._feed({hello: 1});
                this._changed();
                if (++n < 2)
                    return GLib.SOURCE_CONTINUE;
                this._back = 0;
                return GLib.SOURCE_REMOVE;
            });
        }
    }

    // Stehen mehrere Tastaturen in der Liste, nimmt GNOME die zuletzt benutzte. Beim Anmelden gilt die eingerichtete
    _keys() {
        try {
            const [, b] = GLib.file_get_contents("/etc/default/keyboard"), want = /^XKBLAYOUT="?([a-z]{2,3})/m.exec(new TextDecoder().decode(b))?.[1];
            const m = Keyboard.getInputSourceManager(), set = () => {
                const s = Object.values(m.inputSources).find(x => x.type === "xkb" && x.id.split("+")[0] === want);
                if (s && m.currentSource !== s)
                    s.activate(false);
            };
            // GNOME lädt die Liste erst, wenn es seine Sprachanzeige in der oberen Leiste aufbaut. Die gibt es hier nicht, ohne diesen Aufruf bliebe es bei Englisch
            if (!m.currentSource)
                m.reload();
            if (!want)
                return;
            set();
            const id = m.connect("sources-changed", set);   // die Liste füllt sich erst kurz nach dem Start
            this._ids.push([m, id]);
            this._first = GLib.timeout_add_seconds(GLib.PRIORITY_DEFAULT, 20, () => {   // danach entscheidet nur noch der Benutzer
                this._first = 0;
                this._ids = this._ids.filter(([o, i]) => o !== m || i !== id);
                m.disconnect(id);
                return GLib.SOURCE_REMOVE;
            });
        } catch (e) {
            logError(e, "Tastatur");
        }
    }

    // Während ein Fenster wächst oder ins Dock gleitet, soll es durch das Glas zu sehen sein. Danach reicht wieder das gespeicherte Bild
    _stir() {
        scenery.busy = true;
        behind();
        if (this._rest)
            GLib.source_remove(this._rest);
        this._rest = GLib.timeout_add(GLib.PRIORITY_DEFAULT, 650, () => {
            this._rest = 0;
            scenery.busy = false;
            behind();
            return GLib.SOURCE_REMOVE;
        });
    }

    // Ein angeschlossener Monitor hat Vorrang vor dem eingebauten Bildschirm: Dort stehen Leiste und Startseite. Geprüft wird nur, wenn sich
    // die angeschlossenen oder eingeschalteten Bildschirme ändern, wer es danach in den Einstellungen anders wählt, behält das
    _outer() {
        const to = ["org.gnome.Mutter.DisplayConfig", "/org/gnome/Mutter/DisplayConfig", "org.gnome.Mutter.DisplayConfig"], ask = (m, a, f) => Gio.DBus.session.call(...to, m, a, null, Gio.DBusCallFlags.NONE, 5000, null, (c, r) => {
            try {
                f?.(c.call_finish(r).recursiveUnpack());
            } catch (e) {
                logError(e, "Bildschirme");
            }
        });
        if (Main.sessionMode.isLocked)
            return;
        ask("GetCurrentState", null, ([serial, mons, logical]) => {
            const names = [...mons.map(m => m[0][0]).sort(), "an", ...logical.flatMap(l => l[5].map(c => c[0])).sort()].join(" ");
            if (names === this._plugged)
                return;
            this._plugged = names;
            const inner = new Set(mons.filter(m => m[2]["is-builtin"] || m[0][0] === this._pretend).map(m => m[0][0])), now = logical.find(l => l[4]);
            const outer = logical.filter(l => l[5].some(x => !inner.has(x[0]))), mode = c => mons.find(m => m[0][0] === c)?.[1].find(x => x[6]["is-current"])?.[0];
            if (!now || !outer.length || now[5].some(x => !inner.has(x[0])))
                return;
            const big = outer.sort((a, b) => (this._area(b, mons) - this._area(a, mons)))[0];
            const l = logical.map(x => [x[0], x[1], x[2], x[3], x === big, x[5].map(c => [c[0], mode(c[0]), {}])]);
            if (l.every(x => x[5].every(c => c[1])))
                ask("ApplyMonitorsConfig", new GLib.Variant("(uua(iiduba(ssa{sv}))a{sv})", [serial, 1, l, {}]));
        });
    }

    _area(l, mons) {
        const m = mons.find(x => x[0][0] === l[5][0][0])?.[1].find(x => x[6]["is-current"]);
        return m ? m[1] * m[2] : 0;
    }

    // Die Startseite ist so groß wie der Bildschirm. Liegt sonst kein Fenster darüber, reicht GNOME sie am Zusammensetzen vorbei direkt an die
    // Grafikkarte, und die Leiste darüber fehlt oder alles bleibt schwarz. Erlaubt ist das nur für Vollbild, etwa bei Filmen
    _direct(end) {
        const d = global.display, full = end || d.get_monitor_in_fullscreen(Math.max(0, d.get_primary_monitor()));
        if (!full === !!this._held)
            return;
        this._held = !full;
        this._held ? Meta.disable_unredirect_for_display(d) : Meta.enable_unredirect_for_display(d);
    }

    // Kurzes Protokoll der ersten Minuten, damit sich ein dunkler Bildschirm erklären lässt. Es bleibt auf dem Gerät und enthält keine Fenstertitel
    _watch() {
        let n = 0, was = "";
        const line = () => {
            const L = Main.layoutManager, a = this._start?.get_compositor_private(), r = o => o ? [o.x, o.y, o.width, o.height].join(" ") : "-";
            return JSON.stringify({schirme: L.monitors.map(r), haupt: L.primaryIndex, start: r(this._start?.get_frame_rect()), sichtbar: a ? [a.visible, a.opacity, a.mapped] : null, fertig: !!this._ready, leiste: this._dock ? [this._dock._root.visible, this._dock._root.opacity] : null,
                vollbild: L.monitors.map((_m, i) => global.display.get_monitor_in_fullscreen(i)), gruppe: [L.uiGroup.visible, L.uiGroup.opacity], anlauf: !!L._startingUp, art: Main.sessionMode.currentMode, fenster: global.get_window_actors().map(x => `${x.meta_window.get_wm_class() ?? "?"} ${x.visible ? r(x.meta_window.get_frame_rect()) : "aus"}`)});
        };
        this._note = GLib.timeout_add(GLib.PRIORITY_DEFAULT, 2000, () => {
            try {
                if (!Main.layoutManager._startingUp && Main.layoutManager.uiGroup.opacity < 255 && !Main.layoutManager.uiGroup.get_transition("opacity"))
                    this._seen();   // zur Sicherheit: nie im Dunkeln stehen lassen
                const t = line();
                if (t !== was)
                    console.log(`RAIDPool Anzeige: ${t}`);
                was = t;
            } catch (e) {
                logError(e, "Anzeige");
            }
            if (++n < 60)
                return GLib.SOURCE_CONTINUE;
            this._note = 0;
            return GLib.SOURCE_REMOVE;
        });
    }

    // Die Leiste steht beim Anmelden sofort da, auch bevor die Startseite läuft oder falls sie gar nicht startet
    _recall() {
        try {
            const d = JSON.parse(new TextDecoder().decode(GLib.file_get_contents(STORE)[1]));
            if (d.v !== 1 || !d.l?.length)
                return;
            const {apps, desk, ...rest} = d;
            this._early = true;
            this._feed(rest, true);
            if (desk)
                this._feed({desk}, true);
            if (apps)
                this._feed({apps}, true);
        } catch {   // beim allerersten Mal gibt es noch nichts
        }
    }

    _store() {
        if (this._save || !this._last)
            return;
        this._save = GLib.timeout_add_seconds(GLib.PRIORITY_LOW, 5, () => {
            this._save = 0;
            try {
                const d = this._last, a = this._apps, want = new Set([d.dots, ...d.l.map(e => e.p), ...Object.values(d.glyphs ?? {}), ...a?.l?.map(e => e.p) ?? []]);
                if (d.hide)
                    return GLib.SOURCE_REMOVE;
                const t = JSON.stringify({v: 1, ...d, l: d.l.filter(e => !e.gap && !e.nur && (e.hr || e.p)).map(e => e.hr ? e : {...e, n: "", act: 0, open: 0}), extra: {}, apps: a, desk: this._desk && {...this._desk, weg: 0, chips: []}, pics: Object.fromEntries(Object.entries(this._pics).filter(([k]) => want.has(k)))});
                if (t === this._stored)
                    return GLib.SOURCE_REMOVE;
                this._stored = t;
                GLib.mkdir_with_parents(GLib.path_get_dirname(STORE), 0o700);
                Gio.File.new_for_path(STORE).replace_contents_bytes_async(new GLib.Bytes(new TextEncoder().encode(t)), null, false, Gio.FileCreateFlags.PRIVATE, null, (f, q) => {
                    try {
                        f.replace_contents_finish(q);
                    } catch (e) {
                        logError(e, "Leiste merken");
                    }
                });
            } catch (e) {
                logError(e, "Leiste merken");
            }
            return GLib.SOURCE_REMOVE;
        });
    }

    // Was die Startseite zuletzt geschickt hat, reicht für eine neue Leiste, auch wenn die Startseite selbst gerade nicht antwortet
    _feed(d, old) {
        Object.assign(this._pics ??= {}, d.pics);
        if (d.apps)
            this._apps = d.apps;
        if (d.l) {
            const {pics: _p, apps: _a, ...rest} = d;
            this._last = {...rest, k: d.k ?? this._wins?.scale ?? 1};
        }
        if (d.desk?.an)
            this._desk = d.desk;
        this._dock?.take(d, old ? d.k : this._wins?.scale ?? 1);
        if (!old && (d.l || d.apps || d.desk?.an))
            this._store();
    }

    // Nach dem Ruhezustand kann der Speicher der Grafikkarte leer sein. GNOME erneuert dann nur seine eigenen Bilder, unsere Symbole blieben weg
    _fresh() {
        forget();
        if (this._last)
            this._feed({...this._last, pics: this._pics});
        this._feed({hello: 1});
        this.repane();
        global.stage.queue_redraw();
    }

    _woke() {
        if (this._up)
            GLib.source_remove(this._up);
        let n = 0;
        this._up = GLib.timeout_add(GLib.PRIORITY_DEFAULT, 1200, () => {   // einmal gleich und noch einmal, wenn alles zur Ruhe gekommen ist
            this._fresh();
            if (++n < 4)
                return GLib.SOURCE_CONTINUE;
            this._up = 0;
            return GLib.SOURCE_REMOVE;
        });
    }

    // Etwas ist schiefgegangen, etwa beim Aufwachen des Bildschirms: Leiste neu aufbauen. Klappt das mehrmals nicht, übernimmt die der Startseite
    dockGone() {
        const d = this._dock, now = GLib.get_monotonic_time();
        this._dock = null;
        this._falls = (this._falls ?? []).filter(t => now - t < 60e6);
        this._falls.push(now);
        if (this._falls.length < 4 && !this._again) {
            this._again = GLib.timeout_add(GLib.PRIORITY_DEFAULT, 700, () => {
                this._again = 0;
                try {
                    this._dock = new Leiste(this);
                    if (this._last) {
                        this._dock.take({...this._last, pics: this._pics}, this._wins?.scale ?? 1);
                        if (this._apps)
                            this._dock?.take({apps: this._apps});
                        this.ready && this._dock?.show();
                    }
                } catch (e) {
                    logError(e, "Leiste neu");
                    this.dockGone();
                }
                return GLib.SOURCE_REMOVE;
            });
        }
        try {
            d?.destroy();
        } catch (e) {
            logError(e, "Leiste");
        }
        if (!this._again)
            this.tell({k: "dock", do: "gone"});
    }

    // ---------- Uhr, Suche und Hinweise auf dem Schreibtisch
    _tischAn() {
        this.tisch = null;
        if (this._tischFalls >= 2)
            return;
        try {
            this.tisch = new Schreibtisch(this);
            if (this._desk)
                this.tisch.nimm(this._desk, n => this._dock?.picture(n));
        } catch (e) {
            logError(e, "Schreibtisch");
            this.tischWeg();
        }
    }

    /** Ein Fehler beim Zeichnen: Dann zeigt die Startseite wieder ihre eigene Uhr und Suche, es fehlt also nie etwas. */
    tischWeg() {
        const t = this.tisch;
        this.tisch = null;
        this._tischFalls = (this._tischFalls ?? 0) + 1;
        this.tell({k: "dock", do: "tisch", tisch: 0});
        try {
            t?.destroy();
        } catch (e) {
            logError(e, "Schreibtisch");
        }
    }

    sucheAuf(von) {
        if (!this._dock?.look || !this.tisch)
            return;
        const da = this.tisch.da;   // sonst liegen Fenster darüber, dann erscheint die Suche frei schwebend
        this._dock.toggle(Suche, da ? von ?? this.tisch._feld : null);
        if (da && this._dock._panel instanceof Suche)
            this.tisch.offen(true);
    }

    sucheZu() {
        this.tisch?.offen(false);
    }

    get suchtext() {
        return this._desk?.hint;
    }

    get massstab() {
        return this._dock?.scale ?? this._wins?.scale ?? 1;
    }

    glyph(n, g) {
        return this._dock?.look ? this._dock.glyph(n, g) : null;
    }

    startActor() {
        return this._start?.get_compositor_private() ?? null;
    }

    get ready() {
        return this._ready || this._early;
    }

    /** Auftrag an die Startseite. Läuft sie noch nicht, bekommt sie ihn, sobald sie da ist. */
    wish(d) {
        this._ready ? this.tell(d) : this._wish = d;
    }

    /** Platz des Symbols in der Leiste, dorthin legen sich Fenster ab. */
    spot(w) {
        return this._dock?.spot(this.own(w)?.key, this._programm(w, Shell.WindowTracker.get_default())?.get_id());
    }

    repane() {
        this._wins?.panes();
    }

    get look() {
        return this._dock?.look;
    }

    focusStart() {
        this._start?.activate(global.get_current_time());
    }

    /** Eigenes Programm der Startseite in einem echten Fenster? Der Weg im Bus gehört fest zu einem Fenster. */
    own(w) {
        return this._own.get(w.get_gtk_window_object_path()) ?? NATIV[w.get_wm_class()];
    }

    windows() {
        const f = global.display.focus_window;
        return this._windows().map(({w, app}) => ({w, app: app?.get_id() ?? "", active: w === f, min: w.minimized}));
    }

    disable() {
        if (this._again)
            GLib.source_remove(this._again);
        this._again = 0;
        if (this._first)
            GLib.source_remove(this._first);
        this._first = 0;
        if (this._up)
            GLib.source_remove(this._up);
        this._up = 0;
        if (this._back)
            GLib.source_remove(this._back);
        this._back = 0;
        for (const n of ["_rest", "_save"]) {
            if (this[n])
                GLib.source_remove(this[n]);
            this[n] = 0;
        }
        scenery.busy = false;
        scenery.desk = () => null;
        scenery.hit = () => true;
        this._keep = {ready: this._ready, wins: this._wins.keep()};
        // Jeder Schritt für sich: Bleibt beim Sperren etwas halb abgebaut zurück, schaltet GNOME die Oberfläche danach nicht mehr ein und der Bildschirm bleibt dunkel
        const sure = (what, f) => {
            try {
                f();
            } catch (e) {
                logError(e, what);
            }
        };
        if (this._note)
            GLib.source_remove(this._note);
        this._note = 0;
        sure("Direktausgabe", () => this._direct(true));
        sure("Bilder", () => this.bilder?.destroy());
        this.bilder = null;
        sure("Schreibtisch", () => this.tisch?.destroy());
        this.tisch = null;
        sure("Leiste", () => this._dock?.destroy());
        this._dock = null;
        sure("Fenster", () => this._wins.destroy());
        sure("Aufnahme", () => this._shots.destroy());
        this._shots = null;
        this._wins = null;
        if (this._soon)
            GLib.source_remove(this._soon);
        this._soon = 0;
        if (this._wait)
            GLib.source_remove(this._wait);
        this._wait = 0;
        if (this._late)
            GLib.source_remove(this._late);
        this._late = 0;
        const a = this._start?.get_compositor_private();
        if (a)
            a.opacity = 255;
        for (const [o, id] of this._ids)
            sure("Signale", () => GObject.signal_handler_disconnect(o, id));
        this._ids = [];
        Gio.bus_unown_name(this._name);
        this._bus.unexport();
        this._bus = null;
        Main.layoutManager.removeChrome(this._bar);
        this._bar.destroy();
        this._bar = null;
        this._start = null;
        Main.layoutManager.removeChrome(Main.layoutManager.panelBox);
        Main.layoutManager.addChrome(Main.layoutManager.panelBox, {affectsStruts: true, trackFullscreen: true});
        Main.layoutManager.panelBox.show();
    }

    _on(o, s, f) {
        this._ids.push([o, o.connect(s, f)]);
    }

    _changed() {
        this._bus?.emit_signal("Changed", null);
        if (this._soon)
            return;
        this._soon = GLib.timeout_add(GLib.PRIORITY_DEFAULT, 30, () => {
            this._soon = 0;
            this.tell({k: "list", list: this._list()});
            this._dock?.mark();
            behind();
            return GLib.SOURCE_REMOVE;
        });
    }

    changed() {
        this._changed();
    }

    // Nachricht an die Startseite, ihr Fenster hört auf dem Bus mit
    tell(d) {
        this._bus?.emit_signal("Say", new GLib.Variant("(s)", [JSON.stringify(d)]));
    }

    // Bild der Startseite, aus dem die Ecken der Programmfenster genommen werden
    actor() {
        return this._start?.get_compositor_private()?.get_first_child();
    }

    frame() {
        return this._start?.get_frame_rect();
    }

    // Ein eigenes Programm will einen Bereich der Startseite zeigen
    /** Gedrückte Umschalttasten. Während etwas gezogen wird, erfährt ein Programm sie sonst nicht. 1 Umschalt, 2 Strg, 4 Alt. */
    Keys() {
        const m = global.get_pointer()[2];
        return (m & Clutter.ModifierType.SHIFT_MASK ? 1 : 0) | (m & Clutter.ModifierType.CONTROL_MASK ? 2 : 0) | (m & Clutter.ModifierType.MOD1_MASK ? 4 : 0);
    }

    Open(s) {
        const d = JSON.parse(s);
        this.tell({k: "dock", do: "open", key: String(d.key), arg: d.arg});
    }

    Do(s) {
        const d = JSON.parse(s);
        if (d.bild) {
            try {
                this.bilder?.lage(d.bild);
                this.repane();
            } catch (e) {
                logError(e, "Bilder");
            }
            return;
        }
        if (d.own)
            this._own.set(d.own.path, {key: d.own.key, id: d.own.id, r: d.own.r});
        this._wins?.run(d, id => id ? this._find(id) : null);
        if (d.dock)
            this._feed(d.dock);
        if (d.hello)
            this._changed();
    }

    /** Der Anmeldebildschirm zeigt dasselbe Bild verschwommen. Von dort wird es hier in Ruhe scharf, statt zu springen. */
    _weich(an) {
        if (!an)
            return;
        const [width, height] = [global.stage.width, global.stage.height], l = new Clutter.Actor({reactive: false, clip_to_allocation: true, width, height}), b = new Clutter.Actor({width, height, clip_to_allocation: true});
        const bg = new Meta.BackgroundGroup(), viele = Main.layoutManager.monitors.map((_m, monitorIndex) => new Background.BackgroundManager({container: bg, monitorIndex}));
        b.add_child(bg);
        b.add_effect(new Shell.BlurEffect({mode: Shell.BlurMode.ACTOR, radius: 90, brightness: 1}));
        l.add_child(b);
        Main.layoutManager.uiGroup.insert_child_above(l, global.window_group);
        l.ease({opacity: 0, delay: 150, duration: 900, mode: Clutter.AnimationMode.EASE_IN_OUT_QUAD, onStopped: () => {
            viele.forEach(x => x.destroy());
            l.destroy();
        }});
    }

    istStart(w) {
        return w === this._start || this._isStart(w) && !this.own(w);
    }

    _isStart(w) {
        return (w.get_wm_class() === START || w.get_gtk_application_id() === "org.raidpool.Start") && w.get_title() !== "Bei YouTube anmelden";
    }

    _adopt(w) {
        const take = () => {
            if (this._start || !this._isStart(w) || this.own(w))   // weitere Fenster derselben Anwendung sind eigene Programme
                return;
            this._start = w;
            this.tisch?.ordne();
            this._wins?.drop(w);
            this._veil();
            const q = w.get_compositor_private();   // GNOME setzt sie beim Öffnen sonst wieder auf sichtbar, dann steht ein leeres Fenster vor dem Hintergrund
            if (q)
                this._on(q, "notify::opacity", () => !this._ready && q.opacity !== 1 && this._veil());
            w.stick();
            this._on(w, "raised", () => w.lower());
            this._on(w, "unmanaged", () => {
                this._ids = this._ids.filter(([o]) => o !== w && o !== q);
                if (this._start === w)
                    this._start = null;
            });
            this._place();
            // Beim ersten Anzeigen kürzt GNOME große Fenster auf den freien Platz, danach nicht mehr
            this._on(w, "shown", () => {
                this._veil();
                this._place();
            });
            this._on(w, "size-changed", () => this._later());
            this._on(w, "position-changed", () => this._later());   // kommt ein Bildschirm dazu, schiebt GNOME sie erst danach weiter
        };
        const bild = () => {
            try {
                this.bilder?.kenne(w);
            } catch (e) {
                logError(e, "Bilder");
            }
        };
        bild();
        for (const s of ["notify::wm-class", "notify::title", "shown"])
            this._on(w, s, bild);
        take();
        // Unter Wayland steht der Name erst kurz nach dem Anlegen fest
        const id = w.connect("notify::wm-class", take);
        this._ids.push([w, id]);
        const at = w.connect("notify::gtk-window-object-path", () => {
            this._wins?.birth(w);
            this._changed();
        });
        this._ids.push([w, at]);
        const gone = w.connect("unmanaging", () => {
            this._ids = this._ids.filter(([o]) => o !== w || o === this._start);
            this._changed();   // abgelegte Fenster schließen sich ohne eigenes Zeichen
        });
        void gone;
        this._changed();
    }

    // Bis die Startseite fertig gezeichnet ist, steht nur der Hintergrund da. Danach blendet sie weich ein
    _veil() {
        const a = this._ready ? null : this._start?.get_compositor_private();
        if (!a)
            return;
        a.remove_all_transitions();
        a.set({scale_x: 1, scale_y: 1, translation_x: 0, translation_y: 0});
        a.opacity = 1;   // nicht 0: Ganz unsichtbare Fenster bekommen keine neuen Bilder und bleiben dann halb gezeichnet
        if (!this._late) {
            this._late = GLib.timeout_add(GLib.PRIORITY_DEFAULT, 15000, () => {
                this._late = 0;
                this.Ready();
                return GLib.SOURCE_REMOVE;
            });
        }
    }

    // Bildschirmfoto für Claude. Nur, wenn der Benutzer den Zugang eingeschaltet hat, und nie unbemerkt
    async LookAsync(_args, call) {
        let ok = false;
        try {
            const on = Gio.File.new_for_path(GLib.build_filenamev([GLib.get_user_config_dir(), "raidpool-os", "claude"]));
            if (on.query_exists(null) && !Main.screenShield?.locked) {
                const f = Gio.File.new_for_path(GLib.build_filenamev([GLib.get_user_runtime_dir(), "raidpool-claude.png"]));
                const out = f.replace(null, false, Gio.FileCreateFlags.PRIVATE | Gio.FileCreateFlags.REPLACE_DESTINATION, null);
                const cam = new Shell.Screenshot();
                await new Promise((yes, no) => cam.screenshot(false, out, (o, r) => {
                    try {
                        yes(o.screenshot_finish(r));
                    } catch (e) {
                        no(e);
                    }
                }));
                out.close(null);
                ok = true;
                Main.osdWindowManager.show(-1, Gio.icon_new_for_string("camera-photo-symbolic"), "Claude sieht sich den Bildschirm an", null, null);
            }
        } catch (e) {
            logError(e, "Bildschirmfoto");
        }
        call.return_value(new GLib.Variant("(b)", [ok]));
    }

    // Auswahl für Bildschirmfotos und Videos, auch mit der Druck-Taste
    Photo() {
        this._shots.open(false);
    }

    Film() {
        this._shots.open(true);
    }

    Ready() {
        if (this._ready)
            return;
        this._ready = true;
        if (this._wish)
            this.tell(this._wish);
        this._wish = null;
        this._place();
        this._dock?.show();
        const klar = () => {
            this._klar = true;
            behind();
        };
        const a = this._start?.get_compositor_private();
        if (!a)
            return klar();
        a.ease({opacity: 255, duration: 700, mode: Clutter.AnimationMode.EASE_IN_OUT_QUAD, onStopped: klar});
    }

    _place() {
        const m = Main.layoutManager.primaryMonitor;
        if (!m || !this._bar)
            return;
        this._bar.set_position(m.x, m.y + m.height - BAR);
        this._bar.set_size(m.width, BAR);
        if (this._start) {
            if (this._start.maximized_horizontally || this._start.maximized_vertically)
                this._start.unmaximize(Meta.MaximizeFlags.BOTH);
            this._start.move_resize_frame(true, m.x, m.y, m.width, m.height);
            this._start.lower();
        }
    }

    _later() {
        if (this._wait)
            return;
        this._wait = GLib.timeout_add(GLib.PRIORITY_DEFAULT, 60, () => {
            this._wait = 0;
            if (GLib.get_monotonic_time() - this._calm > 2e6)
                this._tries = 0;   // nach einer Pause zählt ein neuer Anlass, etwa ein Dialog
            this._calm = GLib.get_monotonic_time();
            const m = Main.layoutManager.primaryMonitor, r = this._start?.get_frame_rect();
            if (m && r && (r.width !== m.width || r.height !== m.height || r.x !== m.x || r.y !== m.y) && this._tries++ < 20)
                this._place();
            return GLib.SOURCE_REMOVE;
        });
    }

    _windows() {
        const t = Shell.WindowTracker.get_default();
        return global.get_window_actors().map(a => a.meta_window).filter(w => w !== this._start && !istBild(w) && !w.skip_taskbar && (!this._isStart(w) || this.own(w)))
            .map(w => ({w, app: this._programm(w, t)}));
    }

    /** Zu welchem Programm gehört das Fenster? Alle Fenster eines Programms bekommen dieselbe Antwort und stehen so unter einem Symbol. */
    _programm(w, t) {
        const S = Shell.AppSystem.get_default(), k = w.get_wm_class() ?? "";
        if (k === "raidpool-dokumente")   // eine geöffnete Datei gehört zu Dateien
            return S.lookup_app("raidpool-dateien.desktop") ?? t.get_window_app(w);
        const a = t.get_window_app(w);
        if (a && !a.is_window_backed())
            return a;
        const s = k && (S.lookup_startup_wmclass(k) ?? S.lookup_desktop_wmclass(k));
        if (s)
            return s;
        const n = global.get_window_actors().map(x => x.meta_window).filter(x => x !== w && x.get_pid() === w.get_pid()).map(x => t.get_window_app(x)).find(x => x && !x.is_window_backed());
        if (n)
            return n;
        const name = w.get_wm_class() || a?.get_name() || "";   // ohne Eintrag im System: nach dem Namen der Fensterklasse
        return name ? {get_id: () => `klasse:${name}`, get_name: () => a?.get_name() || name} : a;
    }

    _find(id) {
        return this._windows().find(x => String(x.w.get_id()) === String(id))?.w;
    }

    List() {
        return JSON.stringify(this._list());
    }

    _list() {
        const f = global.display.focus_window;
        return this._windows().filter(({w}) => {
            this._wins?.add(w);
            return !(this._dock?.avatar.there && belongs(w) || this._dock?.quad.there && quad(w));
        }).map(({w, app}) => {
            return {...this._wins?.info(w), own: this.own(w) && !this.own(w).nativ && {key: this.own(w).key, id: this.own(w).id}, pin: !!w._raidpoolPin, id: w.get_id(), title: w.get_title() ?? "", app: app?.get_id() ?? "", name: app?.get_name() ?? "", active: w === f, min: w.minimized};
        });
    }

    Activate(id) {
        const w = this._find(id);
        w?.activate(global.get_current_time());
    }

    Minimize(id) {
        this._find(id)?.minimize();
    }

    Close(id) {
        this._find(id)?.delete(global.get_current_time());
    }

    Home() {
        for (const {w} of this._windows())
            w.minimize();
    }
}
