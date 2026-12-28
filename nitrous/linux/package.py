#!/usr/bin/env python3
import argparse
import importlib.util
import json
import pathlib
import shutil
import subprocess
import sys

sys.dont_write_bytecode = True
HERE = pathlib.Path(__file__).resolve().parent
UPSTREAM = HERE.parents[1] / 'scripts/linux/package.py'
ICONS = HERE / 'icons'
ICON_SIZES = (16, 24, 32, 48, 64, 128, 256, 512)
LAUNCHER = 'ardia-launch'
UPSTREAM_LAUNCHER = 'ardia-launch-upstream'
UPDATER = ('ardia-update', 'ardia-update-verify', 'linux-update.pem')
STAGED = {'bin/ardia', 'install.sh', 'lib/ardia', 'share/applications', 'share/apparmor.d/ardia',
          'share/icons/hicolor/256x256/apps/ardia.png', 'share/polkit-1/actions/dev.ardia.linux.policy'}


def load_upstream():
    spec = importlib.util.spec_from_file_location('ardia_linux_package', UPSTREAM)
    module = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(module)
    return module


upstream = load_upstream()


def nitrous_text(text):
    return text.replace('Ardia', 'Nitrous').replace('ardia', 'nitrous')


def desktop_entries():
    entries = {nitrous_text(name): nitrous_text(entry).replace('application/pdf;', '')
               for name, entry in upstream.linux_formats.desktop_entries().items()}
    for name, entry in entries.items():
        if '\nExec=nitrous %U\n' not in entry or '\nIcon=nitrous\n' not in entry:
            raise ValueError(f'{name} does not start Nitrous: {entry}')
    return entries


def unexpected_files(root):
    known = [pathlib.PurePosixPath(name) for name in STAGED]
    files = (path.relative_to(root) for path in root.rglob('*') if not path.is_dir())
    return sorted(str(path) for path in files
                  if not any(path == name or name in path.parents for name in known))


def rebrand(root):
    unexpected = unexpected_files(root)
    (root / 'install.sh').unlink()
    if unexpected:
        raise ValueError('upstream now installs files Nitrous has no answer for: ' + ', '.join(unexpected))
    runtime = root / 'lib/ardia'
    (runtime / LAUNCHER).rename(runtime / UPSTREAM_LAUNCHER)
    shutil.copyfile(HERE / 'nitrous-launch', runtime / LAUNCHER)
    (runtime / LAUNCHER).chmod(0o755)
    (runtime / upstream.PRE_RENAME_BROWSER_NAME).unlink()
    for name in UPDATER:
        (runtime / name).unlink(missing_ok=True)
    shutil.rmtree(root / 'share')
    applications = root / 'share/applications'
    applications.mkdir(parents=True)
    for name, entry in desktop_entries().items():
        (applications / name).write_text(entry)
    for size in ICON_SIZES:
        icon = root / f'share/icons/hicolor/{size}x{size}/apps/nitrous.png'
        icon.parent.mkdir(parents=True)
        shutil.copyfile(ICONS / f'nitrous-{size}.png', icon)
    profile = root / 'share/apparmor.d/nitrous'
    profile.parent.mkdir(parents=True)
    shutil.copyfile(HERE / 'nitrous.apparmor', profile)
    shutil.copyfile(HERE / 'install.sh', root / 'install.sh')
    (root / 'install.sh').chmod(0o755)
    upstream.normalize_modes(root)
    return root


def stage(output, app_lib, root, content_blocker=None, **options):
    return rebrand(upstream.stage_runtime(output, app_lib, root, content_blocker, **options))


def main():
    parser = argparse.ArgumentParser(description='Stage Nitrous for Linux with the upstream packager, then give it its own name, icon, launcher and installer.')
    parser.add_argument('--out', type=pathlib.Path, required=True, help='the engine build or the folder fetch-engine.sh prints')
    parser.add_argument('--app-lib', type=pathlib.Path, required=True, help='the libardia_app_host.so build-gpui.sh prints')
    parser.add_argument('--stage-only', type=pathlib.Path, required=True, metavar='DIR', help='the new folder to stage into; run its install.sh to install')
    parser.add_argument('--content-blocker', type=pathlib.Path, help='the prepared uBlock Origin fetch-ubo.sh prints')
    parser.add_argument('--no-ubo-seed', action='store_true', help="don't run the staged engine once to precompile the content blocker")
    parser.add_argument('--allow-host-glibc', action='store_true', help='for a --native build that only runs on this machine')
    parser.add_argument('--cpu', choices=upstream.runtime_files.VALID_CPUS, default=upstream.runtime_files.TARGET_CPU)
    args = parser.parse_args()
    try:
        blocker = args.content_blocker.resolve() if args.content_blocker else None
        print(stage(args.out.resolve(), args.app_lib.resolve(), args.stage_only.resolve(), blocker, cpu=args.cpu,
                    allow_host_glibc=args.allow_host_glibc, ubo_seed=not args.no_ubo_seed))
    except (ValueError, OSError, json.JSONDecodeError, subprocess.CalledProcessError) as error:
        parser.error(str(error))


if __name__ == '__main__':
    upstream.interruptible.run(main)
