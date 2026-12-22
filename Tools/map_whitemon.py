"""Map measured Whitemon atlases and build a local preview; never edits image pixels."""
import json
import statistics
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
ART = ROOT / "Resources"
REPORTS = ROOT / "build/whitemon"
specs = json.loads((ART / "whitemon-art.json").read_text())
original = json.loads((ART / "pet.json").read_text())
config = {
    "name": "Whitemon", "sheet": "whitemon-movement.png", "baseHeight": 120,
    "bodyHalfWidth": 0.42,
    "sheets": {s["id"]: f'whitemon-{s["id"]}.png' for s in specs if s["id"] != "movement"},
    "effectsSheet": "effects", "sections": {}, "effects": original["effects"], "animations": {},
}
config["sheets"]["effects"] = original["sheets"][original["effectsSheet"]]

for spec in specs:
    report = json.loads((REPORTS / f'{spec["id"]}.json').read_text())
    local = spec["id"] != "activities"
    frame_count = 12 if local else 6
    source_map = json.loads((ART / "whitemon-source-map.json").read_text())
    reference_height = 160 if local else statistics.median(c["bounds"][3] - c["bounds"][1] for c in report["cells"])
    for row, (name, _) in enumerate(spec["rows"]):
        cells = [c for c in report["cells"] if c["row"] == row]
        assert len(cells) == frame_count, (name, "incomplete sequence")
        for c in cells:
            assert c["solidPixels"] > 200, (name, "empty cell", c["column"])
            assert c["transparentFraction"] > 0.2, (name, "missing alpha", c["column"])
            assert c["edgePixels"] == 0, (name, "clipped artwork", c["column"])
        cw = cells[0]["rect"][2] - cells[0]["rect"][0]
        ch = cells[0]["rect"][3] - cells[0]["rect"][1]
        section = {
            "trim": False, "scale": 120 / reference_height,
            "anchorX": cw / 2, "anchorY": 30 if local else ch - max(c["bounds"][3] for c in cells),
            "frames": [c["rect"] for c in cells],
        }
        if spec["id"] != "movement":
            section["sheet"] = spec["id"]
        config["sections"][name] = section
        animation = {**original["animations"][name], "frames": [f"{name}:0-{frame_count-1}"]}
        if local:
            animation["fps"] *= 2
            animation.pop("motion", None)
            animation["faces"] = source_map["actions"][name].get("faces", "front")
        if name in ("jumpUp", "jumpDown", "land"):
            animation["fps"] = 48 if name == "land" else 36
        config["animations"][name] = animation

assert set(config["animations"]) == set(original["animations"]), "Every behaviour needs Whitemon artwork"
(ART / "whitemon.json").write_text(json.dumps(config, indent=2) + "\n")
template = (ROOT / "Tools/animation-preview.html").read_text()
(ROOT / "build/whitemon-animations.html").write_text(
    template.replace("__PET_CONFIG__", json.dumps(config)).replace("Mochi", "Whitemon")
)
print(f'Mapped {len(config["animations"])} Whitemon actions / 684 frames / {len(config["effects"])} effects')
