"""Construit assets/models/blend/ted_stage.blend et exporte un .glb par objet racine :
ted_hall, stage, curtains, screen_frame, stage_rig, larp_it_letters, audience_seat,
seat_row_center, seat_row_center_front, seat_row_side (dans assets/models/).

Commande (depuis la racine du depot) :
  "C:/Program Files (x86)/Steam/steamapps/common/Blender/blender.exe" --background --factory-startup --python tools/blender/build_ted_stage.py
  (ajouter "-- LarpItLetters" pour n exporter que les lettres)

Toutes les cotes viennent de ted_layout.py (lu aussi pour placer les noeuds de
scenes/world/ted_stage.tscn). En resume, en coordonnees Godot :
  salle de 26 m de large, de z 9.3 (mur du fond de scene) a z -23 (fond de salle), 13 m de haut
  scene de 26 x 9 m, 1 m de haut, face avant en z 0 ; rond rouge de 4 m centre en (0, 1, 2.4)
  ecran de 16 x 7 m centre en (0, 7.3, 8.3) : ScreenFrame a son origine au centre de la dalle
  sol du public plat jusqu'a z -4, puis pente continue de 10 degres ; 13 rangs tous les 1.3 m
  TedHall, Stage, Curtains et StageRig sont modeles a leur place : origine en (0, 0, 0)
  sieges : origine au sol sous l'assise, avant vers la scene (-Z du modele, tourne dans la scene)
"""

import math
import os
import sys

import bmesh
from mathutils import Matrix, Vector

sys.path.append(os.path.dirname(os.path.abspath(__file__)))
import larp_lib as L  # noqa: E402
import ted_layout as T  # noqa: E402

FLOOR = (0.06, 0.058, 0.08)
CEILING = (0.02, 0.02, 0.03)
WALL_LO = (0.1, 0.085, 0.12)
WALL_HI = (0.035, 0.03, 0.05)
BLACK_LO = (0.035, 0.035, 0.045)
BLACK_HI = (0.11, 0.11, 0.13)
BOARD_LO = (0.04, 0.04, 0.05)
BOARD_HI = (0.19, 0.18, 0.19)
DRAPE_LO = (0.075, 0.065, 0.085)
DRAPE_HI = (0.02, 0.02, 0.03)
VELVET_LO = (0.3, 0.02, 0.04)
VELVET_HI = (0.58, 0.05, 0.08)
SHELL_LO = (0.1, 0.1, 0.13)
SHELL_HI = (0.26, 0.26, 0.31)
WOOD_LO = (0.4, 0.24, 0.14)
WOOD_HI = (0.62, 0.41, 0.26)
STEEL_LO = (0.16, 0.16, 0.19)
STEEL_HI = (0.34, 0.34, 0.39)
CARPET_LO = (0.5, 0.02, 0.05)
CARPET_HI = (0.8, 0.05, 0.09)
RUNNER = (0.36, 0.03, 0.05)
LENS = {
    "warm": ("EmitWarm", (1.0, 0.8, 0.5)),
    "white": ("EmitNeon", (1.0, 0.98, 0.92)),
    "red": ("EmitRed", (1.0, 0.1, 0.08)),
}


def quad(b, points, toward, bottom, top=None, mat="Matte"):
    """Face plane de sommets Godot `points`, visible depuis le point Godot `toward`."""
    bm = bmesh.new()
    face = bm.faces.new([bm.verts.new(L.g(*p)) for p in points])
    bm.normal_update()
    if face.normal.dot(L.g(*toward) - face.calc_center_median()) < 0.0:
        bmesh.ops.reverse_faces(bm, faces=[face])
    b.add(bm, Matrix.Identity(4), bottom, top, mat)


def on_slope(z0, z1, lift=0.0):
    """Centre (y, z) et longueur d'une bande posee sur le sol entre z0 et z1, relevee de `lift`."""
    y0, y1 = T.floor_y(z0), T.floor_y(z1)
    return (y0 + y1) / 2.0 + lift, (z0 + z1) / 2.0, math.hypot(z1 - z0, y1 - y0)


