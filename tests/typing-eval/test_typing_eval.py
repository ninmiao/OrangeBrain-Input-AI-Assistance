"""python -m unittest discover -s tests/typing-eval -p test_typing_eval.py"""
import importlib.util
import json
import random
import re
import tempfile
import unittest
from pathlib import Path

HERE = Path(__file__).resolve().parent
spec = importlib.util.spec_from_file_location('typing_eval_build', HERE / 'build.py')
build = importlib.util.module_from_spec(spec)
spec.loader.exec_module(build)


def valid_syllables():
    """Every toneless syllable that appears for a single character in the bundled dictionary."""
    entries = build.load_dictionary()
    return {r for word, readings in entries.items() if len(word) == 1 for r in readings if ' ' not in r}


class PhraseTests(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        cls.phrases = build.read_tsv(HERE / 'phrases.tsv')
        cls.syllables = valid_syllables()

    def test_every_phrase_is_reviewed_unique_and_spelled_with_real_syllables(self):
        texts = [p['text'] for p in self.phrases]
        self.assertEqual(len(texts), len(set(texts)), 'duplicate reference text')
        self.assertGreaterEqual(len(texts), 300)
        for p in self.phrases:
            self.assertEqual(p['review'], 'ok', p['id'])
            parts = p['pinyin'].split()
            self.assertEqual(len(parts), len(p['text']), f"{p['id']}: one syllable per character")
            for s in parts:
                self.assertIn(s, self.syllables, f"{p['id']}: {s}")

    def test_ids_are_stable_and_categorised(self):
        for p in self.phrases:
            self.assertTrue(p['id'].startswith(p['category'] + '-'), p['id'])


class FragmentTests(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        cls.phrases = {p['text']: p for p in build.read_tsv(HERE / 'phrases.tsv')}
        cls.fragments = build.read_tsv(HERE / 'fragments.tsv')
        cls.entries = build.load_dictionary()
        cls.syllables = {r for word, readings in cls.entries.items() if len(word) == 1 for r in readings if ' ' not in r}

    def test_every_syllable_is_covered_once_with_its_own_characters(self):
        rows = [f for f in self.fragments if f['category'] == 'char']
        self.assertEqual([f['pinyin'] for f in rows], sorted(self.syllables - build.NOT_TYPED))
        for f in rows:
            for char in f['text'].split('|'):
                self.assertEqual(len(char), 1, f['id'])
                self.assertIn(f['pinyin'], self.entries[char], f['id'])

    def test_sentence_parts_carry_the_reviewed_pinyin(self):
        rows = [f for f in self.fragments if f['category'] == 'fragment']
        self.assertGreaterEqual(len(rows), 200)
        texts = [f['text'] for f in rows]
        self.assertEqual(len(texts), len(set(texts)))
        for f in rows:
            self.assertNotIn(f['text'], self.phrases, f['id'])
            source = self.phrases[f['source']]
            starts = [i for i in range(len(source['text'])) if source['text'].startswith(f['text'], i)]
            readings = [' '.join(source['pinyin'].split()[i:i + len(f['text'])]) for i in starts]
            self.assertIn(f['pinyin'], readings, f['id'])

    def test_the_decoder_knows_the_same_syllables(self):
        """isSyllable() in shared/native-core/src/typing.h protects correct single syllables; it is written by hand."""
        source = (build.ROOT / 'shared/native-core/src/typing.h').read_text('utf-8')
        listed = re.findall(r'"([a-z]+)"', source.split('syllables[] = {', 1)[1].split('};', 1)[0])
        self.assertEqual(listed, sorted(listed), 'binary search needs a sorted list')
        self.assertEqual(set(listed), (self.syllables - build.NOT_TYPED) | {'lue', 'nue'})


class GeneratorTests(unittest.TestCase):
    def test_touch_model_measures_close_to_the_intended_levels(self):
        rng = random.Random(7)
        clean = 'woyaochihuoguo' * 40
        for level, low, high in (('touch_careful', 0.005, 0.04), ('touch_normal', 0.06, 0.13), ('touch_hurried', 0.15, 0.30)):
            _, _, errors = build.touch_type(clean, build.TOUCH_LEVELS[level], rng)
            self.assertTrue(low <= errors / len(clean) <= high, f'{level}: {errors / len(clean):.3f}')

    def test_seams_go_to_the_nearest_key_like_the_keyboards(self):
        x0, y0, x1, y1 = build.KEYS['g']
        self.assertEqual(build.nearest_key((x0 + x1) / 2, (y0 + y1) / 2), 'g')
        # Half-way between g and h, a hair closer to h.
        hx0 = build.KEYS['h'][0]
        self.assertEqual(build.nearest_key((x1 + hx0) / 2 + 0.01, (y0 + y1) / 2), 'h')
        self.assertEqual(build.neighbours('o')[0], ['i', 'p'])
        self.assertIn('l', build.neighbours('o')[1])

    def test_built_cases_replay_and_are_deterministic(self):
        with tempfile.TemporaryDirectory() as a, tempfile.TemporaryDirectory() as b:
            build.build(Path(a), overwrite=False)
            build.build(Path(b), overwrite=False)
            first = (Path(a) / 'cases.jsonl').read_text('utf-8')
            self.assertEqual(first, (Path(b) / 'cases.jsonl').read_text('utf-8'))
            manifest = json.loads((Path(a) / 'manifest.json').read_text('utf-8'))
            rows = [json.loads(line) for line in first.splitlines()]
            self.assertEqual(manifest['total'], len(rows))
            ids = set()
            for row in rows:
                self.assertNotIn(row['id'], ids)
                ids.add(row['id'])
                self.assertEqual(build.apply(row['clean_input'], row['ops']), row['input'], row['id'])
                self.assertEqual(''.join(row['syllables']), row['clean_input'])
                if row['error'] == 'clean':
                    self.assertEqual((row['input'], row['ops']), (row['clean_input'], []))
                elif row['error'].startswith('touch_'):
                    # A simulated phrase can come out without a single mis-tap.
                    self.assertEqual(row['touch']['letter_errors'] == 0, row['input'] == row['clean_input'], row['id'])
                    self.assertEqual(len(build.tap_points(row)), len(row['input']), row['id'])  # also checks the letters
                else:
                    self.assertNotEqual(row['input'], row['clean_input'], row['id'])
                self.assertTrue(row['input'].isascii() and row['input'].isalpha() and row['input'].islower(), row['id'])
            with self.assertRaises(FileExistsError):
                build.build(Path(a), overwrite=False)


if __name__ == '__main__':
    unittest.main()
