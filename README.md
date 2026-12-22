# Desktop Pet 🐾

A native macOS desktop companion with three summonable characters. The original Cute Girl has 240 character frames
across movement, rest, reactions, expressions, gestures and activities, plus eight flying
frames and 12 particle icons. All 60 behaviours use the refreshed artwork. She lives on top of your windows,
walks along the Dock, climbs the screen edges, **flies anywhere on the screen**, and reacts to
almost everything you do. No external dependencies: just Swift and Apple's native frameworks.

Choose **Summon Cute Girl 🎀**, **Summon Blonde Girl 🌼**, or **Summon Whitemon 🥚**
from the menu bar or any pet's right-click menu. These replace **Add a Friend**.
An existing character's entry becomes **Call … Here** and recalls that same pet,
including hidden or sleeping pets, without creating duplicates. Custom names and
needs are saved; existing colored friends remain compatible. The six-pet limit
still applies to new summons, while recall works at capacity.

**Blonde Girl** matches the supplied blonde sprite sheet, including her black bows
and dark dress. She has all 60 actions with **480 authored animation frames**,
registered origins, action-specific timing and transparent backgrounds. Inspect
[her animation preview](build/blonde-animations.html) or read
[her artwork notes](Resources/blonde-art.md). She uses the same interactions as
Cute Girl and does not evolve.

**Whitemon is also available:** choose **Summon Whitemon 🥚** from the menu bar or any pet's
right-click menu, or press **⌃⌥T**. Whitemon joins the existing pet and has all 60 actions,
480 newly drawn animation frames, its own saved identity, name and needs. Once summoned, the command
becomes **Call Whitemon Here**; it recalls the same pet and shows hidden pets. The six-pet
limit still applies. Use **Say Goodbye to Whitemon** to dismiss it when another pet remains.

**Whitemon has three evolution stages.** A new Whitemon starts with low needs (hunger 10%,
energy 20%, happiness 10%). Once **all three reach 90%**, it becomes **Whitemon 2**. The same
threshold evolves Whitemon 2 into **Whitemon 3**. Each change is saved; the
pet keeps its identity and custom name. Whitemon 2 starts with every need at 50%, so it has to be
raised to 90% again; Whitemon 3 keeps the needs it earned. The Evolution bar appears while another stage remains.
The summon command recalls the same pet in any of its three forms.

**Neglect sends it back to the start.** If **any one** need of Whitemon 2 or Whitemon 3 falls to
**10%**, it turns back into the first Whitemon with the low starting needs, and grows up again
from there. It keeps its identity and custom name. Below 20% hunger or happiness it warns you;
food in reach saves it right up to the last moment. Left alone from 90%, this takes roughly two
hours. It naps before its energy gets that low, and time with the app closed never counts: an
evolved pet comes back with every need at 20% or more.

**Whitemon 3 uses flying artwork with the normal actions.** Its 480 frames cover the same
60 actions as Whitemon 1 and 2. Walking uses a low flying cycle and running uses a dash cycle,
with a small visual gap above the physical floor. Jumping, climbing, throwing, dropping,
impact fainting, recovery, resting and activities use the ordinary interaction rules. Fly,
Fly to a Window and Land Now remain separate actions controlled by the Can Fly setting.
Drag and fainting use original poses from the newly supplied expanded reference sheet.

Whitemon 2 and Whitemon 3 both use `sizeFactor: 1.2` (20% larger than Whitemon 1).
Whitemon 2 keeps its approved design. Inspect the third form in
[build/whitemon3-animations.html](build/whitemon3-animations.html), with details in
[Whitemon 3 artwork notes](Resources/whitemon3-art.md).

