"""Nachgestelltes Gmail für mail_check.py und test_all.py. Aufruf: fake_gmail.py <Port>. Liegt die Datei fake_gmail_aus da, antwortet es nicht."""
import base64
import email
import json
import os
import re
import sys
import time
import uuid
from email import policy
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer
from pathlib import Path
from urllib.parse import parse_qs, urlsplit

AUS = Path(os.environ.get("TMPDIR", "/tmp")) / "fake_gmail_aus"
b64 = lambda b: base64.urlsafe_b64encode(b if isinstance(b, bytes) else b.encode()).decode()  # noqa: E731
LABELS = [{"id": "Label_1", "name": "Rechnungen", "type": "user"}, {"id": "Label_2", "name": "Verein", "type": "user"}]
PNG = base64.b64decode("iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mNk+M/wHwAEBgIApD5fRAAAAABJRU5ErkJggg==")
M, DRAFTS, LOG = {}, {}, []


def teil(x, nr=""):
    """Teil einer echten Mail → so, wie Gmail ihn ausliefert"""
    o = {"partId": nr, "mimeType": x.get_content_type(), "filename": x.get_filename() or "", "headers": [{"name": k, "value": str(v)} for k, v in x.items()], "body": {"size": 0}}
    if x.is_multipart():
        o["parts"] = [teil(y, f"{nr}.{i}".strip(".")) for i, y in enumerate(x.iter_parts())]
    else:
        d = x.get_payload(decode=True) or b""
        o["body"] = {"size": len(d), "data": b64(d)}
    return o


def neu(m, labels, t=None, at=None):
    i = uuid.uuid4().hex[:16]
    text = m.get_body(("plain", "html"))
    M[i] = {"id": i, "threadId": t or i, "labelIds": list(labels), "internalDate": str(int((at or time.time()) * 1000)), "snippet": " ".join(re.sub("<[^>]+>", " ", text.get_content()).split())[:180] if text else "", "payload": teil(m)}
    return M[i]


def mail(von, betreff, text, labels=("INBOX",), vor=0, t=None, html="", an="Max <max@example.com>", anhang=None, cc=""):
    m = email.message.EmailMessage()
    m["From"], m["To"], m["Subject"], m["Message-ID"] = von, an, betreff, f"<{uuid.uuid4().hex}@example.com>"
    if cc:
        m["Cc"] = cc
    m.set_content(text)
    if html:
        m.add_alternative(html, subtype="html")
    for n, a, d in anhang or []:
        m.add_attachment(d, maintype=a.split("/")[0], subtype=a.split("/")[1], filename=n)
    return neu(m, labels, t, time.time() - vor)


def welt():
    a = mail("Anna Beispiel <anna@example.com>", "Urlaub 2026", "Hallo Max,\n\nwollen wir die Fähre schon buchen? Hier steht mehr: https://example.com/faehre\n\nGruß Anna", vor=7200)
    mail("Max <max@example.com>", "Re: Urlaub 2026", "Ja, mach ich heute Abend.", ("SENT",), 5400, a["threadId"], an="Anna Beispiel <anna@example.com>")
    mail("Anna Beispiel <anna@example.com>", "Re: Urlaub 2026", "Super, danke! Der Plan hängt an.", ("INBOX", "UNREAD"), 900, a["threadId"], cc="Ben <ben@example.com>", anhang=[("Plan.pdf", "application/pdf", b"%PDF-1.4\n%%EOF"), ("Fähre.png", "image/png", PNG), ("start.desktop", "application/octet-stream", b"[Desktop Entry]")])
    mail("Stadtwerke <service@example.org>", "Deine Rechnung ist da", "Rechnung", ("INBOX", "UNREAD", "Label_1"), 3600, html="""<html><body style="background:#f2f4f7"><table width="600" style="margin:auto;background:#fff;border-radius:8px"><tr><td style="padding:24px"><h2 style="color:#0a7">Deine Rechnung</h2><p>Guten Tag Max,</p><p>deine Rechnung über <b>42,00 €</b> liegt bereit.</p><p><a href="https://example.org/rechnung" style="background:#0a7;color:#fff;padding:10px 18px;border-radius:6px;text-decoration:none">Ansehen</a></p><img src="https://example.org/zaehler.gif" width="40" height="40"><script>document.body.innerHTML='böse'</script></td></tr></table></body></html>""")
    for i, (v, b, x) in enumerate([("Ben <ben@example.com>", "Grillen am Samstag", "Bringst du Salat mit?"), ("Sportverein <verein@example.org>", "Einladung zur Versammlung", "Am 12. um 19 Uhr im Vereinsheim."), ("Newsletter <news@example.net>", "Neues im Januar", "Die besten Angebote der Woche"),
                                   ("Clara <clara@example.com>", "Fotos vom Garten", "Schau mal, wie das Beet geworden ist."), ("Werkstatt <info@example.org>", "Termin bestätigt", "Dein Auto ist Dienstag um 9 Uhr dran.")]):
        mail(v, b, x, ("INBOX", "STARRED") if i == 1 else ("INBOX",), 86400 * (i + 1))
    for i in range(60):
        mail(f"Absender {i + 1} <a{i}@example.com>", f"Ältere Mail {i + 1}", "Text " * 20, vor=86400 * (8 + i))
    d = mail("Max <max@example.com>", "Halb fertig", "Das muss noch", ("DRAFT",), 4000, an="Ben <ben@example.com>")
    DRAFTS["r1"] = d["id"]


