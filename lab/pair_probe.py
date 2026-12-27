import ctypes, sqlite3
from ctypes import wintypes
import http.server, json, os, pathlib, shutil, socketserver, struct, subprocess, sys, threading, time

APPS, OUT = {"before": pathlib.Path(sys.argv[1]), "after": pathlib.Path(sys.argv[2])}, pathlib.Path(sys.argv[3])
ROUNDS = int(os.environ.get("ROUNDS", "3"))
WAYS = os.environ.get("WAYS", "quit raise-main raise-all").split()
OUT.mkdir(parents=True, exist_ok=True)
CPUS = os.cpu_count() or 4

kernel = ctypes.WinDLL("kernel32", use_last_error=True)
ntdll = ctypes.WinDLL("ntdll")
for name in ("OpenProcess", "OpenThread", "GetCurrentProcess", "LocalFree"):
    getattr(kernel, name).restype = ctypes.c_void_p
kernel.OpenProcess.argtypes = kernel.OpenThread.argtypes = [wintypes.DWORD, wintypes.BOOL, wintypes.DWORD]
kernel.CloseHandle.argtypes = [ctypes.c_void_p]
kernel.SetPriorityClass.argtypes = [ctypes.c_void_p, wintypes.DWORD]
kernel.SetThreadPriority.argtypes = [ctypes.c_void_p, ctypes.c_int]
kernel.GetThreadDescription.argtypes = [ctypes.c_void_p, ctypes.POINTER(ctypes.c_void_p)]
kernel.LocalFree.argtypes = [ctypes.c_void_p]
ntdll.NtQuerySystemInformation.argtypes = [ctypes.c_ulong, ctypes.c_void_p, ctypes.c_ulong, ctypes.POINTER(ctypes.c_ulong)]
kernel.SetProcessAffinityMask.argtypes = [ctypes.c_void_p, ctypes.c_size_t]
kernel.SetPriorityClass(kernel.GetCurrentProcess(), 0x80)
buffer = ctypes.create_string_buffer(8 << 20)
STATES = ["Init", "Ready", "Running", "Standby", "Terminated", "Waiting", "Transition", "DeferredReady", "GateWait", "WaitProcInSwap"]
NOT_RUNNING_BUT_READY = {1, 3, 7}