To tune it, edit `startingNeeds` and `evolution.at` in `Resources/whitemon.json` (and in
`Tools/map_whitemon_v2.py`, which regenerates that file), then run `./build.sh`. Whitemon 2's
own `startingNeeds` are in `Resources/whitemon2.json`. The way back is
`devolution.at` in `Resources/whitemon2.json` and `Resources/whitemon3.json`; the stage 3 mapper
copies the stage 2 value. Whitemon 2's
new animation set has 480 drawn frames across all 60 actions, including a forward-leaning
dash run. The previous character design is restored across all actions.
Whitemon 2 renders at **1.2× Whitemon 1’s standing size**. Adjust `sizeFactor` in
`Resources/whitemon2.json` (default `1.2`) to tune that ratio; the global Size setting
scales all three stages. Frames keep their aligned origins to reduce jitter.
See [Whitemon 2 artwork notes](Resources/whitemon2-art.md) for the sprites and rebuild steps;
preview them in [build/whitemon2-animations.html](build/whitemon2-animations.html).

Open [build/whitemon-animations.html](build/whitemon-animations.html) to inspect every sequence.
The v2 artwork has eight new illustrated poses for each of the 60 actions, with shared
registration anchors and action-specific timing. The previous sheets are kept alongside it.
[Whitemon artwork notes](Resources/whitemon-art.md) describe the source, final prompts,
frame mapping and regeneration commands. Voice reactions currently use
the same voice catalogue as the original pet.

The earlier purple sheets remain as `Resources/sheet-main.png` and `sheet-extra.png`, with
their mapping in `Resources/pet-legacy.json`. The first black-background sheet is in `OldSheet/`.

## Build & run

```bash
cd ~/DesktopPet
./build.sh
open build/DesktopPet.app
```

Needs the Xcode Command Line Tools (`xcode-select --install`) and macOS 13 or later.
To keep it around, drag `build/DesktopPet.app` into `/Applications`, then turn on
**Settings → Launch at Login** from her menu.

There's no Dock icon. She lives in the **menu bar** (her face) and on your desktop.

Open [build/animations.html](build/animations.html) to play every animation, change the preview
background, mirror it, slow it down, or inspect individual frames. This local preview uses
the same frame mapping and continuous breathing/step motion as the app.

## Interactions

| You do | She does |
|---|---|
| **Click her body** | Giggles and sparkles ("poke") |
| **Click her head** | Head pat: blushes, hearts float up |
| **Double-click** | Jumps (while flying: she lands) |
| **Click 6+ times quickly** | Gets annoyed 💢. Keep going (10+) and she faints, then gets back up |
| **Move the cursor back and forth over her** | Petting: she gives a soft voice reaction and hearts float up |
| **Scroll over her** | Tickles: she laughs |
| **⌥ Option + scroll over her** | Resize her |
| **Drag her** | Picks her up; she swings from where you grabbed her |
| **Shake her while dragging** | She gets dizzy 💫 |
| **Throw her** (drag and let go fast) | Flies with real physics, bounces off screen edges, may grab a wall and climb it. A hard landing knocks her out |
| **Drop her from high up** | Sometimes she catches herself and flies off ("Hehe, I can fly!") |
| **Click her while she flies** | She giggles and darts off somewhere else |
| **Fly Around** (menu) | Takes off and flies between spots anywhere on the screen, with a sparkle trail, then lands on the floor or on top of a window. **Land Now** brings her down |
| **Right-click her** | Her menu: stats, feed, ball, actions, rename, settings |
| **Hover over her** while she walks | She stops and looks at you |
| **Move the cursor near her** | She turns to look at it |
| **Flick the cursor past her fast** | She's startled |
| **Feed** (menu or ⌃⌥F) | A snack drops from the top of the screen; she runs over and eats it. Drag snacks anywhere, even onto windows |
| **Play Ball** (menu or ⌃⌥B) | She chases and kicks the ball; you can throw it too. Double-click a toy to remove it |
| **Come Here** (menu or ⌃⌥C) | Runs to your cursor, or **flies** to it when it's far away or high up, and hovers beside it |
| **Follow the Cursor** (menu) | Chases your cursor everywhere, flying up when it's out of reach |
| **Activities** (menu) | Plays games 🎮, reads 📖, works on her laptop 💻, studies ✏️, eats ramen 🍜, drinks bubble tea 🧋, snacks 🍿, sings 🎤, hugs her bunny 🐰 or holds a big heart 💗 |
| **Summon Cute Girl / Blonde Girl** (menu) | Adds the selected character or calls the existing one to you; wakes and shows her when needed |
| **Summon Whitemon** (menu or ⌃⌥T) | Adds Whitemon alongside the existing pet; subsequent uses call the same Whitemon back, in any stage |
| **⌃⌥P** | Hide or show all pets |
| **Sound 🔊** (menu or ⌃⌥S) | Turns her voice on or off. Off is silent at once, even mid-line. She says “Sound on!” in a bubble and giggles when it comes back on |

