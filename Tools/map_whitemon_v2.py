"""Map generated Whitemon v2 cells without resampling or changing their RGBA pixels.

Run InspectAtlas on each original sheet first; see Resources/whitemon-art.md.
The original generated images are copied byte-for-byte into Resources.
"""
import json
import statistics
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
ART = ROOT / "Resources"
REPORTS = ROOT / "build/whitemon-v2"
specs = json.loads((ART / "whitemon-art.json").read_text())
original = json.loads((ART / "pet.json").read_text())

# Eight new drawings per action. Timing is chosen for the actual drawings, not
# inherited from the old repeated/stretched sticker frames.
FPS = {
    "idle": 6, "look": 6, "lookSide": 6, "walk": 12, "run": 16, "climb": 12,
    "jumpUp": 24, "jumpDown": 24, "land": 32, "fall": 10, "fly": 12, "hover": 8,
    "sit": 6, "sitLook": 6, "lounge": 4, "sleep": 4, "yawn": 6, "wake": 8,
    "happy": 8, "excited": 12, "giggle": 12, "laugh": 12, "dance": 12, "cheer": 12,
    "content": 6, "bliss": 6, "wink": 8, "love": 6, "hug": 6, "shy": 6,
    "smug": 6, "cry": 6, "confused": 6, "pout": 6, "shocked": 12, "surprised": 8,
    "thumbsUp": 8, "chatty": 10, "flex": 8, "wave": 10, "think": 6, "idea": 8,
    "gaming": 10, "reading": 6, "working": 10, "studying": 8, "singing": 8, "plushie": 6,
    "eat": 8, "ramen": 8, "drinking": 6, "snack": 8, "peek": 6, "notice": 8,
    "click": 12, "hit": 16, "ko": 4, "recover": 8, "dizzy": 8, "drag": 8,
}

config = {
    "name": "Whitemon", "sheet": "whitemon-movement-v2.png", "baseHeight": 120,
    "bodyHalfWidth": 0.42,
    # A new Whitemon starts needy and becomes Whitemon 2 once all three needs reach "at" percent.
    "startingNeeds": {"hunger": 10, "energy": 20, "happiness": 10},
    "evolution": {"into": "whitemon2", "at": 90},
    "sheets": {s["id"]: f'whitemon-{s["id"]}-v2.png' for s in specs if s["id"] != "movement"},
    "effectsSheet": "effects", "sections": {}, "effects": original["effects"], "animations": {},
}
config["sheets"]["effects"] = original["sheets"][original["effectsSheet"]]
movement = json.loads((REPORTS / "movement-raw.json").read_text())
reference_height = statistics.median(
    c["bounds"][3] - c["bounds"][1] for c in movement["cells"] if c["row"] == 0
)

manifest = {"version": 2, "method": "built-in image generation", "columns": 8,
            "rows": 6, "uniqueDrawings": 480, "atlases": []}
for spec in specs:
    atlas_id = spec["id"]
    report = json.loads((REPORTS / f"{atlas_id}-raw.json").read_text())
    assert report["width"] % 8 == 0 and report["height"] % 6 == 0, (atlas_id, "uneven grid")
    assert (ART / f"whitemon-{atlas_id}-v2.png").is_file(), (atlas_id, "missing image")
    scale = 120 / (reference_height * report["width"] / movement["width"])
    for row, (name, _) in enumerate(spec["rows"]):
        cells = sorted((c for c in report["cells"] if c["row"] == row), key=lambda c: c["column"])
        assert len(cells) == 8, (name, "incomplete sequence")
        for c in cells:
            assert c["solidPixels"] > 200, (name, "empty cell", c["column"])
            assert c["transparentFraction"] > 0.2, (name, "missing alpha", c["column"])
            assert c["edgePixels"] == 0, (name, "clipped artwork", c["column"])
        cw = cells[0]["rect"][2] - cells[0]["rect"][0]
        ch = cells[0]["rect"][3] - cells[0]["rect"][1]
        section = {
            "trim": False, "scale": scale,
            # One registration per row preserves intentional arm/foot motion.
            "anchorX": statistics.median((c["bounds"][0] + c["bounds"][2]) / 2 for c in cells),
            "anchorY": ch - max(c["bounds"][3] for c in cells),
            "frames": [c["rect"] for c in cells],
        }
        if atlas_id != "movement":
            section["sheet"] = atlas_id
        if name in ("jumpUp", "jumpDown", "land"):
            # The physics engine supplies vertical travel. Keep the drawn feet
            # attached to that origin rather than adding the atlas's drawn rise.
            section["anchorYs"] = [ch - c["bounds"][3] for c in cells]
        config["sections"][name] = section
        animation = {**original["animations"][name], "frames": [f"{name}:0-7"], "fps": FPS[name]}
        animation.pop("motion", None)
        config["animations"][name] = animation
    manifest["atlases"].append({"id": atlas_id, "file": f"whitemon-{atlas_id}-v2.png",
                               "width": report["width"], "height": report["height"],
                               "rowCropOffsetsY": [next(c["rect"][1] for c in report["cells"] if c["row"] == r)
                                                   - r * report["height"] // 6 for r in range(6)],
                               "actions": [r[0] for r in spec["rows"]]})

assert set(config["animations"]) == set(original["animations"]) == set(FPS)
(ART / "whitemon.json").write_text(json.dumps(config, indent=2) + "\n")
(ART / "whitemon-v2-art.json").write_text(json.dumps(manifest, indent=2) + "\n")
template = (ROOT / "Tools/animation-preview.html").read_text()
preview = template.replace("__PET_CONFIG__", json.dumps(config)).replace("Mochi", "Whitemon")
preview = preview.replace("Every animation, with clean transparent artwork.",
                          "60 actions · 480 newly drawn frames · Whitemon v2")
(ROOT / "build/whitemon-animations.html").write_text(preview)
print("Mapped 60 Whitemon actions / 480 newly drawn frames / 10 transparent atlases")
