# Whitemon v2 sprite frames

The current Whitemon set contains **480 newly drawn animation frames across all 60
existing actions**: ten transparent PNG atlases, each with eight columns and six rows.
The artwork was created with the built-in image generation tool, using the original
`whitemon-source.png` as the character reference and the new movement sheet as a shared
model reference. No API/CLI fallback was used.

The new drawings preserve the cream crown-shaped head, tiny hands and feet, round white
shell, red and blue markings, pink cheeks, dark outlines and pastel shading. Walk/run
sequences now have ordered limb poses. Expressions, gestures and activities have their
own drawn changes instead of the previous sticker rotations and stretches.

## Files

| Atlas | Rows, top to bottom | Drawings |
|---|---|---:|
| `whitemon-movement-v2.png` | Idle, look, look side, walk, run, climb | 48 |
| `whitemon-air-v2.png` | Jump up, jump down, land, fall, fly, hover | 48 |
| `whitemon-rest-v2.png` | Sit, sit look, lounge, sleep, yawn, wake | 48 |
| `whitemon-joy-v2.png` | Happy, excited, giggle, laugh, dance, cheer | 48 |
| `whitemon-affection-v2.png` | Content, bliss, wink, love, hug, shy | 48 |
| `whitemon-moods-v2.png` | Smug, cry, confused, pout, shocked, surprised | 48 |
| `whitemon-gestures-v2.png` | Thumbs up, chatty, flex, wave, think, idea | 48 |
| `whitemon-activities-v2.png` | Gaming, reading, working, studying, singing, plushie | 48 |
| `whitemon-snacks-v2.png` | Eat, ramen, drinking, snack, peek, notice | 48 |
| `whitemon-reactions-v2.png` | Click, hit, knocked out, recover, dizzy, drag | 48 |

`whitemon-v2-art.json` records actual image dimensions and action order. `whitemon.json`
contains the exact cell rectangles, registration anchors, playback rates and loop flags.
Read frames left to right within each row. Use the recorded dimensions: the generator
was asked for 2048×1536 but its returned size can differ.

These sheets are 1448×1086 with 181×181 cells. The knocked-out row uses a crop origin
12 pixels lower than the nominal grid so its lowest outline has clear padding. Use
the exact rectangles in `whitemon.json`; `rowCropOffsetsY` records this in the manifest.

The original generated files and final prompts are saved under
`output/whitemon-v2/originals/` and `output/whitemon-v2/prompts/`. Resource PNGs are
byte-for-byte copies; their authored alpha is preserved. Mapping does not resize,
redraw, morph, crossfade or alter image pixels.

## Playback and registration

Each row uses a shared horizontal centre and ground baseline. All sheets use a scale
derived from the new neutral standing model, so resting poses are not stretched to
standing height. Existing facing directions and single-action/loop behaviour are retained.
Additional runtime sticker deformation is disabled for this set.

Jump and landing rows have individual ground anchors so the physics engine supplies
travel. Landing plays at 32 fps, finishing its eight frames in 0.25 seconds, within the
existing 0.28-second landing state. Walk and run play at 12 and 16 fps; quiet rest plays
more slowly. The original character's particle icons remain shared.

Generated drawings can retain small line or shape variations. Alignment and silhouette
overlap checks catch clipping and large jumps; they do not certify pixel-perfect animation.
Use the preview to judge pose changes and loop joins visually.

## Preview, validate and rebuild

Open `build/whitemon-animations.html` to play every action, inspect individual frames,
mirror playback, change speed/size and switch between light, dark and checker backgrounds.

Recreate measurement reports and mapping from the saved resource sheets:

```bash
swiftc -O -parse-as-library -module-cache-path build/ModuleCache \
  Tools/InspectAtlas.swift -o build/inspect-atlas
mkdir -p build/whitemon-v2
for name in movement air rest joy affection moods gestures activities snacks reactions; do
  ./build/inspect-atlas "Resources/whitemon-$name-v2.png" 8 6 \
    > "build/whitemon-v2/$name-raw.json"
done
./build/inspect-atlas Resources/whitemon-reactions-v2.png 8 6 0,0,12,0,0,0 \
  > build/whitemon-v2/reactions-raw.json
python3 Tools/map_whitemon_v2.py
swiftc -O -swift-version 5 -module-cache-path build/ModuleCache \
  Sources/SheetSlicer.swift Sources/Sprites.swift Tests/main.swift -o build/sprite-tests
./build/sprite-tests
./build.sh
```

The sprite tests load both pets, check all 120 actions, eight distinct Whitemon frames
per action, transparency, clear cell edges, shared loop anchors, adjacent silhouette
overlap including the loop seam, and one-shot final-frame holding.

## Previous version

The previous unversioned PNG sheets and `whitemon-source.png` remain intact.
`output/whitemon-v2/whitemon-v1.json` and `whitemon-v1-art.md` preserve the previous mapping
and authoring notes. `Tools/BuildWhitemon.swift` and `Tools/map_whitemon.py` are the old
648-motion-frame/36-generated-frame pipeline; use the **v2 mapper above** for this set.
The original pet's assets and behaviour are unchanged.
