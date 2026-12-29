import json
import os
import subprocess
import unittest
from pathlib import Path
from tempfile import TemporaryDirectory


VENA = 'target/Vena.app/Contents/MacOS/Vena'


class Reliability(unittest.TestCase):
    def setUp(self):
        temp = TemporaryDirectory()
        self.addCleanup(temp.cleanup)
        self.root = Path(temp.name).resolve()
        self.home = self.root / 'profile'
        self.home.mkdir()
        self.library = self.home / 'library.json'

    def file(self, name):
        path = self.root / name
        path.touch()
        return str(path)

    def vena(self, *args, reject=False):
        result = subprocess.run(
            [VENA, *args],
            env={'HOME': str(self.root), 'VENA_HOME': str(self.home), 'PATH': os.defpath},
            stdin=subprocess.DEVNULL, capture_output=True, encoding='utf-8', timeout=15,
        )
        if reject:
            self.assertGreater(result.returncode, 0, result)
        else:
            self.assertEqual(result.returncode, 0, result)
        return result.stdout

    def array(self, *args):
        rows = json.loads(self.vena(*args))
        self.assertIsInstance(rows, list, args)
        return rows

    def test_corrupt_library_is_not_replaced_by_a_fresh_profile(self):
        self.vena('workspace', 'Original', self.file('outline.txt'))
        saved = self.library.read_bytes()
        replacement = self.file('draft.txt')
        for damage, raw in [('truncated', saved.rstrip()[:-1]),
                            ('second document', saved + b'\n{}'),
                            ('invalid UTF-8', b'\xff' + saved)]:
            with self.subTest(damage=damage):
                self.library.write_bytes(raw)
                self.vena('workspace', 'Revision', replacement, reject=True)
                self.assertEqual(self.library.read_bytes(), raw)

    def test_workspace_keeps_first_occurrence_after_path_normalization(self):
        folder = self.root / 'Sketches'
        folder.mkdir()
        zoom = self.file('Zoom.txt')
        agenda = self.file('Agenda.txt')
        self.vena('workspace', 'Planning', f'{folder}/', f'{folder}/../Zoom.txt',
                  agenda, zoom, f'{self.root}/./Sketches', agenda)
        self.assertEqual(self.array('members', 'Planning'), [str(folder), zoom, agenda])

    def test_alias_can_be_released_after_a_move_but_not_stolen(self):
        original = self.file('Outline.txt')
        key = 'venabeacon'
        self.vena('alias', original, key)
        self.vena('alias', self.file('Other.txt'), key.upper(), reject=True)
        self.assertEqual(self.array('search', key)[0]['target'], original)

        moved = Path(original).rename(self.root / 'Revision.txt')
        self.vena('alias', original, '')
        # A new file at the old address must not inherit the released alias.
        Path(original).touch()
        self.vena('alias', str(moved), key)
        targets = [row['target'] for row in self.array('search', key)]
        self.assertEqual(targets[0], str(moved))
        self.assertNotIn(original, targets)

    def test_unicode_paths_distinguish_literal_escapes_from_control_characters(self):
        name = '音楽 "Take 2"'
        paths = [self.file('𝄞 "夜" \\n.txt'), self.file('𝄞 "夜" \n.txt')]
        self.vena('workspace', name, *paths)
        self.vena('alias', paths[0], 'venascore')
        self.assertEqual(self.array('members', name), paths)
        self.assertEqual(self.array('search', 'venascore')[0]['target'], paths[0])

    def test_read_only_commands_leave_empty_and_saved_profiles_untouched(self):
        name = 'Script Review'
        self.assertEqual(self.array('search', '@' + name), [])
        self.vena('members', name, reject=True)
        self.assertFalse(any(self.home.iterdir()))

        script = self.file('Script.txt')
        self.vena('workspace', name, script)
        saved = self.library.read_bytes()
        # Backdate once to detect even a byte-identical rewrite without a sleep.
        os.utime(self.library, (1, 1))
        modified = self.library.stat().st_mtime_ns
        entries = set(self.home.iterdir())
        self.assertEqual(self.array('members', name), [script])
        self.assertIn(name, [row['title'] for row in self.array('search', '@' + name)])
        self.assertEqual(set(self.home.iterdir()), entries)
        self.assertEqual(self.library.read_bytes(), saved)
        self.assertEqual(self.library.stat().st_mtime_ns, modified)


if __name__ == '__main__':
    unittest.main()
