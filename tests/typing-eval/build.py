"""Mobile typing error-rate test set for OrangeCell (standard library only, deterministic).

  python tests/typing-eval/build.py --refresh-phrases   # phrases.txt -> phrases.tsv (pinyin from the bundled
                                                         # Wanxiang dictionary; reviewed rows are kept as they are)
                                                         # and phrases.tsv -> fragments.tsv (single syllables, sentence parts)
  python tests/typing-eval/build.py                      # phrases.tsv + fragments.tsv -> cases.jsonl + manifest.json

Every case is one way a person might have typed a reference phrase on a phone keyboard: the clean pinyin,
one deliberate error of a known kind (dropped n/g/h, same-row or diagonal neighbour, transposition, double
tap, extra neighbour, a combination), or a simulated thumb typing the whole phrase with touch scatter on the
real key geometry. Each case records the edit operations, so it can be replayed and audited.
"""
from __future__ import annotations

import argparse
import collections
import functools
import hashlib
import json
import math
import random
import unicodedata
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
HERE = Path(__file__).resolve().parent
DICTS = ROOT / 'android/app/src/main/assets/shared/orangecell_wanxiang_d_2a94c48aa51e_data/dicts'
SCHEMA = 3
# One folder per schema: generated sets and their runs are kept, never overwritten.
DEFAULT_OUT = ROOT / f'tests/corpus/generated/typing-eval-v{SCHEMA}'

# ---------------------------------------------------------------- pinyin from the Wanxiang dictionary

_TONES = {'̀', '́', '̄', '̌'}


def toneless(reading: str) -> str:
    """'lǜ sè' -> 'lv se' (ü is typed as v)."""
    return ' '.join(map(_toneless_syllable, reading.split(' ')))


@functools.lru_cache(maxsize=None)
def _toneless_syllable(syllable: str) -> str:
    out = []
    for ch in unicodedata.normalize('NFD', syllable.lower()):
        if ch in _TONES:
            continue
        if ch == '̈':  # diaeresis: u + ¨ -> v
            if out and out[-1] == 'u':
                out[-1] = 'v'
            continue
        out.append(ch)
    return unicodedata.normalize('NFC', ''.join(out)).replace('ü', 'v')


@functools.lru_cache(maxsize=1)
def load_dictionary():
    """word -> {toneless reading: weight}. Single characters also come from zi.dict.yaml."""
    entries: dict[str, dict[str, float]] = collections.defaultdict(dict)
    for name in ('zi', 'jichu', 'diming', 'mingren', 'duoyin'):
        path = DICTS / f'{name}.dict.yaml'
        body = False
        for line in path.read_text('utf-8').splitlines():
            if not body:
                body = line.strip() == '...'
                continue
            if not line or line.startswith('#'):
                continue
            cols = line.split('\t')
            if len(cols) < 2:
                continue
            word, reading = cols[0], toneless(cols[1]).strip()
            if not reading or not all(s.isascii() and s.isalpha() for s in reading.split()):
                continue
            try:
                weight = float(cols[2]) if len(cols) > 2 and cols[2] else 1.0
            except ValueError:
                weight = 1.0
            readings = entries[word]
            readings[reading] = max(readings.get(reading, 0.0), weight)
    return entries


