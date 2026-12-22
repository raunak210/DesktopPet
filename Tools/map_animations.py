"""Map measured RGBA atlases to the pet's existing behaviours; does not edit images."""
import json
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
ART = ROOT / "Resources"
REPORTS = ROOT / "build/animation-refresh"
specs = json.loads((ART / "animation-art.json").read_text())
old = json.loads((ART / "pet-legacy.json").read_text())

config = {
    "name": old["name"], "sheet": "sheet-movement.png", "baseHeight": 120,
    "sheets": {s["id"]: f'sheet-{s["id"]}.png' for s in specs if s["id"] != "movement"},
    "effectsSheet": "effects", "sections": {}, "effects": {}, "animations": {},
}
config["sheets"].update(flight="sheet-flight.png", effects="sheet-effects.png")
for spec in specs:
    report = json.loads((REPORTS / f'{spec["id"]}.json').read_text())
    for row, (name, _) in enumerate(spec["rows"]):
        cells = [c for c in report["cells"] if c["row"] == row]
        assert len(cells) == 6, name
        for c in cells:
            assert c["solidPixels"] > 200, (name, "empty sprite")
            assert c["transparentFraction"] > 0.15, (name, "missing transparency")
            assert c["edgePixels"] == 0, (name, "clipped at cell edge", c["column"])
        cw = cells[0]["rect"][2] - cells[0]["rect"][0]
        ch = cells[0]["rect"][3] - cells[0]["rect"][1]
        section = {
            "scale": 0.55 * 256 / cw, "trim": False,
            "anchorX": cw / 2, "anchorY": ch - max(c["bounds"][3] for c in cells),
            "frames": [c["rect"] for c in cells],
        }
        if spec["id"] != "movement":
            section["sheet"] = spec["id"]
        if name == "hit":
            # Recoil drawings were reduced to 80% in the atlas to leave safe cell padding.
            section["scale"] *= 1.25
        if name == "recover":
            section["anchorYs"] = [ch - c["bounds"][3] for c in cells]
        config["sections"][name] = section
config["sections"]["fly"] = old["sections"]["fly"]

def animation(name, section=None, fps=6, *, faces=None, motion=None, loop=True, frames="0-5"):
    value = {"frames": [f"{section or name}:{frames}"], "fps": fps}
    if faces:
        value["faces"] = faces
    if motion:
        value["motion"] = motion
    if not loop:
        value["loop"] = False
    config["animations"][name] = value

animation("idle", fps=3, motion="breathe")
animation("look", fps=4, faces="left", motion="breathe")
animation("lookSide", "look", fps=4, faces="left", motion="breathe")
animation("walk", fps=8, faces="left", motion="walk")
animation("run", fps=12, faces="left", motion="run")
animation("climb", "walk", fps=8, faces="left")
animation("jumpUp", "jump", fps=10, loop=False, frames="1-3", faces="left")
animation("jumpDown", "jump", fps=8, loop=False, frames="3,4", faces="left")
animation("land", "jump", loop=False, frames="5", faces="left")
animation("fall", "drag", fps=8)
animation("drag", fps=6)
animation("fly", fps=12, faces="left", frames="0-7")
animation("hover", "fly", fps=8, faces="left", frames="0-7")
animation("sit", fps=4, motion="breathe")
animation("sitLook", "sit", fps=4, motion="breathe")
animation("lounge", fps=3, motion="breathe")
animation("sleep", fps=2, motion="breathe")
animation("yawn", fps=4, loop=False)
animation("wake", "recover", fps=7, loop=False)
animation("happy", fps=6, motion="breathe")
animation("excited", fps=8)
animation("smug", "pout", fps=4)
animation("surprised", "drag", fps=6)
animation("content", fps=4, motion="breathe")
animation("giggle", "laugh", fps=8)
animation("cry", fps=5)
animation("wink", fps=5)
animation("bliss", "content", fps=4, motion="breathe")
animation("thumbsUp", fps=6)
animation("love", "hug", fps=5)
animation("confused", fps=5)
animation("chatty", "laugh", fps=6)
animation("flex", fps=6)
animation("pout", fps=4, motion="breathe")
animation("laugh", fps=8)
animation("shocked", "drag", fps=10, loop=False)
animation("dance", fps=10)
animation("wave", fps=8)
animation("think", fps=3, motion="breathe")
animation("idea", "thumbsUp", fps=8)
animation("hug", fps=5, motion="breathe")
animation("eat", "ramen", fps=6)
animation("peek", fps=4, faces="left")
animation("notice", "drag", fps=6)
for name, fps in [("gaming",8),("reading",4),("cheer",8),("shy",5),("working",8),
                  ("studying",6),("ramen",6),("drinking",4),("singing",6),("plushie",4),("snack",6)]:
    animation(name, fps=fps)
animation("click", fps=8, loop=False)
animation("hit", fps=10, loop=False)
animation("ko", fps=3, motion="breathe")
animation("recover", fps=7, loop=False)
animation("dizzy", "ko", fps=5)

effects = json.loads((REPORTS / "effects.json").read_text())
names = ["heart","heartLight","heartBroken","heartSmall","sparkleSmall","sparkle",
         "starSmall","anger","sweat","zz","note","swirl"]
for name, cell in zip(names, effects["cells"]):
    x0,y0,x1,y1 = cell["rect"]
    assert cell["edgePixels"] == 0 and cell["transparentFraction"] > 0.4, name
    config["effects"][name] = [x0,y0,x1-x0,y1-y0]

assert set(config["animations"]) == set(old["animations"]), "Every existing behaviour must be covered"
(ART / "pet.json").write_text(json.dumps(config, indent=2) + "\n")
template = (ROOT / "Tools/animation-preview.html").read_text()
(ROOT / "build/animations.html").write_text(template.replace("__PET_CONFIG__", json.dumps(config)))
print(f'Mapped {len(config["animations"])} animations, {len(config["sections"])} sections, {len(names)} effects')
