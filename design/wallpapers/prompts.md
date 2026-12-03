# Wallpaper prompts

The bundled wallpapers are generated art, made with GPT Image 2.5 (`gpt-image-2.5-flare`, 2048 x 2048, quality high) in December 2026. The owner chose the look: soft, simple, film-grain landscapes, like a hazy summer photograph. Each prompt is the wallpaper's line followed by the shared style. Import the results with `scripts/wallpapers.py`.

Shared style:

> Square wallpaper. Soft dreamy analog film photograph, visible fine 35mm film grain, gentle hazy sunlight, soft pastel colors, slightly faded and warm, shallow depth of field. Simple calm composition with large areas of open sky or soft space, nothing busy. No people, no text, no letters, no logos, no signs, no watermark.

| id | prompt |
|---|---|
| `meadow` | A soft grassy hill under a bright blue sky with big fluffy white cumulus clouds, a few tiny birds far away, blurred pink cosmos wildflowers in the out-of-focus foreground. |
| `launch` | A slim white rocket lifting off far in the distance from a small launch tower on a flat coast, a tall bright flame and huge soft billowing clouds of white and peach steam, calm pale blue hazy sky taking most of the frame, a still lagoon reflecting golden light in the foreground. Plain unbranded rocket. |
| `dune` | Smooth rolling sand dunes at golden hour, soft peach and apricot light, long gentle shadows, a pale lavender sky with a faint haze. |
| `bloom` | Close view of soft pink and peach poppy petals floating against a creamy pale sky, very shallow depth of field, petals mostly out of focus like soft glowing shapes. |
| `mist` | A still misty lake at dawn, layers of pale blue-grey mountains fading into fog, a soft pink glow on the horizon, quiet mirror reflections. |
| `aurora` | A soft green and violet aurora glowing over gentle snowy hills under a deep blue night sky full of faint stars, dreamy and quiet. |

## Second set: color fields, swirl and pixel art

Added after the owner sent dithered color-field, holographic and pixel-art references. `sorbet`, `lagoon`, `mint` and `canyon` are generated as smooth color fields; `scripts/wallpapers.py` turns them into coarse halftone pixels with an ordered dither. `pixel-sky` is snapped to a 128-pixel grid. `canyon` and `pixel-sky` replace their first-set images. Each prompt below is used as is, with no shared style line.

Color-field ending, added to each of the four: "Square. Abstract smooth fluid color field: a few large soft blurry blobs and flowing ribbons of color melting into each other, airbrushed, no hard edges, no objects, no texture, no text."

| id | prompt |
|---|---|
| `sorbet` | Colors: warm orange, sunny yellow and soft pink-lilac with a pale near-white glow in the middle. |
| `lagoon` | Colors: mustard and golden ochre ground with one winding ribbon of soft teal-mint crossing it diagonally like a river seen from above. |
| `mint` | Colors: fresh mint green and pale aqua with a few soft patches of magenta-violet and one of bright cyan. |
| `canyon` | Colors: peach and sand with a deep warm vermilion red pool on one side and a soft dusty teal-blue edge on the other. |
| `holo` | Square wallpaper. Abstract holographic silk: smooth flowing swirls of pastel pink, peach, aqua and cyan over periwinkle blue and violet, like iridescent smoke or liquid light, very soft and dreamy, fine film grain. No objects, no text. |
| `pixel-sky` | Square pixel art landscape with large chunky pixels and a limited soft palette: a bright blue sky with three small cream and pink pixel clouds and a round yellow sun, soft lilac pixel hills far away, a row of simple white pixel towers and arches, green bushes, and a strip of yellow-green grass at the bottom. Calm, simple, lots of sky. No text, no people. |

The ids are stored in documents and Recents, so a new image keeps its slot's id even when the subject changes.
