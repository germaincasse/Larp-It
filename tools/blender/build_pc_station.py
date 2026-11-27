"""Construit assets/models/blend/pc_station.blend et exporte assets/models/pc_station.glb.

Commande (depuis la racine du depot) :
  "C:/Program Files (x86)/Steam/steamapps/common/Blender/blender.exe" --background --factory-startup --python tools/blender/build_pc_station.py

Origine = le SeatPoint de scenes/world/pc_station.tscn : au sol, sous l'assise de la
chaise, l'ecran est vers l'avant (-Z Godot, +Y Blender). Cotes cle reprises dans la scene :
  assise de chaise a 0.45 m, dessus du bureau a 0.75 m,
  ecran 4:3 de 0.48 x 0.36 m centre en (0, 1.215, -0.61) (le quad est un noeud Godot),
  tete du pion assis (CameraPoint) a 1.34 m.
"""

import os
import sys

sys.path.append(os.path.dirname(os.path.abspath(__file__)))
import larp_lib as L  # noqa: E402

BEIGE_LO = (0.80, 0.76, 0.64)
BEIGE_HI = (0.97, 0.94, 0.84)
BEIGE_DARK = (0.62, 0.58, 0.48)
WOOD_LO = (0.86, 0.6, 0.36)
WOOD_HI = (1.0, 0.8, 0.52)
METAL_LO = (0.45, 0.47, 0.52)
METAL_HI = (0.82, 0.84, 0.9)
DARK = (0.08, 0.08, 0.1)


def build_desk(root):
    b = L.MeshBuilder()
    b.box((1.4, 0.04, 0.88), (0, 0.73, 0), WOOD_LO, WOOD_HI, "Satin", bevel=0.012)
    for side in (-1, 1):
        b.box((0.04, 0.71, 0.84), (0.66 * side, 0.355, 0), (0.7, 0.45, 0.25), WOOD_LO, "Satin", bevel=0.01)
        b.box((0.06, 0.02, 0.86), (0.66 * side, 0.01, 0), (0.25, 0.2, 0.18), None, "Matte", bevel=0.005)
    b.box((1.28, 0.4, 0.02), (0, 0.45, -0.40), (0.7, 0.45, 0.25), WOOD_LO, "Satin", bevel=0.006)
    # Chant du plateau en plastique vert, typique des tables de college
    b.box((1.41, 0.025, 0.012), (0, 0.73, 0.444), (0.15, 0.55, 0.4), (0.25, 0.7, 0.5), "Satin", bevel=0.004)
    b.to_object("Desk", root, (0, 0, -0.74))


# Deux dictionnaires sous l'ecran : ils remontent le CRT a hauteur de la tete du pion
# assis (vrai reflexe de salle informatique). Tout ce qui est au-dessus est decale de LIFT.
LIFT = 0.07


def build_monitor(root):
    b = L.MeshBuilder()
    b.box((0.36, 0.07, 0.28), (0, 0.035, 0), (0.7, 0.05, 0.08), (0.9, 0.12, 0.12), "Satin", bevel=0.01)
    b.box((0.34, 0.055, 0.005), (0, 0.035, 0.14), (0.45, 0.02, 0.05), None, "Satin", bevel=0.0)
    b.text("LAROUSSE", "ArchivoBlack-Regular.ttf", 0.035, 0.004, (0, 0.022, 0.143), (1.0, 0.85, 0.2), None,
           "Satin", rot=(0, 180, 0))
    b.box((0.34, 0.07, 0.27), (0.01, 0.105, -0.005), (0.08, 0.2, 0.6), (0.15, 0.35, 0.85), "Satin", rot=(0, 3, 0),
          bevel=0.01)
    b.box((0.32, 0.055, 0.005), (0.01, 0.105, 0.132), (0.05, 0.12, 0.4), None, "Satin", rot=(0, 3, 0), bevel=0.0)
    b.text("ROBERT", "ArchivoBlack-Regular.ttf", 0.035, 0.004, (0.01, 0.092, 0.135), (1.0, 1.0, 1.0), None,
           "Satin", rot=(0, 183, 0))
    b.cylinder(0.11, 0.13, 0.05, (0, 0.095 + LIFT, 0), BEIGE_DARK, BEIGE_LO, "Satin", segments=24, bevel=0.01)
    # Caisson avant + culot arriere du tube cathodique
    b.box((0.6, 0.52, 0.36), (0, 0.38 + LIFT, 0.06), BEIGE_LO, BEIGE_HI, "Satin", bevel=0.035)
    b.box((0.44, 0.40, 0.2), (0, 0.37 + LIFT, -0.21), BEIGE_DARK, BEIGE_LO, "Satin", bevel=0.05)
    # Encadrement sombre de la dalle (le quad d'affichage vient devant, cote Godot)
    b.box((0.52, 0.40, 0.012), (0, 0.395 + LIFT, 0.241), (0.1, 0.1, 0.12), (0.2, 0.2, 0.24), "Glossy", bevel=0.004)
    b.box((0.025, 0.012, 0.006), (0.24, 0.165 + LIFT, 0.243), (0.3, 1.0, 0.4), None, "EmitGreen", bevel=0.0)
    b.cylinder(0.016, 0.016, 0.01, (0.2, 0.165 + LIFT, 0.243), BEIGE_DARK, None, "Satin", rot=(90, 0, 0),
               segments=12)
    # Textes tournes de 180 deg : ils font face au joueur assis (+Z), pas a l'avant du poste.
    b.text("COMPAK", "ArchivoBlack-Regular.ttf", 0.028, 0.003, (-0.17, 0.152 + LIFT, 0.2425), (0.45, 0.43, 0.38),
           None, "Satin", rot=(0, 180, 0))
    b.to_object("Monitor", root, (0, 0.75, -0.86))


