"""Measure and register saved Whitemon 2 sheets without changing image pixels."""
import json
import subprocess
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
plan = json.loads((ROOT / "Resources/whitemon2-sequences.json").read_text())
reports = ROOT / "build/whitemon2-smooth"
reports.mkdir(parents=True, exist_ok=True)
for spec in plan["atlases"]:
    name = spec["id"]
    offsets = plan["rowCropOffsets"].get(name, [0] * plan["rowsPerAtlas"])
    with (reports / f"{name}.json").open("w") as output:
        subprocess.run([str(ROOT / "build/inspect-atlas"),
                        str(ROOT / f"Resources/whitemon2-{name}-smooth.png"),
                        str(plan["columns"]), str(plan["rowsPerAtlas"]),
                        ",".join(map(str, offsets)), "--register-x"],
                       stdout=output, check=True)
    report = json.loads((reports / f"{name}.json").read_text())
    clipped = [(c["row"], c["column"]) for c in report["cells"] if c["edgePixels"]]
    print(f"{name}: {len(report['cells'])} frames; cells touching an edge: {clipped}")
