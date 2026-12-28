import pathlib
import re
import subprocess
import sys

CRATES = ('app', 'browsing-core', 'engine', 'import-readers', 'omnibox', 'platform', 'profile', 'state', 'sync', 'sync-merge', 'ui', 'webkit')
SKIPPED = re.compile(
    r'brand\.rs$|ardia-engine/src/(?:desktop_ops|engine_api|launch|loader|windows)|/freeze/|/locked/tests/|/profile_folder\.rs$|/child_cpu/|/cli/(?:folders|windows)|/installed_apps/|/linux_update_kind|/notifications_toast|/omnibox/labels\.rs$'
    r'|/system_probe/windows|/webui_import|/windows_updates|/fixtures/')
KEEPS_THE_BARE_NAME = re.compile(r'/adopt/|/cli/|/control_protocol\.rs$|/hosted_desktop/|/idle_profiles/deletion/tests|/plugins/official/fetch')
KEPT_PHRASE = re.compile(r'Ardia (?:Crash Reports|GPUI|Ltd|Helper|Dev\b|Browser|Find|Scripts|Share Staging|Tab History|put back)|belongs? to Ardia|modified version of Ardia|comes from Ardia|This Ardia\'s engine can\'t do that yet; update Ardia|Ardia\'s own and chrome://|beside (?:any )?Ardia')
WORD = re.compile(r'(?:(?<![A-Za-z0-9_./\\$@-])|(?<=\\n))Ardia(?!\\(?!n)|[A-Za-z0-9_/=({-]|\.[A-Za-z])')
IN_A_SHOWN_PATH = re.compile(r'(?<=[/\\])Ardia(?= (?:Sync|Bookmarks)\b)')
LITERAL = re.compile(r'r(#*)".*?"\1|"(?:[^"\\]|\\.)*"|\'(?:[^\'\\]|\\.[^\']*)\'|//[^\n]*', re.S)


def reworded(text):
    kept = [match.span() for match in KEPT_PHRASE.finditer(text)]
    named = WORD.sub(lambda m: m[0] if any(a <= m.start() < b for a, b in kept) else 'Nitrous', text)
    return re.sub(r'\b([Aa])n (?=Nitrous\b)', r'\1 ', named)


def rust(source, keeps_the_bare_name):
    kept = lambda literal: literal[0] not in 'r"' or keeps_the_bare_name and literal == '"Ardia"'
    return LITERAL.sub(lambda m: m[0] if kept(m[0]) else reworded(m[0]), source)


def main():
    root = pathlib.Path(sys.argv[1] if len(sys.argv) > 1 else '.')
    listed = subprocess.run(['git', 'ls-files', *(f'crates/ardia-{crate}' for crate in CRATES)], cwd=root, check=True, capture_output=True, text=True).stdout.splitlines()
    for name in listed:
        if SKIPPED.search(name) or not name.endswith(('.rs', '.json')):
            continue
        path = root / name
        before = path.read_text(encoding='utf-8')
        after = rust(before, KEEPS_THE_BARE_NAME.search(name)) if name.endswith('.rs') else reworded(before)
        if re.match('crates/ardia-(?:app|ui)/', name):
            after = IN_A_SHOWN_PATH.sub('Nitrous', after)
        if after != before:
            path.write_text(after, encoding='utf-8')


if __name__ == '__main__':
    main()