def snapshot():
    size = ctypes.c_ulong()
    status = ntdll.NtQuerySystemInformation(5, buffer, len(buffer), ctypes.byref(size))
    if status:
        raise OSError(f"NtQuerySystemInformation {status & 0xFFFFFFFF:#x}")
    raw, at, found = buffer.raw[: size.value], 0, {}
    while True:
        following, count = struct.unpack_from("<II", raw, at)
        pid, parent = struct.unpack_from("<QQ", raw, at + 0x50)
        threads = {}
        for index in range(count):
            t = at + 0x100 + index * 0x50
            used_kernel, used_user = struct.unpack_from("<QQ", raw, t)
            thread_id, = struct.unpack_from("<Q", raw, t + 0x30)
            priority, base, switches, state, reason = struct.unpack_from("<iiIII", raw, t + 0x38)
            threads[thread_id] = (state, reason, priority, base, switches, (used_kernel + used_user) // 10000)
        found[pid] = (parent, threads)
        if not following:
            return found
        at += following


names = {}


def name_of(thread_id):
    if thread_id in names:
        return names[thread_id]
    handle, text = kernel.OpenThread(0x0800, False, thread_id), ctypes.c_void_p()
    if handle:
        if kernel.GetThreadDescription(handle, ctypes.byref(text)) >= 0 and text.value:
            names[thread_id] = ctypes.wstring_at(text.value) or "unnamed"
            kernel.LocalFree(text)
        kernel.CloseHandle(handle)
    return names.get(thread_id, "unnamed")


LATE = b"<!doctype html><title>late</title><script>document.cookie='late=1;max-age=999999'</script>late"
PAGE = b"<!doctype html><title>page</title><script>localStorage.a=Date.now();document.cookie='a=1;max-age=999999'</script><p>page"
if os.environ.get("CHAT"):
    PAGE = PAGE.replace(b"</script>", b";setInterval(()=>{document.title=Math.random();document.cookie='a='+Math.random();fetch('/x'+Math.random()).catch(()=>0)},5)</script>")


class Site(http.server.BaseHTTPRequestHandler):
    def do_GET(self):
        self.send_response(200)
        self.send_header("content-type", "text/html")
        self.end_headers()
        self.wfile.write(LATE if self.path == "/late" else PAGE)
        if self.path == "/late":
            late.set()

    def log_message(self, *_):
        pass


class Local(http.server.ThreadingHTTPServer):
    def server_bind(self):
        socketserver.TCPServer.server_bind(self)
        self.server_name, self.server_port = self.server_address[:2]


late = threading.Event()
server = Local(("127.0.0.1", 0), Site)
threading.Thread(target=server.serve_forever, daemon=True).start()
SITE = f"http://127.0.0.1:{server.server_port}/"


class Control:
    def __init__(self, data):
        self.node = subprocess.Popen(["node", str(pathlib.Path(__file__).with_name("pipe.mjs")), str(data)], stdin=subprocess.PIPE, stdout=subprocess.PIPE, stderr=open(OUT / "pipe.log", "ab"))
        time.sleep(0.7)
        self.rest, self.n = b"", 0
        self("hello", protocol=4)

    def __call__(self, method, **params):
        self.n += 1
        self.node.stdin.write((json.dumps({"id": self.n, "method": method, "params": params}) + "\n").encode())
        self.node.stdin.flush()
        while True:
            while b"\n" in self.rest:
                line, self.rest = self.rest.split(b"\n", 1)
                reply = json.loads(line)
                if reply.get("id") == self.n:
                    if reply.get("error"):
                        raise RuntimeError(f"{method}: {reply['error']}")
                    return reply.get("result")
            chunk = os.read(self.node.stdout.fileno(), 1 << 16)
            if not chunk:
                raise RuntimeError(f"{method}: closed")
            self.rest += chunk


STATE = {"version": 2, "profiles": {"default": {"id": "default", "name": "Personal", "color": "#007AFF", "icon": None, "createdAt": 1}}, "profileOrder": ["default"],
         "windows": [{"id": "w1", "profileId": "default", "incognito": False, "sidebarOpen": True, "frame": [20, 40, 960, 600], "createdAt": 1, "tabIds": [], "activeTabIds": {}}],
         "windowOrder": ["w1"], "focusedWindowId": "w1", "tabs": [], "groups": [], "splits": [], "closedTabs": [], "closedWindows": [], "closedGroups": [], "cleanedTabs": [],
         "settings": {"defaultProfileId": "default", "onboardingCompleted": True, "restoreSession": True, "warnBeforeQuitting": False, "warnBeforeClosingWindow": False, "cliControl": True}}


def start(data, APP):
    env = dict(os.environ, RUST_LOG="info", ARDIA_DATA_DIR=str(data), ARDIA_TEST_TELEMETRY_ENDPOINT="http://127.0.0.1:9/x")
    child = subprocess.Popen([str(APP / "Ardia.exe"), "--no-onboarding"], cwd=APP, env=env, stdin=subprocess.DEVNULL, stdout=open(OUT / f"{data.name}.log", "ab"), stderr=subprocess.STDOUT)
    time.sleep(3)
    last = None
    for _ in range(80):
        try:
            control = Control(data)
            control("status")
            return control, child
        except (OSError, RuntimeError, ValueError) as problem:
            last = problem
            time.sleep(0.5)
    print((OUT / f"{data.name}.log").read_text(errors="replace")[-3000:], (OUT / "pipe.log").read_text(errors="replace")[-600:], sorted(p.name for p in data.iterdir()), child.poll(), flush=True)
    raise RuntimeError(f"no answer: {last!r}")


def kinds(main):
    text = subprocess.run(["powershell", "-NoProfile", "-Command", "Get-CimInstance Win32_Process | % { \"$($_.ProcessId)`t$($_.ParentProcessId)`t$($_.CommandLine)\" }"], capture_output=True, text=True).stdout
    rows = [line.split("\t", 2) for line in text.splitlines() if line.count("\t") == 2]
    found = {main: "browser"}
    for _ in range(4):
        for pid, parent, command in rows:
            if int(parent) in found and int(pid) not in found:
                kind = next((part.split("=", 1)[1] for part in command.split() if part.startswith("--type=")), command.split("\\")[-1][:20])
                sub = next((part.split("=", 1)[1].split(".")[-1] for part in command.split() if part.startswith("--utility-sub-type=")), "")
                found[int(pid)] = f"{kind}{':' + sub if sub else ''}{' ext' if '--extension-process' in command else ''}"
    return found


def raise_low(pid, threads, whole):
    if whole:
        handle = kernel.OpenProcess(0x0200, False, pid)
        if handle:
            kernel.SetPriorityClass(handle, 0x20)
            kernel.CloseHandle(handle)
    done = 0
    for thread_id, (_, _, _, base, _, _) in threads.items():
        if base < 8:
            handle = kernel.OpenThread(0x0400, False, thread_id)
            if handle:
                done += bool(kernel.SetThreadPriority(handle, 0x20000))
                done += bool(kernel.SetThreadPriority(handle, 0))
                kernel.CloseHandle(handle)
    return done


closing = {}


def boost(thread_id):
    handle = kernel.OpenThread(0x0400, False, thread_id)
    done = bool(handle) and bool(kernel.SetThreadPriority(handle, 15))
    if handle:
        kernel.CloseHandle(handle)
    return done


def watch(child, family, way):
    walker, due, AGAIN = None, [], [1.0]
    stuck, others, freed = [], False, None
    closing.clear()
    closing.update(io=None, since=None, longest=0, began=None)
    began, sent = time.monotonic(), time.time()
    events, waiting_since, before, seen_low = [], {}, {}, {}
    main_thread, main_last, starved = None, None, {}
    gone, shapes, raised_once, main_steps = None, {}, set(), []
    while time.monotonic() - began < 60:
        at = round(time.monotonic() - began, 3)
        now = snapshot()
        for pid, (parent, _) in now.items():
            if parent in family and pid not in family and parent != 0:
                family[pid] = "new child"
                events.append([at, f"new child of {family[parent]}"])
        for pid, kind in family.items():
            threads = now.get(pid, (0, {}))[1]
            old = before.get(pid)
            if old is not None:
                for thread_id in old.keys() - threads.keys():
                    if threads or pid == child.pid:
                        events.append([at, f"{kind} thread gone: {name_of(thread_id)}"])
                if old and not threads:
                    events.append([at, f"PROCESS GONE {kind} {pid}"])
            before[pid] = threads
            for thread_id, (state, reason, priority, base, switches, used) in threads.items():
                label = f"{kind} / {name_of(thread_id)}"
                since = waiting_since.get(thread_id)
                if since is None or since[1] != switches or state not in NOT_RUNNING_BUT_READY:
                    if since and since[2] in NOT_RUNNING_BUT_READY and at - since[0] >= 0.3:
                        starved.setdefault(label, []).append([since[0], round(at - since[0], 2), since[3]])
                    waiting_since[thread_id] = (at, switches, state, base)
            net, mine = "NetworkService" in kind, pid == child.pid
            if way == "raise-all" or (net and way in ("raise-net", "raise-net-once")) or (mine and way == "raise-main") or ((net or mine) and way == "raise-both"):
                if way != "raise-net-once" or pid not in raised_once:
                    raised_once.add(pid)
                    raise_low(pid, threads, way == "raise-all")
            if net or mine:
                bases = {}
                for _, _, _, base, _, _ in threads.values():
                    bases[base] = bases.get(base, 0) + 1
                shape = (kind, json.dumps(dict(sorted(bases.items()))))
                if shape != shapes.get(pid):
                    shapes[pid] = shape
                    events.append([at, f"{kind} threads by base priority {shape[1]}"])
        threads = before.get(child.pid, {})
        if threads:
            if main_thread is None:
                main_thread = next((t for t in threads if name_of(t) == "CrBrowserMain"), min(threads))
            row = threads.get(main_thread)
            if row and (main_last is None or row[4] != main_last[1]):
                if main_last and at - main_last[0] >= 0.3:
                    events.append([main_last[0], f"MAIN still for {at - main_last[0]:.2f} s: {STATES[main_last[2]]} reason {main_last[3]} cpu {row[5] - main_last[4]} ms"])
                main_last = (at, row[4], row[0], row[1], row[5])
            if row and int(at * 2) != (main_steps[-1][0] if main_steps else -1):
                main_steps.append([int(at * 2), at, STATES[row[0]], row[1], row[4], row[5]])
        if closing["io"] is None:
            closing["io"] = next((t for t in threads if name_of(t) == "Chrome_IOThread"), None)
        io = closing["io"] if closing["io"] in threads else None
        if io and threads[io][0] == 5 and threads[io][1] == 4:
            closing["since"] = closing["since"] or at
            if at - closing["since"] > closing["longest"]:
                closing["longest"], closing["began"] = round(at - closing["since"], 3), closing["since"]
        elif io and closing["since"] and closing["longest"] < at - closing["since"]:
            closing["longest"] = round(at - closing["since"], 3)
            closing["since"] = None
        else:
            closing["since"] = None
        if AGAIN and at >= AGAIN[0] and io:
            AGAIN.pop(0)
            import stacks
            walker = stacks.Stacks(child.pid)
            events.append([at, "STACK IO\n" + "\n".join("      " + line for line in walker.of(io))])
            stuck = [(pid, t) for pid, kind in family.items() if pid != child.pid for t, r in before.get(pid, {}).items() if r[0] in NOT_RUNNING_BUT_READY and r[1] == 32]
            events.append([at, "INTERRUPTED " + json.dumps([[family[pid], pid, name_of(t), *before[pid][t][1:4]] for pid, t in stuck])])
        if walker and not others and at >= 1.05 and not os.environ.get('PLAIN'):
            others = True
            count = sum(boost(t) for pid in family if pid != child.pid for t, r in before.get(pid, {}).items() if r[3] < 8 and (pid, t) not in stuck)
            events.append([at, f"RAISED {count} other threads"])
        if walker and stuck and freed is None and at >= 2.5 and not os.environ.get('PLAIN'):
            freed = at
            events.append([at, f"RAISED the interrupted {[boost(t) for _, t in stuck]}"])
        if walker and due and at >= due[0] and main_thread:
            due.pop(0)
            events.append([at, "MAIN STACK\n" + "\n".join("      " + line for line in walker.of(main_thread))])
            network = next((pid for pid, kind in family.items() if "NetworkService" in kind), None)
            left = before.get(network, {})
            events.append([at, f"network threads left: {[[name_of(t), STATES[r[0]], r[1], r[2], r[3]] for t, r in left.items()][:30]}"])
        if child.poll() is not None or (not threads and at > 0.2):
            gone = at
            break
        time.sleep(0.01)
    alive = {thread_id for threads in before.values() for thread_id in threads}
    for thread_id, (since, _, state, base) in waiting_since.items():
        if thread_id not in alive:
            continue
        if state in NOT_RUNNING_BUT_READY and (gone or 60) - since >= 0.3:
            starved.setdefault("until the end " + name_of(thread_id), []).append([since, round((gone or 60) - since, 2), base])
    events.append([99, "main thread each half second [at, state, reason, switches, cpu ms]: " + json.dumps([step[1:] for step in main_steps])])
    if walker:
        print('STALL', json.dumps({'gone': gone, 'interrupted': len(stuck), 'raised_others_at': 1.05, 'raised_interrupted_at': freed}), flush=True)
    return sent, gone, sorted(events, key=lambda event: event[0]), starved


def one(turn, side, load):
    way = "quit"
    data = pathlib.Path(os.environ["LOCALAPPDATA"]) / "Temp" / f"q{int(time.time())}"
    data.mkdir()
    (data / "session.json").write_text(json.dumps(STATE))
    (data / "telemetry.json").write_text(json.dumps({"version": 2, "sharing": False, "installId": "99999999-2222-4333-8444-555555555555", "decidedAt": 1, "askDoneAt": 1, "epoch": "q", "crashCursor": 1}))
    control, child = start(data, APPS[side])
    for number in range(int(os.environ.get('TABS', '3'))):
        control("new_tab", url=f"{SITE}{number}")
    time.sleep(3)
    busy = [subprocess.Popen([sys.executable, "-c", "while True: pass"]) for _ in range(CPUS if load else 0)]
    time.sleep(1.5)
    family = kinds(child.pid)
    names.clear()
    for pid in list(family):
        for thread_id in snapshot().get(pid, (0, {}))[1]:
            name_of(thread_id)

    late.clear()
    control("new_tab", url=f"{SITE}late")
    late.wait(20)
    time.sleep(1)
    tied = 0
    if os.environ.get("TIE"):
        for pid in family:
            handle = kernel.OpenProcess(0x0200, False, pid)
            if handle:
                tied += bool(kernel.SetProcessAffinityMask(handle, int(os.environ["TIE"], 0)))
                kernel.CloseHandle(handle)
    control("bookmarks.addFolder", title="LateFolder")
    time.sleep(0.2)

    aimed = None
    if os.environ.get("AIM") and load:
        began, seen = time.monotonic(), {}
        while aimed is None and time.monotonic() - began < 20:
            now, held = snapshot(), {}
            for pid, kind in family.items():
                if kind.startswith("renderer"):
                    for thread_id, (state, reason, _, base, switches, _) in now.get(pid, (0, {}))[1].items():
                        if state == 1 and reason == 32 and base < 8 and name_of(thread_id) == "Chrome_ChildIOThread":
                            held[thread_id] = switches
            if any(seen.get(thread_id) == switches for thread_id, switches in held.items()):
                aimed = round(time.monotonic() - began, 2)
            seen = held
            if aimed is None:
                time.sleep(0.015)

    def ask():
        try:
            control("quit")
        except (OSError, RuntimeError):
            pass

    threading.Thread(target=ask, daemon=True).start()
    sent, gone, events, starved = watch(child, family, way)
    for one_busy in busy:
        one_busy.kill()
    for pid in family:
        subprocess.run(["taskkill", "/F", "/PID", str(pid)], capture_output=True)
    control.node.kill()
    kept = {}
    for file in (data / "Chromium").rglob("Cookies"):
        try:
            copy = OUT / f"{data.name}-cookies"
            shutil.copy(file, copy)
            kept["cookie"] = kept.get("cookie", 0) + sqlite3.connect(copy).execute("select count(*) from cookies where name='late'").fetchone()[0]
        except (OSError, sqlite3.Error) as problem:
            kept["cookie_problem"] = repr(problem)[:120]
    kept["folder"] = any("LateFolder" in file.read_text(errors="replace") for file in (data / "Chromium").rglob("Bookmarks"))
    kept["tab"] = "/late" in (data / "session.json").read_text(errors="replace")
    said = [line[:200] for line in (OUT / f"{data.name}.log").read_text(errors="replace").splitlines() if "[quit]" in line or "engine is stopping" in line or "quit" in line.lower()]
    print("RESULT", json.dumps({"side": side, **kept, "load": load, "try": turn, "gone_s": gone, "close_s": closing.get("longest"), "close_at": closing.get("began"), "sent": round(sent, 3), "processes": len(family), "tied": tied, "aimed": aimed}), flush=True)
    if not gone or gone < 1:
        events, starved, said = [], {}, []
    for at, what in events:
        print(f"  EVENT {side} {turn} {at:7.3f} {what}")
    for label, times in sorted(starved.items(), key=lambda item: ("Network" not in item[0], "browser" not in item[0], -sum(t[1] for t in item[1])))[:24]:
        print(f"  STARVED {side} {turn} {label}: {times[:8]}")
    for line in said[-24:]:
        print(f"  APP {side} {turn} {line}")
    sys.stdout.flush()
    time.sleep(1)
    shutil.rmtree(data, ignore_errors=True)


print("CPUS", CPUS, flush=True)
for line in subprocess.run(["powershell", "-NoProfile", "-Command", "Get-Process | ? { $_.ProcessName -match 'runner|blacksmith' } | % { try { $_.PriorityClass = 'High' } catch {}; \"$($_.ProcessName) $($_.PriorityClass)\" }"], capture_output=True, text=True).stdout.splitlines():
    print("RUNNER", line, flush=True)
plan = [(0, side, 0) for side in ("before", "after")] * int(os.environ.get("CALM", "1"))
for turn in range(1, ROUNDS + 1):
    plan += [(turn, side, 1) for side in (("before", "after") if turn % 2 else ("after", "before"))]
if os.environ.get("ONLY"):
    plan = [(turn, os.environ["ONLY"], 1) for turn in range(1, ROUNDS + 1)]
for turn, side, load in plan:
    try:
        one(turn, side, load)
    except Exception as problem:
        print("RESULT", json.dumps({"side": side, "try": turn, "load": load, "problem": repr(problem)[:300]}), flush=True)
