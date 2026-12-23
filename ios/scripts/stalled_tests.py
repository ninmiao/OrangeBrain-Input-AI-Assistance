#!/usr/bin/env python3
# SPDX-License-Identifier: GPL-3.0-or-later
"""Names the tests that may run once more because the simulator did not answer.

    stalled_tests.py <xcodebuild log>

Prints one -only-testing id per line, and only if that explains the whole failure: every error is an app that
never came up or an accessibility call without a reply. A failed assertion, a skipped test, a crash, a count that
does not add up or more than two such tests print nothing, and the run stays failed.
"""
import pathlib
import re
import sys

STALLED = re.compile(r"Timed out attempting to launch app|Timed out while requesting launch progress|kAXErrorIPCTimeout")
MOST = 2


def stalled(text: str) -> list:
    errors = [line for line in text.splitlines() if ": error: " in line]
    named = [re.search(r": error: -\[(\S+) (\S+)\] : (.*)", line) for line in errors]
    if not errors or not all(m and STALLED.search(m.group(3)) for m in named):
        return []
    failed = set(re.findall(r"Test Case '-\[(\S+) (\S+)\]' failed", text))
    totals = re.findall(r"Executed (\d+) tests?, with (\d+) failures? \((\d+) unexpected\)", text)
    if failed != {(m.group(1), m.group(2)) for m in named} or len(failed) > MOST or not totals:
        return []
    if int(totals[-1][1]) != len(errors) or int(totals[-1][2]) != 0:
        return []
    if re.search(r"Test Case '-\[\S+ \S+\]' skipped|Restarting after unexpected exit", text):
        return []
    return sorted(f"{suite.replace('.', '/')}/{test}" for suite, test in failed)


if __name__ == "__main__":
    print("\n".join(stalled(pathlib.Path(sys.argv[1]).read_text(encoding="utf8", errors="replace"))))