# ---------------------------------------------------------------------------
# Salle
# ---------------------------------------------------------------------------

def build_hall():
    root = L.empty("TedHall", None, (0, 0, 0), size=0.5)
    x = T.HALL_X
    rear_y = T.floor_y(T.HALL_Z_REAR)
    inside = (0.0, 6.0, -8.0)

    b = L.MeshBuilder()
    quad(b, [(-x, 0, T.HALL_Z_BACK), (x, 0, T.HALL_Z_BACK), (x, 0, T.SLOPE_Z0), (-x, 0, T.SLOPE_Z0)], inside, FLOOR)
    quad(b, [(-x, 0, T.SLOPE_Z0), (x, 0, T.SLOPE_Z0), (x, rear_y, T.HALL_Z_REAR), (-x, rear_y, T.HALL_Z_REAR)],
         inside, FLOOR)
    quad(b, [(-x, T.HALL_H, T.HALL_Z_BACK), (x, T.HALL_H, T.HALL_Z_BACK), (x, T.HALL_H, T.HALL_Z_REAR),
             (-x, T.HALL_H, T.HALL_Z_REAR)], inside, CEILING)
    b.to_object("FloorCeiling", root)

    # Tapis rouge des deux allees : sur la pente, puis a plat jusqu'au pied des escaliers
    b = L.MeshBuilder()
    for side in (-1, 1):
        cy, cz, length = on_slope(T.SLOPE_Z0, T.HALL_Z_REAR + 0.1, 0.008)
        b.box((1.2, 0.012, length), (side * T.AISLE_X, cy, cz), RUNNER, None, "Velvet",
              rot=(T.SLOPE_DEG, 0, 0), bevel=0.0)
        flat_z0 = -(T.STAIR_RUN - T.STAIR_TREAD)
        b.box((1.2, 0.012, flat_z0 - T.SLOPE_Z0), (side * T.AISLE_X, 0.008, (flat_z0 + T.SLOPE_Z0) / 2.0),
              RUNNER, None, "Velvet", bevel=0.0)
    b.to_object("AisleCarpets", root)

    depth = T.HALL_Z_BACK - T.HALL_Z_REAR
    zc = (T.HALL_Z_BACK + T.HALL_Z_REAR) / 2.0
    b = L.MeshBuilder()
    b.box((x * 2 + 0.4, T.HALL_H, 0.2), (0, T.HALL_H / 2, T.HALL_Z_BACK + 0.1), WALL_LO, WALL_HI, "Matte", bevel=0.0)
    b.box((x * 2 + 0.4, T.HALL_H, 0.2), (0, T.HALL_H / 2, T.HALL_Z_REAR - 0.1), WALL_LO, WALL_HI, "Matte", bevel=0.0)
    for side in (-1, 1):
        b.box((0.2, T.HALL_H, depth), (side * (x + 0.1), T.HALL_H / 2, zc), WALL_LO, WALL_HI, "Matte", bevel=0.0)
        # Panneaux acoustiques, qui montent avec la pente : bordeaux et anthracite alternes
        for i in range(9):
            z = -1.4 - 2.6 * i
            col = ((0.14, 0.02, 0.035), (0.27, 0.04, 0.06)) if i % 2 == 0 else ((0.06, 0.06, 0.08), (0.13, 0.13, 0.16))
            b.box((0.1, 3.6, 2.0), (side * (x - 0.05), T.floor_y(z) + 3.4, z), col[0], col[1], "Velvet", bevel=0.03)
    b.to_object("Walls", root)

    # Appliques basses entre les panneaux
    b = L.MeshBuilder()
    for side in (-1, 1):
        for i in range(8):
            z = -2.7 - 2.6 * i
            y = T.floor_y(z) + 2.2
            b.box((0.05, 0.3, 0.14), (side * (x - 0.025), y - 0.06, z), SHELL_LO, SHELL_HI, "Satin", bevel=0.01)
            b.box((0.06, 0.1, 0.1), (side * (x - 0.05), y + 0.1, z), (1.0, 0.8, 0.5), None, "EmitWarm", bevel=0.01)
    b.to_object("Sconces", root)

    # Mur du fond : deux portes en haut des allees, leur balise verte, et la regie
    b = L.MeshBuilder()
    for side in (-1, 1):
        b.box((1.7, 2.45, 0.08), (side * T.AISLE_X, rear_y + 1.2, T.HALL_Z_REAR + 0.04), SHELL_LO, SHELL_HI,
              "Satin", bevel=0.02)
        b.box((1.5, 2.3, 0.06), (side * T.AISLE_X, rear_y + 1.15, T.HALL_Z_REAR + 0.08), (0.2, 0.11, 0.07),
              (0.36, 0.2, 0.12), "Satin", bevel=0.02)
        b.box((0.6, 0.2, 0.06), (side * T.AISLE_X, rear_y + 2.75, T.HALL_Z_REAR + 0.05), (0.2, 1.0, 0.35), None,
              "EmitGreen", bevel=0.01)
    b.box((7.0, 1.9, 0.8), (0, rear_y + 4.4, T.HALL_Z_REAR + 0.4), SHELL_LO, SHELL_HI, "Satin", bevel=0.04)
    b.box((6.4, 1.0, 0.04), (0, rear_y + 4.55, T.HALL_Z_REAR + 0.81), (0.02, 0.04, 0.08), (0.07, 0.12, 0.2),
          "Glossy", bevel=0.0)
    for k, (mat, col) in enumerate((("EmitRed", (1, 0.1, 0.08)), ("EmitGreen", (0.2, 1, 0.35)),
                                    ("EmitCyan", (0.2, 0.85, 1.0)))):
        b.box((0.05, 0.05, 0.02), (2.6 + 0.16 * k, rear_y + 3.75, T.HALL_Z_REAR + 0.81), col, None, mat, bevel=0.0)
    b.to_object("RearWall", root)
    return root


