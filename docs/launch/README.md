# Launch kit

Copy and art for the launch of Shott on the App Store: https://apps.apple.com/app/id6841496062 (version 0.1.20 went live on 2026-12-05).

| File | What it is |
| --- | --- |
| `app-store.md` | App Store listing, a claim ledger, and what to trim if a feature is missing |
| `testflight.md` | The TestFlight beta program, kept for reference: Beta App Description, What to Test, feedback steps |
| `posts.md` | Launch posts for X, Threads, LinkedIn, Reddit, Show HN, and Product Hunt |
| `art/` | Hero, social card, Instagram card, and "On the App Store" card |
| `appstore/` | Product page header, search results asset, and screenshots |
| `readme/` | Captures for the repository README |

## Check the copy

```bash
python3 scripts/launch_copy_check.py        # exits 1 on a wrong count, a banned word, a dash, or another app's name
python3 scripts/launch_copy_check.py --fix  # rewrites the Count lines first
```

## Render the art

```bash
uv run --with pillow --with cairosvg python scripts/launch_art.py
```

The output is the same on every run. It uses Inter when it is installed, or when `SHOTT_FONT_DIR` points at a folder with Inter-Regular, Medium, SemiBold, and Bold. Otherwise it falls back to Noto Sans, then Liberation Sans, then DejaVu Sans. The committed PNGs use Noto Sans. The script prints the font it picked.

## Render the App Store art

Every app screen in the store art is a capture from the `ui-screenshots` artifact of a green CI run on `main`. The scripts draw no app UI, and they stop when a capture is missing.

```bash
run=$(gh run list -R duyet/shott -w CI -b main -s success -L 1 --json databaseId -q '.[0].databaseId')
gh run download "$run" -R duyet/shott -n ui-screenshots -D /tmp/ui-shots
export SHOTT_FONT_DIR=~/.cache/shott-fonts
uv run --with pillow --with cairosvg python scripts/appstore_header.py /tmp/ui-shots
uv run --with pillow --with cairosvg python scripts/appstore_screens.py /tmp/ui-shots
```

`SHOTT_FONT_DIR` must hold `InterVariable.ttf` from github.com/rsms/inter. Inter stands in for SF Pro. The colors come from `App/Design/Theme.swift`. The header's headline is `HEADLINE` in `scripts/appstore_header.py`, and the site's hero says the same.

| Output in `docs/launch/` | Size | Use |
| --- | --- | --- |
| `appstore/header-3840x1646.png` | 3840 by 1646 | Product page header |
| `appstore/search-3840x2560.png` | 3840 by 2560 | Search results asset |
| `appstore/universal-5244x2950.png` | 5244 by 2950 | One file that App Store Connect accepts for both placements |
| `appstore/iphone-69/` | 1320 by 2868 | 6.9-inch screenshots |
| `appstore/iphone-61/` | 1206 by 2622 | 6.3-inch and 6.1-inch screenshots |
| `appstore/ipad-13/` | 2064 by 2752 | 13-inch iPad screenshots |
| `readme/` | 600 wide | Captures for the repository README |

- Apple crops the header and the search results asset by device. The wordmark and the headline sit inside Apple's Art Safe Area, and `appstore_header.py` stops if they leave it. The safe areas are in [Creative assets specifications](https://developer.apple.com/help/app-store-connect/reference/app-information/creative-assets-specifications/). Pass `--guides` to draw them.
- Each slide takes the first capture whose name matches its patterns in `SLIDES`, at the top of `scripts/appstore_screens.py`.
- Captions carry no prices and no price words (Guideline 2.3.7). The script checks them.- Apple's frames are not used. The script draws the phone and the iPad.

## Upload the App Store art

```bash
uv run -q --with pyjwt --with cryptography python scripts/asc_assets.py
```

The script needs the same three `ASC_` variables as `scripts/asc_metadata.py`. It runs three steps: `screenshots`, `header`, and `search`. Name one or more steps to run only those. A slot that already holds the same file stays as it is. Otherwise the script deletes the old asset and uploads the new one. It never submits for review.

To place the header by hand instead, open the app in App Store Connect, then the iOS version, then **Product Page Information**. Drag `header-3840x1646.png` onto the **Header** tab and `search-3840x2560.png` onto the **Search Results** tab. Check both in **Preview**.
