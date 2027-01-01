"""Das Programm Fotos mit nachgestelltem Immich. Aufruf wie dateien_check.py."""
import os
from pathlib import Path

os.environ["FOTOS"] = "1"
_t = Path(__file__).with_name("ansichten_check.py").read_text()
exec(_t[:_t.index("def neu(pfad)")])  # noqa: S102


def win():
    return next((w for w in wins().values() if w["title"] == TITEL), None)


TITEL = "Fotos"


def starte(art, *a):
    global p
    p.kill()
    time.sleep(.5)
    p = subprocess.Popen([PROG, art, *a], env=env, stderr=err)
    soon(lambda: win())


def menue(t):
    q(f"(() => {{ const x = menue.l.find(x => x.t && x.t.startsWith('{t}')); if (!x || x.aus) throw new Error('kein Eintrag {t}: ' + menue.l.map(x => x.t)); menue.nimm(x); }})()")
    time.sleep(.5)


def log():
    import urllib.request
    r = urllib.request.Request("http://127.0.0.1:18377/test/log", headers={"X-RAIDPool-Device": "geheim"})
    return json.loads(urllib.request.urlopen(r).read())["log"]


if __name__ == "__main__" and Path(__file__).name == "fotos_check.py":
    shutil.copy(S / "Fotos/Immich/DJI_0001.JPG", B / "DJI_0001.JPG")
    os.truncate(B / "DJI_0001.JPG", os.path.getsize(B / "DJI_0001.JPG"))
    starte("fotos")
    is_("Fenster da", win() is not None)
    is_("Fotos von Laptop und Server zusammen", soon(lambda: int(q("o.anzahl")) > 140, 15))
    print(q("o.anzahl"), q("JSON.stringify(jahre)"))
    time.sleep(2.5)
    shot("f1_alle")
    q("rolle.geh(900, true)")
    time.sleep(1.5)
    shot("f2_gerollt")
    q("rolle.geh(0, true)")
    for b in ("Alben", "Personen", "Orte"):
        q(f"geh('{b}')")
        is_(b, soon(lambda: int(q("orte.length")) > 1))
        time.sleep(1.5)
        shot("f3_" + b)
    q("geh('Alben/Urlaub 2026')")
    is_("Album", soon(lambda: int(q("o.anzahl")) > 5))
    time.sleep(1)
    q("o.waehle(1); o.waehle(3, true)")
    time.sleep(.6)
    shot("f4_album")
    q("oeffne(0)")
    time.sleep(2)
    shot("f5_bild")
    is_("Bild offen", q("an.visible") == "true")
    alt = q("an.d.imm")
    fav = q("an.d.fav")
    key("l")
    time.sleep(1)
    is_("Herz", log()[-1][0] == "fav" and log()[-1][1] == alt)
    key("Delete")
    time.sleep(.6)
    shot("f6_loeschen")
    key("Return")
    is_("Gelöscht in Immich", soon(lambda: log()[-1][0] == "weg"))
    print(log()[-2:])
    time.sleep(1)
    is_("Nächstes Bild", q("an.d.imm") != alt)
    key("Escape")
    q("geh('Suche/Strand')")
    is_("Suche", soon(lambda: q("o.anzahl") == "11"))
    q("geh('Favoriten')")
    time.sleep(1.5)
    is_("Favoriten", int(q("o.anzahl")) >= 2)
    q("geh('laptop')")
    time.sleep(1.5)
    is_("Auf dem Laptop", int(q("o.anzahl")) > 20 and q("o.nimm(0).root") == "local:pictures")
    RUN[0].kill()
    q("geh('alle')")
    time.sleep(3)
    is_("Ohne Server bleibt die Sammlung", int(q("o.anzahl")) > 140)
    starte("fotos")
    is_("Auch nach einem Neustart", soon(lambda: int(q("o.anzahl")) > 140, 8))
    time.sleep(2.5)
    shot("f7_ohne")
    starte("fotos", "rp:Alben/Urlaub 2026")
    is_("Direkt in ein Album", soon(lambda: q("blick") == "Alben/Urlaub 2026" and int(q("o.anzahl")) > 5))
    p.kill()
    print("FEHLER: " + ", ".join(BAD) if BAD else "alles ok")
    sys.exit(bool(BAD))