# ---------------------------------------------------------------------------
# Scene, rond rouge, escaliers
# ---------------------------------------------------------------------------

def build_stage():
    b = L.MeshBuilder()
    b.box((T.STAGE_W, T.STAGE_H, T.STAGE_D), (0, T.STAGE_H / 2, T.STAGE_D / 2), BOARD_LO, BOARD_HI, "Satin",
          bevel=0.02)
    rise = T.STAGE_H / T.STAIR_RISERS
    for side in (-1, 1):
        sx = side * T.STAIR_X
        for i in range(1, T.STAIR_RISERS):
            run = (T.STAIR_RISERS - i) * T.STAIR_TREAD
            b.box((T.STAIR_W, rise, run), (sx, (i - 0.5) * rise, -run / 2), BLACK_LO, BOARD_HI, "Satin", bevel=0.012)
        # Limons : deux joues pleines qui ferment les cotes des marches
        for edge in (-1, 1):
            for i in range(1, T.STAIR_RISERS):
                run = (T.STAIR_RISERS - i) * T.STAIR_TREAD
                b.box((0.08, rise + 0.05, run + 0.04), (sx + edge * (T.STAIR_W / 2 + 0.04), (i - 0.5) * rise + 0.025,
                                                       -run / 2 - 0.02), SHELL_LO, SHELL_HI, "Satin", bevel=0.01)
    stage = b.to_object("Stage")

    # Lumieres : filet rouge sous le nez de scene, veilleuse chaude sur chaque nez de marche
    e = L.MeshBuilder()
    e.box((T.STAGE_W - 0.1, 0.035, 0.02), (0, T.STAGE_H - 0.1, -0.008), (1, 0.1, 0.08), None, "EmitRed", bevel=0.0)
    for side in (-1, 1):
        for i in range(1, T.STAIR_RISERS):
            run = (T.STAIR_RISERS - i) * T.STAIR_TREAD
            e.box((T.STAIR_W - 0.16, 0.014, 0.014), (side * T.STAIR_X, i * rise - 0.03, -run - 0.004),
                  (1.0, 0.8, 0.5), None, "EmitWarm", bevel=0.0)
    e.to_object("EdgeLights", stage)

    c = L.MeshBuilder()
    c.cylinder(T.CIRCLE_R, T.CIRCLE_R, 0.01, (0, 0.005, 0), CARPET_LO, CARPET_HI, "CarpetRed", segments=72,
               bevel=0.003)
    c.to_object("RedCircle", stage, (0, T.STAGE_H, T.CIRCLE_Z))
    return stage


