import json, os, pathlib, shutil, subprocess, sys, time
sys.argv = ["lab", sys.argv[1]]; sys.path.insert(0, "film")
import lab
from lab import fa, say, sh, dav, tap, shot, words, OUT
ROOT = fa.ROOT; SRC = ROOT / "apps/android/app/src/main/kotlin/com/ardia/android/sync/DocumentSyncFolder.kt"
V = ROOT / "crates/ardia-mobile-sync/tests/vectors"; CHAIN = "h2zf35mqk7uz4achercqnm7zbm"
PHRASE = json.loads((V / "crypto.json").read_text())["chains"]["ordinary"]["phrase"]
def fill():
    try: dav("DELETE", "Ardia Sync")
    except Exception as e: say("nothing to clear", e)
    dav("MKCOL", "Ardia Sync"); dav("MKCOL", f"Ardia Sync/{CHAIN}")
    for scope in sorted((V / "rust-folder" / CHAIN).iterdir()):
        dav("MKCOL", f"Ardia Sync/{CHAIN}/{scope.name}")
        for f in scope.iterdir(): dav("PUT", f"Ardia Sync/{CHAIN}/{scope.name}/{f.name}", f.read_bytes())
    old = (V / "rust-folder" / CHAIN); return {f"{CHAIN}/{f.parent.name}/{f.name}" for f in old.rglob("*.nns")}
def side(d, name, apks):
    old = fill(); say(name, "folder ready with", len(old), "files")
    said = fa.prepare_app(d, name, apks, []); say("prepared", said)
    d.shell("am force-stop com.nextcloud.client"); d.shell("monkey -p com.nextcloud.client -c android.intent.category.LAUNCHER 1"); time.sleep(6); tap(d, "Ardia Sync"); time.sleep(5); say("nextcloud shows", words(d)[:20]); d.shell("input keyevent KEYCODE_HOME"); time.sleep(62)
    d.shell("logcat -c"); d.start(f"-n {fa.LAUNCHER}"); time.sleep(6); say("start", words(d))
    if not tap(d, "Settings", tries=2, need=False): tap(d, "Menu", "More", "Open menu"); tap(d, "Settings")
    tap(d, "Sync With Computer"); say("sync page", words(d)); shot(d, f"{name}-0-start")
    rec = subprocess.Popen(["adb", "-s", f"emulator-{fa.PORT}", "shell", "screenrecord --size 720x1560 --bit-rate 6000000 --time-limit 175 /sdcard/film.mp4"]); time.sleep(2)
    tap(d, "Connect to Your Computer"); tap(d, "Enter Recovery Phrase"); tap(d, "Enter your 24-word", "Recovery Phrase")
    d.shell(f"input text '{PHRASE.replace(' ', '%s')}'"); time.sleep(1)
    if not tap(d, "Use Phrase", tries=2): d.shell("input keyevent KEYCODE_BACK"); tap(d, "Use Phrase")
    time.sleep(1); ("mInputShown=true" in d.shell("dumpsys input_method", may_fail=True)) and d.shell("input keyevent KEYCODE_BACK"); tap(d, "Choose Folder", "Choose the Folder", "Choose Sync Folder")
    time.sleep(3)
    for _ in range(5):
        if tap(d, "Ardia Sync", tries=2, need=False): break
        tap(d, "Show roots", tries=2); time.sleep(1.5); tap(d, "Nextcloud", tries=2); time.sleep(4)
    else: raise RuntimeError("the folder never showed up in the picker")
    time.sleep(3); tap(d, "USE THIS FOLDER", "Use this folder"); tap(d, "ALLOW", "Allow")
    t = time.time()
    calm = 0
    while time.time() - t < 85 and calm < 3:
        w = words(d)[:9]; say(name, round(time.time() - t), "s", w); calm = 0 if any("Syncing" in x or "Connecting" in x for x in w) or "Sync With Computer" not in w else calm + 1; time.sleep(2)
    shot(d, f"{name}-1-end"); d.shell("pkill -INT screenrecord", may_fail=True); rec.wait(timeout=30); d.adb("pull", "/sdcard/film.mp4", str(OUT / f"{name}.mp4"), limit=120)
    time.sleep(8); (OUT / f"{name}-logcat.txt").write_text(d.shell("logcat -d", 120))
    for l in d.shell("logcat -d -s ArdiaSync").splitlines()[-25:]: say("ArdiaSync", l[31:])
    listing = sh(f"docker exec nc sh -c \"cd '/var/www/html/data/admin/files/Ardia Sync' && find . -type f -printf '%s %P\\n'\"").stdout.split("\n")
    new = [l for l in listing if l and l.split(" ", 1)[1] not in old]; empty = [l for l in new if l.startswith("0 ")]
    say("RESULT", name, "status", [w for w in words(d) if "ync" in w or "reach" in w][:4], "| new files on the server", len(new), "| of them empty", len(empty)); [print("NEW", name, l, flush=True) for l in new]
def main():
    lab.server(); fa.run(["sudo", "chmod", "666", "/dev/kvm"]); fa.run(["sudo", "rm", "-rf", "/usr/share/dotnet", "/opt/ghc", "/usr/local/share/boost"])
    sdk = pathlib.Path(os.environ["ANDROID_HOME"]); os.environ["PATH"] = f"{sdk}/platform-tools:" + os.environ["PATH"]
    image = fa.install_sdk(sdk, lab.API); prepare = fa.PREPARE_SOURCE.read_text(); gradle = ROOT / "apps/android/app/build.gradle.kts"; clean = gradle.read_text(); fixed = SRC.read_text()
    apks = {"after": fa.build("after", prepare)}; gradle.write_text(clean); SRC.write_text((ROOT / "film/before.kt.txt").read_text()); apks["before"] = fa.build("before", prepare); SRC.write_text(fixed); say("both sides built")
    fa.run(["./gradlew", "--stop"], OUT / "stop.log", cwd=ROOT / "apps/android")
    d = fa.Device(); fa.boot(sdk, image, d); say("booted", d.shell("getprop ro.build.version.release").strip()); d.shell("settings put global hide_error_dialogs 1")
    lab.sign_in(d)
    for name in ("before", "after"):
        try: side(d, name, apks[name])
        except Exception as e: say("SIDE FAILED", name, repr(e)); shot(d, f"{name}-failed")
main()
