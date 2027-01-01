"""Nachgestelltes YouTube für youtube_check.py: dieselbe Seite wie im Videofenster, der Player darin ist eine gemalte Uhr.
Aufruf: fake_tube.py <Port>. Ein Video, das mit „lahm“ beginnt, lädt 4 Sekunden; „werbung“ zeigt erst etwas, das einen Klick braucht.
Mitten im Video anzufangen klappt nie, wie so oft beim echten. Bei „stur“ ist es umgekehrt, da hängt der Sprung."""
import sys
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer
from pathlib import Path

WEB, PORT = Path(__file__).resolve().parents[1] / "desktop/web", int(sys.argv[1])
EMBED = """<!doctype html><style>html,body{height:100%}body{margin:0;background:#000;overflow:hidden}canvas{width:100%;height:100%;display:block;object-fit:contain}p{position:fixed;left:0;right:0;top:4px;text-align:center;color:#f44;font:700 26px sans-serif}</style><p>TITEL VON YOUTUBE</p><canvas width=1280 height=720></canvas><script>
let id=location.pathname.slice(7),g=document.querySelector('canvas').getContext('2d');let s=-1,t=+new URLSearchParams(location.search).get('start')||0,d=213,hoert=0,l=0;
const sag=(i)=>hoert&&parent.postMessage(JSON.stringify({event:'infoDelivery',info:i}),'*'),setz=(n)=>{s=n;sag({playerState:n})};
let mitte=t>0&&!id.startsWith('stur');let erst=id.startsWith('stur')&&!t;const los=()=>{setz(3);if(mitte)return;setTimeout(()=>{setz(1)},id.startsWith('lahm')?4000:500)};
addEventListener('message',(e)=>{let m;try{m=JSON.parse(e.data)}catch{return}if(m.event==='listening'&&!hoert){hoert=1;sag({playerState:-1,duration:d,currentTime:t,videoData:{title:'Video '+id,author:'Testkanal'}});if(!id.startsWith('werbung'))los()}
if(m.func==='stopVideo'){s=5}if(m.func==='loadVideoById'){id=m.args[0].videoId;t=m.args[0].startSeconds||0;mitte=false;erst=id.startsWith('stur');s=-1;sag({playerState:-1,currentTime:t,duration:d,videoData:{title:'Video '+id,author:'Testkanal',video_id:id}});if(!id.startsWith('werbung'))los();return}if(m.func==='pauseVideo')setz(2);if(m.func==='playVideo'&&s!==3&&!(s<0&&id.startsWith('werbung')))setz(1);if(m.func==='seekTo'){t=m.args[0];sag({currentTime:t});setz(3);if(!erst)setTimeout(()=>setz(1),200)}});
for(const k of ['mousedown','mouseup','pointermove'])addEventListener(k,()=>sag({videoData:{title:k}}));
addEventListener('click',()=>s<0&&los());
setInterval(()=>{if(s===1){t+=.1;if(t>=d){t=d;setz(0)}else sag({currentTime:t,videoLoadedFraction:Math.min(1,t/d+.2),playbackQuality:'hd1080'})}const q=g.createLinearGradient(0,0,1280,720);q.addColorStop(0,'#0a6');q.addColorStop(1,'#36c');g.fillStyle=q;g.fillRect(0,0,1280,720);g.fillStyle='#fff';g.font='700 150px sans-serif';g.textAlign='center';g.fillText(t.toFixed(1),640,410);g.fillRect(40+(l=(l+12)%1200),640,40,40)},100)</script>"""


class H(BaseHTTPRequestHandler):
    def do_GET(self):
        p = self.path.split("?")[0]
        t = (WEB / "yt.html").read_text() if p == "/yt" else (WEB / "yt.js").read_text().replace('"https://www.youtube.com"', f'"http://localhost:{PORT}"') if p == "/yt.js" else EMBED if p.startswith("/embed/") else ""
        self.send_response(200 if t else 404)
        self.send_header("Content-Type", "text/javascript" if p.endswith(".js") else "text/html; charset=utf-8")
        self.end_headers()
        self.wfile.write(t.encode())

    def log_message(self, *_):
        pass


ThreadingHTTPServer(("127.0.0.1", PORT), H).serve_forever()