## Things she does on her own

- Walks, runs, sits, lies down, looks around, dances, flexes, thinks, chats in speech bubbles
- **Flies**: takes off, roams to random spots anywhere on the screen (other screens too), hovers
  with a little bob, and lands on the floor or a window top. She comes down when she's tired,
  when food appears, or after about 50 seconds
- Picks up activities by herself: gaming, reading, her laptop, studying, snacks, singing and more
- **Jumps onto app windows and walks on top of them**, rides along when you move a window,
  and falls off when you close or minimise it
- Climbs the left and right screen edges and leaps off
- Plays peekaboo at the screen edge
- **Needs**: hunger, energy and happiness drift over time (see them in her menu).
  Hungry → asks for food. Tired → yawns and naps. Sad → cries. Feeding and petting fix it
- Falls asleep when you've been away for 10 minutes and says "Welcome back!" when you return
- Greets you by time of day and when your Mac wakes from sleep
- Sometimes comments on the app you switch to (only the app name; nothing leaves your Mac)
- Remembers her name and needs between launches

## Settings (menu → Settings)

Size, speed, walk on windows, climb walls, **can fly**, react to cursor, comment on apps,
speech bubbles, always on top, launch at login, and **Preview Voice**. Sound has its own
switch in the main menu (see above).

## Voice reactions

