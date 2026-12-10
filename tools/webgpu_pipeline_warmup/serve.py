import http.server, socketserver, os, gzip
import argparse
ap = argparse.ArgumentParser()
ap.add_argument('--dir', default='.')
ap.add_argument('--manifest', default='grit_manifest.json')
ap.add_argument('--port', type=int, default=8125)
ARGS = ap.parse_args()
ROOT = ARGS.dir
MANIFEST = ARGS.manifest
class H(http.server.SimpleHTTPRequestHandler):
    extensions_map = {**http.server.SimpleHTTPRequestHandler.extensions_map,
        '.wasm': 'application/wasm', '.pck': 'application/octet-stream', '.js': 'text/javascript'}
    def end_headers(self):
        self.send_header('Cross-Origin-Opener-Policy','same-origin')
        self.send_header('Cross-Origin-Embedder-Policy','require-corp')
        self.send_header('Cross-Origin-Resource-Policy','cross-origin')
        self.send_header('Cache-Control','no-store')
        super().end_headers()
    def log_message(self, *a): pass
    def __init__(self,*a,**kw): super().__init__(*a,directory=ROOT,**kw)
    def do_POST(self):
        if self.path.startswith('/manifest'):
            n = int(self.headers.get('Content-Length') or 0)
            body = self.rfile.read(n)
            open(MANIFEST,'wb').write(body)
            print('manifest saved %d bytes' % len(body), flush=True)
            self.send_response(200); self.send_header('Content-Length','2'); self.end_headers(); self.wfile.write(b'ok')
        else:
            self.send_response(404); self.end_headers()
    def do_GET(self):
        if self.path.startswith('/grit_manifest.json'):
            raw = open(MANIFEST,'rb').read()
            if 'gzip' in (self.headers.get('Accept-Encoding') or ''):
                data = gzip.compress(raw, 6)
                self.send_response(200)
                self.send_header('Content-Type','application/json')
                self.send_header('Content-Encoding','gzip')
                self.send_header('Content-Length', str(len(data)))
                self.end_headers(); self.wfile.write(data); return
            self.send_response(200)
            self.send_header('Content-Type','application/json')
            self.send_header('Content-Length', str(len(raw)))
            self.end_headers(); self.wfile.write(raw); return
        return super().do_GET()
class S(socketserver.ThreadingTCPServer):
    allow_reuse_address = True
with S(('0.0.0.0',ARGS.port),H) as s:
    s.serve_forever()