def build_tower(root):
    b = L.MeshBuilder()
    b.box((0.2, 0.46, 0.45), (0, 0.23, 0), BEIGE_LO, BEIGE_HI, "Satin", bevel=0.015)
    b.box((0.17, 0.045, 0.01), (0, 0.38, 0.226), BEIGE_DARK, None, "Satin", bevel=0.003)
    b.box((0.12, 0.006, 0.006), (0, 0.375, 0.232), DARK, None, "Matte", bevel=0.0)
    b.box((0.1, 0.012, 0.01), (0, 0.31, 0.226), DARK, None, "Matte", bevel=0.0)
    b.cylinder(0.022, 0.022, 0.012, (0, 0.15, 0.228), BEIGE_DARK, None, "Satin", rot=(90, 0, 0), segments=14)
    b.box((0.012, 0.012, 0.006), (0.05, 0.15, 0.228), (0.3, 1.0, 0.4), None, "EmitGreen", bevel=0.0)
    for k in range(4):
        b.box((0.16, 0.006, 0.006), (0, 0.06 + 0.02 * k, 0.226), BEIGE_DARK, None, "Matte", bevel=0.0)
    b.to_object("Tower", root, (0.52, 0.75, -0.82))


def build_keyboard(root):
    b = L.MeshBuilder()
    b.box((0.46, 0.025, 0.16), (0, 0.0125, 0), BEIGE_DARK, BEIGE_LO, "Satin", bevel=0.008)
    for row in range(4):
        b.box((0.40, 0.014, 0.024), (-0.01, 0.031, -0.045 + 0.03 * row), BEIGE_LO, BEIGE_HI, "Satin", bevel=0.004)
    b.box((0.05, 0.014, 0.115), (0.2, 0.031, 0), BEIGE_LO, BEIGE_HI, "Satin", bevel=0.004)
    b.to_object("Keyboard", root, (0, 0.75, -0.44))


def build_mouse(root):
    b = L.MeshBuilder()
    b.box((0.22, 0.004, 0.18), (0, 0.002, 0), (0.15, 0.35, 0.85), None, "Matte", bevel=0.0)
    b.sphere((0.032, 0.02, 0.05), (0, 0.022, 0), BEIGE_DARK, BEIGE_HI, "Satin", segments=16, rings=8)
    b.box((0.004, 0.004, 0.03), (0, 0.042, -0.025), BEIGE_DARK, None, "Matte", bevel=0.0)
    b.to_object("Mouse", root, (0.36, 0.75, -0.44))


def build_chair(root):
    b = L.MeshBuilder()
    blue_lo, blue_hi = (0.08, 0.3, 0.85), (0.3, 0.55, 1.0)
    b.box((0.44, 0.04, 0.42), (0, 0.43, 0), blue_lo, blue_hi, "Glossy", bevel=0.015)
    b.box((0.42, 0.32, 0.03), (0, 0.74, 0.22), blue_lo, blue_hi, "Glossy", rot=(8, 0, 0), bevel=0.012)
    for side in (-1, 1):
        b.cylinder(0.012, 0.012, 0.3, (0.17 * side, 0.6, 0.215), METAL_LO, METAL_HI, "Metal", segments=10,
                   bevel=0.0)
        for depth in (-1, 1):
            b.cylinder(0.014, 0.014, 0.41, (0.19 * side, 0.205, 0.17 * depth), METAL_LO, METAL_HI, "Metal",
                       segments=10, bevel=0.0)
            b.sphere((0.02, 0.012, 0.02), (0.19 * side, 0.006, 0.17 * depth), DARK, None, "Matte", segments=10,
                     rings=5, hemisphere=True)
    b.to_object("Chair", root, (0, 0, 0.05))


def main():
    L.reset_scene()
    root = L.empty("PcStation", None, (0, 0, 0), size=0.3)
    build_desk(root)
    build_monitor(root)
    build_tower(root)
    build_keyboard(root)
    build_mouse(root)
    build_chair(root)
    L.save_blend("pc_station")
    L.export_roots()


main()
