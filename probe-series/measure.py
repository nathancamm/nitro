import contextlib, importlib.util, io, os, pathlib, shutil, sys, time
sys.path.insert(0, "scripts/engine")
label, path = sys.argv[1], sys.argv[2]
spec = importlib.util.spec_from_file_location("checker", path); checker = importlib.util.module_from_spec(spec); spec.loader.exec_module(checker)
spent, calls = {}, {}
def timed(name, real):
    def call(*args, **kwargs):
        start = time.perf_counter()
        try: return real(*args, **kwargs)
        finally: spent[name] = spent.get(name, 0) + time.perf_counter() - start; calls[name] = calls.get(name, 0) + 1
    return call
def opened(url, *args, **kwargs):
    host = (url if isinstance(url, str) else url.full_url).split("/")[2]; calls["request " + host] = calls.get("request " + host, 0) + 1
    return real_open(url, *args, **kwargs)
if os.environ.get("OFFLINE"): checker.FETCH_ATTEMPTS = 1
real_open = checker.urllib.request.urlopen; checker.urllib.request.urlopen = opened
real_git = checker.packer.pinned_git
def git(checkout, *args, **kwargs):
    if args[0] == "fetch": calls["git fetch"] = calls.get("git fetch", 0) + 1
    return real_git(checkout, *args, **kwargs)
checker.packer.pinned_git = git
checker.download = timed("downloads", checker.download); checker.packer.helium_checkout = timed("helium", checker.packer.helium_checkout)
sys.argv = ["series-zero-fuzz.py", "--platform", "all", "--offsets", "warn"]; start = time.perf_counter(); out = io.StringIO()
with contextlib.redirect_stdout(out):
    try: checker.main(); code = 0
    except SystemExit as end: code = end.code
total = time.perf_counter() - start
print(f"row: {label:22} exit {code} total {total:5.1f} s, " + ", ".join(f"{k} {v:.1f} s" for k, v in sorted(spent.items())) + "; " + ", ".join(f"{k} x{v}" for k, v in sorted(calls.items())), flush=True)
if code: print("row:   " + next((l for l in out.getvalue().splitlines() if l.startswith("error")), "")[:230], flush=True)
