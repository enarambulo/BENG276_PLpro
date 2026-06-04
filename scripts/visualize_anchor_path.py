#!/usr/bin/env python
"""Print SEEKR anchor PDB health table and write a PyMOL script to compare states.

Usage:
  source env.sh
  python scripts/visualize_anchor_path.py ligand1_zinc
  # Optional: pymol -cq analysis/ligand1_zinc_anchor_path.pml
"""
import glob
import json
import os
import re
import sys

import mdtraj as md
import numpy as np

HERE = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))


def com_idx(t, idx):
    m = np.array([t.topology.atom(i).element.mass for i in idx])
    xyz = t.xyz[0, idx, :]
    return (xyz * m[:, None]).sum(0) / m.sum()


def analyze_pdb(path, lig_sel="resname LIG"):
    t = md.load(path)
    lig = t.topology.select(f"({lig_sel}) and not element H")
    ca = []
    for r in [162, 163, 247, 263, 272, 300]:
        ca.extend(t.topology.select(f"protein and resid {r} and name CA"))
    cv = float(np.linalg.norm(com_idx(t, lig) - com_idx(t, ca)) * 10)
    pocket = []
    for r in [161, 162, 163, 207, 245, 246, 247, 263, 266, 267, 268, 269, 270, 272, 300]:
        pocket.extend(t.topology.select(f"protein and resid {r} and not element H"))
    pairs = np.array([(i, j) for i in lig for j in pocket])
    d = md.compute_distances(t[0], pairs)[0]
    return cv, int((d < 0.45).sum()), float(d.min() * 10)


def _ligand_sel(name):
    if "ligand2" in name or "1436" in name or "wuxi" in name or "ligand3" in name:
        return "resname UNL"
    return "resname LIG"


def main():
    name = sys.argv[1] if len(sys.argv) > 1 else "ligand1_zinc"
    lig_sel = _ligand_sel(name)
    model_dir = os.path.join(HERE, "models", name)
    build_dir = os.path.join(HERE, "build", name)
    out_dir = os.path.join(HERE, "analysis")
    os.makedirs(out_dir, exist_ok=True)

    summary_path = os.path.join(build_dir, "setup_summary.json")
    radii = []
    if os.path.isfile(summary_path):
        radii = json.load(open(summary_path)).get("anchor_radii_nm", [])

    pdbs = []
    bound = os.path.join(build_dir, "bound.pdb")
    if os.path.isfile(bound):
        pdbs.append((bound, "bound (anchor 0)", 0))
    for p in sorted(glob.glob(os.path.join(model_dir, "anchor_*/building/hidr_smd_at_*.pdb"))):
        m = re.search(r"hidr_smd_at_([\d.]+)\.pdb", p)
        tag = m.group(1) if m else "?"
        pdbs.append((p, f"hidr @ {tag} nm", float(tag) if m else 0))

    print(f"\n=== {name}: anchor structures ===\n")
    print(f"{'label':<22} {'CV_A':>6} {'contacts':>9} {'minDist_A':>10}")
    print("-" * 52)
    rows = []
    for path, lab, _ in pdbs:
        cv, nc, mdist = analyze_pdb(path, lig_sel)
        rows.append((path, lab, cv, nc, mdist))
        print(f"{lab:<22} {cv:6.2f} {nc:9d} {mdist:10.2f}")

    if radii:
        print(f"\nMilestone radii (Å): " + ", ".join(f"{r*10:.2f}" for r in radii[:8]) + " ...")

    # PyMOL script
    pml = os.path.join(out_dir, f"{name}_anchor_path.pml")
    with open(pml, "w") as f:
        f.write(f"# PyMOL script for {name} — load: pymol {pml}\n")
        f.write("reinitialize\n")
        for i, (path, lab, *_rest) in enumerate(rows):
            obj = f"s{i}"
            f.write(f'load "{path}", {obj}\n')
        if rows:
            ref = "s0"
            f.write(f"\n# Align on pocket anchor CAs\n")
            f.write(f"align s1, {ref} and name CA and resi 162+163+247+263+272+300\n")
            for i in range(2, len(rows)):
                f.write(f"align s{i}, {ref} and name CA and resi 162+163+247+263+272+300\n")
            f.write("\nhide everything, show cartoon, polymer\n")
            resn = "UNL" if "UNL" in lig_sel else "LIG"
            f.write(f"show sticks, resn {resn}\n")
            f.write(f"color marine, resn {resn} and s0\n")
            for i in range(1, len(rows)):
                f.write(f"color tv_orange, resn {resn} and s{i}\n")
            f.write("set all_states, on\n")
            f.write("util.cnc\n")
            if radii:
                f.write("\n# Draw inner/outer milestone radii (Å) at anchor COM — edit XYZ manually:\n")
                f.write("# pseudoatom cv_center, pos=[...]\n")
                for r in radii[:4]:
                    f.write(f"# sphere scale ~{r*10:.2f} A for anchor at {r:.3f} nm\n")
    print(f"\nWrote PyMOL script: {pml}")
    print("  pymol " + pml)
    print("  or open PDBs manually in ChimeraX / VMD\n")


if __name__ == "__main__":
    main()
