# Whitemon 3 — flying artwork, standard interactions

The source is the user's `whitemon3.png`, preserved as `Resources/whitemon3-source.png`.
The character has a rounded white body, broad wings, red/blue crown tips, triangular belly
markings, tiny feet and a feathered tail. The movement and activity art looks airborne;
the character retains all standard interaction and physics states.

There are ten transparent atlases, each with eight frames across six rows. The built-in image
tool produced seven sheets (336 drawings). Moods, gestures and reactions were rejected again
on retry, so those three sheets (144 frames) adapt the completed flight cycles with local face
expressions, small tilts and hover motion. This follows the user's earlier sprite fallback
preference. The later reaction revision described below replaces KO, recover and drag.
Wing gestures reuse compatible cheerful or winking poses; they are approximate
gestures rather than separate new wing drawings.

Prompts and untouched generated files are in `output/whitemon3/prompts/` and
`output/whitemon3/originals/`. `Tools/CompleteWhitemon3.swift` reproduces the adapted sheets;
`output/whitemon3/adapted-frames.json` records each action's source. No API/CLI generation
fallback is used. The `*-edit.txt` prompts record generation retries against the movement sheet.

The expanded reference is preserved as `Resources/whitemon3-reactions-reference.jpeg`.
The reaction-sheet generation request was rejected again. Following the user's sprite
fallback preference, `Tools/ReviseWhitemon3Reactions.swift` extracts its original fainted,
tilted/dangling and drooping poses. Their faces are preserved. KO and drag have subtle
breathing/sway cycles; recovery moves through the supplied poses and the existing wake
drawings. These are adaptations of source poses, not eight newly illustrated in-betweens.
Click, hit and dizzy remain unchanged. The attempted prompt, cutouts, previous assets and
source rectangles are saved under `output/whitemon3-revision/`.

| Atlas | Rows, top to bottom |
|---|---|
| `whitemon3-movement.png` | Hover idle, look, profile look, cruise, air dash, ascend |
| `whitemon3-air.png` | Upward boost, descent, air brake, controlled fall, fly, hover |
| `whitemon3-rest.png` | Relaxed hover, look while resting, reclined hover, sleep, yawn, wake |
| `whitemon3-joy.png` | Happy, excited, giggle, laugh, dance, cheer |
| `whitemon3-affection.png` | Content, bliss, wink, love, hug, shy |
| `whitemon3-moods.png` | Smug, cry, confused, pout, shocked, surprised |
| `whitemon3-gestures.png` | Approval, chatty, flex, wave, think, idea |
| `whitemon3-activities.png` | Gaming, reading, working, studying, singing, plushie |
| `whitemon3-snacks.png` | Eat, ramen, drinking, snack, peek, notice |
| `whitemon3-reactions.png` | Click, hit, fainted pose, recover, dizzy, dangling drag |

The 60 action IDs match Whitemon 2 so all existing interactions remain available. Running
uses dash artwork at 18 fps while keeping the ordinary run state. Each loop has eight
distinct frames; one-shot actions
retain their timing and final-frame holding behavior. The runtime mirrors left-facing art
for rightward travel. The mapper registers each crop's horizontal origin and retains a
shared vertical anchor per action. Jump, landing, descent and recovery use measured per-frame
vertical anchors to remove placement drift; runtime physics supplies travel. Non-reaction
movement/activity rows have a 12-pixel visual lift, so walking looks like low flight while
the physical position, collisions and hit testing continue to work normally.
Mapping preserves each completed atlas's alpha and pixels.

`flightOnly: false` restores the same action logic as Whitemon 1 and 2. Walk and run move
along floors/window tops; throws retain velocity, gravity, spinning, impacts and fainting.
Climb, peek, jump, sit, lounge, sleeping, eating, ball play and activities remain available.
Fly is a separate action with ordinary takeoff, hovering and landing. The Can Fly preference
applies to this form as well. The action menu matches the earlier forms.

Whitemon 2 evolves into this form when hunger, energy and happiness are all at least 90%,
using the same latched threshold, animation and persistence logic as the first evolution.
The pet keeps its ID, custom name, tint and needs. Whitemon 3 is the final stage.
If any need falls to 10% (`devolution` in the config), it returns to the first Whitemon and
starts over; `Tools/map_whitemon3.py` copies that setting from `whitemon2.json`.
Whitemon 2 and Whitemon 3 both use `sizeFactor: 1.2`, relative to Whitemon 1's 1.0.

## Rebuild and preview

```bash
swiftc -O -parse-as-library -module-cache-path build/ModuleCache \
  Tools/InspectAtlas.swift -o build/inspect-atlas
swiftc -O -parse-as-library -module-cache-path build/ModuleCache \
  Tools/ReviseWhitemon3Reactions.swift -o build/revise-whitemon3-reactions
./build/revise-whitemon3-reactions
python3 Tools/measure_whitemon3.py
python3 Tools/map_whitemon3.py
swiftc -O -swift-version 5 -module-cache-path build/ModuleCache \
  Sources/SheetSlicer.swift Sources/Sprites.swift Tests/main.swift -o build/sprite-tests
./build/sprite-tests
./build.sh
```

To rebuild the three adapted sheets, first retain the generated-sheet measurements in
`build/whitemon3/`, compile `Tools/CompleteWhitemon3.swift` with `swiftc -O -parse-as-library`,
run it from the project root, then run the reaction revision, measurement and mapping above.
The revision uses the original reaction atlas archived under
`output/whitemon3-revision/previous/Resources/` to preserve its unchanged rows.

Open `build/whitemon3-animations.html` to play, slow, mirror and inspect every sequence.
The mapper validates full rows, transparency, clear cell edges and registration before
writing the runtime configuration. Tests also check loop overlap, all action IDs, distinct
frames, both evolution thresholds, matching action menus, normal throwing/impact/fainting,
walking/running, optional flight/landing, activities and both 1.2× sizes.
Small generated drawing variations can remain; these checks do not guarantee pixel-perfect
in-betweens.