def build_curtains():
    """Fond de scene et pendrillons en velours presque noir, plisses."""
    b = L.MeshBuilder()
    height = T.HALL_H - T.STAGE_H
    yc = T.STAGE_H + height / 2
    x = -T.HALL_X + 0.2
    while x <= T.HALL_X - 0.2 + 1e-6:
        b.cylinder(0.2, 0.2, height, (x, yc, T.BACKDROP_Z + 0.2), DRAPE_LO, DRAPE_HI, "Velvet", segments=10, bevel=0.0)
        x += 0.36
    for side in (-1, 1):
        z = 0.5
        while z <= T.BACKDROP_Z - 0.3:
            b.cylinder(0.2, 0.2, height, (side * (T.HALL_X - 0.25), yc, z), DRAPE_LO, DRAPE_HI, "Velvet",
                       segments=10, bevel=0.0)
            z += 0.36
    return b.to_object("Curtains")


def build_screen_frame():
    """Cadre de l'ecran geant, origine au centre de la dalle, avant vers -Z."""
    b = L.MeshBuilder()
    lo, hi = (0.03, 0.03, 0.04), (0.12, 0.12, 0.15)
    w, h = T.SCREEN_W, T.SCREEN_H
    bar = 0.25
    for sign in (-1, 1):
        b.box((w + 2 * bar, bar, 0.18), (0, sign * (h + bar) / 2, 0.06), lo, hi, "Satin", bevel=0.03)
        b.box((bar, h, 0.18), (sign * (w + bar) / 2, 0, 0.06), lo, hi, "Satin", bevel=0.03)
    b.box((w + 0.2, h + 0.2, 0.04), (0, 0, 0.13), lo, None, "Matte", bevel=0.0)
    # Suspentes jusqu'au plafond
    top = h / 2 + bar
    hang = T.HALL_H - T.SCREEN_POS[1] - top
    for sx in (-6.0, -2.0, 2.0, 6.0):
        b.cylinder(0.015, 0.015, hang, (sx, top + hang / 2, 0.08), (0.3, 0.3, 0.35), None, "Metal", segments=8,
                   bevel=0.0)
    b.box((w, 0.03, 0.012), (0, -h / 2 - bar - 0.02, -0.02), (1, 0.1, 0.08), None, "EmitRed", bevel=0.0)
    return b.to_object("ScreenFrame")


# Logo en volume, d'apres assets/ui/logo.svg (unites du SVG : majuscules de 138 de haut,
# ligne de base de LARP en y 178). LETTERS_WIDTH : largeur totale en metres.
LETTERS_WIDTH = 8.0
LOGO_FONT = "ArchivoBlack-Regular.ttf"
LOGO_RED = ((0.851, 0.102, 0.165), (1.0, 0.42, 0.42))  # #D91A2A en bas, #FF6B6B en haut
LOGO_NAVY = (0.118, 0.071, 0.314)  # #1E1250
LOGO_CHIP = ((0.067, 0.078, 0.106), (0.227, 0.255, 0.314))  # #11141B -> #3A4150
LOGO_GREEN = (0.251, 1.0, 0.349)  # #40FF59


def _text_size(text, cap):
    """Taille de police qui donne des majuscules de `cap` metres de haut."""
    bm = L.prim_text(text, LOGO_FONT, 1.0, 0.1)
    height = max(v.co.z for v in bm.verts)
    bm.free()
    return cap / height


def _outline_offset(text, size, grow):
    """Offset de courbe qui elargit chaque contour de `grow` metres (mesure, pas devinee)."""
    def width(off):
        bm = L.prim_text(text, LOGO_FONT, size, 0.1, offset=off)
        xs = [v.co.x for v in bm.verts]
        bm.free()
        return max(xs) - min(xs)
    per_unit = (width(0.05) - width(0.0)) / 2.0 / 0.05
    return grow / per_unit


