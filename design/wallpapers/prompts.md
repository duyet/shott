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
| `pixel-sky` | A wide open sky at sunset filled with soft cotton candy clouds in pink, lilac and pale gold, the thin edge of a calm sea at the very bottom. |
| `canyon` | Soft terracotta mesas and canyon walls far away under a hazy warm sky, dusty pastel orange and rose tones, a few small desert shrubs blurred in the foreground. |
| `mist` | A still misty lake at dawn, layers of pale blue-grey mountains fading into fog, a soft pink glow on the horizon, quiet mirror reflections. |
| `aurora` | A soft green and violet aurora glowing over gentle snowy hills under a deep blue night sky full of faint stars, dreamy and quiet. |

The ids are stored in documents and Recents, so a new image keeps its slot's id even when the subject changes.