def segment(text: str, entries):
    """Fewest dictionary words, then the highest total log weight. Returns [(word, reading, alternatives)]."""
    n = len(text)
    best: list[tuple[int, float, int, str] | None] = [None] * (n + 1)
    best[0] = (0, 0.0, -1, '')
    for i in range(n):
        if best[i] is None:
            continue
        for j in range(i + 1, min(n, i + 8) + 1):
            word = text[i:j]
            if word not in entries:
                continue
            reading, weight = max(entries[word].items(), key=lambda kv: kv[1])
            cand = (best[i][0] + 1, best[i][1] + math.log(weight + 1), i, reading)
            cur = best[j]
            if cur is None or cand[0] < cur[0] or (cand[0] == cur[0] and cand[1] > cur[1]):
                best[j] = cand
    if best[n] is None:
        missing = [c for c in text if c not in entries]
        raise ValueError(f'{text}: no reading for {"".join(missing) or "a segment"}')
    parts = []
    j = n
    while j > 0:
        _, _, i, reading = best[j]
        word = text[i:j]
        readings = entries[word]
        top = max(readings.values())
        # A single character whose second reading is common enough is checked by hand.
        alternatives = sorted(r for r, w in readings.items() if r != reading and w >= top / 20) if len(word) == 1 else []
        parts.append((word, reading, alternatives))
        j = i
    return parts[::-1]


def refresh_phrases():
    """phrases.txt -> phrases.tsv. Rows already in phrases.tsv keep their (reviewed) pinyin."""
    tsv = HERE / 'phrases.tsv'
    kept = {}
    if tsv.exists():
        for row in read_tsv(tsv):
            kept[row['text']] = row
    entries = load_dictionary()
    rows, seen, category = [], set(), None
    for line in (HERE / 'phrases.txt').read_text('utf-8').splitlines():
        line = line.strip()
        if not line:
            continue
        if line.startswith('#'):
            words = line[1:].split()
            if words and words[0].isascii() and words[0].isidentifier():
                category = words[0]
            continue
        if line in seen:
            print(f'duplicate skipped: {line}')
            continue
        seen.add(line)
        if line in kept:
            row = dict(kept[line])
            row['category'] = category
        else:
            parts = segment(line, entries)
            checks = [f'{w}={r}|{"|".join(a)}' for w, r, a in parts if a]
            row = dict(text=line, category=category, pinyin=' '.join(r for _, r, _ in parts),
                       review='check ' + ' '.join(checks) if checks else 'auto')
        rows.append(row)
    counters = collections.Counter()
    for row in rows:
        counters[row['category']] += 1
        row['id'] = f"{row['category']}-{counters[row['category']]:03d}"
    with tsv.open('w', encoding='utf-8', newline='\n') as f:
        f.write('id\tcategory\ttext\tpinyin\treview\n')
        for row in rows:
            f.write('\t'.join([row['id'], row['category'], row['text'], row['pinyin'], row['review']]) + '\n')
    pending = [r for r in rows if r['review'].startswith('check')]
    print(f'{len(rows)} phrases, {len(pending)} with readings to check by hand:')
    for r in pending:
        print(f"  {r['id']}\t{r['text']}\t{r['pinyin']}\t{r['review']}")
    if not pending:
        refresh_fragments(rows, entries)


# Syllabic nasals (嗯, 呣, 哼) are typed `en`, `me`: the schema has no such spelling.
NOT_TYPED = {'m', 'n', 'ng', 'hm'}
HOMOPHONES = 30
FRAGMENTS_PER_PHRASE = 3


