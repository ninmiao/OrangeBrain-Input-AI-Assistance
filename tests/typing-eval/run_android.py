"""Runs the typing error-rate test set on an Android emulator (or a phone) over adb.

  python tests/typing-eval/run_android.py decoder [--correction on|off|both] [--limit N] [--errors a,b] [--split dev|test]
  python tests/typing-eval/run_android.py touch   [--phrases N] [--levels touch_normal,...] [--open-field]
  python tests/typing-eval/run_android.py report  <run.json> [<run.json> ...]

decoder: each case's typed letters go straight into the app's librime (exactly the deployed schema and data the
         keyboard uses) through TypingEvalReceiver; measures what the decoder makes of a given letter string.
touch:   real taps (`adb shell input tap`) at points scattered around the keys of the keyboard on screen, then reads
         the letters the keyboard produced and the candidates; measures the whole path, hit testing included.

Needs: the OrangeCell APK installed and selected as the input method; for `touch` a text field with the keyboard
open (or --open-field). Results go to tests/corpus/generated/typing-eval-v<schema>/runs/ (kept out of Git).
"""
from __future__ import annotations

import argparse
import collections
import datetime as dt
import json
import os
import random
import re
import shutil
import statistics
import subprocess
import sys
import time
from pathlib import Path

HERE = Path(__file__).resolve().parent
ROOT = HERE.parents[1]
RECEIVER = 'com.osfans.trime.eval.TypingEvalReceiver'
KEYCODE_A = 29
sys.path.insert(0, str(HERE))
import build  # noqa: E402  (layout model, touch levels)

GENERATED = build.DEFAULT_OUT


# ---------------------------------------------------------------- adb

class Device:
    def __init__(self, adb: str, serial: str | None, package: str):
        self.adb, self.serial, self.package = adb, serial, package
        self.remote = f'/sdcard/Android/data/{package}/files/eval'

    def run(self, *args, check=True, timeout=120) -> str:
        cmd = [self.adb] + (['-s', self.serial] if self.serial else []) + list(args)
        result = subprocess.run(cmd, capture_output=True, text=True, encoding='utf-8', errors='replace', timeout=timeout)
        if check and result.returncode != 0:
            raise RuntimeError(f'{" ".join(cmd)}\n{result.stdout}{result.stderr}')
        return result.stdout

    def shell(self, command: str, **kw) -> str:
        return self.run('shell', command, **kw)

    def prepare(self):
        state = self.run('get-state', check=False).strip()
        if state != 'device':
            raise SystemExit(f'no device ({state or "adb get-state failed"}); start the emulator first')
        if f'package:{self.package}' not in self.shell(f'pm list packages {self.package}'):
            raise SystemExit(f'{self.package} is not installed')
        self.shell(f'mkdir -p {self.remote}')

    def info(self) -> dict:
        version = re.search(r'versionName=(\S+)', self.shell(f'dumpsys package {self.package}'))
        return dict(model=self.shell('getprop ro.product.model').strip(),
                    android=self.shell('getprop ro.build.version.release').strip(),
                    abi=self.shell('getprop ro.product.cpu.abi').strip(),
                    app=version.group(1) if version else '?',
                    ime=self.shell('settings get secure default_input_method').strip())

    def broadcast(self, action: str, out: str, timeout: float, **extras):
        args = ['am', 'broadcast', '-n', f'{self.package}/{RECEIVER}', '--es', 'action', action, '--es', 'out', out]
        for key, value in extras.items():
            flag = '--ez' if isinstance(value, bool) else '--ei' if isinstance(value, int) else '--es'
            args += [flag, key, str(value).lower() if isinstance(value, bool) else str(value)]
        self.shell(f'rm -f {self.remote}/{out}.done')
        self.shell(' '.join(args))
        deadline = time.time() + timeout
        while time.time() < deadline:
            status = self.shell(f'cat {self.remote}/{out}.done 2>/dev/null', check=False).strip()
            if status:
                if status != 'ok':
                    raise RuntimeError(f'{action}: {status}')
                return
            time.sleep(0.3)
        raise TimeoutError(f'{action} did not finish in {timeout:.0f} s')

    def push_text(self, text: str, name: str):
        local = GENERATED / 'runs' / f'.upload-{self.serial or "device"}'
        local.parent.mkdir(parents=True, exist_ok=True)
        local.write_text(text, 'utf-8')
        self.run('push', str(local), f'{self.remote}/{name}')

    def pull_text(self, name: str) -> str:
        return self.shell(f'cat {self.remote}/{name}')


