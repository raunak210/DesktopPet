# Blonde Girl artwork

The new character follows `Chibi Blonde Girl Sprite Sheet.png`: pale blonde hair,
a side-swept fringe, black hair bows, a charcoal dress and dark shoes. She uses the
same movement, interaction, needs, activities and optional flight code as Cute Girl.
She does not evolve. Her saved species is `blonde`.

Ten transparent atlases (`Resources/blonde-*.png`) contain 480 newly generated
drawings: eight for each of the existing 60 actions. They were created with the
built-in image-generation tool, using the supplied sheet for character identity
and the first movement atlas for scale/style consistency. The PNGs retain their
authored transparency. The mapper only sets crop rectangles, anchors and timing;
it does not stretch, recolor, redraw or synthesize intermediate artwork.

The final prompt set is in `output/blonde/prompts.json`; row/action descriptions
are in `output/blonde/action-specs.json`; untouched generated originals are in
`output/blonde/originals/`. `Resources/blonde-art.json` lists all final atlases.

Each action has its own sequence and speed. Loops wrap naturally; reactions,
landing, yawning, waking and recovery preserve the existing one-shot semantics.
Landing takes 0.25 seconds to fit the physics state. Frame anchors register each
drawing to its body centre and foot/bottom baseline so source-sheet placement
does not make the character slide or bounce. The dash uses narrower equal-size
crops to exclude neighboring hair while keeping each complete drawing.

Preview all actions, slow playback, mirror them, or inspect individual frames in
`build/blonde-animations.html`. Regenerate the mapping and preview with:

```sh
swiftc -O -parse-as-library -module-cache-path build/ModuleCache \
  Tools/InspectAtlas.swift -o build/inspect-atlas
mkdir -p build/blonde
for id in movement air rest joy affection moods gestures activities snacks reactions; do
  build/inspect-atlas "Resources/blonde-$id.png" 8 6 --register-x > "build/blonde/$id-raw.json"
done
python3 Tools/map_blonde.py
./build.sh
```

The sprite regressions cover all 60 sequences, distinct frames, clear edges,
transparency, registered origins, adjacent silhouette overlap including the
loop seam, and final-frame holding. Manager tests exercise the blonde girl through
walking, running, jumping, dragging, throwing, fainting/recovery, gentle drops,
climbing, peeking, every activity, rest, feeding and optional flight/landing.
Summon tests cover both menus, recalling hidden/sleeping/renamed pets, persistence,
legacy tinted friends, removal/resummoning and the six-pet limit.
