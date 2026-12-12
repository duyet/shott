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

# App Store Connect refuses an over-long field with a 409 only when the listing is pushed (0.1.33's review notes did).
report "Every App Store field in scripts/asc_metadata.json is within Apple's limit" \
  "$(python3 - <<'PY'
import json
d = json.load(open("scripts/asc_metadata.json"))
limits = {("appInfo", "localization", "name"): 30, ("appInfo", "localization", "subtitle"): 30,
          ("version", "localization", "description"): 4000, ("version", "localization", "keywords"): 100,
          ("version", "localization", "promotionalText"): 170, ("version", "localization", "whatsNew"): 4000,
          ("version", "reviewDetail", "notes"): 4000, ("testFlight", "localization", "description"): 4000}
for path, limit in limits.items():
    value = d
    for key in path:
        value = value.get(key, {}) if isinstance(value, dict) else {}
    if isinstance(value, str) and len(value) > limit:
        print(f"{'.'.join(path)} is {len(value)} characters, over {limit}")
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

# Buttons.swift holds the five styles. A call site never sets its own, and never uses .plain (docs/design/buttons.md).
report "Every button takes a style from App/Design/Buttons.swift: IconButtonStyle, CapsuleButtonStyle, ToolButtonStyle, ChoiceButtonStyle or PressScaleButtonStyle" \
  "$(git grep -nE "buttonStyle\(|PlainButtonStyle|BorderedButtonStyle|BorderlessButtonStyle" -- App ShottAction \
    | grep -vE "buttonStyle\((IconButtonStyle|CapsuleButtonStyle|ToolButtonStyle|ChoiceButtonStyle|PressScaleButtonStyle)\b" \
    | grep -v "App/Design/Buttons.swift" || true)"

# The editor is an overlay inside Home, not a modal cover. A cover presented while a picker closed came up with no safe area.
report "Nothing opens as a sheet in the editor or the share extension" \
  "$(git grep -nE "\.sheet\(" -- App/Editor ShottAction || true)"

report "The editor is an overlay inside Home: no full-screen cover or popover anywhere" \
  "$(git grep -nE "fullScreenCover|\.popover\(" -- App ShottAction || true)"

report "Every sheet sets presentationBackground(Theme.page)" \
  "$(sheets=$(git grep -hE "\.sheet\(" -- App ShottAction | wc -l)
     grounds=$(git grep -hE "presentationBackground\(Theme\.page\)" -- App ShottAction | wc -l)
     if [ "$sheets" -gt "$grounds" ]; then echo "$sheets sheets, $grounds presentationBackground(Theme.page)"; fi)"

report "Only App/Design/LayoutStyle.swift reads size classes; views read \\.layoutStyle" \
  "$(git grep -nE "horizontalSizeClass|verticalSizeClass|UserInterfaceSizeClass" -- App ShottAction ShottKit \
    | grep -v "App/Design/LayoutStyle.swift" || true)"

report "@AppStorage names store: SharedContainer.defaults" \
  "$(git grep -nE "@AppStorage\(" -- App ShottAction ShottKit | grep -v "store: SharedContainer.defaults" || true)"

report "Only Raster.swift makes a CIContext (Raster.ciContext)" \
  "$(git grep -nE "CIContext\(" -- App ShottAction ShottKit | grep -v "ShottKit/Render/Raster.swift" || true)"

report "Rendering never runs Vision: only ShottKit/Recognize uses it" \
  "$(git grep -nE "import Vision|VNRequest|VNRecognize|VNDetect" -- App ShottAction ShottKit | grep -v "ShottKit/Recognize/" || true)"

report "Strokes are a Stroke list, not PencilKit" \
  "$(git grep -nE "import PencilKit|PKDrawing|PKCanvasView" -- App ShottAction ShottKit || true)"

report "Unit tests use Swift Testing, not XCTest" \
  "$(git grep -n "import XCTest" -- Tests || true)"

report "There is no in-app purchase" \
  "$(git grep -nE "SKPayment|SKProduct|Product\.products|Product\.purchase|Transaction\.(updates|currentEntitlements)" -- App ShottAction ShottKit || true)"

# Both SDKs live in App/GoogleAnalytics and App/PostHog, which the share extension does not compile (project.yml).
report "Only App/GoogleAnalytics and App/PostHog import Firebase or PostHog" \
  "$(git grep -nE "^[[:space:]]*import (Firebase|PostHog)" -- App ShottAction ShottKit \
    | grep -vE "^App/(GoogleAnalytics|PostHog)/" || true)"

report "The repo is public: no Xcode project, signing file, .env or GoogleService-Info.plist is tracked" \
  "$(git ls-files | grep -E "\.(xcodeproj|xcworkspace)/|(^|/)GoogleService-Info\.plist$|(^|/)\.env($|\.)|\.(p8|p12|cer|mobileprovision|provisionprofile)$" \
    | grep -v "\.env\.example$" || true)"

report "project.yml: the only packages are Firebase and PostHog, each pinned with exactVersion" \
  "$(awk '
    /^packages:/ { in_packages = 1; next }
    /^[^ #]/ { in_packages = 0 }
    in_packages && /^  [A-Za-z0-9_-]+:/ {
      if (name != "" && !pinned) print name " has no exactVersion"
      name = $1; pinned = 0
      if ($1 != "Firebase:" && $1 != "PostHog:") print "package " $1 " is not allowed"
    }
    in_packages && /exactVersion:/ { pinned = 1 }
    END { if (name != "" && !pinned) print name " has no exactVersion" }
  ' project.yml)"

report "project.yml: only the Shott target links a package (the share extension links none)" \
  "$(awk '
    /^targets:/ { in_targets = 1; next }
    /^[^ #]/ { in_targets = 0 }
    in_targets && /^  [A-Za-z0-9_-]+:/ { target = $1 }
    in_targets && /^ +- package:/ && target != "Shott:" { print target " links " $3 }
  ' project.yml)"

report "project.yml: Firebase collection starts off (FIREBASE_ANALYTICS_COLLECTION_ENABLED: false)" \
  "$(grep -qE "^[[:space:]]*FIREBASE_ANALYTICS_COLLECTION_ENABLED: false" project.yml || echo "FIREBASE_ANALYTICS_COLLECTION_ENABLED is not false in project.yml")"

report "Every file path AGENTS.md names exists" \
  "$(python3 - <<'PY'
import re, subprocess
files = set(subprocess.run(["git", "ls-files"], capture_output=True, text=True, check=True).stdout.split("\n"))
text = open("AGENTS.md").read()
# CI writes GoogleService-Info.plist and the app writes document.json; neither is in the repo.
skip = {"origin/main", "GoogleService-Info.plist", "document.json"}
for token in sorted(set(re.findall(r"`([A-Za-z0-9_./+-]+)`", text))):
    if token in skip or not re.search(r"\.(swift|md|py|sh|yml|json|xcassets)$", token):
        continue
    if "/" in token:
        if not any(f == token or f.startswith(token + "/") for f in files):
            print(f"`{token}` is not in the repo")
    elif not any(token in f.split("/") for f in files):
        print(f"`{token}` is not in the repo")
PY
)"

if [ "$fail" -ne 0 ]; then exit 1; fi
echo "rules ok"
