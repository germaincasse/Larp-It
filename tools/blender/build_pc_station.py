"""Construit assets/models/blend/pc_station.blend et exporte assets/models/pc_station.glb.

Commande (depuis la racine du depot) :
  "C:/Program Files (x86)/Steam/steamapps/common/Blender/blender.exe" --background --factory-startup --python tools/blender/build_pc_station.py

Poste de travail moderne : bureau a plateau clair et pietement metal noir, laptop ouvert
(volontairement plus grand que nature pour se lire de loin), souris sans fil, gobelet,
casque audio, telephone pose a plat (le meme que celui du pion, larp_lib.build_phone), fauteuil
de bureau a roulettes.

Origine = le SeatPoint de scenes/world/pc_station.tscn : au sol, sous l'assise de la
chaise, l'ecran est vers l'avant (-Z Godot, +Y Blender). Cotes cle reprises dans la scene :
  assise de chaise a 0.45 m, dessus du bureau a 0.75 m, tete du pion assis a 1.34 m,
  dalle 16:10 de SCREEN_W x SCREEN_H, penchee de SCREEN_TILT degres vers l'arriere.
L'objet vide Laptop/LaptopLid/ScreenAnchor marque le centre de la dalle : le quad
d'affichage (noeud ScreenMesh de la scene Godot) reprend sa transformation. Ce script
affiche a la fin les valeurs a recopier dans pc_station.tscn (ScreenMesh, CameraPoint,
ScreenGlow) si on change les cotes ci-dessous.
"""

import math
import os
import sys

import bpy

sys.path.append(os.path.dirname(os.path.abspath(__file__)))
import larp_lib as L  # noqa: E402

DESK_TOP = 0.75

# Laptop (metres). La dalle fait environ 1.9 fois celle d'un 16 pouces.
SCREEN_W = 0.64
SCREEN_H = 0.40
SCREEN_TILT = 20.0      # ecran ouvert a 110 degres : penche de 20 degres vers l'arriere
BEZEL = 0.014           # bords fins sur les cotes et en haut
CHIN = 0.022            # bord bas, cote charniere
LID_W = SCREEN_W + 2.0 * BEZEL
LID_H = SCREEN_H + BEZEL + CHIN
LID_T = 0.012
BASE_D = 0.44
BASE_T = 0.022
LAPTOP_Z = -0.56        # centre de la base sur le bureau
HINGE_Y = BASE_T + 0.004
HINGE_Z = -BASE_D / 2.0 + 0.006
GLASS_FRONT = LID_T / 2.0 + 0.0015
SCREEN_GAP = 0.002      # le quad Godot flotte devant la vitre : pas de z-fighting
CAMERA_DISTANCE = 0.5   # recul de la camera sur la normale de l'ecran

WOOD_LO = (0.88, 0.68, 0.44)
WOOD_HI = (1.0, 0.86, 0.62)
BLACK_LO = (0.06, 0.06, 0.08)
BLACK_HI = (0.2, 0.2, 0.24)
ALU_LO = (0.56, 0.58, 0.63)
ALU_HI = (0.86, 0.87, 0.91)
KEY_LO = (0.05, 0.05, 0.07)
KEY_HI = (0.13, 0.13, 0.16)
GLASS = (0.015, 0.015, 0.02)
CORAL = (1.0, 0.42, 0.3)


