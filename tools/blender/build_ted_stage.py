"""Construit assets/models/blend/ted_stage.blend et exporte un .glb par objet racine :
ted_hall, stage, curtains, screen_frame, larp_it_letters, audience_seat (assets/models/).

Commande (depuis la racine du depot) :
  "C:/Program Files (x86)/Steam/steamapps/common/Blender/blender.exe" --background --factory-startup --python tools/blender/build_ted_stage.py

Cotes reprises par scenes/world/ted_stage.tscn (origine = sol de la salle, au centre de
l'ecran ; le public est vers -Z) :
  estrade de 14 x 6 m, 0.6 m de haut, de z -1.6 a z 4.4
  rond rouge (place de l'orateur) en (SPEAKER_X, 0.6, 0) : l'orateur est sur le cote pour ne
  jamais masquer l'ecran depuis les sieges, il se retourne d'environ 125 deg pour le viser
  ecran 8 x 4.5 m centre en (0, 4.85, 5.2) : ScreenFrame a son origine au centre de l'ecran
  gradin du 2e rang : 0.7 m de haut, centre en z -6.65
  AudienceSeat : origine au sol sous l'assise (assise a 0.45 m), avant vers la scene.
"""

import os
import sys

sys.path.append(os.path.dirname(os.path.abspath(__file__)))
import larp_lib as L  # noqa: E402

HALL_X = 11.0
HALL_Z_BACK = 7.2     # mur derriere l'ecran
HALL_Z_REAR = -13.0   # mur du fond de la salle
HALL_H = 10.0
STAGE_H = 0.6
RISER_H = 0.7       # gradin du 2e rang : ses yeux passent au-dessus des tetes (et chapeaux) du 1er
SPEAKER_X = -4.5     # doit rester egal a la position de SpeakerSpot dans ted_stage.tscn

WALL_LO = (0.07, 0.06, 0.16)
WALL_HI = (0.16, 0.1, 0.3)
VELVET_LO = (0.75, 0.04, 0.1)
VELVET_HI = (0.32, 0.0, 0.06)
DARK = (0.08, 0.08, 0.1)
WOOD_LO = (0.62, 0.38, 0.22)
WOOD_HI = (0.88, 0.6, 0.38)


def build_hall():
    root = L.empty("TedHall", None, (0, 0, 0), size=0.5)
    depth = HALL_Z_BACK - HALL_Z_REAR
    zc = (HALL_Z_BACK + HALL_Z_REAR) / 2
    b = L.MeshBuilder()
    b.add(L.prim_grid(HALL_X * 2, depth, 1, 1), L.gxform((0, 0, zc)), (0.13, 0.12, 0.27), mat="Matte")
    b.add(L.prim_grid(HALL_X * 2, depth, 1, 1), L.gxform((0, HALL_H, zc), (180, 0, 0)), (0.03, 0.03, 0.06),
          mat="Matte")
    b.to_object("FloorCeiling", root)

    b = L.MeshBuilder()
    b.box((HALL_X * 2 + 0.4, HALL_H, 0.2), (0, HALL_H / 2, HALL_Z_BACK + 0.1), WALL_LO, WALL_HI, "Matte", bevel=0.0)
    b.box((HALL_X * 2 + 0.4, HALL_H, 0.2), (0, HALL_H / 2, HALL_Z_REAR - 0.1), WALL_LO, WALL_HI, "Matte", bevel=0.0)
    for side in (-1, 1):
        b.box((0.2, HALL_H, depth), (side * (HALL_X + 0.1), HALL_H / 2, zc), WALL_LO, WALL_HI, "Matte", bevel=0.0)
        # Panneaux acoustiques violets / bleus : rythment les murs sombres
        for i, z in enumerate(range(-11, 6, 2)):
            col = ((0.35, 0.12, 0.55), (0.55, 0.25, 0.8)) if i % 2 == 0 else ((0.12, 0.18, 0.5), (0.25, 0.35, 0.8))
            b.box((0.08, 2.4, 1.5), (side * (HALL_X - 0.04), 3.6, z), col[0], col[1], "Velvet", bevel=0.03)
    b.to_object("Walls", root)

    b = L.MeshBuilder()
    for side in (-1, 1):
        for z in range(-12, 6, 2):
            b.box((0.1, 0.32, 0.14), (side * (HALL_X - 0.05), 2.0, z), (1.0, 0.8, 0.5), None, "EmitWarm", bevel=0.02)
    b.to_object("Sconces", root)

    # Gradin du 2e rang
    b = L.MeshBuilder()
    b.box((6.4, RISER_H, 1.7), (0, RISER_H / 2, -6.65), (0.12, 0.11, 0.25), (0.2, 0.18, 0.36), "Matte", bevel=0.02)
    b.box((6.4, 0.03, 0.02), (0, RISER_H - 0.03, -5.81), (0.3, 0.9, 1.0), None, "EmitCyan", bevel=0.0)
    b.to_object("Riser", root)
    return root


