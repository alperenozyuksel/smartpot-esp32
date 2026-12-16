from datetime import datetime, timezone
from http.server import SimpleHTTPRequestHandler, ThreadingHTTPServer
from pathlib import Path
from http.client import HTTPConnection, HTTPException
import hmac, json, struct, sys

root = Path(__file__).resolve().parents[1] / 'build/web'
hosts = ('127.0.0.1:8767', 'localhost:8767')

def latest():
    conn = HTTPConnection('127.0.0.1',8088,timeout=2)
    try:
        conn.request('GET','/v1/latest')
        data=json.load(conn.getresponse())
    finally:
        conn.close()
    if not data:
        return {"fresh":False}
    age=(datetime.now(timezone.utc)-datetime.fromisoformat(data['receivedAt'])).total_seconds()
    def valid(*names):
        return all(data[k] is not None for k in names)
    flags=int(valid('temperature','humidity')) + 2*valid('lux') + 4*valid('soil','adc')
    def scaled(k,m=100):
        return round((data[k] or 0)*m)
    frame=struct.pack('<BBHIhHIHH',1,flags,data['sequence'],data['uptimeMs'],scaled('temperature'),
                      scaled('humidity'),scaled('lux',10),scaled('soil'),scaled('adc',1))
    return dict(fresh=-2<=age<6, control=data.get('control',False),
                frame=list(frame),pump=data['pump'],receivedAt=data['receivedAt'])

class Handler(SimpleHTTPRequestHandler):
    def end_headers(self):
        self.send_header('Cache-Control','no-store')
        self.send_header('X-Frame-Options','DENY')
        super().end_headers()

    def do_POST(self):
        host = self.headers.get('Host')
        if (host not in hosts or self.headers.get('Origin') != 'http://' + host or
            self.headers.get('X-SmartPot-Control') != '1' or
            self.path not in ('/api/pump/start','/api/pump/stop')):
            return self.send_error(403)
        conn = HTTPConnection('127.0.0.1',8088,timeout=2)
        try:
            conn.request('POST','/v1/pump/'+self.path.split('/')[-1],
                         headers={'Authorization':'Bearer '+self.server.controller})
            status = conn.getresponse().status
        except (OSError,HTTPException):
            status = 503
        finally:
            conn.close()
        self.send_response(status)
        self.send_header('Content-Length','0')
        self.end_headers()

    def __init__(self,*args,**kw):
        super().__init__(*args,directory=str(root),**kw)
    def do_GET(self):
        if self.headers.get('Host') not in hosts:
            return self.send_error(403)
        if self.path.split('?')[0]!='/api/reading':
            return super().do_GET()
        try:
            payload=json.dumps(latest()).encode()
        except (OSError,KeyError,ValueError,struct.error,HTTPException):
            payload=b'{"fresh":false}'
        self.send_response(200)
        self.send_header('Content-Type','application/json')
        self.send_header('Content-Length',str(len(payload)))
        self.end_headers()
        self.wfile.write(payload)
    def log_message(self,*args): pass

if __name__ == '__main__':
    if not (root/'index.html').exists():
        sys.exit('Build the PC web application first.')
    token = (Path(sys.argv[1])/'token').read_bytes().strip()
    server = ThreadingHTTPServer(('127.0.0.1',8767),Handler)
    server.controller = hmac.digest(token,b'SmartPot PC v1','sha256').hex()
    server.serve_forever()
