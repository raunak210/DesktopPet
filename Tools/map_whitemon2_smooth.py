"""Map newly drawn Whitemon 2 atlases; source RGBA pixels are never modified.

Run Tools/InspectAtlas.swift for the ten sheets first. All validation completes
before replacing the runtime config. The first-stage Whitemon is not changed.
"""
import json
import statistics
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
ART = ROOT / "Resources"
REPORTS = ROOT / "build/whitemon2-smooth"
plan = json.loads((ART / "whitemon2-sequences.json").read_text())
previous = json.loads((ART / "whitemon2.json").read_text())
original = json.loads((ART / "pet.json").read_text())
columns, rows = plan["columns"], plan["rowsPerAtlas"]
config = {k: v for k, v in previous.items()
          if k not in ("sheet", "sheets", "sections", "animations", "effectsSheet", "effects")}
config.update({"sheet": "whitemon2-movement-smooth.png", "sections": {}, "animations": {},
               "sheets": {s["id"]: f'whitemon2-{s["id"]}-smooth.png'
                          for s in plan["atlases"] if s["id"] != "movement"},
               "effectsSheet": "effects", "effects": original["effects"]})
config["sheets"]["effects"] = original["sheets"][original["effectsSheet"]]
movement = json.loads((REPORTS / "movement.json").read_text())
reference_height = statistics.median(c["bounds"][3] - c["bounds"][1]
                                     for c in movement["cells"] if c["row"] == 0)
manifest = {"character": "Whitemon 2", "method": "built-in image generation",
            "columns": columns, "rows": rows, "uniqueDrawings": 480, "atlases": []}
for spec in plan["atlases"]:
    atlas = spec["id"]
    report = json.loads((REPORTS / f"{atlas}.json").read_text())
    assert report.get("registeredX"), (atlas, "Measure with --register-x to remove placement drift")
    filename = f"whitemon2-{atlas}-smooth.png"
    assert (ART / filename).is_file(), (atlas, "missing resource image")
    assert report["width"] % columns == 0 and report["height"] % rows == 0, (atlas, "uneven grid")
    scale = config["baseHeight"] / (reference_height * report["width"] / movement["width"])
    offsets = plan["rowCropOffsets"].get(atlas, [0] * rows)
    for row, (name, _) in enumerate(spec["rows"]):
        cells = sorted((c for c in report["cells"] if c["row"] == row), key=lambda c: c["column"])
        assert len(cells) == columns, (name, "incomplete row")
        for c in cells:
            assert c["solidPixels"] > 200, (name, "empty drawing", c["column"])
            assert c["transparentFraction"] > 0.2, (name, "missing alpha", c["column"])
            assert c["edgePixels"] == 0, (name, "clipped drawing", c["column"])
            assert c["rect"][1] == row * report["height"] // rows + offsets[row], (name, "stale crop report")
        ch = cells[0]["rect"][3] - cells[0]["rect"][1]
        section = {"trim": False, "scale": scale,
                   "anchorX": statistics.median(c["registrationX"] for c in cells),
                   "anchorXs": [c["registrationX"] for c in cells],
                   "anchorY": ch - max(c["bounds"][3] for c in cells),
                   "frames": [c["rect"] for c in cells]}
        if atlas != "movement":
            section["sheet"] = atlas
        if name in ("jumpUp", "jumpDown", "land"):
            # Physics moves the pet; avoid adding the drawing's vertical travel.
            section["anchorYs"] = [ch - c["bounds"][3] for c in cells]
        config["sections"][name] = section
        config["animations"][name] = {
            "frames": [f"{name}:0-{columns-1}"], "fps": plan["frameRates"][name],
            "loop": previous["animations"][name].get("loop", True), "faces": "left",
        }
    manifest["atlases"].append({"id": atlas, "file": filename, "width": report["width"],
                               "height": report["height"], "rowCropOffsetsY": offsets, "registeredX": True,
                               "actions": [r[0] for r in spec["rows"]]})

assert set(config["animations"]) == set(previous["animations"]) == set(original["animations"])
assert config.get("evolution") == previous.get("evolution"), "Preserve the evolution stage"
assert config.get("devolution") == previous.get("devolution"), "Preserve the way back to the first stage"
refinement_active = previous["sheet"].endswith("-refined.png")
(ART / "whitemon2-smooth.json").write_text(json.dumps(config, indent=2) + "\n")
if not refinement_active:
    (ART / "whitemon2.json").write_text(json.dumps(config, indent=2) + "\n")
(ART / "whitemon2-smooth-art.json").write_text(json.dumps(manifest, indent=2) + "\n")
template = (ROOT / "Tools/animation-preview.html").read_text()
preview = template.replace("__PET_CONFIG__", json.dumps(config)).replace("Mochi", "Whitemon 2")
preview = preview.replace("Every animation, with clean transparent artwork.",
                          "60 actions · 480 new frames · Dash running")
(ROOT / ("build/whitemon2-smooth-animations.html" if refinement_active else "build/whitemon2-animations.html")).write_text(preview)
print("Mapped Whitemon 2: 60 actions, 480 new drawings, 10 transparent atlases; dash at 18 fps")

if refinement_active:
    print("Preserved the active refinement. Run build/refine-whitemon2 to rebuild it from the updated smooth mapping.")
