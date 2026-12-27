import ctypes, json, os, pathlib, subprocess, sys, tempfile, threading, time
from ctypes import wintypes as w
sides = [s.split("=", 1) for s in sys.argv[1].split(";")]; work = pathlib.Path(tempfile.mkdtemp(prefix="settled-")).resolve()
K = ctypes.WinDLL("kernel32", use_last_error=True); K.CreateFileW.restype = K.CreateEventW.restype = ctypes.c_void_p
class OVERLAPPED(ctypes.Structure): _fields_ = [("a", ctypes.c_void_p), ("b", ctypes.c_void_p), ("o", w.DWORD), ("oh", w.DWORD), ("event", ctypes.c_void_p)]
class Hold:
    def __init__(self, path):
        P = ctypes.c_void_p; self.h = P(K.CreateFileW(str(path), 0x80000000, 7, None, 2, 0x40000000, None)); self.o = OVERLAPPED(); self.o.event = K.CreateEventW(None, True, False, None); got = w.DWORD()
        ok = K.DeviceIoControl(self.h, 0x00090008, None, 0, None, 0, ctypes.byref(got), ctypes.byref(self.o)); error = ctypes.get_last_error()
        if ok or error != 997: raise RuntimeError(f"no hold: {ok} {error}")
    def reached(self, seconds): return K.WaitForSingleObject(ctypes.c_void_p(self.o.event), int(seconds * 1000)) == 0
    def release(self): K.CloseHandle(self.h)
def pipes_of(data):
    try: text = (data / "ardia.pipes").read_text(errors="replace")
    except OSError: return []
    slots = [l.strip().lower() for l in text.splitlines() if len(l.strip()) == 32]; names = [n for n in os.listdir(r"\\.\pipe\\") if n.lower().startswith("ardia-control-")]
    return [n for slot in slots for n in names if n.lower().endswith("-" + slot)]
class Control:
    def __init__(self, data):
        self.i = 0; end = time.time() + 60; last = None
        while True:
            for name in pipes_of(data):
                self.pipe = None
                try:
                    self.pipe = open("\\\\.\\pipe\\" + name, "r+b", buffering=0); said = self.ask("hello", {"protocol": 4})
                    if "result" in said: return
                    last = said
                except (OSError, RuntimeError) as e: last = repr(e)
                if self.pipe: self.pipe.close()
            if time.time() > end: raise RuntimeError(f"no control: {last}")
            time.sleep(0.2)
    def ask(self, method, params):
        self.i += 1; self.pipe.write((json.dumps({"id": self.i, "method": method, "params": params}) + "\n").encode())
        while True:
            line = b""
            while not line.endswith(b"\n"):
                c = self.pipe.read(1)
                if not c: raise RuntimeError("the control pipe closed")
                line += c
            said = json.loads(line)
            if said.get("id") == self.i: return said
def session():
    tab = dict(id="t0", windowId="w1", profileId="default", url="about:blank", title="Tab", favicon=None, pinned=False, muted=False, zoom=1, customTitle=None, customIcon=None, pinnedUrl=None, openerId=None, createdAt=1, lastActiveAt=1)
    return dict(version=2, profiles={"default": dict(id="default", name="Personal", color="blue", icon=None, createdAt=0)}, profileOrder=["default"], windows=[dict(id="w1", profileId="default", incognito=False, sidebarOpen=True, frame=[80, 80, 1280, 800], createdAt=1, tabIds=["t0"], activeTabIds={"default": "t0"})], windowOrder=["w1"], focusedWindowId="w1", tabs=[tab], groups=[], splits=[], closedTabs=[], closedWindows=[], closedGroups=[], cleanedTabs=[], settings=dict(cliControl=True, restoreSession=True, warnBeforeQuitting=False))
def run(side, app, case):
    data = pathlib.Path(tempfile.mkdtemp(dir=work)) / "data"; data.mkdir(); starts, temp = data / "launch-starts.txt", data / "launch-starts.txt.tmp"; count = lambda: starts.read_text().strip() if starts.exists() else "missing"
    (data / "session.json").write_text(json.dumps(session())); (data / "onboarding.json").write_text('{"version":1,"completedAt":1}'); (data / "telemetry.json").write_text('{"sharing":false,"installId":null,"decidedAt":1,"askDoneAt":1}')
    env = dict(os.environ, ARDIA_BACKGROUND="1", ARDIA_DATA_DIR=str(data), RUST_LOG="warn", ARDIA_REMOTE_DEBUGGING_PORT=str(9400 + os.getpid() % 500)); began = time.time(); said = []
    p = subprocess.Popen([app, "--no-onboarding"], env=env, stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
    try:
        c = Control(data); said.append(f"count at the start {count()}")
        def quit_it(): threading.Thread(target=lambda: c.pipe.write(b'{"id":99,"method":"quit","params":{}}\n'), daemon=True).start()
        if case == "quit early": quit_it(); p.wait(60)
        elif case == "killed early": p.kill(); p.wait(30)
        elif case == "normal":
            end = time.time() + 40
            while count() != "0" and time.time() < end: time.sleep(0.1)
            said.append(f"settled {time.time() - began:.0f} s after the start"); p.kill(); p.wait(30)
        else:
            hold = Hold(temp)
            if not hold.reached(60): raise RuntimeError("nobody opened the file")
            said.append(f"file held {time.time() - began:.0f} s after the start"); wait = 6 if case == "held" else 3; threading.Timer(wait, hold.release).start(); t = time.time()
            if case == "held": a = c.ask("windows", {}); said.append(f"{'ANSWER' if 'result' in a else 'NO ANSWER: ' + a['error']['message'][:40]} after {time.time() - t:.2f} s"); time.sleep(max(0, 7 - time.time() + t)); said.append(f"count {count()}"); quit_it(); p.wait(60)
            else: quit_it(); p.wait(90); said.append(f"quit took {time.time() - t:.2f} s (file held for {wait})")
        said.append(f"code {p.returncode}, count at the end {count()}")
        print(f"row: {side:4} {case:16} " + ", ".join(said), flush=True); return True
    except Exception as e: print(f"row: FAILED {side} {case} {e!r} after {said} code {p.poll()}", flush=True); return False
    finally:
        subprocess.run(["taskkill", "/F", "/T", "/PID", str(p.pid)], capture_output=True)
good = True
for turn in range(int(sys.argv[2])):
    for case in ("held", "quit while held", "quit early", "killed early", "normal"):
        for side, app in sides if turn % 2 == 0 else sides[::-1]: good &= run(side, app, case)
sys.exit(0 if good else 1)