def refresh_fragments(phrases, entries):
    """What people type between two selections, which whole words and whole sentences do not cover.

    char: every syllable typed correctly; any of its characters is right, a longer word is not.
    fragment: 1-3 consecutive words (2-6 characters) out of a reviewed sentence, with the sentence's own pinyin.
    """
    rows = []
    by_syllable: dict[str, dict[str, float]] = collections.defaultdict(dict)
    for word, readings in entries.items():
        if len(word) == 1:
            for reading, weight in readings.items():
                by_syllable[reading][word] = weight
    for syllable in sorted(set(by_syllable) - NOT_TYPED):
        chars = sorted(by_syllable[syllable].items(), key=lambda kv: (-kv[1], kv[0]))[:HOMOPHONES]
        rows.append(dict(id=f'char-{syllable}', category='char', source='', text='|'.join(c for c, _ in chars), pinyin=syllable))
    whole = {p['text'] for p in phrases}
    seen = set()
    for p in phrases:
        if p['category'] not in ('chat', 'long', 'report'):
            continue
        bounds = [0]
        for word, _, _ in segment(p['text'], entries):
            bounds.append(bounds[-1] + len(word))
        runs = [(a, b) for i, a in enumerate(bounds) for b in bounds[i + 1:i + 4] if 2 <= b - a <= 6]
        runs = [(a, b) for a, b in runs if p['text'][a:b] not in whole and p['text'][a:b] not in seen]
        runs.sort(key=lambda r: hashlib.sha256(f"{p['text']}/{r[0]}/{r[1]}".encode()).digest())
        for n, (a, b) in enumerate(sorted(runs[:FRAGMENTS_PER_PHRASE]), 1):
            seen.add(p['text'][a:b])
            rows.append(dict(id=f"fragment-{p['id']}-{n}", category='fragment', source=p['text'], text=p['text'][a:b],
                             pinyin=' '.join(p['pinyin'].split()[a:b])))
    with (HERE / 'fragments.tsv').open('w', encoding='utf-8', newline='\n') as f:
        f.write('id\tcategory\tsource\ttext\tpinyin\n')
        for row in rows:
            f.write('\t'.join(row[k] for k in ('id', 'category', 'source', 'text', 'pinyin')) + '\n')
    print(f'{len(rows)} fragments: {dict(collections.Counter(r["category"] for r in rows))}')


def read_tsv(path: Path):
    lines = path.read_text('utf-8').splitlines()
    header = lines[0].split('\t')
    return [dict(zip(header, line.split('\t'))) for line in lines[1:] if line.strip()]


# ---------------------------------------------------------------- keyboard geometry and touch model

# The letter panel of both mobile keyboards, in key pitches (one key width plus its gap = 1.0).
# Rows: q..p, a..l (offset half a key), shift + z..m + delete. Keys are taller than wide on a phone.
ROW_PITCH = 1.45
KEY_W, KEY_H = 0.86, 1.05
LETTER_ROWS = [('qwertyuiop', 0.0), ('asdfghjkl', 0.5), ('zxcvbnm', 1.5)]


def layout():
    """name -> (x0, y0, x1, y1). Letters plus the function keys around them (touches there type nothing)."""
    keys = {}
    for r, (row, offset) in enumerate(LETTER_ROWS):
        for i, ch in enumerate(row):
            cx, cy = offset + i + 0.5, r * ROW_PITCH + ROW_PITCH / 2
            keys[ch] = (cx - KEY_W / 2, cy - KEY_H / 2, cx + KEY_W / 2, cy + KEY_H / 2)
    y2 = 2 * ROW_PITCH + ROW_PITCH / 2
    keys['<shift>'] = (0.07, y2 - KEY_H / 2, 1.43, y2 + KEY_H / 2)
    keys['<delete>'] = (8.57, y2 - KEY_H / 2, 9.93, y2 + KEY_H / 2)
    y3 = 3 * ROW_PITCH + ROW_PITCH / 2
    keys['<123>'] = (0.07, y3 - KEY_H / 2, 1.43, y3 + KEY_H / 2)
    keys['<lang>'] = (1.57, y3 - KEY_H / 2, 2.43, y3 + KEY_H / 2)
    keys['<space>'] = (2.57, y3 - KEY_H / 2, 7.43, y3 + KEY_H / 2)
    keys['<return>'] = (7.57, y3 - KEY_H / 2, 9.93, y3 + KEY_H / 2)
    return keys


KEYS = layout()
CENTERS = {k: ((x0 + x1) / 2, (y0 + y1) / 2) for k, (x0, y0, x1, y1) in KEYS.items()}


def nearest_key(x: float, y: float) -> str:
    """The same rule as both keyboards: on a key, that key; in a seam or margin, the key nearest by edge."""
    def distance(rect):
        x0, y0, x1, y1 = rect
        dx = max(x0 - x, 0.0, x - x1)
        dy = max(y0 - y, 0.0, y - y1)
        return dx * dx + dy * dy
    return min(KEYS, key=lambda k: distance(KEYS[k]))