def build_desk(root):
    b = L.MeshBuilder()
    b.box((1.4, 0.035, 0.88), (0, DESK_TOP - 0.0175, 0), WOOD_LO, WOOD_HI, "Satin", bevel=0.012)
    # Pietement en tube carre noir : deux cadres lateraux et une traverse arriere
    for side in (-1, 1):
        x = 0.64 * side
        for depth in (-1, 1):
            b.box((0.04, 0.715, 0.04), (x, 0.3575, 0.38 * depth), BLACK_LO, BLACK_HI, "Satin", bevel=0.006)
        b.box((0.05, 0.03, 0.86), (x, 0.015, 0), BLACK_LO, BLACK_HI, "Satin", bevel=0.006)
        b.box((0.04, 0.03, 0.72), (x, 0.7, 0), BLACK_LO, BLACK_HI, "Satin", bevel=0.004)
    b.box((1.24, 0.04, 0.03), (0, 0.695, -0.38), BLACK_LO, BLACK_HI, "Satin", bevel=0.004)
    # Voile de fond en tole sombre : cache les cables et les jambes du voisin d'en face
    b.box((1.24, 0.3, 0.012), (0, 0.5, -0.38), (0.1, 0.1, 0.13), (0.24, 0.24, 0.29), "Satin", bevel=0.004)
    b.to_object("Desk", root, (0, 0, -0.74))


def build_laptop(root):
    b = L.MeshBuilder()
    b.slab((LID_W, BASE_T, BASE_D), 0.022, (0, BASE_T / 2.0, 0), ALU_LO, ALU_HI, "Metal", bevel=0.004, flat=True)
    # Cuvette du clavier, puis les touches noires
    b.slab((0.576, 0.0016, 0.236), 0.008, (0, BASE_T + 0.0002, -0.085), (0.03, 0.03, 0.04), None, "Matte",
           flat=True)
    key_y = BASE_T + 0.003
    pitch = 0.04
    for i in range(14):
        x = -0.26 + pitch * i
        b.box((0.034, 0.004, 0.018), (x, key_y, -0.187), KEY_LO, KEY_HI, "Satin", bevel=0.0)
        for row in range(4):
            b.box((0.034, 0.004, 0.034), (x, key_y, -0.15 + pitch * row), KEY_LO, KEY_HI, "Satin", bevel=0.0)
    for i in (0, 1, 2, 9, 10):
        b.box((0.034, 0.004, 0.034), (-0.26 + pitch * i, key_y, 0.01), KEY_LO, KEY_HI, "Satin", bevel=0.0)
    b.box((pitch * 6 - 0.006, 0.004, 0.034), (-0.26 + pitch * 5.5, key_y, 0.01), KEY_LO, KEY_HI, "Satin", bevel=0.0)
    # Fleches : gauche et droite en demi-touches basses, haut et bas superposees
    for (i, dz) in ((11, 0.008), (12, 0.008), (12, -0.009), (13, 0.008)):
        b.box((0.034, 0.004, 0.015), (-0.26 + pitch * i, key_y, 0.01 + dz), KEY_LO, KEY_HI, "Satin", bevel=0.0)
    # Trackpad en verre, a peine plus sombre que le chassis
    b.slab((0.25, 0.001, 0.15), 0.012, (0, BASE_T + 0.0003, 0.12), (0.5, 0.52, 0.57), (0.74, 0.75, 0.8), "Glossy",
           flat=True)
    # Charniere
    b.cylinder(0.009, 0.009, 0.5, (0, HINGE_Y, HINGE_Z), BLACK_LO, BLACK_HI, "Satin", rot=(0, 0, 90),
               segments=12, bevel=0.002)
    laptop = b.to_object("Laptop", root, (0, DESK_TOP, LAPTOP_Z))

    # Ecran : objet a part, pivot sur l'axe de la charniere (on peut l'ouvrir ou le fermer)
    b = L.MeshBuilder()
    b.slab((LID_W, LID_H, LID_T), 0.022, (0, LID_H / 2.0, 0), ALU_LO, ALU_HI, "Metal", bevel=0.003)
    # Vitre noire bord a bord : le quad d'affichage Godot vient juste devant
    b.slab((LID_W - 0.006, LID_H - 0.006, 0.002), 0.019, (0, LID_H / 2.0, GLASS_FRONT - 0.001), GLASS, None,
           "Glossy")
    b.cylinder(0.004, 0.004, 0.0006, (0, LID_H - BEZEL / 2.0, GLASS_FRONT + 0.0002), (0.05, 0.08, 0.2), None,
               "Glossy", rot=(90, 0, 0), segments=10, bevel=0.0)
    # Logo fictif au dos : une orbite et sa petite planete
    back = -LID_T / 2.0
    logo_y = LID_H * 0.52
    b.ring(0.062, 0.045, 0.002, (0, logo_y, back - 0.0006), (0.1, 0.1, 0.13), (0.22, 0.22, 0.27), "Glossy",
           rot=(90, 0, 0), segments=32)
    b.cylinder(0.02, 0.02, 0.003, (-0.038, logo_y + 0.038, back - 0.001), CORAL, None, "Glossy", rot=(90, 0, 0),
               segments=20, bevel=0.0)
    lid = b.to_object("LaptopLid", laptop, (0, HINGE_Y, HINGE_Z), (-SCREEN_TILT, 0, 0))
    return L.empty("ScreenAnchor", lid, (0, CHIN + SCREEN_H / 2.0, GLASS_FRONT + SCREEN_GAP), size=0.05)


