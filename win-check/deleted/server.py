#!/usr/bin/env python3
import http.server, os, subprocess
version = 0
PAGE = """<!doctype html><meta name=viewport content="width=device-width"><title>Files</title><body style="font:22px system-ui;padding:36px"><h1>Files</h1><p>%s"""
class H(http.server.BaseHTTPRequestHandler):
    def do_GET(self):
        global version
        kind, extra = "text/html", None
        if self.path == "/f":
            version += 1
            body, kind, extra = f"Report, version {version}\n", "text/plain", 'attachment; filename="report.txt"'
        elif self.path == "/delete":
            done = subprocess.run([os.path.join(os.environ["ANDROID_HOME"], "platform-tools", "adb"), "shell", "rm -f /sdcard/Download/report.txt; content delete --uri content://media/external/downloads --where \"_display_name='report.txt'\"; ls /sdcard/Download"], capture_output=True, text=True)
            print("deleted", done, flush=True)
            body = PAGE % ("report.txt is deleted." if "report" not in done.stdout and done.returncode == 0 else "It is still there.") + '<p><a href="/f">Get a new report</a>'
        elif self.path == "/": body = PAGE % '<a href="/f">Get the report</a>'
        else: return self.send_error(404)
        raw = body.encode(); self.send_response(200); self.send_header("Content-Type", kind); self.send_header("Content-Length", str(len(raw)))
        if extra: self.send_header("Content-Disposition", extra)
        self.end_headers(); self.wfile.write(raw)
http.server.ThreadingHTTPServer(("127.0.0.1", 8899), H).serve_forever()