def neighbours(ch: str):
    """(same row: left/right), (adjacent rows: the keys whose centres are within 1.2 pitches)."""
    row = next(r for r, _ in LETTER_ROWS if ch in r)
    i = row.index(ch)
    same = [row[j] for j in (i - 1, i + 1) if 0 <= j < len(row)]
    cx, cy = CENTERS[ch]
    other = [k for k in 'abcdefghijklmnopqrstuvwxyz' if k not in row and
             math.hypot((CENTERS[k][0] - cx), (CENTERS[k][1] - cy) / ROW_PITCH) <= 1.2]
    return same, sorted(other)


# Touch scatter in key pitches (horizontal; vertical scatter is 1.2x). Per-letter error rates are measured
# and written into the manifest; "normal" is close to the 8-9 % reported for undecoded phone typing.
TOUCH_LEVELS = {'touch_careful': 0.20, 'touch_normal': 0.28, 'touch_hurried': 0.36}
TOUCH_SAMPLES = 2


def touch_type(clean: str, sigma: float, rng: random.Random, bias_y: float = 0.0):
    """Taps every letter with Gaussian scatter; returns (typed, ops, letter_errors)."""
    typed, ops, errors = [], [], 0
    for pos, ch in enumerate(clean):
        cx, cy = CENTERS[ch]
        x = rng.gauss(cx, sigma)
        y = rng.gauss(cy + bias_y, sigma * 1.2)
        hit = nearest_key(x, y)
        if hit == ch:
            typed.append(ch)
            continue
        errors += 1
        if len(hit) == 1:
            typed.append(hit)
            ops.append(['replace', pos, ch, hit])
        else:  # a function key: the letter is lost (delete/space/shift are modelled as no letter)
            ops.append(['lose', pos, ch, hit])
    return ''.join(typed), ops, errors


def tap_points(row: dict) -> list[tuple[float, float]] | None:
    """Where the simulated thumb landed for each letter of a touch case, in the units of CENTERS. The cases do not store
    it, but the same seed gives the same taps. None for every other case."""
    if 'touch' not in row:
        return None
    if row['category'] == 'fragment':
        seed = f"{row['family']}/{row['id'].rsplit('-', 1)[0]}"
    else:
        seed = f"{row['family']}/{row['error']}/{row['touch']['sample']}"
    rng, sigma = random.Random(seed), row['touch']['sigma']
    taps = [(rng.gauss(CENTERS[ch][0], sigma), rng.gauss(CENTERS[ch][1], sigma * 1.2)) for ch in row['clean_input']]
    taps = [(tap, nearest_key(*tap)) for tap in taps]
    letters = [(tap, hit) for tap, hit in taps if len(hit) == 1]
    if ''.join(hit for _, hit in letters) != row['input']:
        raise ValueError(f"{row['id']}: the taps do not give the recorded letters")
    return [tap for tap, _ in letters]


# ---------------------------------------------------------------- deliberate single errors

def syllable_spans(syllables):
    spans, start = [], 0
    for s in syllables:
        spans.append((start, start + len(s)))
        start += len(s)
    return spans


def apply(clean: str, ops):
    """Replays edit operations (positions refer to the clean string; applied right to left)."""
    text = list(clean)
    for kind, pos, old, new in sorted(ops, key=lambda o: o[1], reverse=True):
        if kind in ('delete', 'lose'):
            assert text[pos] == old
            del text[pos]
        elif kind == 'replace':
            assert text[pos] == old
            text[pos] = new
        elif kind == 'insert':
            text.insert(pos, new)
        elif kind == 'swap':
            assert ''.join(text[pos:pos + 2]) == old
            text[pos:pos + 2] = list(new)
        else:
            raise ValueError(kind)
    return ''.join(text)


