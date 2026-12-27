import socket, threading, importlib.machinery, importlib.util, os, pathlib, random, subprocess, sys, time, urllib.request, base64
loader = importlib.machinery.SourceFileLoader("fa", "scripts/agent/film-android")
fa = importlib.util.module_from_spec(importlib.util.spec_from_loader("fa", loader)); loader.exec_module(fa)
API = sys.argv[1]; USER, PASSWORD = "admin", "lab-" + os.urandom(6).hex(); BASE = "http://127.0.0.1:8080"
OUT = fa.OUT; OUT.mkdir(parents=True, exist_ok=True)
say = lambda *a: print("LAB", time.strftime("%H:%M:%S"), *a, flush=True)
sh = lambda c, **k: subprocess.run(c, shell=True, text=True, capture_output=True, **k)
def dav(method, path, data=None):
    q = urllib.request.Request(f"{BASE}/remote.php/dav/files/{USER}/{urllib.request.quote(path)}", data=data, method=method)
    q.add_header("Authorization", "Basic " + base64.b64encode(f"{USER}:{PASSWORD}".encode()).decode())
    if method == "PROPFIND": q.add_header("Depth", "infinity" if data is None else "1")
    return urllib.request.urlopen(q, timeout=60).read()
def server():
    r = sh(f"docker run -d --name nc -p 8080:80 -e SQLITE_DATABASE=nc -e NEXTCLOUD_ADMIN_USER={USER} -e NEXTCLOUD_ADMIN_PASSWORD={PASSWORD} -e NEXTCLOUD_TRUSTED_DOMAINS='10.0.2.2:8080 10.0.2.2:8081 10.0.2.2 127.0.0.1:8080 localhost' nextcloud:stable-apache"); say("docker", r.returncode, r.stderr[-300:])
    for _ in range(150):
        try:
            if b'"installed":true' in urllib.request.urlopen(BASE + "/status.php", timeout=5).read(): break
        except Exception: pass
        time.sleep(2)
    say("server", urllib.request.urlopen(BASE + "/status.php").read().decode())
    sh("docker exec -u www-data nc php occ config:system:set ratelimit.protection.enabled --value=false --type=boolean")
    sh("docker exec -u www-data nc php occ app:disable firstrunwizard")
    chain = "Ardia Sync/" + "m" * 26
    dav("MKCOL", "Ardia Sync"); dav("MKCOL", chain)
    for n in range(6):
        scope = f"{chain}/{chr(97 + n) * 26}"; dav("MKCOL", scope)
        for f in range(5): dav("PUT", f"{scope}/seed-{n}-{f}.nns", os.urandom(random.randint(800, 6000)))
    say("seeded 6 scopes with 5 files each")
def tree():
    import xml.etree.ElementTree as E
    r = sh("docker exec nc sh -c \"cd '/var/www/html/data/admin/files/Ardia Sync' && find . -type f -printf '%s %P\\n' | sort -k2 | grep -v seed-\"")
    return r.stdout.strip()
def words(d):
    try: return [t for n in d.screen().iter("node") for t in (n.get("text"), n.get("content-desc")) if t][:40]
    except Exception as e: return [str(e)]
def tap(d, *labels, tries=8, need=True):
    for _ in range(tries):
        for l in labels:
            spot = fa.found(d.screen(), l)
            if spot: d.shell(f"input tap {spot[0]} {spot[1]}"); say("tapped", l); time.sleep(1.5); return True
        time.sleep(1.5)
    say("NOT FOUND" if need else "absent", labels, words(d)); return False
def shot(d, name): (OUT / f"{name}.png").write_bytes(d.adb("exec-out", "screencap", "-p", binary=True))
def slow():
    def pump(a, b, wait):
        try:
            while data := a.recv(65536): time.sleep(wait); b.sendall(data)
        except OSError: pass
        for x in (a, b):
            try: x.shutdown(socket.SHUT_RDWR)
            except OSError: pass
    s = socket.create_server(("0.0.0.0", 8081))
    while True:
        c, _ = s.accept(); u = socket.create_connection(("127.0.0.1", 8080))
        threading.Thread(target=pump, args=(c, u, 0.3), daemon=True).start(); threading.Thread(target=pump, args=(u, c, 0.1), daemon=True).start()