def find_adb() -> str:
    for candidate in (os.environ.get('ADB'), ROOT / '.tools/android-sdk/platform-tools/adb.exe',
                      ROOT / '.tools/android-sdk/platform-tools/adb', shutil.which('adb')):
        if candidate and Path(candidate).exists():
            return str(candidate)
    raise SystemExit('adb not found: set ADB=/path/to/adb')


# ---------------------------------------------------------------- metrics

def levenshtein(a: str, b: str) -> int:
    prev = list(range(len(b) + 1))
    for i, ca in enumerate(a, 1):
        cur = [i]
        for j, cb in enumerate(b, 1):
            cur.append(min(prev[j] + 1, cur[j - 1] + 1, prev[j - 1] + (ca != cb)))
        prev = cur
    return prev[-1]


def length_bucket(syllables: int) -> str:
    return '1-2' if syllables <= 2 else '3-4' if syllables <= 4 else '5-8' if syllables <= 8 else '9+'


def score(row: dict, topk: int) -> dict:
    candidates, expected = row['candidates'], row['expected']
    rank = next((i + 1 for i, c in enumerate(candidates) if c in expected), None)
    top1 = candidates[0] if candidates else ''
    cer = min(levenshtein(top1, e) / len(e) for e in expected)
    return dict(rank=rank, top1=top1, cer=cer, **{f'hit{k}': rank is not None and rank <= k for k in (1, 3, topk)})


def summarize(rows: list[dict], topk: int, keys=('error', 'category', 'length', 'split')) -> dict:
    def table(group):
        n = len(group)
        if not n:
            return {}
        out = dict(n=n, top1=sum(r['hit1'] for r in group) / n, top3=sum(r['hit3'] for r in group) / n,
                   **{f'top{topk}': sum(r[f'hit{topk}'] for r in group) / n},
                   cer=sum(r['cer'] for r in group) / n)
        latencies = [r['us'] / 1000 for r in group if r.get('us') is not None]
        if latencies:
            out['ms_median'] = statistics.median(latencies)
            out['ms_p95'] = sorted(latencies)[int(0.95 * (len(latencies) - 1))]
        return out
    result = dict(overall=table(rows))
    # Correct input, by content: correction must not push out what was typed right.
    groups = collections.defaultdict(list)
    for r in rows:
        if r['error'] == 'clean':
            groups[r['category']].append(r)
    result['clean_by_category'] = {k: table(v) for k, v in sorted(groups.items())}
    for key in keys:
        groups = collections.defaultdict(list)
        for r in rows:
            groups[r[key]].append(r)
        result['by_' + key] = {k: table(v) for k, v in sorted(groups.items())}
    return result


# ---------------------------------------------------------------- decoder level

def load_cases(path: Path, args) -> list[dict]:
    rows = [json.loads(line) for line in path.read_text('utf-8').splitlines() if line.strip()]
    if args.split != 'all':
        rows = [r for r in rows if r['split'] == args.split]
    if args.errors:
        wanted = set(args.errors.split(','))
        rows = [r for r in rows if r['error'] in wanted]
    if args.categories:
        wanted = set(args.categories.split(','))
        rows = [r for r in rows if r['category'] in wanted]
    if args.shard:
        part, parts = map(int, args.shard.split('/'))
        rows = rows[part - 1::parts]
    if args.limit and len(rows) > args.limit:
        rows = sorted(random.Random(args.seed).sample(rows, args.limit), key=lambda r: r['id'])
    return rows


