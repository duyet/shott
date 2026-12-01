# Third-party notices

Shott ships no third-party assets and no third-party code.

The wallpapers (`App/Resources/Assets.xcassets/Wallpapers`) and the app icon are generated procedurally by `scripts/wallpapers.py` in this repository, using fixed random seeds:

```
uv run --with pillow --with numpy python scripts/wallpapers.py
```