def build_mouse(root):
    b = L.MeshBuilder()
    b.sphere((0.037, 0.03, 0.06), (0, 0, 0), (0.78, 0.8, 0.84), (1.0, 1.0, 1.0), "Glossy", segments=20, rings=10,
             hemisphere=True)
    b.cylinder(0.009, 0.009, 0.007, (0, 0.022, -0.03), BLACK_LO, BLACK_HI, "Satin", rot=(0, 0, 90), segments=12,
               bevel=0.001)
    b.to_object("Mouse", root, (0.44, DESK_TOP, -0.48), (0, 8, 0))


def build_cup(root):
    """Gobelet reutilisable : corps clair, bague coloree, couvercle sombre."""
    b = L.MeshBuilder()
    b.lathe([(0.0, 0.0), (0.036, 0.0), (0.04, 0.006), (0.052, 0.15), (0.0, 0.15)], (0, 0, 0), (0.86, 0.84, 0.8),
            (1.0, 0.99, 0.96), "Satin", segments=24)
    b.ring(0.051, 0.04, 0.045, (0, 0.085, 0), (0.85, 0.28, 0.2), CORAL, "Matte", segments=24)
    b.cylinder(0.055, 0.055, 0.018, (0, 0.159, 0), BLACK_LO, BLACK_HI, "Satin", segments=24, bevel=0.004)
    b.box((0.022, 0.006, 0.012), (0, 0.17, -0.034), BLACK_LO, BLACK_HI, "Satin", bevel=0.002)
    b.to_object("Cup", root, (-0.5, DESK_TOP, -0.95), (0, 20, 0))


def build_headphones(root):
    """Casque audio pose a plat, coussinets contre le bureau et coques blanches vers le haut."""
    b = L.MeshBuilder()
    b.torus(0.105, 0.011, (0, 0.036, 0), BLACK_LO, BLACK_HI, "Satin", arc_deg=180, segments=24, sides=8)
    for side in (-1, 1):
        x = 0.105 * side
        b.torus(0.036, 0.013, (x, 0.013, 0), BLACK_LO, BLACK_HI, "Matte", segments=20, sides=8)
        b.cylinder(0.046, 0.052, 0.03, (x, 0.037, 0), (0.8, 0.82, 0.86), (1.0, 1.0, 1.0), "Glossy", segments=20,
                   bevel=0.01)
        b.cylinder(0.018, 0.018, 0.003, (x, 0.0525, 0), (0.85, 0.28, 0.2), CORAL, "Glossy", segments=16, bevel=0.0)
    b.to_object("Headphones", root, (-0.53, DESK_TOP, -0.52), (0, 25, 0))


