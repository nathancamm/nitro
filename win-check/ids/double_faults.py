import subprocess, sys
B = "crates/ardia-sync/src/adapters/pinned/"
C = [
    ("a tab on another site is taken", "apply.rs", "} else if !shares_tabs && ids.shows_another_page(t.pin_key(), &t.url) {", "} else if ids.shows_another_page(t.pin_key(), &t.url) && false {"),
    ("a tab on another site keeps the key", "apply.rs", "    for copies in moved_on.values() {", "    for copies in moved_on.values().take(0) {"),
    ("copies in two windows are parted", "apply.rs", "tab.pin_key = Some(key.clone());", "tab.pin_key = Some(key.clone() + id.as_str());"),
    ("only a tab with an old key gets its own", "apply.rs", "} else if !shares_tabs && ids.shows_another_page(t.pin_key(), &t.url) {", "} else if !shares_tabs && t.pin_key.is_some() && ids.shows_another_page(t.pin_key(), &t.url) {"),
    ("tabs that all computers share are split", "apply.rs", "} else if !shares_tabs && ids.shows_another_page(t.pin_key(), &t.url) {", "} else if (!shares_tabs || true) && ids.shows_another_page(t.pin_key(), &t.url) {"),
    ("a part of the page doesn't count", "ids.rs", "page.is_some_and(|page| !same_address(page, url))", "page.is_some_and(|page| !ardia_state::tabs::same_page_key(page, url))"),
]
bad = [n for n, f, a, b in C if open(B + f).read().count(a) != 1]
if bad or "--list" in sys.argv:
    print(bad or f"{len(C)} patterns match"); sys.exit(bool(bad))
for n, f, a, b in C:
    s = open(B + f).read(); open(B + f, "w").write(s.replace(a, b))
    r = subprocess.run(["cargo", "test", "-p", "ardia-sync", "--lib", "--", "adapters::pinned"], capture_output=True, text=True); open(B + f, "w").write(s)
    hit = [x.split()[1].split("::")[-1] for x in r.stdout.splitlines() if x.startswith("test ") and x.endswith("FAILED")]
    print(("CAUGHT  " if hit else "MISSED  " if "running " in r.stdout else "NOBUILD ") + n, hit[:3], flush=True)
    if not hit:
        bad.append(n); print("\n".join(x for x in r.stderr.splitlines() if x.startswith("error"))[:300])
sys.exit(bool(bad))
