import http.server, json, os, pathlib, signal, subprocess, sys, tempfile, threading, time
import numpy as np
out = pathlib.Path(sys.argv[1]); W, H = 1600, 1000; FPS = 30
PAGE = "<!doctype html><title>Green</title><style>html,body{margin:0;background:#0f0}.r{display:flex;flex-wrap:wrap;color:#0a0;font:12px sans-serif}.r span{flex:1 1 60px}</style><body>" + "".join("<div class=r>" + "<span>some words</span>" * 24 + "</div>" for _ in range(1200))
class Site(http.server.BaseHTTPRequestHandler):
    def do_GET(self): b = PAGE.encode(); self.send_response(200); self.send_header("Content-Type", "text/html"); self.send_header("Content-Length", str(len(b))); self.end_headers(); self.wfile.write(b)
    def log_message(self, *_): pass
site = http.server.ThreadingHTTPServer(("127.0.0.1", 0), Site); threading.Thread(target=site.serve_forever, daemon=True).start()
url = f"http://127.0.0.1:{site.server_port}/"
kind = os.environ["DESKTOP"]; raw = out / "raw.mkv"
if kind == "gnome":
    import dbus
    from dbus.mainloop.glib import DBusGMainLoop
    from gi.repository import GLib
    DBusGMainLoop(set_as_default=True); loop = GLib.MainLoop(); threading.Thread(target=loop.run, daemon=True).start(); bus = dbus.SessionBus()
    def iface(name, path, i): return dbus.Interface(bus.get_object(name, path), i)
    RD, SC = "org.gnome.Mutter.RemoteDesktop", "org.gnome.Mutter.ScreenCast"
    for _ in range(60):
        try: rd = iface(RD, "/org/gnome/Mutter/RemoteDesktop", RD); rs = iface(RD, rd.CreateSession(), RD + ".Session"); break
        except dbus.DBusException as e: last = e; time.sleep(0.25)
    else: sys.exit(f"no remote desktop: {last}")
    sid = dbus.Interface(rs.proxy_object, "org.freedesktop.DBus.Properties").Get(RD + ".Session", "SessionId")
    ss = iface(SC, iface(SC, "/org/gnome/Mutter/ScreenCast", SC).CreateSession({"remote-desktop-session-id": sid}), SC + ".Session")
    stream = ss.RecordMonitor("", {"cursor-mode": dbus.UInt32(1)}); node = {}; ready = threading.Event()
    bus.add_signal_receiver(lambda n: (node.update(id=int(n)), ready.set()), "PipeWireStreamAdded", SC + ".Stream", SC, stream); rs.Start()
    if not ready.wait(15): sys.exit("no stream")
    print("row: stream", node["id"], flush=True)
    def move(x, y): rs.NotifyPointerMotionAbsolute(stream, float(x), float(y))
    def button(down): rs.NotifyPointerButton(dbus.Int32(0x110), down)
    record = ["gst-launch-1.0", "-e", "-q", "pipewiresrc", f"path={node['id']}", "do-timestamp=true", "keepalive-time=33", "!", "videorate", "!", f"video/x-raw,framerate={FPS}/1", "!", "videoconvert", "!", "x264enc", "qp-max=12", "speed-preset=ultrafast", "key-int-max=1", "!", "matroskamux", "streamable=true", "!", "filesink", f"location={raw}", "sync=false"]
