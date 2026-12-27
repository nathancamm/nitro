#!/usr/bin/env python3
import http.server
ROWS = "".join(f"<div style='background:hsl({n * 37 % 360} 70% 82%);border-radius:18px;padding:34px 24px;margin:14px 0;font:600 24px system-ui'>Stop {n} of the trip</div>" for n in range(1, 25))
PAGE = f"<!doctype html><meta name=viewport content='width=device-width,initial-scale=1'><title>Road trip</title><body style='margin:0;padding:24px;background:#fff7ec;font:18px system-ui'><h1>Road trip</h1>{ROWS}".encode()
class H(http.server.BaseHTTPRequestHandler):
    def do_GET(self):
        self.send_response(200 if self.path == "/" else 404); self.send_header("Content-Type", "text/html; charset=utf-8"); self.send_header("Content-Length", str(len(PAGE))); self.end_headers(); self.wfile.write(PAGE)
http.server.ThreadingHTTPServer(("127.0.0.1", 8899), H).serve_forever()
