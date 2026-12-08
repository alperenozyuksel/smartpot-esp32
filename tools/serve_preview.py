"""Serve the compiled Flutter app locally: python tools/serve_preview.py."""
from http.server import ThreadingHTTPServer, SimpleHTTPRequestHandler
from pathlib import Path
from functools import partial
import argparse

root = Path(__file__).resolve().parents[1] / 'build' / 'web'
parser = argparse.ArgumentParser()
parser.add_argument('--port', type=int, default=8766)
args = parser.parse_args()
if not (root / 'index.html').exists():
    raise SystemExit('Önce flutter build web --release --no-web-resources-cdn çalıştırın.')

class Handler(SimpleHTTPRequestHandler):
    def end_headers(self):
        self.send_header('Cache-Control', 'no-store')
        super().end_headers()

print(f'SmartPot: http://127.0.0.1:{args.port}/', flush=True)
ThreadingHTTPServer(('127.0.0.1', args.port), partial(Handler, directory=str(root))).serve_forever()
