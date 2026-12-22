# Animation artwork

The active library has 60 behaviours backed by 248 character drawings and 12 effect icons.
Every active sheet has authored transparency; no purple or black background is keyed out at runtime.
The ten new character atlases each contain six columns and four rows (24 frames), at 1536 × 1024.
The approved eight-frame flight sheet is retained.

Created with the built-in image-generation tool, using `sheet-flight.png` for the approved character
identity and the original `sheet-main.png` for pose context. Original sheets are preserved.

| Saved asset | Rows, from top to bottom |
|---|---|
| [sheet-movement.png](sheet-movement.png) | Idle, looking, walking, running |
| [sheet-rest.png](sheet-rest.png) | Sitting, lounging, sleeping, yawning |
| [sheet-reactions.png](sheet-reactions.png) | Click, recoil/fall, dazed, getting up |
| [sheet-friendly.png](sheet-friendly.png) | Happy, excited, content, laughing |
| [sheet-feelings.png](sheet-feelings.png) | Crying, pouting, shy, confused |
| [sheet-gestures.png](sheet-gestures.png) | Dancing, waving, thumbs-up, flexing |
| [sheet-air-and-thinking.png](sheet-air-and-thinking.png) | Jump phases, dangling, thinking, peeking |
| [sheet-affection.png](sheet-affection.png) | Holding a heart, bunny plush, cheering, singing |
| [sheet-activities.png](sheet-activities.png) | Gaming, reading, laptop, studying |
| [sheet-snacks.png](sheet-snacks.png) | Ramen, bubble tea, popcorn, winking |
| [sheet-flight.png](sheet-flight.png) | Eight matching flight frames; shared with hover |
| [sheet-effects.png](sheet-effects.png) | Twelve hearts, sparkles, stars and reaction icons |

The exact prompts for the ten character atlases are in [animation-art.json](animation-art.json).
The effects prompt is in [animation-effects-prompt.txt](animation-effects-prompt.txt).
A targeted correction to the recoil row is recorded in
[animation-reactions-fix-prompt.txt](animation-reactions-fix-prompt.txt): the drawing size was reduced
inside each cell to prevent neighbouring hair from overlapping, and its display scale compensates.
The earlier flight prompt is in [flight-art.md](flight-art.md).

`pet.json` maps every existing action to these cells. Fixed horizontal anchors and shared loop
baselines prevent crop-induced jitter. Getting-up frames have individual ground anchors so the
body remains on the floor as it changes shape. The renderer adds continuous breathing and stride
motion, and flight/hover retain their phase when changing speed.

`Tools/InspectAtlas.swift` reads alpha and measures cell bounds without changing image pixels.
`Tools/map_animations.py` validates those reports, maps every behaviour, and generates
`build/animations.html` for local playback. See the project README for commands.

Some PNG viewers show the hidden RGB behind transparent pixels as a grey or dark glow. Use a
viewer that composites the alpha channel, such as the app or the local animation preview.