elif kind == "sway":
    import socket, struct
    wire = socket.socket(socket.AF_UNIX); wire.connect(os.path.join(os.environ["XDG_RUNTIME_DIR"], os.environ["WAYLAND_DISPLAY"])); wire.settimeout(5)
    def send(obj, op, *parts): body = b"".join(p if isinstance(p, bytes) else struct.pack("<I", p) for p in parts); wire.sendall(struct.pack("<II", obj, (8 + len(body)) << 16 | op) + body)
    send(1, 1, 2); send(1, 0, 3); got = b""; found_at = None; synced = False
    while not synced:
        got += wire.recv(65536)
        while len(got) >= 8 and len(got) >= (size := struct.unpack("<II", got[:8])[1] >> 16):
            obj, head = struct.unpack("<II", got[:8]); body, got = got[8:size], got[size:]
            if obj == 3: synced = True
            if obj == 2 and head & 0xffff == 0:
                n = struct.unpack("<I", body[4:8])[0]
                if body[8:8 + n - 1] == b"zwlr_virtual_pointer_manager_v1": found_at = struct.unpack("<I", body[:4])[0]
    if found_at is None: sys.exit("no virtual pointer in this compositor")
    kind_name = b"zwlr_virtual_pointer_manager_v1\0"
    send(2, 0, found_at, len(kind_name), kind_name, 1, 4); send(4, 0, 0, 5)
    def stamp(): return int(time.monotonic() * 1000) & 0xffffffff
    def move(x, y): send(5, 1, stamp(), int(x), int(y), W, H); send(5, 4)
    def button(down): send(5, 2, stamp(), 0x110, int(down)); send(5, 4)
    record = ["wf-recorder", "-y", "-D", "-r", str(FPS), "-c", "libx264", "-p", "qp=12", "-p", "preset=ultrafast", "-p", "g=1", "-f", str(raw)]
else:
    def move(x, y): subprocess.run(["xdotool", "mousemove", str(int(x)), str(int(y))], check=True)
    def button(down): subprocess.run(["xdotool", "mousedown" if down else "mouseup", "1"], check=True)
    record = ["ffmpeg", "-v", "error", "-y", "-f", "x11grab", "-framerate", str(FPS), "-video_size", f"{W}x{H}", "-i", os.environ["DISPLAY"], "-c:v", "libx264", "-qp", "12", "-preset", "ultrafast", "-g", "1", "-flush_packets", "1", str(raw)]
data = pathlib.Path(tempfile.mkdtemp(prefix="ar-", dir=os.path.expanduser("~")))
tab = dict(id="t0", windowId="w1", profileId="default", url=url, title="Green", favicon=None, pinned=False, muted=False, zoom=1, customTitle=None, customIcon=None, pinnedUrl=None, openerId=None, createdAt=1, lastActiveAt=1)
(data / "session.json").write_text(json.dumps(dict(version=2, profiles={"default": dict(id="default", name="Personal", color="blue", icon=None, createdAt=0)}, profileOrder=["default"], windows=[dict(id="w1", profileId="default", incognito=False, sidebarOpen=True, frame=[80, 60, 1300, 820], createdAt=1, tabIds=["t0"], activeTabIds={"default": "t0"})], windowOrder=["w1"], focusedWindowId="w1", tabs=[tab], groups=[], splits=[], closedTabs=[], closedWindows=[], closedGroups=[], cleanedTabs=[], settings=dict(restoreSession=True, warnBeforeQuitting=False))))
(data / "onboarding.json").write_text('{"version":1,"completedAt":1}'); (data / "telemetry.json").write_text('{"sharing":false,"installId":null,"decidedAt":1,"askDoneAt":1}')
env = dict(os.environ, ARDIA_BACKGROUND="1", ARDIA_DATA_DIR=str(data), RUST_LOG="info", **({"WAYLAND_DEBUG": "1"} if os.environ.get("TRACE") else {}))
app = subprocess.Popen([os.environ.get("ARDIA_BIN", "ardia"), "--no-onboarding", "--no-sandbox"], env=env, stdout=open(out / "ardia.txt", "w"), stderr=subprocess.STDOUT, start_new_session=True)
rec = subprocess.Popen(record, stdin=subprocess.DEVNULL, stdout=subprocess.DEVNULL, stderr=open(out / "gst.txt", "w"))
def frames(path, start=0):
    p = subprocess.Popen(["ffmpeg", "-v", "error", "-ss", str(start), "-i", str(path), "-f", "rawvideo", "-pix_fmt", "rgb24", "-"], stdout=subprocess.PIPE)
    size = W * H * 3
    while len(b := p.stdout.read(size)) == size: yield np.frombuffer(b, np.uint8).reshape(H, W, 3).astype(int)
