"""Construit assets/models/blend/items.blend et exporte un .glb par objet que l'on trouve
dans l'aile de bureaux (assets/models/item_*.glb) : pistolet en or, boule de bowling,
agrafeuse, bouteille d'helium, bouteille d'hexafluorure de soufre, cle USB, enceinte.

Commande (depuis la racine du depot) :
  "C:/Program Files (x86)/Steam/steamapps/common/Blender/blender.exe" --background --factory-startup --python tools/blender/build_items.py

Origine de chaque objet : au sol, sous son centre. Les objets sont un peu plus gros que
nature pour se reperer de loin dans les pieces.
"""

import os
import sys

sys.path.append(os.path.dirname(os.path.abspath(__file__)))
import larp_lib as L  # noqa: E402

GOLD_LO, GOLD_HI = (0.85, 0.55, 0.08), (1.0, 0.86, 0.35)
DARK = (0.08, 0.08, 0.1)
METAL_LO, METAL_HI = (0.45, 0.47, 0.52), (0.82, 0.84, 0.9)


def build_golden_gun():
    b = L.MeshBuilder()
    b.box((0.06, 0.07, 0.26), (0, 0.16, -0.02), GOLD_LO, GOLD_HI, "Metal", bevel=0.01)
    b.cylinder(0.018, 0.018, 0.12, (0, 0.17, -0.2), GOLD_LO, GOLD_HI, "Metal", rot=(90, 0, 0), segments=12)
    b.box((0.05, 0.14, 0.07), (0, 0.07, 0.07), GOLD_LO, GOLD_HI, "Metal", rot=(-15, 0, 0), bevel=0.012)
    b.torus(0.03, 0.006, (0, 0.1, 0.0), GOLD_LO, GOLD_HI, "Metal", rot=(0, 0, 90), segments=16, sides=6)
    b.box((0.012, 0.025, 0.012), (0, 0.205, -0.13), GOLD_LO, None, "Metal", bevel=0.002)
    return b.to_object("ItemGoldenGun")


def build_bowling_ball():
    b = L.MeshBuilder()
    r = 0.12
    b.sphere((r, r, r), (0, r, 0), (0.22, 0.05, 0.42), (0.55, 0.2, 0.9), "Glossy", segments=28, rings=14)
    for (x, y, z) in ((-0.03, 0.2, -0.085), (0.03, 0.2, -0.085), (0.0, 0.15, -0.105)):
        b.cylinder(0.014, 0.014, 0.02, (x, y, z), DARK, None, "Matte", rot=(70, 0, 0), segments=10, bevel=0.0)
    return b.to_object("ItemBowlingBall")


def build_stapler():
    b = L.MeshBuilder()
    red_lo, red_hi = (0.6, 0.05, 0.08), (0.95, 0.2, 0.2)
    b.box((0.07, 0.025, 0.24), (0, 0.0125, 0), DARK, (0.25, 0.25, 0.3), "Satin", bevel=0.008)
    b.box((0.06, 0.04, 0.22), (0, 0.06, 0.01), red_lo, red_hi, "Glossy", rot=(-6, 0, 0), bevel=0.012)
    b.cylinder(0.012, 0.012, 0.07, (0, 0.04, 0.1), METAL_LO, METAL_HI, "Metal", rot=(0, 0, 90), segments=10)
    return b.to_object("ItemStapler")


def build_bottle(name, lo, hi, label):
    b = L.MeshBuilder()
    b.cylinder(0.075, 0.075, 0.42, (0, 0.21, 0), lo, hi, "Glossy", segments=20, bevel=0.03)
    b.sphere((0.075, 0.05, 0.075), (0, 0.42, 0), lo, hi, "Glossy", segments=20, rings=6, hemisphere=True)
    b.cylinder(0.02, 0.02, 0.06, (0, 0.49, 0), METAL_LO, METAL_HI, "Metal", segments=10)
    b.box((0.08, 0.02, 0.02), (0, 0.52, 0), METAL_LO, METAL_HI, "Metal", bevel=0.004)
    b.box((0.11, 0.09, 0.004), (0, 0.24, -0.073), (1, 1, 1), None, "Matte", bevel=0.0)
    b.text(label, "ArchivoBlack-Regular.ttf", 0.06, 0.004, (0, 0.215, -0.077), DARK, None, "Matte")
    return b.to_object(name)


def build_usb():
    b = L.MeshBuilder()
    b.box((0.05, 0.02, 0.11), (0, 0.01, 0.02), (0.1, 0.35, 0.85), (0.3, 0.6, 1.0), "Glossy", bevel=0.006)
    b.box((0.034, 0.012, 0.05), (0, 0.01, -0.055), METAL_LO, METAL_HI, "Metal", bevel=0.002)
    b.box((0.012, 0.004, 0.012), (0, 0.021, 0.05), (0.3, 1.0, 1.0), None, "EmitCyan", bevel=0.0)
    return b.to_object("ItemUsb")


def build_speaker():
    b = L.MeshBuilder()
    b.box((0.26, 0.4, 0.22), (0, 0.2, 0), DARK, (0.22, 0.22, 0.26), "Satin", bevel=0.02)
    for (y, r) in ((0.14, 0.085), (0.31, 0.04)):
        b.cylinder(r, r, 0.02, (0, y, -0.11), (0.25, 0.25, 0.28), None, "Satin", rot=(90, 0, 0), segments=24,
                   bevel=0.0)
        b.cylinder(r * 0.45, r * 0.45, 0.026, (0, y, -0.11), (0.5, 0.5, 0.55), None, "Metal", rot=(90, 0, 0),
                   segments=16, bevel=0.0)
    b.box((0.03, 0.012, 0.004), (0.09, 0.37, -0.111), (0.2, 1.0, 0.35), None, "EmitGreen", bevel=0.0)
    return b.to_object("ItemSpeaker")


def main():
    L.reset_scene()
    build_golden_gun()
    build_bowling_ball()
    build_stapler()
    build_bottle("ItemHelium", (0.85, 0.35, 0.6), (1.0, 0.6, 0.8), "He")
    build_bottle("ItemSf6", (0.1, 0.35, 0.2), (0.25, 0.6, 0.35), "SF6")
    build_usb()
    build_speaker()
    L.save_blend("items")
    L.export_roots()
    L.layout_roots(0.8)
    L.save_blend("items")


main()
