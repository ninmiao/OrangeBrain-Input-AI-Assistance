"""Build bounded offline spelling indexes from the bundled Rime dictionaries."""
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


if __name__ == "__main__":
    destination = Path(sys.argv[1])
    wanxiang, = DATA.glob("orangecell_wanxiang_d_*_data/dicts")
    build([wanxiang / f"{name}.dict.yaml" for name in ("jichu", "mingren", "diming")],
          destination / "typing-wanxiang.tsv", 50)
    build([DATA / "cn_dicts/base.dict.yaml"], destination / "typing-ice.tsv", 500)