def decoder(device: Device, args) -> list[Path]:
    cases = load_cases(args.cases, args)
    if not cases:
        raise SystemExit('no cases selected')
    lines = [dict(centers=[round(v, 4) for c in 'abcdefghijklmnopqrstuvwxyz' for v in build.CENTERS[c]])] if args.taps else []
    for c in cases:
        points = build.tap_points(c) if args.taps else None
        lines.append(dict(id=c['id'], input=c['input']) | (dict(taps=[round(v, 4) for p in points for v in p]) if points else {}))
    device.push_text(''.join(json.dumps(line) + '\n' for line in lines), 'cases.jsonl')
    modes = ['on', 'off'] if args.correction == 'both' else [args.correction]
    written = []
    for mode in modes:
        print(f'decoder: {len(cases)} cases, near-key correction {mode} …', flush=True)
        started = time.time()
        extras = dict(cases='cases.jsonl', topk=args.topk)
        if mode != 'keep':
            extras['correction'] = mode
        device.broadcast('run', f'results-{mode}.jsonl', timeout=180 + len(cases) * 0.2, **extras)
        results = {r['id']: r for r in map(json.loads, filter(None, device.pull_text(f'results-{mode}.jsonl').splitlines()))}
        rows = []
        for c in cases:
            r = results[c['id']]
            row = dict(id=c['id'], error=c['error'], category=c['category'], split=c['split'],
                       length=length_bucket(len(c['syllables'])), input=c['input'], expected=c['expected'],
                       candidates=r['candidates'], us=r['us'], schema=r['schema'])
            row.update(score(row, args.topk))
            rows.append(row)
        written.append(save_run('decoder', device, args, dict(correction=mode, taps=args.taps, seconds=round(time.time() - started, 1)), rows))
    if args.correction == 'both':
        print('restoring the setting: near-key correction on')
        device.push_text('', 'empty.jsonl')
        device.broadcast('run', 'restore.jsonl', timeout=300, cases='empty.jsonl', correction='on')
    return written


# ---------------------------------------------------------------- touch level

def open_field(device: Device):
    """Opens a plain text field (Contacts → new contact → first field) so the keyboard shows."""
    device.shell('am start -a android.intent.action.INSERT -t vnd.android.cursor.dir/contact')
    time.sleep(3)
    device.shell('uiautomator dump /sdcard/oc-window.xml')
    xml = device.shell('cat /sdcard/oc-window.xml')
    for node in re.findall(r'<node [^>]*>', xml):
        if 'android.widget.EditText' in node:
            x0, y0, x1, y1 = map(int, re.search(r'bounds="\[(\d+),(\d+)\]\[(\d+),(\d+)\]"', node).groups())
            device.shell(f'input tap {(x0 + x1) // 2} {(y0 + y1) // 2}')
            time.sleep(2)
            return
    raise SystemExit('no text field found; open one by hand and run without --open-field')


def geometry(device: Device) -> dict:
    device.broadcast('geometry', 'geometry.json', timeout=20)
    keys = json.loads(device.pull_text('geometry.json'))['keys']
    letters = {chr(ord('a') + k['code'] - KEYCODE_A): k for k in keys if KEYCODE_A <= k['code'] < KEYCODE_A + 26}
    if len(letters) != 26:
        raise SystemExit(f'the letter panel is not on screen ({len(letters)} letter keys found)')
    centers = {c: (k['x'] + k['w'] / 2, k['y'] + k['h'] / 2) for c, k in letters.items()}
    row = 'qwertyuiop'
    pitch = statistics.median(centers[row[i + 1]][0] - centers[row[i]][0] for i in range(len(row) - 1))
    top = min(k['y'] for k in keys)
    return dict(keys=keys, letters=letters, centers=centers, pitch=pitch, top=top)


def align_errors(intended: str, typed: str) -> int:
    return levenshtein(intended, typed)


