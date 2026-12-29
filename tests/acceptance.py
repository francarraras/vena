import fcntl
import json
import os
import subprocess
import unittest
from decimal import Decimal
from pathlib import Path
from tempfile import TemporaryDirectory


VENA = 'target/Vena.app/Contents/MacOS/Vena'


class Acceptance(unittest.TestCase):
    def setUp(self):
        temp = TemporaryDirectory()
        self.addCleanup(temp.cleanup)
        self.root = Path(temp.name).resolve()
        self.home = self.root / 'primary'
        self.other = self.root / 'secondary'
        self.home.mkdir()
        self.other.mkdir()

    def file(self, name):
        path = self.root / name
        path.touch()
        return str(path)

    def vena(self, *args, home=None, reject=False):
        # Only VENA_HOME changes between profiles, not the user's home directory.
        result = subprocess.run(
            [VENA, *args],
            env={'HOME': str(self.root), 'VENA_HOME': str(home or self.home), 'PATH': os.defpath},
            stdin=subprocess.DEVNULL, capture_output=True, encoding='utf-8', timeout=15,
        )
        if reject:
            self.assertGreater(result.returncode, 0, result)
        else:
            self.assertEqual(result.returncode, 0, result)
        return result.stdout

    def array(self, *args, home=None):
        output = self.vena(*args, home=home)
        try:
            rows = json.loads(output)
        except json.JSONDecodeError as error:
            self.fail(f'{args!r}: {error}; stdout: {output!r}')
        self.assertIsInstance(rows, list, args)
        return rows

    def search(self, query, home=None):
        rows = self.array('search', query, home=home)
        for row in rows:
            self.assertIsInstance(row, dict, query)
            for field in ('title', 'kind', 'target'):
                self.assertIsInstance(row.get(field), str, f'{query!r}: invalid {field} in {row!r}')
        return rows

    def first(self, query):
        rows = self.search(query)
        self.assertTrue(rows, f'No results for {query!r}')
        return rows[0]

    def test_find_applications(self):
        self.assertEqual(self.first('Calculator')['title'], 'Calculator')
        for query, title in [('txedt', 'TextEdit'), ('sysset', 'System Settings')]:
            with self.subTest(query=query):
                self.assertIn(title, [row['title'] for row in self.search(query)])

    def test_calculate_without_misleading_answers(self):
        for query, expected in [('2 + 3 * 4', 14), ('24 / 3 - 5', 3)]:
            with self.subTest(query=query):
                answer = self.first(query)
                self.assertEqual(answer['kind'], 'calculator', answer)
                self.assertRegex(answer['target'], r'\A[+-]?[0-9]+(?:\.[0-9]+)?(?:[eE][+-]?[0-9]+)?\Z')
                self.assertEqual(Decimal(answer['target']), expected)
        for query in ('9 / 0', '6 + * 2'):
            with self.subTest(query=query):
                self.assertNotIn('calculator', [row['kind'] for row in self.search(query)])

    def test_alias_has_priority_over_an_expression(self):
        target = self.file('Calculations.txt')
        self.vena('alias', target, '1+2')
        self.assertEqual(self.first('1+2')['target'], target)
        self.vena('alias', target, '')
        self.assertEqual(self.first('1+2')['target'], '3')

    def test_browsing_reports_an_unavailable_folder_not_an_empty_one(self):
        missing = str(self.root / 'Absent') + '/'
        self.vena('search', missing, reject=True)
        self.assertEqual(self.search(str(self.home) + '/'), [])

    def test_refuse_a_future_library_but_keep_help_available(self):
        library = self.home / 'library.json'
        saved = b'{"spaces":[],"schema":99,"profiles":{"main":{}}}'
        library.write_bytes(saved)
        self.vena('alias', self.file('Test.txt'), 'zz', reject=True)
        self.assertEqual(library.read_bytes(), saved)
        self.assertIn('workspace', self.vena('--help'))

    def test_linked_library_and_target_are_not_overwritten(self):
        link = self.home / 'library.json'
        original = self.other / 'library.json'
        self.vena('workspace', 'Keep', self.file('Do not lose.txt'), home=self.other)
        saved = original.read_bytes()
        link.symlink_to(original)
        self.vena('alias', self.file('Note.txt'), 'link', reject=True)
        self.assertTrue(link.is_symlink())
        self.assertEqual(original.read_bytes(), saved)

    def test_library_is_private_and_busy_writes_are_recoverable(self):
        library = self.home / 'library.json'
        note = self.file('Notes.txt')
        self.vena('workspace', 'One', note)
        self.assertEqual(library.stat().st_mode & 0o077, 0)
        original = library.read_bytes()
        fd = os.open(self.home, os.O_RDONLY)
        try:
            fcntl.flock(fd, fcntl.LOCK_EX | fcntl.LOCK_NB)
            self.vena('alias', note, 'busy', reject=True)
            self.assertEqual(library.read_bytes(), original)
        finally:
            os.close(fd)
        self.vena('alias', note, 'busy')
        self.assertEqual(self.first('busy')['target'], note)
        self.assertEqual(self.array('members', 'One'), [note])

    def test_replace_and_find_an_ordered_workspace(self):
        name = 'Studio Review'
        brief = self.file('Zebra "brief".txt')
        folder = self.root / 'Alpha sketches'
        folder.mkdir()
        notes = self.file('Meeting notes.txt')
        self.vena('workspace', name, brief, str(folder))
        self.assertEqual(self.array('members', name), [brief, str(folder)])
        self.vena('workspace', name, str(folder), notes)
        self.assertEqual(self.array('members', name), [str(folder), notes])
        self.assertIn(('workspace', name), [(r['kind'], r['title']) for r in self.search(name)])
        self.assertNotIn(('workspace', name), [(r['kind'], r['title']) for r in self.search(name, self.other)])

    def test_rejected_replacement_keeps_all_previous_members(self):
        name = 'Rehearsal'
        original = [self.file('score.txt'), self.file('schedule.txt')]
        self.vena('workspace', name, *original)
        start, end = self.file('start.txt'), self.file('end.txt')
        for invalid in (str(self.root / 'missing.txt'), '.'):
            with self.subTest(invalid=invalid):
                self.vena('workspace', name, start, invalid, end, reject=True)
                self.assertEqual(self.array('members', name), original)

    def test_personal_alias_beats_an_exact_app_match_only_in_its_profile(self):
        target = self.file('Local draft.txt')
        self.vena('alias', target, 'tEXTeDIT')
        self.assertEqual(self.first('TextEdit')['target'], target)
        other_results = self.search('TextEdit', self.other)
        self.assertNotIn(target, [row['target'] for row in other_results])
        self.assertEqual(self.first('textedit')['target'], target)


if __name__ == '__main__':
    unittest.main()
