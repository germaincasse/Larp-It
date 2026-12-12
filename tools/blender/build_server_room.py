"""Construit assets/models/blend/server_room.blend et exporte un .glb par objet racine
(server_*.glb dans assets/models/) : la salle des serveurs, derriere le mur de gauche de la salle
des PC, en desordre, ou sont caches les routeurs Wi-Fi.

Commande (depuis la racine du depot) :
  "C:/Program Files (x86)/Steam/steamapps/common/Blender/blender.exe" --background --factory-startup --python tools/blender/build_server_room.py

Repere : origine au sol, au centre de la piece (x et z de -5 a 5, plafond a 3.2 m). L'ouverture
est dans le mur +X, en face du passage perce dans cdi_room_shell (build_cdi_props.py, PASSAGE_Z).
Baies : 0.8 x 2.1 x 0.8 m, ouvertes devant (-Z) et derriere. "ServerRackGap" a un etage vide a
hauteur des yeux, "ServerRackLow" au ras du sol : un routeur y tient. Les collisions sont taillees dans ces maillages
(scenes/world/server_room.gd), sauf ServerCables (on marche dessus). La
scene nomme "Grab_..." les ServerBox et ServerMonitor : on les prend pour voir derriere.
"""

import os
import random
import sys

sys.path.append(os.path.dirname(os.path.abspath(__file__)))
import larp_lib as L  # noqa: E402

HALF = 5.0
HEIGHT = 3.2
# Passage : z de son centre dans ce repere, demi-largeur, hauteur (comme cote salle des PC).
DOOR_Z, DOOR_HALF, DOOR_H = 2.0, 0.6, 2.05
# Rangees de baies (z) : un chemin de cables au-dessus de chacune, et un en travers (x).
ROWS_Z = (-3.3, -0.9, 3.9)
CROSS_X = 3.4

WALL_LO, WALL_HI = (0.3, 0.34, 0.42), (0.42, 0.47, 0.56)
TILE_1, TILE_2 = (0.5, 0.53, 0.58), (0.43, 0.46, 0.51)
FRAME_LO, FRAME_HI = (0.07, 0.07, 0.09), (0.16, 0.16, 0.2)
UNIT_LO, UNIT_HI = (0.16, 0.17, 0.2), (0.28, 0.3, 0.35)
METAL_LO, METAL_HI = (0.45, 0.47, 0.52), (0.82, 0.84, 0.9)
# Tubes lumineux (x, z) : server_room.tscn pose une lumiere sous chacun.
LIGHTS = ((-3.2, -2.1), (1.6, -2.1), (2.0, 1.4), (-2.6, 1.6))
CABLES = ((0.95, 0.75, 0.1), (0.15, 0.4, 0.95), (0.9, 0.2, 0.2), (0.2, 0.75, 0.35), (0.85, 0.85, 0.88))