def build_letters():
    s = LETTERS_WIDTH / (905.0 - 30.0)  # metres par unite du logo (du L au bord droit du cartouche)

    def at(u, v, z):
        """Point du logo (u vers la droite, v vers le haut depuis la base de LARP) vers Godot.
        Lu depuis -Z : la droite du lecteur est -X. Origine : centre en bas de l'ombre."""
        return (-(u - 467.5) * s, (v + 27.0) * s, z)

    def turn(u, v):
        """Rotation de 5 degres du cartouche (sens direct) autour de son centre (766, 69)."""
        a = math.radians(5.0)
        du, dv = u - 766.0, v - 69.0
        return 766.0 + du * math.cos(a) - dv * math.sin(a), 69.0 + du * math.sin(a) + dv * math.cos(a)

    b = L.MeshBuilder()
    # LARP : ombre bleu nuit (contour decale de 14 vers le bas), contour blanc de 13, face rouge.
    size = _text_size("LARP", 138.0 * s)
    off = _outline_offset("LARP", size, 13.0 * s)
    b.text("LARP", LOGO_FONT, size, 0.3, at(328.0, -27.0, 0.0), LOGO_NAVY, None, "Matte", offset=off)
    b.text("LARP", LOGO_FONT, size, 0.3, at(328.0, -13.0, -0.1), (1, 1, 1), None, "LettersWhite", offset=off)
    b.text("LARP", LOGO_FONT, size, 0.3, at(328.0, 0.0, -0.2), LOGO_RED[0], LOGO_RED[1], "Letters", bevel=0.01)
    # Cartouche IT_ : ombre, bord blanc de 6, plaque sombre, lettres vertes lumineuses.
    rot = (0.0, 0.0, -5.0)
    plate = (262.0 * s, 156.0 * s)
    border = (274.0 * s, 168.0 * s)
    b.slab((border[0], border[1], 0.2), 36.0 * s, at(*turn(766.0, 57.0), 0.05), LOGO_NAVY, None, "Matte", rot)
    b.slab((border[0], border[1], 0.2), 36.0 * s, at(*turn(766.0, 69.0), -0.05), (1, 1, 1), None, "LettersWhite",
           rot)
    b.slab((plate[0], plate[1], 0.2), 30.0 * s, at(*turn(766.0, 69.0), -0.1), LOGO_CHIP[0], LOGO_CHIP[1],
           "Glossy", rot)
    it_size = _text_size("IT", 138.0 * 0.78 * s)
    b.text("IT", LOGO_FONT, it_size, 0.08, at(*turn(737.0, 15.0), -0.24), LOGO_GREEN, None, "EmitGreen", rot)
    b.box((46.0 * s, 12.0 * s, 0.08), at(*turn(849.0, 21.0), -0.24), LOGO_GREEN, None, "EmitGreen", rot,
          bevel=0.005)
    obj = b.to_object("LarpItLetters")
    print("[larp] LarpItLetters dimensions (Blender x, y, z) :", tuple(round(d, 3) for d in obj.dimensions))
    return obj


# ---------------------------------------------------------------------------
# Ponts de projecteurs
# ---------------------------------------------------------------------------

def aim(pos, target):
    """Direction unitaire et rotation Godot (rx, ry) qui couche un cylindre (axe +Y) vers la cible."""
    d = (Vector(target) - Vector(pos)).normalized()
    return d, (math.degrees(math.acos(max(-1.0, min(1.0, d.y)))), math.degrees(math.atan2(d.x, d.z)), 0.0)


