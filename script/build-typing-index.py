"""Build bounded offline spelling indexes from the bundled Rime dictionaries."""
import collections
import math
import re
import sys
from pathlib import Path

DATA = Path(__file__).resolve().parents[1] / "android/app/src/main/assets/shared"
TONES = str.maketrans("āáǎàēéěèīíǐìōóǒòūúǔùüǖǘǚǜ", "aaaaeeeeiiiioooouuuuvvvvv")
HAN = re.compile(r"[\u3400-\u9fff]{2,6}")
PINYIN = re.compile(r"[a-z]{4,18}")


def build(paths, target, minimum):
    readings = {}
    for path in paths:
        with path.open(encoding="utf-8") as source:
            for line in source:
                fields = line.rstrip().split("\t")
                if len(fields) < 3 or not fields[2].isdigit():
                    continue
                weight = int(fields[2])
                if not HAN.fullmatch(fields[0]) or (len(fields[0]) > 2 and weight < 1000):
                    continue
                reading = fields[1].translate(TONES).replace(" ", "")
                if not PINYIN.fullmatch(reading):
                    continue
                words = readings.setdefault(reading, {})
                words[fields[0]] = max(weight, words.get(fields[0], 0))
    if not readings:
        raise ValueError(f"empty spelling index for {target}")
    with target.open("w", encoding="utf-8", newline="\n") as output:
        for reading, words in sorted(readings.items()):
            for word, weight in sorted(words.items(), key=lambda pair: -pair[1])[:10]:
                score = round(math.log(max(1, weight) / minimum) * 10)
                output.write(f"{reading}\t{score}\t{word}\n")
    print(f"{target.name}: {len(readings)} readings")


# Syllabic nasals are typed `en`, `me`: the schemas have no such spelling.
NOT_TYPED = {"m", "n", "ng", "hm"}


def build_spelling(paths, destination):
    """What shared/native-core/src/spelling.h needs to go between letters, syllables and characters.

    typing-syllables.bin: how likely one syllable follows another, one byte per pair, -12 ln p.
        "OCSY1\n", the count, the sorted syllables, then a row per preceding syllable and one for "none".
    typing-readings.tsv: every reading of every character, with its share of the commonest one in 1/1000.
    """
    single, pairs, left = collections.Counter(), collections.Counter(), collections.Counter()
    readings = collections.defaultdict(dict)
    for path in paths:
        body = False
        with path.open(encoding="utf-8") as source:
            for line in source:
                if not body:
                    body = line.strip() == "..."
                    continue
                fields = line.rstrip("\n").split("\t")
                if len(fields) < 2 or line.startswith("#"):
                    continue
                word, syllables = fields[0], fields[1].lower().translate(TONES).replace("ü", "v").split()
                if len(word) != len(syllables) or not all(s.isascii() and s.isalpha() for s in syllables):
                    continue
                try:
                    weight = float(fields[2]) if len(fields) > 2 and fields[2] else 1.0
                except ValueError:
                    weight = 1.0
                if len(word) == 1 and syllables[0] not in NOT_TYPED:
                    known = readings[word]
                    known[syllables[0]] = max(weight, known.get(syllables[0], 0))
                for syllable in syllables:
                    single[syllable] += weight
                for pair in zip(syllables, syllables[1:]):
                    pairs[pair] += weight
                    left[pair[0]] += weight
    names = sorted(set(single) - NOT_TYPED)
    total = sum(single.values())
    if not 400 <= len(names) <= 430 or not total:
        raise ValueError(f"unexpected syllable set: {len(names)}")
    rows = bytearray()
    for before in [*names, None]:
        for syllable in names:
            alone = single[syllable] / total
            follows = pairs[before, syllable] / left[before] if left[before] else alone
            rows.append(min(255, round(-12 * math.log(0.3 * alone + 0.7 * follows + 1e-9))))
    with (destination / "typing-syllables.bin").open("wb") as output:
        output.write(("OCSY1\n%d\n%s\n" % (len(names), "\n".join(names))).encode("ascii") + rows)
    with (destination / "typing-readings.tsv").open("w", encoding="utf-8", newline="\n") as output:
        for character, known in sorted(readings.items()):
            top = max(known.values())
            shares = sorted(((max(1, round(1000 * weight / top)) if top else 1000, reading)
                             for reading, weight in known.items()), reverse=True)
            output.write(character + "\t" + ",".join(f"{reading}:{share}" for share, reading in shares) + "\n")
    print(f"typing-syllables.bin: {len(names)} syllables; typing-readings.tsv: {len(readings)} characters")


if __name__ == "__main__":
    destination = Path(sys.argv[1])
    wanxiang, = DATA.glob("orangecell_wanxiang_d_*_data/dicts")
    build_spelling([wanxiang / f"{name}.dict.yaml" for name in ("zi", "jichu", "diming", "mingren", "duoyin")],
                   destination)
    build([wanxiang / f"{name}.dict.yaml" for name in ("jichu", "mingren", "diming")],
          destination / "typing-wanxiang.tsv", 50)
    build([DATA / "cn_dicts/base.dict.yaml"], destination / "typing-ice.tsv", 500)
