#!/usr/bin/env bash
# Checks the AGENTS.md code rules that a grep can see. Prints one line per broken rule and exits 1.
set -euo pipefail
cd "$(dirname "$0")/.."

fail=0
report() { # rule, matches
  if [ -n "$2" ]; then
    echo "AGENTS.md rule broken: $1"
    echo "$2" | sed 's/^/  /'
    fail=1
  fi
}

# A store slide names a pastel; store_kit.py reads the pastels from Theme.swift, so a rename breaks the store pictures.
report "Every store slide pastel in scripts/appstore_screens.py exists in App/Design/Theme.swift" \
  "$(python3 - <<'PY'
import re
theme = open("App/Design/Theme.swift").read()
known = set(re.findall(r"case \.(\w+): Color\(light: 0x", theme))
slides = open("scripts/appstore_screens.py").read()
for pastel in re.findall(r'\),\s*"(\w+)"\),', slides):
    if pastel not in known:
        print(f"slide pastel '{pastel}' is not a Theme pastel ({', '.join(sorted(known))})")
PY
)"

report "ShottKit holds pure engine code with no SwiftUI" \
  "$(git grep -n "import SwiftUI" -- ShottKit || true)"

# Allowed: the UI-test defaults reset and the per-app appearance read.
report "Read settings from SharedContainer.defaults, never UserDefaults.standard" \
  "$(git grep -n "UserDefaults.standard" -- App ShottAction ShottKit \
    | grep -vE 'App/ShottApp.swift:.*removePersistentDomain' \
    | grep -vE 'App/Home/HomeView.swift:.*string\(forKey: "appearance"\)' || true)"

report "No Liquid Glass, glass or bordered buttons" \
  "$(git grep -nE 'glassEffect|buttonStyle\(\.glass|\.bordered' -- App ShottAction || true)"

report "One accent: use Theme.accent, not Color.accentColor" \
  "$(git grep -n "Color.accentColor" -- App ShottAction || true)"

report "Only SharedContainer opens the App Group defaults" \
  "$(git grep -n "UserDefaults(suiteName" -- App ShottAction ShottKit \
    | grep -v "ShottKit/Shared/SharedContainer.swift" || true)"

report "Shott never asks for Photos read access" \
  "$(git grep -nw "NSPhotoLibraryUsageDescription" -- project.yml App ShottAction || true)"

report "PastelSegmented, not system segmented pickers" \
  "$(git grep -nE "pickerStyle\(\.segmented" -- App ShottAction || true)"

report "No system toolbar buttons" \
  "$(git grep -nE "\.toolbar \{|ToolbarItem" -- App ShottAction || true)"

report "No Photos read APIs" \
  "$(git grep -nE "PHAsset\.fetch|requestAuthorization\(for: \.readWrite" -- App ShottAction ShottKit || true)"

if [ "$fail" -ne 0 ]; then exit 1; fi
echo "rules ok"