def deliberate(clean: str, syllables, rng: random.Random):
    """(error, ops) for each error kind that applies to this phrase (one deterministic choice per kind)."""
    spans = syllable_spans(syllables)
    out = []

    def pick(options):
        return rng.choice(options) if options else None

    ng = [e for s, e in spans if clean[s:e].endswith('ng')]
    if (e := pick(ng)) is not None:
        out.append(('drop_ng_n', [['delete', e - 2, 'n', '']]))
    if (e := pick(ng)) is not None:
        out.append(('drop_ng_g', [['delete', e - 1, 'g', '']]))
    n_final = [e for s, e in spans if clean[s:e].endswith('n') and e - s > 1]
    if (e := pick(n_final)) is not None:
        out.append(('drop_n', [['delete', e - 1, 'n', '']]))
    retro = [s for s, e in spans if clean[s:s + 2] in ('zh', 'ch', 'sh')]
    if (s := pick(retro)) is not None:
        out.append(('drop_h', [['delete', s + 1, 'h', '']]))
    if len(clean) >= 3:
        p = rng.randrange(1, len(clean))
        out.append(('drop_any', [['delete', p, clean[p], '']]))
    p = rng.randrange(len(clean))
    same, other = neighbours(clean[p])
    out.append(('sub_row', [['replace', p, clean[p], rng.choice(same)]]))
    p = rng.randrange(len(clean))
    same, other = neighbours(clean[p])
    if other:
        out.append(('sub_vertical', [['replace', p, clean[p], rng.choice(other)]]))
    pairs = [i for i in range(len(clean) - 1) if clean[i] != clean[i + 1]]
    if (i := pick(pairs)) is not None:
        out.append(('transpose', [['swap', i, clean[i:i + 2], clean[i + 1] + clean[i]]]))
    p = rng.randrange(len(clean))
    out.append(('double', [['insert', p, '', clean[p]]]))
    p = rng.randrange(len(clean))
    same, _ = neighbours(clean[p])
    out.append(('insert_neighbor', [['insert', p + rng.randrange(2), '', rng.choice(same)]]))
    if len(clean) >= 6:
        a, b = sorted(rng.sample(range(len(clean)), 2))
        same, _ = neighbours(clean[b])
        out.append(('compound', [['delete', a, clean[a], ''], ['replace', b, clean[b], rng.choice(same)]]))
    return out


# ---------------------------------------------------------------- build

def family_of(text: str) -> str:
    return hashlib.sha256(('typing-eval\0' + text).encode()).hexdigest()[:16]