def touch(device: Device, args) -> list[Path]:
    if args.open_field:
        open_field(device)
    try:
        geo = geometry(device)
    except RuntimeError as error:
        if 'no keyboard' not in str(error):
            raise
        print('keyboard not on screen, opening a text field …')
        open_field(device)
        geo = geometry(device)
    device.broadcast('read', 'read.json', timeout=20, clear=True)  # start from an empty composition
    phrases = build.read_tsv(HERE / 'phrases.tsv')
    if args.categories:
        wanted = set(args.categories.split(','))
        phrases = [p for p in phrases if p['category'] in wanted]
    rng = random.Random(args.seed)
    if args.phrases and len(phrases) > args.phrases:
        phrases = sorted(rng.sample(phrases, args.phrases), key=lambda p: p['id'])
    levels = args.levels.split(',')
    rows = []
    started = time.time()
    total = len(phrases) * len(levels)
    for level in levels:
        sigma = build.TOUCH_LEVELS[level] * geo['pitch']
        for p in phrases:
            clean = p['pinyin'].replace(' ', '')
            tap_rng = random.Random(f"{args.seed}/{level}/{p['id']}")
            taps = []
            for ch in clean:
                cx, cy = geo['centers'][ch]
                x = round(tap_rng.gauss(cx, sigma))
                y = round(max(geo['top'] + 2, tap_rng.gauss(cy, sigma * 1.2)))
                taps.append((x, y))
            device.shell('; '.join(f'input tap {x} {y}' for x, y in taps), timeout=60 + len(taps) * 3)
            device.broadcast('read', 'read.json', timeout=20, topk=args.topk, clear=True)
            read = json.loads(device.pull_text('read.json'))
            typed = read['raw']
            row = dict(id=f"{p['id']}-{level}", error=level, category=p['category'], split='touch',
                       length=length_bucket(len(p['pinyin'].split())), input=typed, intended=clean,
                       expected=[p['text']], candidates=read['candidates'], touch_errors=align_errors(clean, typed),
                       letters=len(clean), taps=taps)
            row.update(score(row, args.topk))
            rows.append(row)
            done = len(rows)
            if done % 10 == 0 or done == total:
                print(f'  {done}/{total} ({time.time() - started:.0f} s)', flush=True)
    return [save_run('touch', device, args, dict(levels=levels, pitch_px=round(geo['pitch'], 1),
                                                 seconds=round(time.time() - started, 1)), rows)]


# ---------------------------------------------------------------- reports

def save_run(kind: str, device: Device, args, details: dict, rows: list[dict]) -> Path:
    stamp = dt.datetime.now().strftime('%Y%m%d-%H%M%S')
    out = Path(args.output) if args.output else GENERATED / 'runs'
    out.mkdir(parents=True, exist_ok=True)
    name = f'{stamp}-{kind}' + (f"-correction-{details['correction']}" if 'correction' in details else '') + (
        '-no-taps' if details.get('taps') is False else '') + (f"-shard-{args.shard.replace('/', '-of-')}" if getattr(args, 'shard', None) else '')
    run = dict(kind=kind, created=stamp, device=device.info(), topk=args.topk, details=details,
               summary=summarize(rows, args.topk), rows=rows)
    if kind == 'touch':
        run['touch'] = touch_summary(rows)
    path = out / f'{name}.json'
    path.write_text(json.dumps(run, ensure_ascii=False, indent=1), 'utf-8')
    (out / f'{name}.md').write_text(markdown([run]), 'utf-8')
    print(f'→ {path}\n→ {path.with_suffix(".md")}')
    print_overall(run)
    return path


