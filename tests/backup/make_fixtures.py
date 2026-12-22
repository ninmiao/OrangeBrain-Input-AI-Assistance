"""Writes the .ocbackup files that the Android, Windows and iOS tests all have to read (standard library only).

AES-256-GCM is written out here on purpose: the fixtures must not come from any of the three implementations.
Format: docs/ai/personal-model-design.md, section 4. Run again only when the format changes.
"""
import hashlib
import hmac
import json
import unicodedata
from pathlib import Path

HERE = Path(__file__).resolve().parent
PASSWORD = "橘脑 Café 123"  # tests type the é as e + U+0301: every platform must normalise it (NFC)


def sbox():
    box, p, q = [0] * 256, 1, 1
    while True:
        p = p ^ ((p << 1) & 0xFF) ^ (0x1B if p & 0x80 else 0)
        for shift in (1, 2, 4):
            q ^= (q << shift) & 0xFF
        q ^= 0x09 if q & 0x80 else 0
        rotated = [((q << n) | (q >> (8 - n))) & 0xFF for n in range(1, 5)]
        box[p] = q ^ rotated[0] ^ rotated[1] ^ rotated[2] ^ rotated[3] ^ 0x63
        if p == 1:
            box[0] = 0x63
            return box


BOX = sbox()


def double(a):
    return ((a << 1) ^ (0x1B if a & 0x80 else 0)) & 0xFF


def expand(key):
    words, constant = [list(key[i:i + 4]) for i in range(0, 32, 4)], 1
    while len(words) < 60:
        word = list(words[-1])
        if len(words) % 8 == 0:
            word = [BOX[b] for b in word[1:] + word[:1]]
            word[0] ^= constant
            constant = double(constant)
        elif len(words) % 8 == 4:
            word = [BOX[b] for b in word]
        words.append([a ^ b for a, b in zip(words[-8], word)])
    return [sum(words[i:i + 4], []) for i in range(0, 60, 4)]


def encrypt_block(keys, block):
    state = [a ^ b for a, b in zip(block, keys[0])]
    for number, key in enumerate(keys[1:], 1):
        state = [BOX[state[(i + 4 * (i % 4)) % 16]] for i in range(16)]
        if number < 14:
            mixed = []
            for c in range(0, 16, 4):
                a = state[c:c + 4]
                whole = a[0] ^ a[1] ^ a[2] ^ a[3]
                mixed += [a[i] ^ whole ^ double(a[i] ^ a[(i + 1) % 4]) for i in range(4)]
            state = mixed
        state = [a ^ b for a, b in zip(state, key)]
    return bytes(state)


def gcm(key, nonce, plain, extra):
    keys = expand(key)
    h = int.from_bytes(encrypt_block(keys, bytes(16)), "big")

    def multiply(x):
        z, v = 0, h
        for bit in range(127, -1, -1):
            if x >> bit & 1:
                z ^= v
            v = (v >> 1) ^ (0xE1 << 120 if v & 1 else 0)
        return z

    sealed = b"".join(
        bytes(a ^ b for a, b in zip(plain[i:i + 16], encrypt_block(keys, nonce + (i // 16 + 2).to_bytes(4, "big"))))
        for i in range(0, len(plain), 16))
    pad = lambda data: data + bytes(-len(data) % 16)
    data = pad(extra) + pad(sealed) + (8 * len(extra)).to_bytes(8, "big") + (8 * len(sealed)).to_bytes(8, "big")
    tag = 0
    for i in range(0, len(data), 16):
        tag = multiply(tag ^ int.from_bytes(data[i:i + 16], "big"))
    first = encrypt_block(keys, nonce + b"\0\0\0\1")
    return sealed + bytes(a ^ b for a, b in zip(tag.to_bytes(16, "big"), first))


def main():
    # NIST GCM test case 14: all-zero key, nonce and block.
    assert gcm(bytes(32), bytes(12), bytes(16), b"").hex() == "cea7403d4d606b6e074ec5d3baf39d18d0d1c8a799996bf0265b98b5d48ab919"
    files = {
        "personal.tsv": "OrangeCell personal 1\ndevice\tfixture00001\ncount\tfixture00001\td\tz\th\t6\n"
                        "text\tzongguo\t中国\t2\t1766000000\n",
        "orangecell_wanxiang.userdb.txt":
            "# Rime user dictionary\n#@/db_name\torangecell_wanxiang\n#@/db_type\tuserdb\n#@/rime_version\t1.13.1\n"
            "#@/tick\t2\n#@/user_id\tfixture\njú nǎo yī kē \t橘脑一颗\tc=2 d=2 t=2\n",
    }
    payload = json.dumps({"format": 1, "app": "OrangeCell", "platform": "fixture", "version": "1.0", "created": 1766000000,
                          "files": files}, ensure_ascii=False).encode("utf-8")
    plain = b"OCBK1\n\0" + bytes(32)
    (HERE / "plain.ocbackup").write_bytes(plain + payload)
    rounds, salt, nonce = 2000, bytes(range(16)), bytes(range(100, 112))
    header = b"OCBK1\n\1" + rounds.to_bytes(4, "big") + salt + nonce
    key = hashlib.pbkdf2_hmac("sha256", unicodedata.normalize("NFC", PASSWORD).encode("utf-8"), salt, rounds)
    (HERE / "encrypted.ocbackup").write_bytes(header + gcm(key, nonce, payload, header))
    print(len(header), "byte header;", len(payload), "byte payload; key", hmac.new(b"check", key, "sha256").hexdigest()[:8])


if __name__ == "__main__":
    main()
