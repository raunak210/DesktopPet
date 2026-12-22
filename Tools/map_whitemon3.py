"""Map Whitemon 3's flying artwork onto the ordinary 60-action behaviour set."""
import json
import statistics
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
ART = ROOT / "Resources"
REPORTS = ROOT / "build/whitemon3"
plan = json.loads((ART / "whitemon3-sequences.json").read_text())
original = json.loads((ART / "pet.json").read_text())
second = json.loads((ART / "whitemon2.json").read_text())
columns, rows = plan["columns"], plan["rowsPerAtlas"]
config = {"name": "Whitemon 3", "baseHeight": 120, "sizeFactor": 1.2,
          "bodyHalfWidth": 0.6, "flightOnly": False,
          # Back to the first stage once any need falls to "at" percent, as in whitemon2.json.
          "devolution": second["devolution"],
          "sheet": "whitemon3-movement.png", "sections": {}, "animations": {},
          "sheets": {s["id"]: f'whitemon3-{s["id"]}.png'
                     for s in plan["atlases"] if s["id"] != "movement"},
          "effectsSheet": "effects", "effects": original["effects"]}
config["sheets"]["effects"] = original["sheets"][original["effectsSheet"]]
movement = json.loads((REPORTS / "movement.json").read_text())
reference_height = statistics.median(c["bounds"][3] - c["bounds"][1]
                                     for c in movement["cells"] if c["row"] == 0)
adapted = {"moods", "gestures", "reactions"}
manifest = {"character": "Whitemon 3", "method": "built-in image generation, adapted flight frames and supplied reaction poses",
            "columns": columns, "rows": rows, "frames": 480,
            "generatedFrames": 336, "adaptedFrames": 144,
            "adaptationRecipe": "output/whitemon3/adapted-frames.json",
            "reactionRevision": "output/whitemon3-revision/source-poses.json",
            "flightOnly": False, "sizeFactor": 1.2,
            "behaviour": "Standard walking, running, throwing, impacts, fainting and optional flight",
            "visualHoverLift": 12, "atlases": []}
for spec in plan["atlases"]:
    atlas = spec["id"]
    report = json.loads((REPORTS / f"{atlas}.json").read_text())
    filename = f"whitemon3-{atlas}.png"
    assert report.get("registeredX"), (atlas, "Measure with --register-x")
    assert (ART / filename).is_file(), (atlas, "missing image")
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
        cell_height = cells[0]["rect"][3] - cells[0]["rect"][1]
        section = {"trim": False, "scale": scale,
                   "anchorX": statistics.median(c["registrationX"] for c in cells),
                   "anchorXs": [c["registrationX"] for c in cells],
                   "anchorY": cell_height - max(c["bounds"][3] for c in cells),
                   "frames": [c["rect"] for c in cells]}
        if atlas not in {"air", "reactions"}:
            # Art-only clearance above the physical floor. Movement, collisions
            # and interaction states remain identical to the earlier forms.
            section["anchorY"] -= 12 * report["width"] / movement["width"]
        if name in {"fall", "jumpUp", "jumpDown", "land", "recover"}:
            # Register the lowest body point so movement comes from physics and
            # recovering artwork stays on the same surface as the fainted pose.
            section["anchorYs"] = [cell_height - c["bounds"][3] for c in cells]
        if atlas != "movement":
            section["sheet"] = atlas
        config["sections"][name] = section
        config["animations"][name] = {
            "frames": [f"{name}:0-{columns-1}"], "fps": plan["frameRates"][name],
            "loop": second["animations"][name].get("loop", True), "faces": "left",
        }
    manifest["atlases"].append({"id": atlas, "file": filename,
                               "method": "adapted" if atlas in adapted else "generated",
                               "width": report["width"],
                               "height": report["height"], "rowCropOffsetsY": offsets,
                               "registeredX": True, "actions": [r[0] for r in spec["rows"]]})

assert set(config["animations"]) == set(second["animations"]) == set(original["animations"])
(ART / "whitemon3.json").write_text(json.dumps(config, indent=2) + "\n")
(ART / "whitemon3-art.json").write_text(json.dumps(manifest, indent=2) + "\n")
template = (ROOT / "Tools/animation-preview.html").read_text()
preview = template.replace("__PET_CONFIG__", json.dumps(config)).replace("Mochi", "Whitemon 3")
preview = preview.replace("Every animation, with clean transparent artwork.",
                          "60 actions · Flying artwork · Throws and fainting · 1.2× size")
(ROOT / "build/whitemon3-animations.html").write_text(preview)
print("Mapped Whitemon 3: 60 standard actions, 480 flying-style frames, 1.2× size; dash at 18 fps")