def build(out: Path, overwrite: bool):
    existing = [n for n in ('cases.jsonl', 'manifest.json') if (out / n).exists()]
    if existing and not overwrite:
        raise FileExistsError(f'{out} already has a test set. Use a new --output directory or pass --overwrite.')
    phrases = read_tsv(HERE / 'phrases.tsv')
    unchecked = [p['id'] for p in phrases if p['review'].startswith('check')]
    if unchecked:
        raise SystemExit(f'readings not reviewed yet: {", ".join(unchecked)} (edit phrases.tsv, set review to ok)')
    out.mkdir(parents=True, exist_ok=True)
    counts = collections.Counter()
    touch_letters = collections.Counter()
    touch_errors = collections.Counter()
    digest = hashlib.sha256()
    total = 0
    # Fragments come last, so the rows of the earlier schema keep their order, ids and bytes.
    fragments = read_tsv(HERE / 'fragments.tsv')
    with (out / 'cases.jsonl').open('w', encoding='utf-8', newline='\n') as f:
        for phrase in phrases:
            syllables = phrase['pinyin'].split()
            clean = ''.join(syllables)
            family = family_of(phrase['text'])
            split = 'dev' if int(family[:4], 16) % 10 < 3 else 'test'
            rng = random.Random(int(family, 16))
            variants = [('clean', [], None)]
            variants += [(error, ops, None) for error, ops in deliberate(clean, syllables, rng)]
            for level, sigma in TOUCH_LEVELS.items():
                for sample in range(TOUCH_SAMPLES):
                    touch_rng = random.Random(f'{family}/{level}/{sample}')
                    typed, ops, errors = touch_type(clean, sigma, touch_rng)
                    touch_letters[level] += len(clean)
                    touch_errors[level] += errors
                    variants.append((level, ops, dict(sigma=sigma, sample=sample, letter_errors=errors)))
            seen = set()
            for n, (error, ops, touch) in enumerate(variants):
                typed = apply(clean, ops)
                key = (error, typed)
                if not typed or key in seen:
                    continue
                seen.add(key)
                row = dict(id=f"{phrase['id']}-{n:02d}", family=family, split=split, category=phrase['category'],
                           error=error, input=typed, clean_input=clean, syllables=syllables, expected=[phrase['text']],
                           ops=ops, reviewed=True)
                if touch:
                    row['touch'] = touch
                line = json.dumps(row, ensure_ascii=False, separators=(',', ':')) + '\n'
                f.write(line)
                digest.update(line.encode())
                counts[error] += 1
                total += 1
        for part in fragments:
            syllables = part['pinyin'].split()
            clean = ''.join(syllables)
            family = family_of(part['source'] or clean)  # the same split as the sentence it was cut from
            variants = [('clean', [], None)]
            if part['category'] == 'fragment':
                sigma = TOUCH_LEVELS['touch_normal']
                _, ops, errors = touch_type(clean, sigma, random.Random(f"{family}/{part['id']}"))
                variants.append(('touch_normal', ops, dict(sigma=sigma, sample=0, letter_errors=errors)))
            for n, (error, ops, touch) in enumerate(variants):
                typed = apply(clean, ops)
                if not typed:
                    continue
                row = dict(id=f"{part['id']}-{n:02d}", family=family, split='dev' if int(family[:4], 16) % 10 < 3 else 'test',
                           category=part['category'], error=error, input=typed, clean_input=clean, syllables=syllables,
                           expected=part['text'].split('|'), ops=ops, reviewed=True)
                if touch:
                    row['touch'] = touch
                line = json.dumps(row, ensure_ascii=False, separators=(',', ':')) + '\n'
                f.write(line)
                digest.update(line.encode())
                counts[error] += 1
                total += 1
    rates = {level: round(touch_errors[level] / touch_letters[level], 4) for level in TOUCH_LEVELS}
    manifest = dict(
        schema=SCHEMA, total=total, phrases=len(phrases), fragments=len(fragments), sha256=digest.hexdigest(),
        categories=dict(collections.Counter(p['category'] for p in phrases + fragments)),
        errors=dict(sorted(counts.items())),
        touch=dict(levels=TOUCH_LEVELS, samples_per_phrase=TOUCH_SAMPLES, measured_letter_error_rate=rates,
                   geometry=dict(row_pitch=ROW_PITCH, key_w=KEY_W, key_h=KEY_H, rows=[r for r, _ in LETTER_ROWS])),
        note='Expected text is one reviewed reference; another valid conversion can exist for short or ambiguous '
             'pinyin. Touch cases are simulated on a model of the letter panel; run_android.py --touch measures real taps.')
    (out / 'manifest.json').write_text(json.dumps(manifest, ensure_ascii=False, indent=2) + '\n', 'utf-8')
    print(f'{total} cases from {len(phrases)} phrases -> {out}')
    print('per error kind:', dict(sorted(counts.items())))
    print('simulated per-letter touch error rate:', rates)


def main():
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument('--refresh-phrases', action='store_true', help='phrases.txt -> phrases.tsv (keeps reviewed rows)')
    parser.add_argument('--output', type=Path, default=DEFAULT_OUT)
    parser.add_argument('--overwrite', action='store_true')
    args = parser.parse_args()
    if args.refresh_phrases:
        refresh_phrases()
    else:
        build(args.output, args.overwrite)


if __name__ == '__main__':
    main()