def green(f): return (f[..., 1] > 120) & (f[..., 0] < 90) & (f[..., 2] < 90)
def shapes(f, back):
    g = green(f); ui = (np.abs(f - back).sum(-1) > 60) & ~g
    def span(mask, axis, least): n = np.flatnonzero(mask.sum(axis) > least); return (int(n[0]), int(n[-1])) if len(n) else None
    return span(g, 0, 40), span(g, 1, 40), span(ui, 0, 40), span(ui, 1, 40)
def picture(f, name): subprocess.run(["ffmpeg", "-v", "error", "-y", "-f", "rawvideo", "-pix_fmt", "rgb24", "-s", f"{W}x{H}", "-i", "-", str(out / name)], input=f.astype(np.uint8).tobytes())
def look():
    if rec.poll() is not None: raise RuntimeError("the recorder stopped: " + (out / "gst.txt").read_text()[-300:])
    last = first = None
    if not raw.exists(): return first, last
    snap = out / "look.mkv"; snap.write_bytes(raw.read_bytes())
    for f in frames(snap): first = f if first is None else first; last = f
    snap.unlink(); return first, last
try:
    end = time.time() + 45; found = None
    while time.time() < end:
        time.sleep(4)
        if app.poll() is not None: raise RuntimeError(f"Ardia ended with {app.returncode}")
        first, last = look()
        if last is None: continue
        back = np.median(first.reshape(-1, 3)[::97], 0); gx, gy, ux, uy = shapes(last, back); print("row: look", back.tolist(), gx, gy, ux, uy, flush=True); picture(last, "look.png")
        if gx and ux and gx[1] - gx[0] > 300 and gy[1] - gy[0] > 300: found = (ux, uy); break
    if not found: raise RuntimeError("the page never showed")
    time.sleep(3); (x0, x1), (y0, y1) = found
    for grab, dx, dy in (("corner", 18, 10), ("right edge", 20, 0)):
        x, y = (x1 - 2, y1 - 9) if dy else (x1 - 2, (y0 + y1) // 2)
        if kind == "sway": x, y = x1 + 5, y1 + 5 if dy else (y0 + y1) // 2
        if kind == "x11": x, y = x1 - 8, y1 - 1
        move(x - 40, y - 40); time.sleep(0.3); move(x, y); time.sleep(0.5); button(True); time.sleep(0.3)
        for turn in range(2):
            for sign in (-1, 1):
                for k in range(28): x += sign * dx; y += sign * dy; move(x, y); time.sleep(1 / 45)
                time.sleep(0.25)
        button(False); time.sleep(1.5)
        now = shapes(look()[1], back); print("row: after the", grab, now, flush=True)
finally:
    rec.send_signal(signal.SIGINT)
    try: rec.wait(15)
    except subprocess.TimeoutExpired: rec.kill()
    os.killpg(app.pid, signal.SIGKILL)
rows = []
for n, f in enumerate(frames(raw)):
    gx, gy, ux, uy = shapes(f, back)
    if n % 30 == 0: picture(f, f"at-{n:04}.png")
    if gx and ux: rows.append((n, gx[1] - ux[1], gy[1] - uy[1], ux[1] - ux[0]))
widths = {r[3] for r in rows}; bad = [r for r in rows if r[1] > 2 or r[2] > 2]
(out / "frames.json").write_text(json.dumps(rows))
print(f"row: {len(rows)} frames, {len(widths)} different window widths from {min(widths)} to {max(widths)}; page outside the window in {len(bad)} frames, at most {max([r[1] for r in rows])} px to the right and {max([r[2] for r in rows])} px down", flush=True)
if len(widths) < 10: sys.exit("the window was never resized")
if bad:
    worst = max(bad, key=lambda r: r[1] + r[2]); print("row: worst frame", worst, flush=True); subprocess.run(["ffmpeg", "-v", "error", "-y", "-i", str(raw), "-vf", f"select=eq(n\\,{worst[0]})", "-frames:v", "1", str(out / "worst.png")])