The macOS alert effects have been replaced with 21 short voice lines across 12 actions.
Most actions now play recorded clips of a real girl's voice (see
[Recorded voice](#recorded-voice)). The rest are synthesized on-device using an installed
English feminine voice (Samantha preferred), with a light, higher pitch and
action-specific pacing.

| Action | Reactions |
|---|---|
| Poke / flying click | “Hee hee!”, “Hi hi!” |
| Happy | “Yay!”, “Yippee!” |
| Head pat / petting | “Hee hee!”, “So cozy!” |
| Jump | “Hup!”, “Whee!” |
| Take off | “Up we go!”, “Let's fly!” |
| Eat | “Yummy!”, “Nom nom!” |
| Kick the ball | “Catch!” |
| Bump / hard landing | “Oof!”, “Oopsie!” |
| Annoyed | “Hey!”, “No fair!” |
| Pick up | “Oh!”, “Easy!” |
| Laugh / giggle | “Hee hee hee!” |
| Wave | “Hi there!” |

Use **Settings → Preview Voice** to hear the voice. **Sound 🔊** (menu or ⌃⌥S) controls all reactions
and immediately stops a line when switched off. Pets share one voice channel, skip
events during speech, and wait between repeated reactions; sleeping pets stay quiet
when stroked. Speech bubbles remain a separate setting.

Lines, pitch and pacing live in [Sources/Voice.swift](Sources/Voice.swift). Optional
recordings named `Resources/voice-<line-id>.wav` take precedence over live synthesis
and are included by `build.sh`. An action with at least one recording plays only its
recordings, so it never mixes a recorded voice with the synthesized one. Empty, invalid
or overlong (over 5 s) recordings are ignored. The runtime needs no account, microphone
access or network connection.

Validate the voice catalogue and playback rules with:

```bash
swiftc -O -swift-version 5 -module-cache-path build/ModuleCache \
  Sources/Support.swift Sources/Voice.swift Tests/VoiceTests.swift -o build/voice-tests
./build/voice-tests
```

### Recorded voice

Some actions use free clips from [Pixabay](https://pixabay.com/sound-effects/), under the
[Pixabay Content License](https://pixabay.com/service/license-summary/). The original
downloads are kept in `Voices/`. Each was trimmed, faded and levelled to about −20 dBFS
into the files below.

| Action | File | Pixabay clip |
|---|---|---|
| Poke | `voice-click-1.wav` | [Giggle](https://pixabay.com/sound-effects/people-giggle-338193/) by voiceofruthie (first half) |
| Petting | `voice-pet-1.wav` | the same giggle (second half) |
| Laugh / giggle | `voice-giggle-1.wav` | the same giggle (whole) |
| Jump, take off | `voice-jump-1.wav`, `voice-fly-1.wav` | [pinkie pie 'whee'](https://pixabay.com/sound-effects/people-084229-pinkie-pie-39whee39wav-86646/) |
| Bump / hard landing | `voice-hurt-1.wav`, `voice-hurt-2.wav` | [girl scream](https://pixabay.com/sound-effects/people-girl-scream-83987/) (2 dB quieter), [Scu' Me](https://pixabay.com/sound-effects/people-scux27-me-338195/) by voiceofruthie |
| Pick up | `voice-pickup-1.wav` | Scu' Me |
| Annoyed | `voice-annoyed-1.wav`, `voice-annoyed-2.wav` | [Hmph!](https://pixabay.com/sound-effects/people-hmph-338183/) by voiceofruthie, [Girl sighs](https://pixabay.com/sound-effects/people-girl-sighs-80765/) |

Happy, eat, kick the ball and wave have no recordings yet, so they still use the
synthesized voice. To add one, save a short clip as `Resources/voice-<line-id>.wav`
using a line ID from `Voice.swift`, for example `voice-happy-1.wav`, and rebuild.

## Using a different sprite sheet

Everything about the art is in `Resources/pet.json`:

- `flightOnly` defaults to false. All current characters use normal interaction physics;
  Whitemon 3's flying appearance is in the artwork and frame anchors.
- `sizeFactor` multiplies the global Size setting for a species (default `1.0`).
  Whitemon 2 and Whitemon 3 both use `1.2`; `baseHeight` remains the source drawing’s normalization height.
- `sheet` is the main sheet; `sheets` names extra ones (`{"extra": "sheet-extra.png"}`), and a
  section with `"sheet": "extra"` is cut from that one.
- `sections`: a rectangle `[x0, y0, x1, y1]` (sheet pixels) and a frame `count` for each
  group of sprites. The slicer removes the background, ignores caption labels, and splits
  each section at the emptiest columns, so sprites may touch. `scale` evens out groups that
  were drawn at a different size. Where sprites overlap, give `frames` (one rectangle per
  frame) and `erase` (rectangles, or polygons as `x, y` pairs, left out of those frames).
  On a coloured background the slicer uses a conservative flood and a soft edge matte;
  enclosed gaps need a contiguous patch of near-background colour so hair shading stays solid.
  Caption removal follows each label's silhouette instead of cutting a large rectangle into
  nearby heads. Existing transparent sheets keep their authored alpha. Each frame keeps only
  its own pieces, with dust and stray haze cleaned from keyed sheets. `tolerance` controls
  background detection. For pre-aligned animation cells, `"trim": false` preserves the full
  frame rectangle and `anchorX` sets a shared horizontal centre in cell pixels. `anchorXs`
  can supply one horizontal anchor per frame when crops sit against a sheet edge. `anchorY`
  places the feet on the ground while retaining transparent cell padding; `anchorYs` can
  supply individual anchors for get-up sequences or registered airborne loops. Authored RGBA cells
  bypass colour removal and component trimming entirely.
- `exclude`: areas of the main sheet to ignore, such as caption text drawn over the art.
- `effects`: rectangles for hearts, sparkles, Zzz and other particle icons. `effectsSheet`
  selects their separate transparent atlas.
- `animations`: which frames play for each behaviour, e.g. `"walk": { "frames": ["walk:0-6"], "fps": 9, "faces": "left" }`.
  `faces` tells the app which way the drawing looks, so it can mirror it.
  `motion` can be `breathe`, `walk`, `run`, or `tap` (typing, gaming, munching) to add continuous movement between drawings.
  Looping poses have six matching frames; action sequences such as recoiling or getting up
  play once and hold their final frame. Jump phases are selected by the existing physics.
  Flight uses eight aligned frames at 12 fps; hovering uses the same cycle at 8 fps. Switching
  between them preserves animation phase and uses separate speed thresholds to prevent flicker.
  All asset paths and generation prompts are indexed in [Resources/animation-art.md](Resources/animation-art.md).

- `cutout` (only needed for sheets on a black background, like the old one): a clean,
  transparent copy of the sheet for the app to use instead. `./build.sh`
  makes it automatically with Apple's Vision subject-lifting model (the "Lift subject from
  background" feature in Photos), one frame at a time. It then fades the dark glow the art
  has around light edges, removes loose specks, and draws one even black outline so she looks
  clean on white and dark backgrounds alike. Run it by hand with
  `./build/pet-tool --config Resources/pet.json --prepare-cutout`. Delete the PNG to fall back to
  plain colour keying.
- `cleanDark`: optional `[x0, y0, x1, y1]` areas where dark smudges drawn into the art
  (smoke, scribbles) are peeled off the outside of the sprite during that step.

To check your mapping:

```bash
swiftc -O -module-cache-path build/ModuleCache Sources/*.swift -o build/pet-tool
./build/pet-tool --config Resources/pet.json --debug-sheet sheet.png   # every animation, frame by frame
./build/pet-tool --config Resources/pet.json --render-test states.png  # the pet in 30 different states
./build/pet-tool --analyze sheet.png blobs.png --tolerance 40            # find sprites and labels on a new sheet
```

Offline sprite regressions (does not launch pets or change saved settings):

```bash
swiftc -O -swift-version 5 -module-cache-path build/ModuleCache \
  Sources/SheetSlicer.swift Sources/Sprites.swift Tests/main.swift -o build/sprite-tests
./build/sprite-tests
```

The suite checks 60 animations in each of the five character libraries for valid frames, transparency, safe edges, consistent
anchors, loop joins, final-frame holding, and continuous motion. It also retains the original
background-removal and caption-overlap regressions.

Summon, persistence and shared behavior regressions (memory-only saves, hidden windows):

```bash
swiftc -O -swift-version 5 -module-cache-path build/ModuleCache \
  $(rg --files Sources -g '*.swift' | sort | sed '/Sources\/main.swift/d') \
  Tests/PetManagerTests.swift -o build/manager-tests
./build/manager-tests
swiftc -O -swift-version 5 -module-cache-path build/ModuleCache \
  Sources/PetIdentity.swift Tests/PetIdentityTests.swift -o build/identity-tests
./build/identity-tests
```

To regenerate the mapping and local preview after replacing an atlas:

```bash
swiftc -O -parse-as-library -module-cache-path build/ModuleCache \
  Tools/InspectAtlas.swift -o build/inspect-atlas
mkdir -p build/animation-refresh
for name in movement rest reactions friendly feelings gestures air-and-thinking affection activities snacks; do
  ./build/inspect-atlas "Resources/sheet-$name.png" 6 4 > "build/animation-refresh/$name.json"
done
./build/inspect-atlas Resources/sheet-effects.png 4 3 > build/animation-refresh/effects.json
python3 Tools/map_animations.py
```

## Privacy & permissions

None needed. Window positions come from `CGWindowList` (bounds only, no titles or
contents). The idle timer uses the system's "seconds since last input" counter.
Hotkeys use Carbon hotkeys, which don't need Accessibility access. Nothing is sent anywhere.