def add_truss(b, z, half_x):
    y = T.TRUSS_Y
    for dy in (-0.2, 0.2):
        for dz in (-0.2, 0.2):
            b.box((half_x * 2, 0.05, 0.05), (0, y + dy, z + dz), STEEL_LO, STEEL_HI, "Metal", bevel=0.0)
    count = int(round(half_x * 2 / 1.5))
    step = half_x * 2 / count
    diagonal = math.degrees(math.atan2(0.4, step))
    for i in range(count + 1):
        x = -half_x + step * i
        for dz in (-0.2, 0.2):
            b.box((0.035, 0.4, 0.035), (x, y, z + dz), STEEL_LO, STEEL_HI, "Metal", bevel=0.0)
        for dy in (-0.2, 0.2):
            b.box((0.035, 0.035, 0.4), (x, y + dy, z), STEEL_LO, STEEL_HI, "Metal", bevel=0.0)
        if i < count:
            turn = diagonal if i % 2 == 0 else -diagonal
            for dz in (-0.2, 0.2):
                b.box((math.hypot(step, 0.4), 0.03, 0.03), (x + step / 2, y, z + dz), STEEL_LO, STEEL_HI, "Metal",
                      rot=(0, 0, turn), bevel=0.0)
    hang = T.HALL_H - (y + 0.2)
    for k in range(5):
        hx = -half_x + 0.75 + (half_x * 2 - 1.5) * k / 4.0
        b.cylinder(0.015, 0.015, hang, (hx, y + 0.2 + hang / 2, z), (0.3, 0.3, 0.35), None, "Metal", segments=8,
                   bevel=0.0)


def add_can(b, lenses, pos, target, kind, size=1.0, hang_to=None):
    d, rot = aim(pos, target)
    b.cylinder(0.17 * size, 0.12 * size, 0.44 * size, pos, (0.03, 0.03, 0.04), (0.14, 0.14, 0.17), "Satin", rot=rot,
               segments=14, bevel=0.01)
    b.ring(0.19 * size, 0.165 * size, 0.06 * size, tuple(Vector(pos) + d * 0.2 * size), (0.03, 0.03, 0.04), None,
           "Satin", rot=rot, segments=14)
    mat, color = LENS[kind]
    lenses.cylinder(0.15 * size, 0.15 * size, 0.02, tuple(Vector(pos) + d * 0.225 * size), color, None, mat, rot=rot,
                    segments=14, bevel=0.0)
    if hang_to is not None:
        b.box((0.035, hang_to - pos[1], 0.035), (pos[0], (hang_to + pos[1]) / 2, pos[2]), STEEL_LO, STEEL_HI,
              "Metal", bevel=0.0)
        b.box((0.4 * size, 0.03, 0.05), (pos[0], pos[1] + 0.21 * size, pos[2]), STEEL_LO, STEEL_HI, "Metal",
              bevel=0.0)


def build_stage_rig():
    """Pont de face, pont de contre et leurs projecteurs, plus les projecteurs poses au sol
    de la scene. Un projecteur par SpotLight3D de ted_stage.tscn (memes positions)."""
    root = L.empty("StageRig", None, (0, 0, 0), size=0.5)
    b = L.MeshBuilder()
    lenses = L.MeshBuilder()
    add_truss(b, T.TRUSS_FRONT_Z, T.TRUSS_FRONT_X)
    add_truss(b, T.TRUSS_BACK_Z, T.TRUSS_BACK_X)
    for (_name, pos, target, kind) in T.FIXTURES:
        add_can(b, lenses, pos, target, kind, 1.0, T.TRUSS_Y - 0.2)
    for (_name, pos, target) in T.UPLIGHTS:
        add_can(b, lenses, pos, target, "red", 0.75)
        b.box((0.3, 0.05, 0.3), (pos[0], T.STAGE_H + 0.025, pos[2]), (0.03, 0.03, 0.04), (0.1, 0.1, 0.12), "Satin",
              bevel=0.01)
    b.to_object("Trusses", root)
    lenses.to_object("Lenses", root)
    return root


# ---------------------------------------------------------------------------
# Sieges
# ---------------------------------------------------------------------------

def add_seat(b, x):
    """Une place : assise et dossier en velours rouge, coque sombre. 0.6 m de profondeur."""
    b.box((0.6, 0.12, 0.42), (x, 0.27, 0.07), SHELL_LO, SHELL_HI, "Satin", bevel=0.0)
    b.box((0.62, 0.12, 0.48), (x, 0.39, 0.04), VELVET_LO, VELVET_HI, "Velvet", bevel=0.04)
    b.box((0.62, 0.84, 0.1), (x, 0.84, 0.27), VELVET_LO, VELVET_HI, "Velvet", rot=(5, 0, 0), bevel=0.04)
    b.box((0.64, 0.86, 0.03), (x, 0.84, 0.325), SHELL_LO, SHELL_HI, "Satin", rot=(5, 0, 0), bevel=0.012)


