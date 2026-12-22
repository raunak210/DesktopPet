"""Register the blonde girl's authored RGBA sequences without changing the artwork.

Run build/inspect-atlas Resources/blonde-<atlas>.png 8 6 --register-x first.
The source sheets and exact generation prompts are retained in output/blonde/.
"""
import json
import statistics
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
ART = ROOT / "Resources"
REPORTS = ROOT / "build/blonde"
specs = json.loads((ROOT / "output/blonde/action-specs.json").read_text())
original = json.loads((ART / "pet.json").read_text())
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
    "name": "Blonde Girl", "sheet": "blonde-movement.png", "baseHeight": 120,
    "sizeFactor": 1, "bodyHalfWidth": 0.31,
    "sheets": {s["id"]: f'blonde-{s["id"]}.png' for s in specs if s["id"] != "movement"},
    "effectsSheet": "effects", "sections": {}, "effects": original["effects"], "animations": {},
}
config["sheets"]["effects"] = original["sheets"][original["effectsSheet"]]
movement = json.loads((REPORTS / "movement-raw.json").read_text())
standing_height = statistics.median(c["mainBounds"][3] - c["mainBounds"][1]
                                    for c in movement["cells"] if c["row"] == 0)
manifest = {"method": "built-in image generation", "actions": 60, "drawings": 480,
            "reference": "Chibi Blonde Girl Sprite Sheet.png", "atlases": []}
for spec in specs:
    atlas = spec["id"]
    report = json.loads((REPORTS / f"{atlas}-raw.json").read_text())
    assert report["width"] % 8 == 0 and report["height"] % 6 == 0
    assert (ART / f"blonde-{atlas}.png").is_file()
    scale = 120 / (standing_height * report["width"] / movement["width"])
    for row, (name, _) in enumerate(spec["rows"]):
        cells = sorted((c for c in report["cells"] if c["row"] == row), key=lambda c: c["column"])
        assert len(cells) == 8
        for cell in cells:
            assert cell["solidPixels"] > 200 and cell["transparentFraction"] > 0.2
        frames = [c["rect"].copy() for c in cells]
        # The last dash crop otherwise includes a few pixels of the preceding
        # drawing's hair. A narrower, equal-width crop keeps every drawing whole.
        if name == "run":
            width = max(c["mainBounds"][2] - c["mainBounds"][0] for c in cells) + 8
            for cell, rect in zip(cells, frames):
                b = cell["mainBounds"]
                rect[0] = max(0, min(report["width"] - width, (b[0] + b[2] - width) // 2))
                rect[2] = rect[0] + width
        xs, ys = [], []
        for cell, rect in zip(cells, frames):
            b = cell["mainBounds"]
            assert rect[0] < b[0] < b[2] < rect[2] and rect[1] < b[1] < b[3] < rect[3], name
            xs.append((b[0] + b[2]) / 2 - rect[0])
            # Each pose's physical foot/bottom origin is registered separately,
            # including lying-to-standing sequences. No baked sheet drift.
            ys.append(rect[3] - b[3])
        section = {"trim": False, "scale": scale, "frames": frames,
                   "anchorX": statistics.median(xs), "anchorXs": xs,
                   "anchorY": statistics.median(ys), "anchorYs": ys}
        if atlas != "movement":
            section["sheet"] = atlas
        config["sections"][name] = section
        animation = {**original["animations"][name], "frames": [f"{name}:0-7"], "fps": FPS[name]}
        animation.pop("motion", None)
        config["animations"][name] = animation
    manifest["atlases"].append({"file": f"blonde-{atlas}.png", "width": report["width"],
                                "height": report["height"], "actions": [r[0] for r in spec["rows"]]})
assert set(config["animations"]) == set(original["animations"]) == set(FPS)
(ART / "blonde.json").write_text(json.dumps(config, indent=2) + "\n")
(ART / "blonde-art.json").write_text(json.dumps(manifest, indent=2) + "\n")
template = (ROOT / "Tools/animation-preview.html").read_text()
preview = template.replace("__PET_CONFIG__", json.dumps(config)).replace("Mochi", "Blonde Girl")
preview = preview.replace("Every animation, with clean transparent artwork.",
                          "60 actions · 480 authored frames · blonde hair, black bows and dress")
(ROOT / "build/blonde-animations.html").write_text(preview)
print("Mapped Blonde Girl: 60 actions, 480 authored frames, 10 transparent atlases")