def sign_in(d):
    d.adb("install", "-g", os.environ["NC_APK"], limit=300); d.shell("appops set com.nextcloud.client MANAGE_EXTERNAL_STORAGE allow", may_fail=True)
    port = 8080
    if os.environ.get("SLOW"): threading.Thread(target=slow, daemon=True).start(); port = 8081; time.sleep(1); t = time.time(); urllib.request.urlopen("http://127.0.0.1:8081/status.php").read(); say("slow: one request takes", round(time.time() - t, 2), "s")
    url = f"nc://login/server:http://10.0.2.2:{port}&user:{USER}&password:{PASSWORD}"
    for attempt in range(5):
        d.shell("am force-stop com.nextcloud.client"); d.shell(f"am start -W -a android.intent.action.VIEW -d '{url}' com.nextcloud.client", may_fail=True); time.sleep(10)
        for i in range(5):
            w = words(d); say("attempt", attempt, "screen", w[:12]); shot(d, f"signin-{attempt}-{i}")
            if "Ardia Sync" in w: break
            if not w or w[0] == "the screen couldn't be read": break
            if not tap(d, "Yes", "Skip", "Allow", "OK", "Not now", "Close", tries=1, need=False): time.sleep(4)
        if "Account {" in d.shell("dumpsys account | grep -m3 'type=nextcloud'", may_fail=True): break
    else: raise RuntimeError("Nextcloud never signed in")
    say("signed in")
def pick(d):
    time.sleep(3); shot(d, "picker-0"); say("picker", words(d))
    tap(d, "Show roots"); shot(d, "picker-roots"); say("roots", words(d))
    tap(d, "Nextcloud", USER); time.sleep(3); say("in root", words(d)); tap(d, "Ardia Sync"); time.sleep(3); shot(d, "picker-folder"); say("in folder", words(d))
    tap(d, "USE THIS FOLDER", "Use this folder"); tap(d, "ALLOW", "Allow")
def main():
    server()
    fa.run(["sudo", "chmod", "666", "/dev/kvm"]); fa.run(["sudo", "rm", "-rf", "/usr/share/dotnet", "/opt/ghc", "/usr/local/share/boost"])
    sdk = pathlib.Path(os.environ["ANDROID_HOME"]); os.environ["PATH"] = f"{sdk}/platform-tools:" + os.environ["PATH"]
    image = fa.install_sdk(sdk, API); say("sdk ready")
    apks = fa.build("lab", pathlib.Path("film/Probe.kt").read_text()); say("app built")
    d = fa.Device(); emulator = fa.boot(sdk, image, d); say("booted", d.shell("getprop ro.build.version.release").strip())
    sign_in(d)
    for n in ("app-debug.apk", "app-debug-androidTest.apk"): d.adb("install", "-g", str(apks / n), limit=240)
    d.shell("logcat -G 16M; logcat -c")
    run = subprocess.Popen(["adb", "-s", f"emulator-{fa.PORT}", "shell", f"am instrument -w -e class com.ardia.android.film.Probe {fa.RUNNER}"], stdout=subprocess.PIPE, text=True)
    until = time.monotonic() + 60
    while "picker open" not in d.shell("logcat -d -s Probe") and time.monotonic() < until: time.sleep(1)
    pick(d)
    try: said = run.communicate(timeout=600)[0]
    except subprocess.TimeoutExpired: run.kill(); said = "the probe took over 10 minutes"
    say("instrument", said[-600:].replace("\n", " | "))
    for line in d.shell("logcat -d -s Probe").splitlines(): print("PROBE", line[31:], flush=True)
    print("SERVER HAS"); print(tree())
    (OUT / "logcat.txt").write_text(d.shell("logcat -d", 120)); print("NEXTCLOUD APP SAYS")
    import re
    pid = [l for l in (OUT / "logcat.txt").read_text().splitlines() if re.search(r"DocumentsStorage|DocumentOpener|DocumentCreator|DocumentEditor|FileUpload|UploadFile|DownloadFile|RenameFile", l)]
    print("\n".join(l[6:260] for l in pid[:260]))
if __name__ == "__main__": main()
