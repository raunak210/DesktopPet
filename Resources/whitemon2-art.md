# Whitemon 2 — complete animation sequences

This is the evolved **second-stage character**, with its existing white body, long neck,
three pointed head spikes, small wings, red chest triangle and blue side markings.
It is separate from `whitemon-*-v2.png`, which belongs to the first-stage Whitemon.

The new set contains **480 generated drawings: eight frames for each of the 60 existing
actions**, in ten transparent PNG sheets. It replaces the previous playback that reused
72 poses. The built-in image generation tool was used, with `whitemon2-source.png` and
the new movement sheet as model references. No API/CLI fallback was used.

Whitemon 2 now evolves into Whitemon 3 when all three needs reach 90%, using the
same evolution logic as Whitemon 1. Its approved artwork remains unchanged.
It starts with every need at 50% (`startingNeeds`), so it must be raised again to evolve.
If any need falls to 10% (`devolution` in the config), it returns to the first Whitemon.

## Current design and size

The previous `*-smooth.png` design is active again, as requested. The wider-body and
reshaped-crown revision is archived in `output/whitemon2-refined/`; it is not used by
`whitemon2.json`.

`sizeFactor: 1.2` makes Whitemon 2 20% larger than Whitemon 1, matching Whitemon 3's
current size factor. The global Size setting scales all three stages. The factor
applies to rendering, collision width, movement clearance, interaction coordinates and
canvas layout. `baseHeight` continues to normalize the source drawing dimensions.

## Sprite sheets

| Resource | Rows, top to bottom |
|---|---|
| `whitemon2-movement-smooth.png` | Idle, look, look side, walk, dash run, climb |
| `whitemon2-air-smooth.png` | Jump up, jump down, land, fall, fly, hover |
| `whitemon2-rest-smooth.png` | Sit, sit look, lounge, sleep, yawn, wake |
| `whitemon2-joy-smooth.png` | Happy, excited, giggle, laugh, dance, cheer |
| `whitemon2-affection-smooth.png` | Content, bliss, wink, love, hug, shy |
| `whitemon2-moods-smooth.png` | Smug, cry, confused, pout, shocked, surprised |
| `whitemon2-gestures-smooth.png` | Thumbs up, chatty, flex, wave, think, idea |
| `whitemon2-activities-smooth.png` | Gaming, reading, working, studying, singing, plushie |
| `whitemon2-snacks-smooth.png` | Eat, ramen, drinking, snack, peek, notice |
| `whitemon2-reactions-smooth.png` | Click, hit, knocked out, recover, dizzy, drag |

Each sheet has eight columns and six rows. Read each action left to right. Actual image
sizes are in `whitemon2-smooth-art.json`; use the exact rectangles in `whitemon2.json`
to slice frames. Crops are individually centred horizontally to remove placement drift,
so they can differ from the nominal grid boundaries.

## Dash and playback

The existing `run` action is now a sustained dash: a low forward lean, swept-back crown
spikes and small wings, tucked arms, and fast alternating strides. It plays at **18 fps**
and faces left; the app mirrors it when travelling right. A correction pass removed
speed strokes that crossed cell boundaries. The character design remains the same.

Every action has its own eight drawings. Extra procedural sprite motion is disabled for
this set, since the pose changes are in the drawings. Normal gameplay physics still applies.
Loop flags are preserved from the previous configuration. Jump and landing frames use
individual ground anchors so world motion comes from physics. Eight landing frames at
32 fps complete in 0.25 seconds, within the 0.28-second landing state.

Scale comes from the neutral standing model, so reclining and dash poses retain the same
body size rather than being stretched to standing height. Each action has a shared origin;
horizontal crop registration removes unintended drift without resampling or modifying pixels.
Per-frame `anchorXs` also align crops that meet the sheet's right edge, keeping the last
frame aligned with the first. The native loader and browser preview use the same anchors.
The resource PNGs are byte-for-byte copies of the generated originals and preserve their alpha.

## Preview and rebuild

Open `build/whitemon2-animations.html` to play all actions, inspect frames, mirror the
character, slow playback and choose a light/dark/checker background.

The sequence plan, descriptions and timing are in `Resources/whitemon2-sequences.json`.
Original generated images and final prompts are saved in
`output/whitemon2-smooth/originals/` and `output/whitemon2-smooth/prompts/`.

Run from the project root:

```bash
swiftc -O -parse-as-library -module-cache-path build/ModuleCache \
  Tools/InspectAtlas.swift -o build/inspect-atlas
python3 Tools/measure_whitemon2.py
python3 Tools/map_whitemon2_smooth.py
swiftc -O -swift-version 5 -module-cache-path build/ModuleCache \
  Sources/SheetSlicer.swift Sources/Sprites.swift Tests/main.swift -o build/sprite-tests
./build/sprite-tests
./build.sh
```

The sprite tests load all four character libraries and check all 240 actions, distinct frames,
transparency, clear edges, consistent frame sizes and anchors, adjacent silhouette
overlap at the rendered anchors including the loop seam, one-shot holding, dash timing and
evolution metadata. A shifted-drawing fixture checks horizontal registration at sheet edges.
These checks detect clipping and large pose jumps; small generated line/shape variations
can remain, so visual playback is still the final quality check.

## Previous artwork

The supplied `whitemon2-source.png` and old `whitemon2-poses.png` are preserved.
The old configuration and notes are backed up in `output/whitemon2-smooth/previous/`.
`Resources/whitemon2-art.json` and `Tools/BuildWhitemon2.swift` are the legacy pose-cutting
pipeline; use the new commands above to rebuild these sequences.

The first-stage artwork, evolution threshold, saved identity, needs and game behaviour
are unchanged. Quit and reopen the rebuilt app to load the new sprites.
