"""Was an Kameras und Fingerabdrucklesern im Gerät steckt, auch wenn noch ein Treiber fehlt."""
import re
from pathlib import Path

USB = Path("/sys/bus/usb/devices")
MAKERS = {"27c6": "Goodix", "06cb": "Synaptics", "138a": "Validity", "04f3": "Elan", "10a5": "FPC", "1c7a": "LighTuning", "08ff": "AuthenTec", "2808": "FocalTech", "298d": "NEXT"}
# Broadcom ControlVault in Dell-Laptops. Der Treiber ist nicht im Verzeichnis von Ubuntu, wohl aber in der Quelle des Ubuntu-Entwicklers, der ihn pflegt
SOURCE = "ppa:medicalwei/dell-cv3-cv3plus"
DRIVER = {**{f"0a5c:{p}": "libfprint-2-tod1-broadcom" for p in ("5842", "5843", "5844", "5845")}, **{f"0a5c:{p}": "libfprint-2-tod1-broadcom-cv3plus" for p in ("5864", "5865", "5866", "5867")}}


def text(p):
    try:
        return p.read_text(errors="replace").strip()
    except OSError:
        return ""


def fingers(root=USB):
    l = []
    for d in sorted(root.glob("*")):
        v, p, n = text(d / "idVendor").lower(), text(d / "idProduct").lower(), text(d / "product")
        i = f"{v}:{p}"
        if v and (i in DRIVER or (v == "0a5c" and re.match(r"58[34]", p)) or v in MAKERS or re.search(r"finger|control ?vault", n, re.I)):
            if v in ("06cb", "04f3") and re.search(r"touch|pad|mouse|keyboard", n, re.I):   # dieselben Hersteller bauen auch Tastfelder
                continue
            l.append({"id": i, "n": n or MAKERS.get(v, "Broadcom"), "pkg": DRIVER.get(i, "")})
    return l
