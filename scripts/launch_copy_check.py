#!/usr/bin/env python3
"""Check the launch copy in docs/launch/*.md.

Every field is a heading like `### Name (limit 30)`, then a ```text block, then a
`Count: N/30` line. The checker recounts each block and fails when a count is wrong,
a block is over its limit, or the copy breaks a house rule.

    python3 scripts/launch_copy_check.py          # check, exit 1 on any problem
    python3 scripts/launch_copy_check.py --fix    # rewrite the Count lines, then check

A heading ending in `(limit 280, x)` counts every URL as 23 characters, like X does.
"""

import re
import sys
from pathlib import Path

LAUNCH = Path(__file__).resolve().parent.parent / "docs" / "launch"

FIELD = re.compile(
    r"^### (?P<title>.+?) \(limit (?P<limit>\d+)(?P<x>, x)?\)\n\n"
    r"```text\n(?P<body>.*?)\n```\n\n"
    r"Count: (?P<count>\d+)/(?P<again>\d+)$",
    re.S | re.M,
)
URL = re.compile(r"https?://\S+")

HYPE = [
    "revolutionary", "seamless", "elevate", "unleash", "game-changing", "game changer",
    "cutting-edge", "next-level", "supercharge", "effortless", "delve", "pivotal",
    "testament", "vibrant", "showcase", "comprehensive", "leverage", "utilize",
    "additionally", "crucial", "foster", "landscape",
]
# Store metadata and TestFlight copy must not name other apps (App Store guideline 2.3.7).
NO_COMPETITORS = {"app-store.md", "testflight.md"}
COMPETITORS = ["shottr", "picsew", "smpro", "cleanshot", "xnapper", "tailor"]
EN_DASH_OK = "Shott – Screenshot Editor"


def measure(body: str, x_mode: bool) -> int:
    if x_mode:
        body = URL.sub("u" * 23, body)
    return len(body)


def check(path: Path, fix: bool) -> list[str]:
    text = path.read_text(encoding="utf-8")
    problems: list[str] = []

    def recount(match: re.Match) -> str:
        n = measure(match["body"], bool(match["x"]))
        limit = int(match["limit"])
        if n > limit:
            problems.append(f"{path.name}: '{match['title']}' is {n}/{limit}")
        head = match.group(0).rsplit("Count:", 1)[0]
        if fix:
            return f"{head}Count: {n}/{limit}"
        if int(match["count"]) != n or int(match["again"]) != limit:
            problems.append(f"{path.name}: '{match['title']}' says {match['count']}/{match['again']}, real count is {n}/{limit}")
        return match.group(0)

    fixed = FIELD.sub(recount, text)
    if fix and fixed != text:
        path.write_text(fixed, encoding="utf-8")
        text = fixed

    lowered = text.lower()
    for number, line in enumerate(text.splitlines(), 1):
        if "—" in line:
            problems.append(f"{path.name}:{number}: em dash")
        if "–" in line and EN_DASH_OK not in line:
            problems.append(f"{path.name}:{number}: en dash")
    for word in HYPE:
        if re.search(rf"\b{re.escape(word)}\b", lowered):
            problems.append(f"{path.name}: banned word '{word}'")
    if path.name in NO_COMPETITORS:
        for name in COMPETITORS:
            if name in lowered:
                problems.append(f"{path.name}: names another app ('{name}')")
    if not FIELD.search(text) and path.name != "README.md":
        problems.append(f"{path.name}: no counted fields found")
    return problems


def main() -> int:
    fix = "--fix" in sys.argv
    files = sorted(LAUNCH.glob("*.md"))
    problems = [p for f in files for p in check(f, fix)]
    for p in problems:
        print(p)
    print(f"{len(files)} files checked, {len(problems)} problems")
    return 1 if problems else 0


if __name__ == "__main__":
    sys.exit(main())
