# Third-party notices

Shott ships no third-party assets and no third-party code.

The wallpapers (`App/Resources/Assets.xcassets/Wallpapers`) are generated procedurally by `scripts/wallpapers.py` in this repository, using fixed random seeds:

```
uv run --with pillow --with numpy python scripts/wallpapers.py
```

The line art in `App/Resources/Assets.xcassets/Doodles` and the mockups in `design/mockups` are original drawings made for Shott. `design/doodles/doodles.py` generates the line art. The mockups name system fonts only, and no font files are in this repository.
