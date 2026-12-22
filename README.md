# Desktop Pet 🐾

A native macOS desktop companion. Summon pets that live on top of your windows, walk along
the Dock, climb the screen edges, **fly anywhere on the screen**, and react to almost
everything you do. No external dependencies: just Swift and Apple's native frameworks.

## Summoning pets

Choose a pet to **summon** from the menu bar or from any pet's right-click menu.

- Up to six pets can be on screen together.
- Summoning a pet that is already here calls that same pet back to you, even if it is hidden
  or asleep. It never creates a duplicate.
- Every pet has 60 actions, plus its own name and needs, which are saved between launches.
- You can rename a pet, or say goodbye to it while another pet remains.

## Evolution

Some pets evolve through three stages. They start with low needs (hunger 10%, energy 20%,
happiness 10%). Once **all three reach 90%**, the pet evolves to its next stage. The second
stage starts with every need at 50%, so it has to be raised to 90% again; the final stage
keeps the needs it earned. The Evolution bar appears while another stage remains, and a pet
keeps its identity and custom name throughout.

**Neglect sends an evolved pet back to the start.** If **any one** need falls to **10%**, it
returns to its first stage. Below 20% hunger or happiness it warns you, and food in reach
saves it right up to the last moment. Left alone from 90%, this takes roughly two hours.
Time with the app closed never counts: an evolved pet comes back with every need at 20% or more.

To tune this, edit `startingNeeds`, `evolution.at` and `devolution.at` in the pet's JSON file
in `Resources/`, then run `./build.sh`.

## Build & run

```bash
git clone https://github.com/raunak210/DesktopPet.git
cd DesktopPet
./build.sh
open build/DesktopPet.app
```

Needs the Xcode Command Line Tools (`xcode-select --install`) and macOS 13 or later.
To keep it around, drag `build/DesktopPet.app` into `/Applications`, then turn on
**Settings → Launch at Login** from a pet's menu.

There's no Dock icon. Pets live in the **menu bar** and on your desktop.

## Interactions

| You do | Your pet does |
|---|---|
| **Click its body** | Giggles and sparkles ("poke") |
| **Click its head** | Head pat: blushes, hearts float up |
| **Double-click** | Jumps (while flying: it lands) |
| **Click 6+ times quickly** | Gets annoyed 💢. Keep going (10+) and it faints, then gets back up |
| **Move the cursor back and forth over your pet** | Petting: it gives a soft voice reaction and hearts float up |
| **Scroll over your pet** | Tickles: it laughs |
| **⌥ Option + scroll over your pet** | Resizes it |
| **Drag your pet** | Picks it up; it swings from where you grabbed it |
| **Shake your pet while dragging** | It gets dizzy 💫 |
| **Throw your pet** (drag and let go fast) | Flies with real physics, bounces off screen edges, may grab a wall and climb it. A hard landing knocks it out |
| **Drop your pet from high up** | Sometimes it catches itself and flies off ("Hehe, I can fly!") |
| **Click your pet while it flies** | It giggles and darts off somewhere else |
| **Fly Around** (menu) | Takes off and flies between spots anywhere on the screen, with a sparkle trail, then lands on the floor or on top of a window. **Land Now** brings it down |
| **Right-click your pet** | Its menu: stats, feed, ball, actions, rename, settings |
| **Hover over your pet** while it walks | It stops and looks at you |
| **Move the cursor near your pet** | It turns to look at it |
| **Flick the cursor past your pet fast** | It's startled |
| **Feed** (menu or ⌃⌥F) | A snack drops from the top of the screen; it runs over and eats it. Drag snacks anywhere, even onto windows |
| **Play Ball** (menu or ⌃⌥B) | It chases and kicks the ball; you can throw it too. Double-click a toy to remove it |
| **Come Here** (menu or ⌃⌥C) | Runs to your cursor, or **flies** to it when it's far away or high up, and hovers beside it |
| **Follow the Cursor** (menu) | Chases your cursor everywhere, flying up when it's out of reach |
| **Activities** (menu) | Plays games 🎮, reads 📖, works on its laptop 💻, studies ✏️, eats ramen 🍜, drinks bubble tea 🧋, snacks 🍿, sings 🎤, hugs its bunny 🐰 or holds a big heart 💗 |
| **Summon** (menu, or ⌃⌥T for the evolving pet) | Adds the selected pet, or calls it back to you if it is already here |
| **⌃⌥P** | Hide or show all pets |
| **Sound 🔊** (menu or ⌃⌥S) | Turns its voice on or off. Off is silent at once, even mid-line. It says “Sound on!” in a bubble and giggles when it comes back on |

## Things pets do on their own

- Walks, runs, sits, lies down, looks around, dances, flexes, thinks, chats in speech bubbles
- **Flies**: takes off, roams to random spots anywhere on the screen (other screens too), hovers
  with a little bob, and lands on the floor or a window top. It comes down when it's tired,
  when food appears, or after about 50 seconds
- Picks up activities by itself: gaming, reading, its laptop, studying, snacks, singing and more
- **Jumps onto app windows and walks on top of them**, rides along when you move a window,
  and falls off when you close or minimise it
- Climbs the left and right screen edges and leaps off
- Plays peekaboo at the screen edge
- **Needs**: hunger, energy and happiness drift over time (see them in its menu).
  Hungry → asks for food. Tired → yawns and naps. Sad → cries. Feeding and petting fix it
- Falls asleep when you've been away for 10 minutes and says "Welcome back!" when you return
- Greets you by time of day and when your Mac wakes from sleep
- Sometimes comments on the app you switch to (only the app name; nothing leaves your Mac)
- Remembers its name and needs between launches

## Settings (menu → Settings)

Size, speed, walk on windows, climb walls, **can fly**, react to cursor, comment on apps,
speech bubbles, always on top, launch at login, and **Preview Voice**. Sound has its own
switch in the main menu (see above).

## Voice reactions

The macOS alert effects have been replaced with 21 short voice lines across 12 actions.
Most actions now play recorded clips of a real voice (see
[Recorded voice](#recorded-voice)). The rest are synthesized on-device using an installed
English voice (Samantha preferred), with a light, higher pitch and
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
downloads are not included in this repository. Each was trimmed, faded and levelled to about −20 dBFS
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

Each pet's art is described by a JSON file in `Resources/`, such as `pet.json`:

- `flightOnly` defaults to false. All current pets use normal interaction physics.
- `sizeFactor` multiplies the global Size setting for a pet (default `1.0`).
  `baseHeight` remains the source drawing’s normalization height.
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
  has around light edges, removes loose specks, and draws one even black outline so it looks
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

The suite checks 60 animations in each of the five pet art sets for valid frames, transparency, safe edges, consistent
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