def build_chair(root):
    """Fauteuil de bureau a roulettes, sans accoudoirs (le pion y pose ses bras) : assise
    en tissu gris anthracite dont le dessus reste a 0.45 m."""
    b = L.MeshBuilder()
    fab_lo, fab_hi = (0.14, 0.15, 0.18), (0.3, 0.31, 0.36)
    b.box((0.48, 0.07, 0.46), (0, 0.415, 0), fab_lo, fab_hi, "Velvet", bevel=0.03)
    b.box((0.44, 0.5, 0.06), (0, 0.8, 0.25), fab_lo, fab_hi, "Velvet", rot=(8, 0, 0), bevel=0.03)
    b.box((0.05, 0.3, 0.025), (0, 0.5, 0.25), BLACK_LO, BLACK_HI, "Satin", rot=(8, 0, 0), bevel=0.006)
    b.box((0.2, 0.03, 0.2), (0, 0.37, 0), BLACK_LO, BLACK_HI, "Satin", bevel=0.006)
    b.cylinder(0.026, 0.026, 0.28, (0, 0.22, 0), (0.5, 0.52, 0.56), (0.75, 0.77, 0.8), "Metal", segments=12)
    b.cylinder(0.04, 0.04, 0.06, (0, 0.1, 0), BLACK_LO, None, "Satin", segments=12)
    for k in range(5):
        a = math.radians(72 * k)
        b.box((0.05, 0.03, 0.3), (math.sin(a) * 0.15, 0.08, -math.cos(a) * 0.15), BLACK_LO, BLACK_HI, "Satin",
              rot=(0, -72 * k, 0), bevel=0.01)
        b.sphere((0.03, 0.03, 0.03), (math.sin(a) * 0.29, 0.03, -math.cos(a) * 0.29), BLACK_LO, None, "Satin",
                 segments=10, rings=5)
    b.to_object("Chair", root, (0, 0, 0.05))


def _godot(v) -> tuple:
    """Point Blender vers coordonnees Godot."""
    return (v.x, v.z, -v.y)


def print_scene_values(anchor) -> None:
    """Affiche les transformations a recopier dans scenes/world/pc_station.tscn."""
    c = _godot(anchor.matrix_world.translation)
    a = math.radians(SCREEN_TILT)
    n = (0.0, math.sin(a), math.cos(a))
    basis = "1, 0, 0, 0, %.7f, %.7f, 0, %.7f, %.7f" % (math.cos(a), math.sin(a), -math.sin(a), math.cos(a))
    print("[larp] ScreenMesh  : QuadMesh %.3f x %.3f, Transform3D(%s, %.6f, %.6f, %.6f)"
          % (SCREEN_W, SCREEN_H, basis, c[0], c[1], c[2]))
    for label, d in (("CameraPoint", CAMERA_DISTANCE), ("ScreenGlow ", 0.22)):
        p = tuple(c[k] + n[k] * d for k in range(3))
        print("[larp] %s : Transform3D(%s, %.6f, %.6f, %.6f)" % (label, basis, p[0], p[1], p[2]))


def main():
    L.reset_scene()
    root = L.empty("PcStation", None, (0, 0, 0), size=0.3)
    build_desk(root)
    anchor = build_laptop(root)
    build_mouse(root)
    build_cup(root)
    build_headphones(root)
    # Telephone a plat a droite du laptop, pres de la souris, ecran vers le haut : il repose
    # sur son bord bas et sur le bloc photo, d'ou la legere inclinaison. Pres du pion, donc
    # hors du cadre depuis le CameraPoint : son ecran allume ne dispute pas l'image a celui
    # du laptop (seul le gobelet, au fond a gauche, reste dans le champ).
    L.build_phone("Phone", root, (0.6, DESK_TOP + 0.0127 * L.PHONE_SCALE, -0.53), (-88.2, -8, 0))
    build_chair(root)
    L.save_blend("pc_station")
    L.export_roots()
    bpy.context.view_layer.update()
    print_scene_values(anchor)


main()
