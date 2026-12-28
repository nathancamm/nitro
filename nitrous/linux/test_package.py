#!/usr/bin/env python3
import os
import pathlib
import shutil
import stat
import subprocess
import sys
import tempfile
import unittest

sys.dont_write_bytecode = True
HERE = pathlib.Path(__file__).resolve().parent
sys.path.insert(0, str(HERE))
import package

upstream = package.upstream
import elf_fixture


def make_engine(directory):
    directory.mkdir(parents=True)
    for name in upstream.REQUIRED:
        if name == 'locales':
            (directory / name).mkdir()
            (directory / name / 'en-US.pak').write_bytes(b'locale')
        else:
            (directory / name).write_bytes(b'runtime')
    (directory / 'chrome').write_bytes(b'#!/bin/sh\nprintf "%s\\n" "$@"\n: ' + upstream.HAND_OFF_MARKER + b'\n')
    (directory / 'chrome').chmod(0o755)
    (directory / 'chrome_sandbox').write_bytes(b'sandbox')
    (directory / 'chrome_sandbox').chmod(0o755)
    return directory


def files_in(root):
    return {str(path.relative_to(root)) for path in root.rglob('*') if path.is_symlink() or path.is_file()}


class StagedNitrous(unittest.TestCase):
    def setUp(self):
        scratch = tempfile.TemporaryDirectory()
        self.addCleanup(scratch.cleanup)
        self.root = pathlib.Path(scratch.name).resolve()
        self.engine = make_engine(self.root / 'engine')
        self.app_lib = self.root / 'libardia_app_host.so'
        self.app_lib.write_bytes(elf_fixture.elf_needing('GLIBC_2.28'))

    def staged(self, name='stage'):
        return package.stage(self.engine, self.app_lib, self.root / name)

    def install(self, stage, *args, prefix=None, check=True):
        where = ['--prefix', str(prefix)] if prefix else []
        done = subprocess.run([str(stage / 'install.sh'), *where, *args], capture_output=True, text=True, timeout=60)
        if check:
            self.assertEqual(done.returncode, 0, done.stderr)
        return done

    def test_the_stage_holds_nitrous_launcher_beside_the_untouched_upstream_one(self):
        runtime = self.staged() / 'lib/ardia'
        self.assertEqual((runtime / 'ardia-launch').read_bytes(), (HERE / 'nitrous-launch').read_bytes())
        self.assertEqual((runtime / 'ardia-launch-upstream').read_bytes(), (upstream.REPO / 'scripts/linux/ardia-launch').read_bytes())
        for name in ('ardia', 'ardia-launch', 'ardia-launch-upstream'):
            self.assertTrue(os.access(runtime / name, os.X_OK), name)
        self.assertEqual((runtime / 'libardia_app.so').read_bytes(), self.app_lib.read_bytes())

    def test_nothing_that_updates_ardia_or_answers_to_its_name_is_staged(self):
        stage = self.staged()
        files = files_in(stage)
        for left_out in ('lib/ardia/chrome', 'lib/ardia/ardia-update', 'lib/ardia/ardia-update-verify', 'lib/ardia/linux-update.pem'):
            self.assertNotIn(left_out, files)
        self.assertFalse([name for name in files if 'polkit' in name or name.startswith('lib/ardia/cli')])
        self.assertFalse([name for name in files if name.startswith('share/') and 'ardia' in name])

    def test_the_desktop_entries_name_nitrous_and_leave_pdfs_alone(self):
        applications = self.staged() / 'share/applications'
        entries = {path.name: path.read_text() for path in applications.iterdir()}
        self.assertEqual(set(entries), {'nitrous.desktop', 'nitrous-little.desktop', 'nitrous-settings.desktop', 'nitrous-import.desktop'})
        for name, entry in entries.items():
            self.assertNotIn('ardia', entry.lower(), name)
            self.assertIn(f'\nStartupWMClass={name.removesuffix(".desktop")}\n', entry)
        self.assertIn('\nMimeType=text/html;x-scheme-handler/http;x-scheme-handler/https;\n', entries['nitrous.desktop'])

    def test_every_icon_is_the_size_its_folder_says(self):
        icons = self.staged() / 'share/icons/hicolor'
        sizes = {}
        for path in icons.glob('*/apps/nitrous.png'):
            header = path.read_bytes()[:24]
            self.assertEqual(header[:8], b'\x89PNG\r\n\x1a\n')
            sizes[path.parents[1].name] = (int.from_bytes(header[16:20], 'big'), int.from_bytes(header[20:24], 'big'))
        self.assertGreaterEqual(len(sizes), 6)
        self.assertEqual(sizes, {folder: tuple(int(side) for side in folder.split('x')) for folder in sizes})

    def test_a_new_upstream_file_stops_the_packager_and_leaves_no_installer(self):
        stage = upstream.stage_runtime(self.engine, self.app_lib, self.root / 'stage')
        (stage / 'share/dbus-1').mkdir()
        (stage / 'share/dbus-1/dev.ardia.service').write_text('new')
        with self.assertRaisesRegex(ValueError, 'share/dbus-1/dev.ardia.service'):
            package.rebrand(stage)
        self.assertFalse((stage / 'install.sh').exists())

    def test_the_install_writes_exactly_what_the_dry_run_lists(self):
        stage, prefix = self.staged(), self.root / 'machine'
        listed = self.install(stage, '--dry-run', prefix=prefix).stdout.splitlines()
        self.assertFalse(prefix.exists())
        self.install(stage, prefix=prefix)
        tree = f'{prefix}/opt/nitrous'
        written = {f'{prefix}/{name}' for name in files_in(prefix)}
        self.assertEqual({name for name in written if not name.startswith(tree + '/')}, set(listed) - {tree, tree + '.new', tree + '.old'})
        self.assertEqual({name.removeprefix(tree + '/') for name in written if name.startswith(tree + '/')},
                         {name for name in files_in(stage) if name.startswith(('bin/', 'lib/'))})
        self.assertFalse(pathlib.Path(tree + '.new').exists() or pathlib.Path(tree + '.old').exists())

    def test_a_real_install_keeps_to_nitrous_own_places(self):
        listed = self.install(self.staged(), '--dry-run').stdout.splitlines()
        allowed = ('/opt/nitrous', '/usr/local/bin/nitrous', '/usr/local/share/applications/nitrous', '/usr/local/share/icons/hicolor/', '/etc/apparmor.d/nitrous')
        self.assertIn('/opt/nitrous', listed)
        for path in listed:
            self.assertTrue(path.startswith(allowed) and pathlib.PurePath(path).name.startswith('nitrous'), path)
            self.assertNotIn('ardia', path)

    def test_the_installed_files_point_at_each_other(self):
        prefix = self.root / 'machine'
        self.install(self.staged(), prefix=prefix)
        command = prefix / 'usr/local/bin/nitrous'
        self.assertEqual(command.resolve(), prefix / 'opt/nitrous/lib/ardia/ardia-launch')
        self.assertIn(f'\nExec={command} %U\n', (prefix / 'usr/local/share/applications/nitrous.desktop').read_text())
        profile = (prefix / 'etc/apparmor.d/nitrous').read_text()
        self.assertIn(f'profile nitrous {prefix}/opt/nitrous/lib/ardia/ardia flags=(unconfined)', profile)
        self.assertEqual(stat.S_IMODE((prefix / 'opt/nitrous/lib/ardia/ardia').stat().st_mode), 0o755)

    def test_an_upgrade_replaces_the_old_copy_and_heals_a_killed_one(self):
        prefix = self.root / 'machine'
        self.install(self.staged(), prefix=prefix)
        tree = prefix / 'opt/nitrous'
        (tree / 'lib/ardia/old-library.so').write_text('old')
        self.app_lib.write_bytes(self.app_lib.read_bytes() + b'newer')
        newer = self.staged('newer')
        self.install(newer, prefix=prefix)
        self.assertFalse((tree / 'lib/ardia/old-library.so').exists())
        self.assertEqual((tree / 'lib/ardia/libardia_app.so').read_bytes(), self.app_lib.read_bytes())

        tree.rename(prefix / 'opt/nitrous.old')
        shutil.copytree(newer / 'bin', prefix / 'opt/nitrous.new')
        self.install(newer, prefix=prefix)
        self.assertEqual({path.name for path in (prefix / 'opt').iterdir()}, {'nitrous'})

    def test_it_never_replaces_something_that_is_not_nitrous(self):
        stage, prefix = self.staged(), self.root / 'machine'
        (prefix / 'opt/nitrous').mkdir(parents=True)
        (prefix / 'opt/nitrous/notes.txt').write_text('mine')
        refused = self.install(stage, prefix=prefix, check=False)
        self.assertEqual(refused.returncode, 1)
        self.assertIn('is not a Nitrous install', refused.stderr)
        self.assertEqual(files_in(prefix), {'opt/nitrous/notes.txt'})

        other = self.root / 'other'
        (other / 'usr/local/bin').mkdir(parents=True)
        (other / 'usr/local/bin/nitrous').write_text('mine')
        self.assertEqual(self.install(stage, prefix=other, check=False).returncode, 1)
        self.assertEqual(files_in(other), {'usr/local/bin/nitrous'})

    @unittest.skipIf(os.geteuid() == 0, 'root may install')
    def test_a_real_install_without_root_changes_nothing(self):
        refused = self.install(self.staged(), check=False)
        self.assertEqual(refused.returncode, 1)
        self.assertIn('needs root', refused.stderr)

    def test_upstreams_own_package_is_not_taken_for_nitrous(self):
        stage = upstream.stage_runtime(self.engine, self.app_lib, self.root / 'ardia')
        shutil.copyfile(HERE / 'install.sh', stage / 'install.sh')
        (stage / 'install.sh').chmod(0o755)
        self.assertIn('not a staged Nitrous package', self.install(stage, '--dry-run', check=False).stderr)


if __name__ == '__main__':
    unittest.main()
