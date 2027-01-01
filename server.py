import base64, json, sys, threading, time
from http.server import BaseHTTPRequestHandler,ThreadingHTTPServer
from pathlib import Path
page=Path(__file__).with_name('widget.html').read_bytes()
stamp, state, art=0,b'null',None
class Handler(BaseHTTPRequestHandler):
    def log_message(self,*args): pass
    def do_GET(self):
        if self.headers.get('Host')!='127.0.0.1:17896':
            return self.send_error(403)
        if self.path.split('?',1)[0] in ('/weather','/weather/'):
            body,kind=Path(__file__).with_name('weather.html').read_bytes(),'text/html; charset=utf-8'
        elif self.path=='/':
            body,kind=page,'text/html'
        elif self.path=='/state':
            body,kind=(state if time.monotonic()-stamp<7 else b'null'),'application/json'
        elif self.path.startswith('/cover?v=') and art:
            body,kind=art
        else: return self.send_error(404)
        self.send_response(200)
        self.send_header('Content-Type',kind)
        self.send_header('Content-Length',str(len(body)))
        self.send_header('Cache-Control','no-store')
        self.send_header('X-Content-Type-Options','nosniff')
        self.end_headers()
        self.wfile.write(body)
with ThreadingHTTPServer(('127.0.0.1',17896),Handler) as server:
    threading.Thread(target=server.serve_forever,daemon=True).start()
    print('OBS ready: http://127.0.0.1:17896/',flush=True)
    version=0
    for line in sys.stdin.buffer:
        try:
            data=json.loads(base64.b64decode(line.strip(),validate=True))
            if not data:
                state,art=b'null',None
                continue
            cover=data.pop('cover',None)
            if cover is not None:
                if cover and (not art or cover!=previous):
                    mime,payload=cover.split(',',1)
                    kind=mime[5:].split(';')[0]
                    if kind not in ('image/jpeg','image/jpg','image/png','image/webp','image/bmp'): continue
                    art=base64.b64decode(payload),kind
                    version+=1
                elif not cover: art=None
                previous=cover
            data['cover']='/cover?v='+str(version) if art else ''
            state=json.dumps(data).encode()
            stamp=time.monotonic()
        except (ValueError,TypeError,AttributeError): continue