def build_stage():
    b = L.MeshBuilder()
    b.box((14.0, STAGE_H, 6.0), (0, STAGE_H / 2, 1.4), (0.04, 0.04, 0.06), (0.13, 0.12, 0.17), "Glossy", bevel=0.02)
    b.box((14.0, 0.04, 0.02), (0, STAGE_H - 0.1, -1.61), (0.8, 0.4, 1.0), None, "EmitPurple", bevel=0.0)
    b.box((1.2, 0.2, 0.7), (5.6, 0.1, -1.95), (0.05, 0.05, 0.07), (0.13, 0.12, 0.17), "Glossy", bevel=0.015)
    b.box((1.2, 0.4, 0.35), (5.6, 0.2, -1.775), (0.05, 0.05, 0.07), (0.13, 0.12, 0.17), "Glossy", bevel=0.015)
    stage = b.to_object("Stage")
    c = L.MeshBuilder()
    c.cylinder(1.5, 1.5, 0.02, (0, 0.01, 0), (0.62, 0.02, 0.05), (0.86, 0.06, 0.1), "CarpetRed", segments=64,
               bevel=0.006)
    c.to_object("RedCircle", stage, (SPEAKER_X, STAGE_H, 0))
    return stage


def build_curtains():
    b = L.MeshBuilder()
    x = -HALL_X + 0.2
    while x <= HALL_X - 0.2:
        b.cylinder(0.2, 0.2, HALL_H - 0.2, (x, (HALL_H - 0.2) / 2, HALL_Z_BACK - 0.45), VELVET_LO, VELVET_HI,
                   "Velvet", segments=12, bevel=0.0)
        x += 0.36
    for side in (-1, 1):
        z = -1.0
        while z <= 4.0:
            b.cylinder(0.2, 0.2, HALL_H - 0.2, (side * 7.6, (HALL_H - 0.2) / 2, z), VELVET_LO, VELVET_HI, "Velvet",
                       segments=12, bevel=0.0)
            z += 0.36
    b.box((HALL_X * 2, 1.2, 0.4), (0, HALL_H - 0.8, HALL_Z_BACK - 0.9), VELVET_LO, VELVET_HI, "Velvet",
          bevel=0.05)
    return b.to_object("Curtains")


def build_screen_frame():
    """Cadre de l'ecran geant, origine au centre de la dalle, avant vers -Z."""
    b = L.MeshBuilder()
    lo, hi = (0.04, 0.04, 0.05), (0.14, 0.14, 0.17)
    b.box((8.4, 0.2, 0.15), (0, 2.35, 0.05), lo, hi, "Satin", bevel=0.03)
    b.box((8.4, 0.2, 0.15), (0, -2.35, 0.05), lo, hi, "Satin", bevel=0.03)
    for side in (-1, 1):
        b.box((0.2, 4.9, 0.15), (side * 4.1, 0, 0.05), lo, hi, "Satin", bevel=0.03)
        b.cylinder(0.012, 0.012, 2.8, (side * 3.5, 2.45 + 1.4, 0.08), (0.3, 0.3, 0.35), None, "Metal", segments=8,
                   bevel=0.0)
    b.box((8.1, 4.6, 0.04), (0, 0, 0.11), lo, None, "Matte", bevel=0.0)
    b.box((8.2, 0.025, 0.01), (0, -2.3, -0.03), (0.3, 0.9, 1.0), None, "EmitCyan", bevel=0.0)
    return b.to_object("ScreenFrame")


def build_letters():
    b = L.MeshBuilder()
    b.text("LARP IT", "ArchivoBlack-Regular.ttf", 1.4, 0.3, (0, 0, 0), (0.72, 0.0, 0.04), (1.0, 0.22, 0.16),
           "Letters", bevel=0.02)
    obj = b.to_object("LarpItLetters")
    dims = obj.dimensions
    print("[larp] LarpItLetters dimensions (Blender x, y, z) :", tuple(round(d, 3) for d in dims))
    return obj


def build_audience_seat():
    b = L.MeshBuilder()
    side_lo, side_hi = (0.12, 0.12, 0.15), (0.28, 0.28, 0.33)
    for side in (-1, 1):
        b.box((0.08, 0.62, 0.6), (side * 0.35, 0.31, 0.08), side_lo, side_hi, "Satin", bevel=0.02)
        b.box((0.11, 0.04, 0.58), (side * 0.35, 0.64, 0.06), WOOD_LO, WOOD_HI, "Satin", bevel=0.012)
    b.box((0.6, 0.12, 0.45), (0, 0.27, 0.1), side_lo, side_hi, "Satin", bevel=0.01)
    b.box((0.62, 0.12, 0.52), (0, 0.39, 0.06), (0.62, 0.03, 0.07), (0.92, 0.12, 0.15), "Velvet", bevel=0.04)
    b.box((0.62, 0.82, 0.12), (0, 0.86, 0.36), (0.62, 0.03, 0.07), (0.92, 0.12, 0.15), "Velvet", rot=(8, 0, 0),
          bevel=0.04)
    b.box((0.64, 0.84, 0.04), (0, 0.86, 0.44), side_lo, side_hi, "Satin", rot=(8, 0, 0), bevel=0.015)
    return b.to_object("AudienceSeat")


def main():
    L.reset_scene()
    build_hall()
    build_stage()
    build_curtains()
    build_screen_frame()
    build_letters()
    build_audience_seat()
    L.save_blend("ted_stage")
    L.export_roots()
    # Dans le .blend : la salle reste en place, cadre, lettres et fauteuil sont ranges a
    # leur emplacement de scene pour retoucher en contexte (l'export les ramene a l'origine).
    import bpy
    objs = bpy.data.objects
    objs["ScreenFrame"].location = L.g(0, 4.85, 5.2)
    objs["LarpItLetters"].location = L.g(2.8, STAGE_H, 3.8)
    objs["AudienceSeat"].location = L.g(0, 0, -5.2)
    L.save_blend("ted_stage")


main()
