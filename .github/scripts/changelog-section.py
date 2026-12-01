#!/usr/bin/env python3
"""Print the CHANGELOG.md section for one version. Prints nothing if the version is not there."""

import pathlib
import sys

version = sys.argv[1]
path = pathlib.Path("CHANGELOG.md")
if not path.exists():
    sys.exit(0)
text = path.read_text()
start = text.find(f"## [{version}]")
if start < 0:
    sys.exit(0)
rest = text[start:]
nxt = rest.find("\n## [", 1)
print(rest[:nxt].strip() if nxt > 0 else rest.strip())
