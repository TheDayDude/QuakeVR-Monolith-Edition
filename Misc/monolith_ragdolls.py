"""Rebuild Monolith's fitted corpse rigs using Arcane Edition's MDL fitter (requires NumPy).

Pass the Arcane source tree and the unpacked qbj3 game directory, in that order.
The game and compiler use only the checked-in include.
"""
import argparse
import importlib.util
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
WEAPONLESS = {
    "soldier_pistol": "grunt", "soldier_shotgun": "grunt", "soldier_rocket": "grunt",
    "enforcer": "enforcer", "knight": "knight", "hknight": "hknight", "ogre": "ogre",
}
CREATURES = {
    "dog": "dog", "wizard": "wizard", "demon": "demon", "shambler": "shambler",
    "fish": None, "shalrath": None, "swarmer": "dog",
}


def vector(values):
    return "{" + ", ".join(f"{x:.4f}f" for x in values) + "}"


def emit(rows):
    lines = ["// Monolith corpse rigs fitted to the installed QBJ3 MDL animations using Arcane Edition's make_ragdolls.py."]
    tables = []
    for row in rows:
        key = "mvr_" + Path(row["model"]).stem
        lines.append(f"constexpr Seed {key}Seeds[] = {{")
        for bone in row["bones"]:
            end = 2 * bone["centre"] - bone["pivot"]
            lines.append('    {"%s", %d, Joint::%s, %s, %s, %s, 0.f, 55.f, 35.f, 0.f, {}},' %
                         (bone["name"], bone["parent"], bone["joint"], vector(bone["centre"]),
                          vector(bone["pivot"]), vector(end)))
        lines.extend(["};", f"constexpr uint8_t {key}Labels[] = {{"])
        labels = row["labels"]
        for i in range(0, len(labels), 48):
            lines.append("    " + ",".join(map(str, labels[i:i + 48])) + ",")
        lines.append("};")
        tables.append('    {modelmeta::Id{}, %d, %sSeeds, %d, 0, {}, {}, 0, false, false, "rag/%s", %sLabels, %d},' %
                      (len(labels), key, len(row["bones"]), row["model"], key, row["poses"]))
    return "\n".join(lines + ["constexpr SeedTable mvrSeedTables[] = {", *tables, "};", ""])


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("arcane", type=Path)
    parser.add_argument("qbj3", type=Path)
    args = parser.parse_args()
    script = args.arcane / "QC_AD/tools/make_ragdolls.py"
    spec = importlib.util.spec_from_file_location("arcane_rigs", script)
    fitter = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(fitter)
    templates = fitter.templates()
    rows = []
    for monster, family in (WEAPONLESS | CREATURES).items():
        name = monster + "_qbj"
        game = args.qbj3
        if monster in WEAPONLESS:
            name += "_corpse"
            game = ROOT / "mvr"
        data = (game / "progs" / (name + ".mdl")).read_bytes()
        seeds = [dict(b) for b in templates[family]] if family else fitter.custom(monster)
        row, _ = fitter.generate(name, data, family, seeds)
        rows.append(row)
    (ROOT / "Quake/vr/vr_mvr_rigs.inc").write_text(emit(rows))


if __name__ == "__main__":
    main()