def build_shell():
    root = L.empty("ServerRoomShell", None, (0, 0, 0), size=0.5)
    # Faux plancher en dalles de 60 cm (il deborde dans l'epaisseur du passage), plafond.
    b = L.MeshBuilder()
    b.add(L.prim_grid(HALF * 2, HALF * 2, 16, 16), L.gxform(), TILE_1, mat="Satin",
          face_colors=lambda f: TILE_1 if (f.index % 16 + f.index // 16) % 2 == 0 else TILE_2)
    b.box((0.2, 0.02, DOOR_HALF * 2), (HALF + 0.1, -0.01, DOOR_Z), METAL_LO, None, "Metal", bevel=0.0)
    b.to_object("Floor", root)
    b = L.MeshBuilder()
    b.box((HALF * 2, 0.1, HALF * 2), (0, HEIGHT + 0.05, 0), (0.24, 0.26, 0.32), None, "Matte", bevel=0.0)
    b.to_object("Ceiling", root)

    b = L.MeshBuilder()
    for sign in (-1, 1):
        b.box((HALF * 2 + 0.2, HEIGHT, 0.1), (0, HEIGHT / 2, sign * (HALF + 0.05)), WALL_LO, WALL_HI, "Matte", bevel=0.0)
    b.box((0.1, HEIGHT, HALF * 2), (-HALF - 0.05, HEIGHT / 2, 0), WALL_LO, WALL_HI, "Matte", bevel=0.0)
    for (a, c) in ((-HALF, DOOR_Z - DOOR_HALF), (DOOR_Z + DOOR_HALF, HALF)):
        b.box((0.02, HEIGHT, c - a), (HALF - 0.01, HEIGHT / 2, (a + c) / 2), WALL_LO, WALL_HI, "Matte", bevel=0.0)
    top = HEIGHT - DOOR_H
    b.box((0.02, top, DOOR_HALF * 2), (HALF - 0.01, DOOR_H + top / 2, DOOR_Z), WALL_LO, WALL_HI, "Matte", bevel=0.0)
    b.to_object("Walls", root)

    # Chambranle, et panneau vierge cote salle des PC (la scene y pose un Label3D).
    b = L.MeshBuilder()
    for side in (-1, 1):
        b.box((0.28, DOOR_H, 0.06), (HALF + 0.1, DOOR_H / 2, DOOR_Z + side * (DOOR_HALF - 0.03)), METAL_LO, METAL_HI,
              "Metal", bevel=0.008)
    b.box((0.28, 0.06, DOOR_HALF * 2), (HALF + 0.1, DOOR_H - 0.03, DOOR_Z), METAL_LO, METAL_HI, "Metal", bevel=0.008)
    b.box((0.03, 0.22, 1.1), (HALF + 0.215, DOOR_H + 0.2, DOOR_Z), (0.05, 0.1, 0.25), (0.08, 0.16, 0.36), "Satin", bevel=0.006)
    b.to_object("DoorFrame", root)

    # Chemins de cables sous le plafond, au-dessus de chaque rangee, et tubes lumineux.
    b = L.MeshBuilder()
    for z in ROWS_Z:
        for side in (-1, 1):
            b.box((9.8, 0.08, 0.02), (0, 2.72, z + 0.2 * side), METAL_LO, METAL_HI, "Metal", bevel=0.0)
        for k in range(25):
            b.box((0.03, 0.015, 0.4), (-4.8 + 0.4 * k, 2.69, z), METAL_LO, METAL_HI, "Metal", bevel=0.0)
        for x in (-4.4, -1.5, 1.5, 4.4):
            b.box((0.02, 0.48, 0.02), (x, 2.98, z), METAL_LO, None, "Metal", bevel=0.0)
        for k, color in enumerate(CABLES):
            dz = z - 0.14 + 0.07 * k
            b.tube([(-4.9, 2.72, dz), (-1.6, 2.73, dz + 0.02), (1.6, 2.72, dz - 0.02), (4.9, 2.73, dz)], [0.022] * 4,
                   (0, 0, 0), tuple(c * 0.7 for c in color), color, "Satin")
    for side in (-1, 1):
        b.box((0.02, 0.08, 9.8), (CROSS_X + 0.2 * side, 2.82, 0), METAL_LO, METAL_HI, "Metal", bevel=0.0)
    for k, color in enumerate(CABLES):
        x = CROSS_X - 0.14 + 0.07 * k
        b.tube([(x, 2.82, -4.9), (x + 0.02, 2.83, 0), (x, 2.82, 4.9)], [0.022] * 3, (0, 0, 0), tuple(c * 0.7 for c in color),
               color, "Satin")
    for (x, z) in LIGHTS:
        b.box((1.3, 0.05, 0.16), (x, HEIGHT - 0.025, z), FRAME_LO, FRAME_HI, "Satin", bevel=0.01)
        b.cylinder(0.025, 0.025, 1.2, (x, HEIGHT - 0.07, z), (0.2, 0.85, 1.0), None, "EmitCyan", rot=(0, 0, 90),
                   segments=10, bevel=0.0)
    b.to_object("CableTrays", root)


def build_rack(name, gap, seed):
    """Baie de serveurs : cadre noir, unites a voyants des deux cotes ; `gap` : (bas, haut) de l'etage vide."""
    rng = random.Random(seed)
    b = L.MeshBuilder()
    for x in (-0.38, 0.38):
        b.box((0.04, 2.1, 0.8), (x, 1.05, 0), FRAME_LO, FRAME_HI, "Satin", bevel=0.006)
    for y in (0.04, 2.08):
        b.box((0.8, 0.04 if y > 1 else 0.08, 0.8), (0, y, 0), FRAME_LO, FRAME_HI, "Satin", bevel=0.006)
    y = 0.1
    while y < 2.0:
        height = rng.choice((0.09, 0.09, 0.18))
        if gap and y + height > gap[0] and y < gap[1]:
            b.box((0.72, 0.02, 0.74), (0, y, 0), METAL_LO, METAL_HI, "Metal", bevel=0.0)
            y = gap[1]
            continue
        height = min(height, 2.05 - y)
        b.box((0.72, height - 0.012, 0.7), (0, y + height / 2, 0), UNIT_LO, UNIT_HI, "Satin", bevel=0.004)
        for side in (-1, 1):  # grille, voyants
            z = side * 0.352
            b.box((0.4, height * 0.45, 0.006), (0.08, y + height / 2, z), (0.04, 0.04, 0.05), None, "Matte", bevel=0.0)
            for k in range(4):
                mat = rng.choice(("EmitGreen", "EmitGreen", "EmitCyan", "EmitCyan", "EmitRed"))
                b.box((0.018, 0.014, 0.008), (-0.31 + 0.04 * k, y + height / 2, z), (1, 1, 1), None, mat, bevel=0.0)
        y += height
    # Cables colores qui pendent a l'arriere (+Z) et remontent vers le chemin de cables.
    for k, color in enumerate(CABLES):
        x = -0.3 + 0.12 * k
        b.tube([(x * 0.5, 2.72, 0.1), (x, 2.2, 0.36), (x, 1.75 - 0.05 * k, 0.41), (x * 0.7, 1.55 - 0.02 * k, 0.36)],
               [0.012] * 4, (0, 0, 0), tuple(c * 0.7 for c in color), color, "Satin")
    b.to_object(name)


def build_cooler():
    """Climatiseur de salle (0.7 x 1.9 x 0.5 m, avant vers -Z)."""
    b = L.MeshBuilder()
    b.box((0.7, 1.9, 0.5), (0, 0.95, 0), (0.7, 0.72, 0.76), (0.9, 0.92, 0.95), "Satin", bevel=0.02)
    for k in range(9):
        b.box((0.56, 0.03, 0.012), (0, 0.35 + 0.08 * k, -0.252), (0.2, 0.22, 0.26), None, "Matte", bevel=0.0)
    b.box((0.3, 0.14, 0.012), (0, 1.5, -0.252), (0.02, 0.04, 0.06), None, "Glossy", bevel=0.0)
    b.box((0.2, 0.03, 0.006), (0, 1.5, -0.26), (0.2, 0.85, 1.0), None, "EmitCyan", bevel=0.0)
    b.to_object("ServerCooler")


def build_box():
    """Carton ferme (0.5 x 0.4 x 0.42 m), origine au sol."""
    b = L.MeshBuilder()
    b.box((0.5, 0.4, 0.42), (0, 0.2, 0), (0.62, 0.46, 0.28), (0.78, 0.6, 0.38), "Matte", bevel=0.006)
    b.box((0.502, 0.004, 0.07), (0, 0.4, 0), (0.85, 0.74, 0.5), None, "Satin", bevel=0.0)
    b.box((0.16, 0.1, 0.004), (0.12, 0.26, -0.211), (0.95, 0.95, 0.92), None, "Matte", bevel=0.0)
    b.to_object("ServerBox")


def build_monitor():
    """Vieil ecran cathodique (0.48 x 0.44 x 0.4 m), avant vers -Z, origine au sol."""
    b = L.MeshBuilder()
    b.box((0.48, 0.4, 0.16), (0, 0.24, -0.12), (0.62, 0.59, 0.5), (0.8, 0.77, 0.68), "Satin", bevel=0.015)
    b.box((0.36, 0.3, 0.24), (0, 0.23, 0.08), (0.55, 0.52, 0.44), (0.7, 0.67, 0.58), "Satin", bevel=0.03)
    b.box((0.38, 0.28, 0.01), (0, 0.26, -0.2), (0.03, 0.05, 0.06), (0.08, 0.12, 0.14), "Glossy", bevel=0.0)
    b.box((0.3, 0.04, 0.26), (0, 0.02, 0), (0.5, 0.48, 0.4), None, "Satin", bevel=0.008)
    b.to_object("ServerMonitor")


def build_crate():
    """Caisse en bois sans couvercle (1.0 x 0.6 x 0.8 m) : on voit dedans en se penchant."""
    b = L.MeshBuilder()
    lo, hi = (0.5, 0.33, 0.18), (0.74, 0.53, 0.32)
    b.box((1.0, 0.03, 0.8), (0, 0.03, 0), lo, hi, "Matte", bevel=0.0)
    for k in range(3):
        y = 0.12 + 0.19 * k
        for side in (-1, 1):
            b.box((1.0, 0.17, 0.025), (0, y, 0.39 * side), lo, hi, "Matte", bevel=0.004)
            b.box((0.025, 0.17, 0.76), (0.488 * side, y, 0), lo, hi, "Matte", bevel=0.004)
    for x in (-0.46, 0.46):
        for z in (-0.36, 0.36):
            b.box((0.05, 0.6, 0.05), (x, 0.3, z), lo, hi, "Matte", bevel=0.004)
    b.to_object("ServerCrate")


def build_bench():
    """Etabli (1.8 x 0.85 x 0.7 m), dos en +Z, vide dessous."""
    b = L.MeshBuilder()
    b.box((1.8, 0.05, 0.7), (0, 0.825, 0), (0.6, 0.42, 0.26), (0.8, 0.6, 0.4), "Satin", bevel=0.008)
    for x in (-0.85, 0.85):
        for z in (-0.3, 0.3):
            b.box((0.05, 0.8, 0.05), (x, 0.4, z), METAL_LO, METAL_HI, "Metal", bevel=0.004)
    b.box((0.3, 0.02, 0.2), (0.6, 0.86, -0.15), UNIT_LO, UNIT_HI, "Satin", rot=(0, 20, 0), bevel=0.004)
    b.cylinder(0.04, 0.035, 0.1, (0.3, 0.9, -0.2), (0.75, 0.15, 0.15), (0.95, 0.3, 0.25), "Glossy", segments=14)
    b.to_object("ServerBench")


def build_pile():
    """Serveurs au rebut, empiles de travers (environ 0.9 x 0.65 x 0.9 m)."""
    rng = random.Random(5)
    b = L.MeshBuilder()
    for k in range(6):
        rot = (0, rng.uniform(-28, 28), 0)
        x, z = rng.uniform(-0.06, 0.06), rng.uniform(-0.06, 0.06)
        b.box((0.72, 0.1, 0.62), (x, 0.055 + 0.105 * k, z), UNIT_LO, UNIT_HI, "Satin", rot=rot, bevel=0.004)
    b.box((0.6, 0.09, 0.5), (0.5, 0.3, -0.1), UNIT_LO, UNIT_HI, "Satin", rot=(0, 10, -58), bevel=0.004)
    b.to_object("ServerPile")


def build_spool():
    """Touret de cable pose sur la tranche (diametre 0.9 m, 0.5 m de large, axe X)."""
    b = L.MeshBuilder()
    for x in (-0.23, 0.23):
        b.cylinder(0.45, 0.45, 0.04, (x, 0.45, 0), (0.55, 0.38, 0.22), (0.76, 0.56, 0.35), "Matte", rot=(0, 0, 90),
                   segments=28)
    b.cylinder(0.3, 0.3, 0.42, (0, 0.45, 0), (0.1, 0.3, 0.75), (0.15, 0.4, 0.95), "Satin", rot=(0, 0, 90), segments=24,
               bevel=0.0)
    b.to_object("ServerSpool")


def build_cables():
    """Cables qui trainent partout : au sol, en boucles, et en guirlandes entre les chemins de cables."""
    rng = random.Random(11)
    b = L.MeshBuilder()
    for k in range(26):
        color = CABLES[k % 5]
        x, z = rng.uniform(-4.6, 4.6), rng.uniform(-4.6, 4.6)
        points = []
        for _ in range(9):
            points.append((x, 0.013 + 0.004 * (k % 4), z))
            x = min(max(x + rng.uniform(-0.7, 0.7), -4.9), 4.9)
            z = min(max(z + rng.uniform(-0.7, 0.7), -4.9), 4.9)
        b.tube(points, [0.013] * 9, (0, 0, 0), tuple(c * 0.7 for c in color), color, "Satin", sides=6)
    for k, (x, z) in enumerate(((2.6, 0.6), (-2.2, 2.4), (-4.2, -1.9), (0.8, -2.1), (3.9, -2.6), (-3.6, 0.9))):
        for turn in range(3):
            color = CABLES[k % 5]
            b.torus(0.2 + 0.02 * turn, 0.014, (x + 0.02 * turn, 0.02 + 0.024 * turn, z), tuple(c * 0.7 for c in color), color,
                    "Satin", segments=20, sides=6)
    for k in range(12):
        color = CABLES[k % 5]
        x, dx = -4.2 + 0.75 * k, rng.uniform(-0.6, 0.6)
        z0, z1 = (ROWS_Z[0], ROWS_Z[1]) if k % 2 else (ROWS_Z[1], ROWS_Z[2])
        sag = rng.uniform(2.1, 2.45)
        b.tube([(x + dx * t, 2.72 - (2.72 - sag) * 4 * t * (1 - t), z0 + (z1 - z0) * t) for t in (0, 0.2, 0.4, 0.6, 0.8, 1)],
               [0.014] * 6, (0, 0, 0), tuple(c * 0.7 for c in color), color, "Satin", sides=6)
    b.to_object("ServerCables")


def main():
    L.reset_scene()
    build_shell()
    build_rack("ServerRack", None, 3)
    build_rack("ServerRackGap", (0.95, 1.5), 8)
    build_rack("ServerRackLow", (0.1, 0.65), 21)
    build_cooler()
    build_box()
    build_monitor()
    build_crate()
    build_bench()
    build_pile()
    build_spool()
    build_cables()
    L.export_roots()
    L.layout_roots()
    L.save_blend("server_room")


main()
