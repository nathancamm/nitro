import socketserver, time, http.server, json, subprocess, sys, urllib.parse
shots, log = sys.argv[1], open(sys.argv[2], "a", buffering=1)
def said(row):
    if "start" in row: return f"at the start: {row['start']}"
    if "done" in row: return "DONE " + row.get("error", "")
    show = lambda b: f"{b['width']}x{b['height']} at {b['left']},{b['top']} ({b['type']}, {b['state']})"
    asked = ", ".join(f"{k} {v}" for k, v in row["asked"].items()) or "nothing"
    return f"{row['name']}: asked {asked}; " + (f"ERROR {row['error']}" if "error" in row else f"answered {show(row['answered'])}, is {show(row['now'])}")
class H(http.server.BaseHTTPRequestHandler):
    def reply(self, body=b"ok", kind="text/plain"):
        self.send_response(200); self.send_header("Content-Type", kind); self.send_header("Access-Control-Allow-Origin", "*"); self.send_header("Content-Length", str(len(body))); self.end_headers(); self.wfile.write(body)
    def do_GET(self):
        name = urllib.parse.unquote(self.path.partition("?")[2]); self.reply(f"<title>{name}</title><body style='background:#dff5e3;font:600 34px system-ui;padding:40px'>{name}".encode(), "text/html")
    def do_POST(self):
        row = json.loads(self.rfile.read(int(self.headers["Content-Length"])))
        if "name" in row and "error" not in row: subprocess.run(["screencapture", "-x", f"{shots}/{row['name'].replace(' ', '-').replace(',', '')}.png"], capture_output=True)
        log.write(f"row: {time.time():.1f} " + said(row) + "\n"); self.reply()
    def log_message(self, *a): pass
class S(http.server.ThreadingHTTPServer):
    def server_bind(self): socketserver.TCPServer.server_bind(self); self.server_name, self.server_port = "127.0.0.1", 8765
S(("127.0.0.1", 8765), H).serve_forever()
