"""Nachbau: Home Assistant hinter nginx, das fremde Namen verwirft. Seite und App müssen trotzdem erscheinen. RPOS_START zeigt auf die Startseite."""
import asyncio,os,sys,json,tempfile
t=tempfile.mkdtemp(); os.environ.update(XDG_DATA_HOME=t,RPOS_START=os.environ['RPOS_START'],RPOS_CONFIG=t+'/c.json',RPS_PORT='8790')
sys.path.insert(0,os.path.join(os.path.dirname(os.path.abspath(__file__)),'../desktop/lib'))
alt='alt' in sys.argv
from aiohttp import web
async def main():
    seen=[]
    async def up(q):   # wie nginx vor Home Assistant: falscher Name, Verbindung zu
        seen.append((q.path,q.host,q.headers.get('Origin')))
        if q.host!='127.0.0.2:18123': q.transport.close(); return web.Response()
        if q.path=='/auth/token': return web.json_response({'access_token':'a','expires_in':1800,'refresh_token':'r'})
        if q.path.startswith('/api/hassio_ingress') and q.headers.get('Upgrade'):
            w=web.WebSocketResponse(); await w.prepare(q); await w.send_str('hallo'); await w.close(); return w
        return web.Response(text='<html>Dashboard</html>',content_type='text/html')
    a=web.Application(); a.router.add_route('*','/{p:.*}',up); r=web.AppRunner(a); await r.setup(); await web.TCPSite(r,'127.0.0.2',18123).start()
    json.dump({'ha':'http://127.0.0.2:18123'},open(t+'/c.json','w'))
    import osserver as o
    if alt: o._trace.on_request_start.clear()
    S=o.OsStart(); asyncio.create_task(S.run()); await asyncio.sleep(1.5)
    c=S.sessions.create('r'); s=S.sessions.get(c); s['ingress'],s['iuntil']='x',9e9
    import aiohttp
    async with aiohttp.ClientSession(cookies={S.cookie:c}) as h:
        async with h.get('http://localhost:8790/mobil/0',headers={'Sec-Fetch-Dest':'iframe'}) as x: print(x.status,(await x.text())[:80])
        try:
            async with h.ws_connect('http://localhost:8790/api/hassio_ingress/'+'a'*43+'/ws',headers={'Origin':'http://localhost:8790'}) as w: print('App:',(await w.receive()).data)
        except Exception as e: print('App:',e)
    print(seen)
asyncio.run(main())