def faden(t, voll=True):
    l = sorted((m for m in M.values() if m["threadId"] == t), key=lambda m: int(m["internalDate"]))
    return {"id": t, "historyId": str(hash(json.dumps([[m["id"], m["labelIds"]] for m in l]))), "messages": l}


def roh(d):
    return email.message_from_bytes(base64.urlsafe_b64decode(d["raw"] + "=="), policy=policy.default)


class H(BaseHTTPRequestHandler):
    def log_message(self, *_):
        pass

    def gib(self, d, code=200):
        t = json.dumps(d).encode()
        self.send_response(code)
        self.send_header("Content-Type", "application/json")
        self.send_header("Content-Length", str(len(t)))
        self.end_headers()
        self.wfile.write(t)

    def tu(self):
        u = urlsplit(self.path)
        w, q = u.path.strip("/").split("/"), {k: v[0] for k, v in parse_qs(u.query).items()}
        d = json.loads(self.rfile.read(int(self.headers.get("Content-Length") or 0)) or b"{}")
        if w[0] == "test":
            return self.gib({"log": LOG})
        if AUS.exists():
            return self.connection.close()
        if self.command != "GET":
            LOG.append([self.command, "/".join(w), {k: v for k, v in d.items() if k != "raw"}, str(roh(d if "raw" in d else d["message"])) if "raw" in d or "message" in d else ""])
        if w == ["profile"]:
            return self.gib({"emailAddress": "max@example.com"})
        if w == ["labels"]:
            return self.gib({"labels": LABELS})
        if w[0] == "labels":
            return self.gib({"threadsUnread": len({m["threadId"] for m in M.values() if {"INBOX", "UNREAD"} <= set(m["labelIds"])})})
        if w == ["threads"]:
            T = {}
            for m in M.values():
                T.setdefault(m["threadId"], []).append(m)
            l = []
            for t, ms in T.items():
                L = {x for m in ms for x in m["labelIds"]}
                text = json.dumps([[h["value"] for h in m["payload"]["headers"]] + [m["snippet"]] for m in ms], ensure_ascii=False).lower()
                if q.get("labelIds") and q["labelIds"] not in L or q.get("labelIds") not in ("TRASH", "SPAM") and L & {"TRASH", "SPAM"}:
                    continue
                if q.get("q") and not q["q"].startswith("-in") and not all(x in text for x in q["q"].lower().split()):
                    continue
                l.append((max(int(m["internalDate"]) for m in ms), t))
            l = [t for _, t in sorted(l, reverse=True)]
            a, n = int(q.get("pageToken", 0)), int(q["maxResults"])
            return self.gib({"threads": [{"id": t, "historyId": faden(t)["historyId"]} for t in l[a:a + n]], **({"nextPageToken": str(a + n)} if a + n < len(l) else {})})
        if w[0] == "threads" and len(w) == 2:
            f = faden(w[1])
            return self.gib(f) if f["messages"] else self.gib({"error": {"message": "Not found"}}, 404)
        if w[0] == "threads":
            add, rem = (["TRASH"], ["INBOX"]) if w[2] == "trash" else (["INBOX"], ["TRASH"]) if w[2] == "untrash" else (d.get("addLabelIds", []), d.get("removeLabelIds", []))
            for m in faden(w[1])["messages"]:
                m["labelIds"] = [x for x in m["labelIds"] if x not in rem] + [x for x in add if x not in m["labelIds"]]
            return self.gib({"id": w[1]})
        if w == ["messages", "send"]:
            m = neu(roh(d), ("SENT",), d.get("threadId"))
            return self.gib({"id": m["id"], "threadId": m["threadId"]})
        if w == ["messages"]:
            return self.gib({"messages": []})
        if w[0] == "messages":
            return self.gib(M[w[1]])
        if w[0] == "drafts":
            if self.command == "GET":
                return self.gib({"drafts": [{"id": k, "message": {"id": v, "threadId": M[v]["threadId"]}} for k, v in DRAFTS.items()]})
            if len(w) > 1:
                M.pop(DRAFTS.pop(w[1], ""), None)
            if self.command == "DELETE":
                return self.gib({})
            m, k = neu(roh(d["message"]), ("DRAFT",), d["message"].get("threadId")), w[1] if len(w) > 1 else "r" + uuid.uuid4().hex[:8]
            DRAFTS[k] = m["id"]
            return self.gib({"id": k, "message": {"id": m["id"], "threadId": m["threadId"]}})
        return self.gib({"error": {"message": "?"}}, 404)
    do_GET = do_POST = do_PUT = do_DELETE = tu


def los(port):
    M.clear()
    DRAFTS.clear()
    LOG.clear()
    welt()
    return ThreadingHTTPServer(("127.0.0.1", port), H)


if __name__ == "__main__":
    los(int(sys.argv[1])).serve_forever()