def touch_summary(rows):
    letters = sum(r['letters'] for r in rows)
    errors = sum(r['touch_errors'] for r in rows)
    clean_rows = [r for r in rows if r['touch_errors'] == 0]
    noisy_rows = [r for r in rows if r['touch_errors'] > 0]
    by_level = {}
    for level in sorted({r['error'] for r in rows}):
        group = [r for r in rows if r['error'] == level]
        by_level[level] = dict(letter_error_rate=sum(r['touch_errors'] for r in group) / max(1, sum(r['letters'] for r in group)),
                               phrases_with_touch_error=sum(r['touch_errors'] > 0 for r in group) / len(group))
    return dict(letter_error_rate=errors / max(1, letters), by_level=by_level,
                top1_when_touch_was_clean=sum(r['hit1'] for r in clean_rows) / len(clean_rows) if clean_rows else None,
                top1_when_touch_had_errors=sum(r['hit1'] for r in noisy_rows) / len(noisy_rows) if noisy_rows else None,
                phrases_clean=len(clean_rows), phrases_with_errors=len(noisy_rows))


def pct(x):
    return '—' if x is None else f'{100 * x:.1f}%'


def print_overall(run):
    o = run['summary']['overall']
    print(f"overall: n={o['n']}  top1 {pct(o['top1'])}  top3 {pct(o['top3'])}  top{run['topk']} {pct(o['top' + str(run['topk'])])}  "
          f"CER {o['cer']:.3f}")


ERROR_NAMES = dict(
    clean='干净输入', drop_ng_n='漏 -ng 的 n（ang→ag）', drop_ng_g='漏 -ng 的 g（ang→an）', drop_n='漏 -n（an→a）',
    drop_h='漏翘舌 h（zh→z）', drop_any='任意漏一键', sub_row='同排邻键（o→i/p）', sub_vertical='上下排邻键（o→l/k）',
    transpose='相邻换位', double='连击重复', insert_neighbor='多按一个邻键', compound='漏键+邻键复合',
    touch_careful='触控模拟·稳', touch_normal='触控模拟·常速', touch_hurried='触控模拟·赶')


def markdown(runs: list[dict]) -> str:
    """One run, or several runs of the same cases side by side (e.g. correction on / off)."""
    first = runs[0]
    topk = first['topk']
    labels = [r['details'].get('correction', r['kind']) for r in runs]
    lines = [f"# 误码率评测 · {first['kind']} · {first['created']}", '',
             f"设备：{first['device']['model']} · Android {first['device']['android']} · {first['device']['abi']} · "
             f"OrangeCell {first['device']['app']}", '']
    for r in runs:
        lines.append(f"- {r['details']}")
    lines.append('')

    def section(title, key, names=None):
        groups = sorted(set().union(*(r['summary'].get(key, {}).keys() for r in runs)))
        if not groups:
            return
        head = '| 分组 | 条数 | ' + ' | '.join(f'{l} top1 | {l} top3 | {l} top{topk}' for l in labels) + ' |'
        lines.extend([f'## {title}', '', head, '|' + ' --- |' * (2 + 3 * len(runs))])
        for g in groups:
            cells = []
            n = None
            for r in runs:
                t = r['summary'].get(key, {}).get(g, {})
                n = n or t.get('n')
                cells += [pct(t.get('top1')), pct(t.get('top3')), pct(t.get(f'top{topk}'))]
            lines.append(f"| {(names or {}).get(g, g)} | {n} | " + ' | '.join(cells) + ' |')
        lines.append('')

    o = [r['summary']['overall'] for r in runs]
    lines += ['## 总体', '', '| 指标 | ' + ' | '.join(labels) + ' |', '|' + ' --- |' * (1 + len(runs))]
    lines.append('| 条数 | ' + ' | '.join(str(x['n']) for x in o) + ' |')
    for metric in ('top1', 'top3', f'top{topk}'):
        lines.append(f'| {metric} 命中 | ' + ' | '.join(pct(x[metric]) for x in o) + ' |')
    lines.append('| 首选字错误率 CER | ' + ' | '.join(f"{x['cer']:.3f}" for x in o) + ' |')
    if 'ms_median' in o[0]:
        lines.append('| 解码耗时 中位 / p95 (ms) | ' + ' | '.join(f"{x['ms_median']:.1f} / {x['ms_p95']:.1f}" for x in o) + ' |')
    lines.append('')
    section('按错误类型', 'by_error', ERROR_NAMES)
    section('打对的输入，按内容类别', 'clean_by_category')
    section('按内容类别', 'by_category')
    section('按音节数', 'by_length')
    if first['kind'] == 'touch':
        t = first['touch']
        lines += ['## 触控', '', f"- 实测每键出错率：{pct(t['letter_error_rate'])}",
                  f"- 触控没出错的短语首选命中：{pct(t['top1_when_touch_was_clean'])}（{t['phrases_clean']} 条）",
                  f"- 触控有出错的短语首选命中：{pct(t['top1_when_touch_had_errors'])}（{t['phrases_with_errors']} 条）", '']
        for level, v in t['by_level'].items():
            lines.append(f"- {ERROR_NAMES.get(level, level)}：每键出错 {pct(v['letter_error_rate'])}，"
                         f"有出错的短语 {pct(v['phrases_with_touch_error'])}")
        lines.append('')
    failures = [row for row in first['rows'] if not row['hit1']]
    lines += [f'## 首选未命中的例子（{labels[0]}，最多 40 条）', '', '| 编号 | 错误 | 输入 | 期望 | 首选 | 期望排名 |',
              '| --- | --- | --- | --- | --- | --- |']
    for row in failures[:40]:
        lines.append(f"| {row['id']} | {ERROR_NAMES.get(row['error'], row['error'])} | `{row['input']}` | {row['expected'][0]} | "
                     f"{row['top1'] or '（无候选）'} | {row['rank'] or '>' + str(topk)} |")
    lines.append('')
    return '\n'.join(lines)


