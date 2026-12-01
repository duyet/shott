# Launch kit

Copy and art for the first public beta of Shott. Written against `main` at `4b60201`.

| File | What it is |
| --- | --- |
| `app-store.md` | App Store listing, a claim ledger, and what to trim if a feature is missing |
| `testflight.md` | Beta App Description, What to Test, feedback steps, public link setup |
| `posts.md` | Launch posts for X, Threads, LinkedIn, Reddit, Show HN, and Product Hunt |
| `art/` | Hero, social card, Instagram card, and "Join the beta" card |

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

## Render the App Store screenshots

The UI tests attach screenshots to the CI run. When the `ui-screenshots` artifact exists, download it and compose the six slides at 1320 by 2868.

```bash
gh run download <run-id> -n ui-screenshots -D /tmp/ui-shots
uv run --with pillow --with cairosvg python scripts/appstore_screens.py /tmp/ui-shots
```

- Each slide takes the first file whose name matches its patterns. The patterns are in `SLIDES` at the top of `scripts/appstore_screens.py`, for example `*backdrop*` for the second slide, or a leading `02`.
- A slide with no match is rendered from `design/mockups/*.svg` if one matches, and otherwise from a drawn placeholder. Placeholders go to `art/appstore-placeholder/`, which is not committed. Real slides go to `art/appstore/`.
- The redact, text, and pro slides show features that are coming soon. Pass `--slides beautify,backdrops,share` to render only what the build has.
- Apple's frames are not used. The script draws the device.