def add_standard(b, x, lights=None, light_side=0):
    """Montant entre deux places, avec son accoudoir. light_side : cote (-1 ou 1) de la
    veilleuse d'allee, sur les montants de bout de rangee."""
    b.box((0.08, 0.62, 0.56), (x, 0.31, 0.08), SHELL_LO, SHELL_HI, "Satin", bevel=0.02)
    b.box((0.11, 0.04, 0.5), (x, 0.64, 0.06), WOOD_LO, WOOD_HI, "Satin", bevel=0.012)
    if lights is not None and light_side != 0:
        lights.box((0.016, 0.05, 0.16), (x + light_side * 0.044, 0.2, 0.02), (1.0, 0.8, 0.5), None, "EmitWarm",
                   bevel=0.0)


def build_audience_seat():
    """Siege d'un joueur (scenes/world/audience_seat.tscn) : une place et ses deux montants."""
    b = L.MeshBuilder()
    add_seat(b, 0.0)
    for side in (-1, 1):
        add_standard(b, side * T.SEAT_PITCH / 2)
    return b.to_object("AudienceSeat")


def build_seat_row(name, seats, skip=()):
    """Rangee de `seats` places, origine au centre. `skip` : indices des places laissees
    libres (celles des joueurs) ; les montants qui les bordent sont fournis par leurs sieges."""
    b = L.MeshBuilder()
    lights = L.MeshBuilder()
    for i in range(seats):
        if i not in skip:
            add_seat(b, (i - (seats - 1) / 2.0) * T.SEAT_PITCH)
    for j in range(seats + 1):
        left_free = j == 0 or (j - 1) in skip
        right_free = j == seats or j in skip
        if (j - 1) in skip or j in skip:
            continue
        side = -1 if left_free else (1 if right_free else 0)
        add_standard(b, (j - seats / 2.0) * T.SEAT_PITCH, lights, side)
    root = b.to_object(name)
    lights.to_object("AisleLights", root)
    return root


def main():
    L.reset_scene()
    build_hall()
    build_stage()
    build_curtains()
    build_stage_rig()
    build_screen_frame()
    build_letters()
    build_audience_seat()
    first = (T.CENTER_SEATS - T.PLAYER_SEATS) // 2
    build_seat_row("SeatRowCenter", T.CENTER_SEATS)
    build_seat_row("SeatRowCenterFront", T.CENTER_SEATS, tuple(range(first, first + T.PLAYER_SEATS)))
    build_seat_row("SeatRowSide", T.SIDE_SEATS)
    L.save_blend("ted_stage")
    # Apres "--" : noms des racines a exporter (toutes sinon), ex. -- LarpItLetters
    L.export_roots(sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else None)
    # Dans le .blend : la salle reste en place ; cadre, lettres et sieges sont ranges a leur
    # emplacement de scene pour retoucher en contexte (l'export les ramene a l'origine).
    import bpy
    objs = bpy.data.objects
    objs["ScreenFrame"].matrix_world = L.gxform(T.SCREEN_POS)
    objs["LarpItLetters"].matrix_world = L.gxform(T.LETTERS_POS, (0, T.LETTERS_YAW, 0))
    objs["SeatRowCenterFront"].matrix_world = L.gxform((0, T.row_y(0), T.row_z(0)), (0, 180, 0))
    objs["AudienceSeat"].matrix_world = L.gxform((T.player_seat_x(0), T.row_y(0), T.row_z(0)), (0, 180, 0))
    objs["SeatRowSide"].matrix_world = L.gxform((-T.SIDE_X, T.row_y(0), T.row_z(0)), (0, 180, 0))
    objs["SeatRowCenter"].matrix_world = L.gxform((0, T.row_y(2), T.row_z(2)), (0, 180, 0))
    L.save_blend("ted_stage")


main()
