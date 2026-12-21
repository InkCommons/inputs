"""Read-only loopback server for the fixed, local WebKit assets."""
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer
from pathlib import Path
from threading import Thread

ROOT = Path(__file__).resolve().parents[2]
ASSETS = {
    "/engine.html": (ROOT / "android/app/src/main/assets/engine.html", "text/html"),
    "/engine.js": (ROOT / "android/app/src/main/assets/engine.js", "text/javascript"),
    "/mathml-sanitize.mjs": (ROOT / "android/app/src/main/assets/mathml-sanitize.mjs", "text/javascript"),
    "/rulings.mjs": (ROOT / "android/app/src/main/assets/rulings.mjs", "text/javascript"),
    "/worker.js": (ROOT / "prototype/worker.js", "text/javascript"),
    "/mixed-reading.mjs": (ROOT / "prototype/mixed-reading.mjs", "text/javascript"),
}

class Handler(BaseHTTPRequestHandler):
    def do_GET(self):
        entry = ASSETS.get(self.path)
        if entry is None:
            self.send_error(404)
            return
        path, mime = entry
        data = path.read_bytes()
        self.send_response(200)
        self.send_header("Content-Type", mime + "; charset=utf-8")
        self.send_header("Content-Length", str(len(data)))
        self.send_header("Cache-Control", "no-store")
        self.send_header("X-Content-Type-Options", "nosniff")
        self.end_headers()
        self.wfile.write(data)

    def log_message(self, *args):
        pass

class AssetServer:
    def __init__(self):
        self.httpd = ThreadingHTTPServer(("127.0.0.1", 0), Handler)
        Thread(target=self.httpd.serve_forever, daemon=True).start()
        self.origin = "http://127.0.0.1:" + str(self.httpd.server_port)

    def close(self):
        self.httpd.shutdown()
        self.httpd.server_close()