def report(paths: list[Path]):
    runs = [json.loads(Path(p).read_text('utf-8')) for p in paths]
    out = Path(paths[0]).with_name(Path(paths[0]).stem + '-compare.md')
    out.write_text(markdown(runs), 'utf-8')
    print(f'→ {out}')


# ---------------------------------------------------------------- main

def main():
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    sub = parser.add_subparsers(dest='command', required=True)
    for name in ('decoder', 'touch'):
        p = sub.add_parser(name)
        p.add_argument('--adb')
        p.add_argument('--serial')
        p.add_argument('--package', default='io.github.ninmiao.orangecell.demo')
        p.add_argument('--topk', type=int, default=5)
        p.add_argument('--seed', type=int, default=1)
        p.add_argument('--categories', help='comma-separated phrase categories')
        p.add_argument('--output', help='run folder (default: runs/ next to the cases)')
    d = sub.choices['decoder']
    d.add_argument('--cases', type=Path, default=GENERATED / 'cases.jsonl')
    d.add_argument('--correction', choices=['on', 'off', 'both', 'keep'], default='keep')
    d.add_argument('--split', choices=['dev', 'test', 'all'], default='all')
    d.add_argument('--errors', help='comma-separated error kinds')
    d.add_argument('--limit', type=int)
    d.add_argument('--shard', help='i/n: every n-th case, to spread a full run over several emulators')
    d.add_argument('--no-taps', dest='taps', action='store_false', help='touch cases: send the letters only, not where they were tapped')
    t = sub.choices['touch']
    t.add_argument('--phrases', type=int, default=40, help='phrases per level (sampled; 0 = all)')
    t.add_argument('--levels', default='touch_normal')
    t.add_argument('--open-field', action='store_true', help='open Contacts → new contact first')
    r = sub.add_parser('report')
    r.add_argument('runs', nargs='+', type=Path)
    args = parser.parse_args()
    if args.command == 'report':
        return report(args.runs)
    device = Device(args.adb or find_adb(), args.serial, args.package)
    device.prepare()
    paths = decoder(device, args) if args.command == 'decoder' else touch(device, args)
    if len(paths) > 1:
        report(paths)


if __name__ == '__main__':
    main()
