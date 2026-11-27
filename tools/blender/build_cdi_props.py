"""Construit assets/models/blend/cdi_props.blend et exporte un .glb par objet racine :
cdi_room_shell, bookshelf, bookshelf_b, wall_clock, librarian_desk, globe, plant,
printer, magazine_rack, trash_bin (dans assets/models/).

Commande (depuis la racine du depot) :
  "C:/Program Files (x86)/Steam/steamapps/common/Blender/blender.exe" --background --factory-startup --python tools/blender/build_cdi_props.py

Les objets "Poster_*" et "Sign_*" sont des supports vierges : scenes/world/cdi_room.tscn
pose un Label3D devant chacun (le texte reste editable dans Godot). Leur avant (-Z Godot)
regarde la salle. CdiRoomShell : interieur de x -7 a 7, z -5.5 a 5.5, plafond a 3.2 m.
"""

import math
import os
import random
import sys

import bpy

sys.path.append(os.path.dirname(os.path.abspath(__file__)))
import larp_lib as L  # noqa: E402

ROOM_X = 7.0
ROOM_Z = 5.5
ROOM_H = 3.2
WINDOWS_Z = (-3.5, 0.0, 3.5)

WOOD_LO = (0.62, 0.38, 0.22)
WOOD_HI = (0.88, 0.6, 0.38)
WOOD_LIGHT_LO = (0.86, 0.6, 0.36)
WOOD_LIGHT_HI = (1.0, 0.8, 0.52)
WHITE_LO = (0.82, 0.84, 0.86)
WHITE_HI = (1.0, 1.0, 1.0)
METAL_LO = (0.45, 0.47, 0.52)
METAL_HI = (0.82, 0.84, 0.9)
ALU_LO = (0.56, 0.58, 0.63)
ALU_HI = (0.86, 0.87, 0.91)
DARK = (0.08, 0.08, 0.1)

BOOK_COLORS = [
    (0.95, 0.2, 0.2), (0.15, 0.45, 0.95), (1.0, 0.8, 0.1), (0.15, 0.75, 0.35), (0.95, 0.45, 0.1),
    (0.6, 0.25, 0.85), (0.1, 0.75, 0.8), (0.95, 0.4, 0.65), (0.9, 0.9, 0.85), (0.2, 0.2, 0.3),
]

# (id, position du centre sur le mur, rotation Y, taille, couleur du papier)
POSTERS = [
    ("Silence", (0.0, 2.3, -ROOM_Z), 180, (2.6, 0.8), (1.0, 0.9, 0.3)),
    ("Manger", (-1.55, 1.4, -ROOM_Z), 180, (0.8, 0.62), (1.0, 0.62, 0.78)),
    ("Lire", (1.55, 1.4, -ROOM_Z), 180, (0.8, 0.62), (0.55, 0.9, 1.0)),
    ("Wiki", (-ROOM_X, 2.55, -2.35), -90, (1.6, 0.6), (1.0, 1.0, 0.97)),
    ("Msn", (-ROOM_X, 2.55, 0.15), -90, (1.4, 0.6), (0.65, 1.0, 0.55)),
    ("Ferme", (-2.4, 1.7, ROOM_Z), 0, (1.0, 0.7), (1.0, 0.7, 0.35)),
    ("Kevin", (1.7, 1.7, ROOM_Z), 0, (0.9, 0.62), (1.0, 1.0, 0.97)),
    ("Imprimer", (6.2, 1.75, ROOM_Z), 0, (0.9, 0.5), (1.0, 0.9, 0.3)),
    ("Echecs", (ROOM_X, 1.8, -1.75), 90, (0.7, 0.9), (0.65, 1.0, 0.55)),
    ("Savoir", (ROOM_X, 1.8, 1.75), 90, (0.7, 0.9), (1.0, 0.62, 0.78)),
]


def build_shell():
    root = L.empty("CdiRoomShell", None, (0, 0, 0), size=0.5)

    # Sol en lino a damier, plafond en dalles
    b = L.MeshBuilder()
    cx, cz = 28, 22
    c1, c2 = (0.72, 0.8, 0.78), (0.56, 0.66, 0.68)
    b.add(L.prim_grid(ROOM_X * 2, ROOM_Z * 2, cx, cz), L.gxform(), c1, mat="Glossy",
          face_colors=lambda f: c1 if ((f.index % cx) + (f.index // cx)) % 2 == 0 else c2)
    b.to_object("Floor", root)

    b = L.MeshBuilder()
    t1, t2 = (0.95, 0.95, 0.93), (0.88, 0.88, 0.87)
    cx2, cz2 = 23, 18
    b.add(L.prim_grid(ROOM_X * 2, ROOM_Z * 2, cx2, cz2), L.gxform((0, ROOM_H, 0), (180, 0, 0)), t1, mat="Matte",
          face_colors=lambda f: t1 if ((f.index % cx2) + (f.index // cx2)) % 2 == 0 else t2)
    b.to_object("Ceiling", root)

    # Murs : peinture pastel, soubassement bleu-vert, cimaise bois, plinthe
    b = L.MeshBuilder()
    paint_lo, paint_hi = (0.96, 0.8, 0.5), (1.0, 0.94, 0.76)
    band_lo, band_hi = (0.3, 0.58, 0.68), (0.45, 0.72, 0.8)
    walls = [
        ((ROOM_X * 2 + 0.4, ROOM_H + 0.1, 0.2), (0, ROOM_H / 2, -ROOM_Z - 0.1), "z", -1),
        ((ROOM_X * 2 + 0.4, ROOM_H + 0.1, 0.2), (0, ROOM_H / 2, ROOM_Z + 0.1), "z", 1),
        ((0.2, ROOM_H + 0.1, ROOM_Z * 2), (-ROOM_X - 0.1, ROOM_H / 2, 0), "x", -1),
        ((0.2, ROOM_H + 0.1, ROOM_Z * 2), (ROOM_X + 0.1, ROOM_H / 2, 0), "x", 1),
    ]
    for size, pos, axis, sign in walls:
        b.box(size, pos, paint_lo, paint_hi, "Matte", bevel=0.0)
        if axis == "z":
            length = ROOM_X * 2
            z = sign * (ROOM_Z - 0.01)
            b.box((length, 1.0, 0.02), (0, 0.5, z), band_lo, band_hi, "Satin", bevel=0.0)
            b.box((length, 0.05, 0.04), (0, 1.0, sign * (ROOM_Z - 0.02)), WOOD_LO, WOOD_HI, "Satin", bevel=0.01)
            b.box((length, 0.1, 0.03), (0, 0.05, sign * (ROOM_Z - 0.02)), (0.15, 0.25, 0.35), None, "Satin",
                  bevel=0.0)
        else:
            length = ROOM_Z * 2
            x = sign * (ROOM_X - 0.01)
            b.box((0.02, 1.0, length), (x, 0.5, 0), band_lo, band_hi, "Satin", bevel=0.0)
            b.box((0.04, 0.05, length), (sign * (ROOM_X - 0.02), 1.0, 0), WOOD_LO, WOOD_HI, "Satin", bevel=0.01)
            b.box((0.03, 0.1, length), (sign * (ROOM_X - 0.02), 0.05, 0), (0.15, 0.25, 0.35), None, "Satin",
                  bevel=0.0)
    b.to_object("Walls", root)

    # Fenetres (mur de droite) : ciel emissif, chassis blanc, appui, radiateur
    b = L.MeshBuilder()
    sky = L.MeshBuilder()
    for z in WINDOWS_Z:
        x = ROOM_X - 0.015
        sky.box((0.02, 1.4, 1.8), (x, 1.85, z), (0.95, 0.97, 1.0), (0.5, 0.75, 1.0), "EmitSky", bevel=0.0)
        # Collines vertes au bas de la vue : la fenetre ne donne pas sur du vide
        sky.box((0.022, 0.3, 1.8), (x - 0.002, 1.3, z), (0.35, 0.7, 0.3), (0.55, 0.85, 0.4), "Matte", bevel=0.0)
        for dy in (-0.74, 0.74):
            b.box((0.1, 0.08, 1.96), (ROOM_X - 0.04, 1.85 + dy, z), WHITE_LO, WHITE_HI, "Satin", bevel=0.01)
        for dz in (-0.94, 0.94):
            b.box((0.1, 1.56, 0.08), (ROOM_X - 0.04, 1.85, z + dz), WHITE_LO, WHITE_HI, "Satin", bevel=0.01)
        b.box((0.06, 1.4, 0.05), (ROOM_X - 0.04, 1.85, z), WHITE_LO, WHITE_HI, "Satin", bevel=0.008)
        b.box((0.06, 0.05, 1.8), (ROOM_X - 0.04, 2.25, z), WHITE_LO, WHITE_HI, "Satin", bevel=0.008)
        b.box((0.26, 0.04, 2.1), (ROOM_X - 0.12, 1.07, z), WHITE_LO, WHITE_HI, "Satin", bevel=0.01)
        b.box((0.08, 0.5, 1.3), (ROOM_X - 0.1, 0.55, z), WHITE_LO, WHITE_HI, "Satin", bevel=0.015)
        for k in range(9):
            b.box((0.12, 0.46, 0.04), (ROOM_X - 0.1, 0.55, z - 0.6 + 0.15 * k), WHITE_LO, WHITE_HI, "Satin",
                  bevel=0.012)
        b.cylinder(0.02, 0.02, 0.3, (ROOM_X - 0.1, 0.15, z + 0.7), METAL_LO, METAL_HI, "Metal", segments=10)
    b.to_object("Windows", root)
    sky.to_object("WindowSky", root)

    # Porte (mur avant)
    b = L.MeshBuilder()
    dx, dz = -5.0, ROOM_Z
    b.box((0.95, 2.05, 0.05), (dx, 1.025, dz - 0.03), (0.7, 0.42, 0.25), (0.88, 0.58, 0.36), "Satin", bevel=0.01)
    b.box((0.42, 0.6, 0.012), (dx, 1.55, dz - 0.058), (0.55, 0.75, 0.9), (0.75, 0.88, 1.0), "Glossy", bevel=0.0)
    for side in (-1, 1):
        b.box((0.08, 2.12, 0.07), (dx + 0.515 * side, 1.06, dz - 0.03), WHITE_LO, WHITE_HI, "Satin", bevel=0.01)
    b.box((1.11, 0.08, 0.07), (dx, 2.12, dz - 0.03), WHITE_LO, WHITE_HI, "Satin", bevel=0.01)
    b.box((0.13, 0.025, 0.03), (dx + 0.33, 1.0, dz - 0.075), METAL_LO, METAL_HI, "Metal", bevel=0.008)
    b.cylinder(0.035, 0.035, 0.02, (dx + 0.39, 1.0, dz - 0.062), METAL_LO, METAL_HI, "Metal", rot=(90, 0, 0),
               segments=12)
    b.to_object("Door", root)
    b = L.MeshBuilder()
    b.box((0.42, 0.16, 0.08), (0, 0, 0.04), (0.1, 0.7, 0.25), None, "EmitGreen", bevel=0.01)
    b.to_object("Sign_Sortie", root, (dx, 2.36, dz - 0.04), (0, 0, 0))

    # Neons de plafond
    b = L.MeshBuilder()
    for x in (-3.5, 0.0, 3.5):
        for z in (-2.5, 2.5):
            b.box((1.3, 0.05, 0.36), (x, ROOM_H - 0.025, z), WHITE_LO, WHITE_HI, "Satin", bevel=0.01)
            for dz2 in (-0.08, 0.08):
                b.cylinder(0.025, 0.025, 1.2, (x, ROOM_H - 0.07, z + dz2), (1, 1, 1), None, "EmitNeon",
                           rot=(0, 0, 90), segments=10, bevel=0.0)
    b.to_object("CeilingLights", root)

    # Supports d'affiches
    for pid, pos, rot_y, size, paper in POSTERS:
        b = L.MeshBuilder()
        w, h = size
        b.box((w, h, 0.006), (0, 0, -0.003), paper, None, "Matte", bevel=0.0)
        for px in (-1, 1):
            for py in (-1, 1):
                b.cylinder(0.012, 0.012, 0.01, (px * (w / 2 - 0.035), py * (h / 2 - 0.035), -0.008),
                           (0.9, 0.15, 0.15), None, "Glossy", rot=(90, 0, 0), segments=8)
        b.to_object("Poster_" + pid, root, pos, (0, rot_y, 0))
    return root


def build_bookshelf(name, seed):
    rng = random.Random(seed)
    root = L.MeshBuilder()
    for side in (-1, 1):
        root.box((0.03, 2.0, 0.35), (0.585 * side, 1.0, 0), WOOD_LO, WOOD_HI, "Satin", bevel=0.006)
    root.box((1.2, 0.03, 0.35), (0, 1.985, 0), WOOD_LO, WOOD_HI, "Satin", bevel=0.006)
    root.box((1.14, 1.97, 0.02), (0, 0.985, 0.165), (0.5, 0.3, 0.18), WOOD_LO, "Satin", bevel=0.0)
    root.box((1.14, 0.08, 0.02), (0, 0.04, -0.165), (0.5, 0.3, 0.18), None, "Satin", bevel=0.004)
    levels = (0.08, 0.52, 0.96, 1.40)
    for y in levels:
        root.box((1.14, 0.03, 0.33), (0, y, 0), WOOD_LO, WOOD_HI, "Satin", bevel=0.005)
    books = L.MeshBuilder()
    for y in levels:
        x = -0.56
        while x < 0.52:
            if rng.random() < 0.08:
                x += rng.uniform(0.05, 0.14)
                continue
            w = rng.uniform(0.03, 0.07)
            if x + w > 0.56:
                break
            h = rng.uniform(0.2, 0.34)
            d = rng.uniform(0.21, 0.27)
            col = rng.choice(BOOK_COLORS)
            lo = tuple(c * 0.65 for c in col)
            books.box((w, h, d), (x + w / 2, y + 0.015 + h / 2, -0.16 + d / 2), lo, col, "Satin", bevel=0.004)
            # Bande de titre claire sur le dos d'un livre sur trois
            if rng.random() < 0.35:
                books.box((w * 0.8, 0.03, 0.004), (x + w / 2, y + 0.015 + h * 0.7, -0.161), (1, 0.95, 0.8), None,
                          "Matte", bevel=0.0)
            x += w + 0.002
        # Un livre penche en bout de rayon
        if rng.random() < 0.6 and x < 0.48:
            h = rng.uniform(0.22, 0.3)
            col = rng.choice(BOOK_COLORS)
            books.box((0.04, h, 0.24), (x + 0.07, y + 0.015 + h / 2 * 0.97, -0.04), tuple(c * 0.65 for c in col),
                      col, "Satin", rot=(0, 0, -14), bevel=0.004)
    shelf = root.to_object(name)
    books.to_object(name + "Books", shelf)
    return shelf


def build_clock():
    b = L.MeshBuilder()
    b.ring(0.24, 0.2, 0.07, (0, 0, -0.035), (0.85, 0.1, 0.12), (1.0, 0.3, 0.25), "Glossy", rot=(90, 0, 0),
           segments=32)
    b.cylinder(0.205, 0.205, 0.03, (0, 0, -0.02), (0.98, 0.98, 0.95), None, "Matte", rot=(90, 0, 0), segments=32,
               bevel=0.0)
    for k in range(12):
        a = math.radians(30 * k)
        major = k % 3 == 0
        r = 0.165
        b.box((0.016, 0.045 if major else 0.022, 0.006), (math.sin(a) * r, math.cos(a) * r, -0.037), DARK, None,
              "Matte", rot=(0, 0, -30 * k), bevel=0.0)
    b.sphere((0.016, 0.016, 0.01), (0, 0, -0.055), DARK, None, "Glossy", segments=10, rings=5)
    clock = b.to_object("WallClock")
    # 16h25 : bientot la sonnerie. Rotation +Z = sens horaire vu depuis l'avant.
    for name, angle, length, width, z, col in (("HourHand", 132.5, 0.11, 0.022, -0.042, DARK),
                                               ("MinuteHand", 150.0, 0.16, 0.014, -0.046, DARK),
                                               ("SecondHand", 60.0, 0.17, 0.005, -0.05, (0.9, 0.1, 0.1))):
        h = L.MeshBuilder()
        h.box((width, length, 0.004), (0, length / 2 - 0.02, 0), col, None, "Matte", bevel=0.0)
        h.to_object(name, clock, (0, 0, z), (0, 0, angle))
    return clock


def build_office_chair(b, pos):
    x, y, z = pos
    b.box((0.48, 0.08, 0.46), (x, 0.48, z), (0.1, 0.15, 0.4), (0.2, 0.3, 0.65), "Matte", bevel=0.03)
    b.box((0.44, 0.5, 0.06), (x, 0.86, z + 0.24), (0.1, 0.15, 0.4), (0.2, 0.3, 0.65), "Matte", rot=(6, 0, 0),
          bevel=0.025)
    b.cylinder(0.025, 0.025, 0.36, (x, 0.27, z), METAL_LO, METAL_HI, "Metal", segments=12)
    for k in range(5):
        a = math.radians(72 * k)
        b.box((0.05, 0.03, 0.3), (x + math.sin(a) * 0.15, 0.07, z - math.cos(a) * 0.15), DARK, (0.25, 0.25, 0.3),
              "Satin", rot=(0, -72 * k, 0), bevel=0.01)
        b.sphere((0.03, 0.03, 0.03), (x + math.sin(a) * 0.29, 0.03, z - math.cos(a) * 0.29), DARK, None, "Satin",
                 segments=10, rings=5)


def build_librarian_desk():
    b = L.MeshBuilder()
    b.box((2.0, 1.05, 0.05), (0, 0.525, -0.3), WOOD_LO, WOOD_HI, "Satin", bevel=0.012)
    for side in (-1, 1):
        b.box((0.05, 1.05, 0.9), (1.0 * side, 0.525, 0.12), WOOD_LO, WOOD_HI, "Satin", bevel=0.012)
    b.box((2.12, 0.04, 0.42), (0, 1.07, -0.18), WOOD_LIGHT_LO, WOOD_LIGHT_HI, "Satin", bevel=0.012)
    b.box((1.95, 0.04, 0.62), (0, 0.73, 0.22), WOOD_LIGHT_LO, WOOD_LIGHT_HI, "Satin", bevel=0.01)
    # Ecran plat tout-en-un tourne vers la documentaliste, clavier fin
    b.box((0.2, 0.012, 0.14), (0.5, 0.756, 0.16), ALU_LO, ALU_HI, "Metal", bevel=0.005)
    b.box((0.05, 0.14, 0.016), (0.5, 0.82, 0.14), ALU_LO, ALU_HI, "Metal", bevel=0.004)
    b.slab((0.5, 0.31, 0.02), 0.018, (0.5, 0.99, 0.16), ALU_LO, ALU_HI, "Metal", bevel=0.004)
    b.slab((0.49, 0.3, 0.002), 0.015, (0.5, 0.99, 0.171), (0.015, 0.015, 0.02), None, "Glossy")
    b.box((0.466, 0.276, 0.001), (0.5, 0.99, 0.1725), (0.3, 0.14, 0.52), (0.75, 0.25, 0.65), "Glossy", bevel=0.0)
    b.slab((0.36, 0.012, 0.12), 0.01, (0.5, 0.756, 0.45), ALU_LO, ALU_HI, "Metal", bevel=0.003, flat=True)
    for row in range(4):
        b.box((0.33, 0.003, 0.02), (0.5, 0.7635, 0.411 + 0.026 * row), DARK, (0.16, 0.16, 0.2), "Satin", bevel=0.0)
    # Plante, pile de livres, sonnette, tampon
    b.cylinder(0.09, 0.07, 0.14, (-0.8, 1.16, -0.18), (0.72, 0.32, 0.18), (0.9, 0.5, 0.3), "Satin", segments=16)
    for (lx, ly, lz, r) in ((-0.8, 1.33, -0.18, 0.13), (-0.9, 1.42, -0.12, 0.09), (-0.7, 1.4, -0.24, 0.1)):
        b.sphere((r, r, r), (lx, ly, lz), (0.1, 0.45, 0.15), (0.35, 0.8, 0.3), "Satin", segments=14, rings=7)
    for k, col in enumerate(((0.95, 0.2, 0.2), (0.15, 0.45, 0.95), (1.0, 0.8, 0.1))):
        b.box((0.24 - 0.02 * k, 0.05, 0.17), (0.55, 1.115 + 0.05 * k, -0.2), tuple(c * 0.65 for c in col), col,
              "Satin", rot=(0, 8 * k - 6, 0), bevel=0.005)
    b.cylinder(0.04, 0.045, 0.012, (-0.35, 1.096, -0.24), DARK, None, "Satin", segments=16)
    b.sphere((0.04, 0.035, 0.04), (-0.35, 1.102, -0.24), (0.85, 0.6, 0.1), (1.0, 0.85, 0.3), "Metal",
             hemisphere=True, segments=16, rings=8)
    b.cylinder(0.025, 0.03, 0.05, (0.0, 1.115, -0.15), (0.2, 0.2, 0.25), None, "Satin", segments=12)
    build_office_chair(b, (0, 0, 0.85))
    # Boite de retour des livres
    b.box((0.5, 0.5, 0.4), (-1.45, 0.25, -0.5), (0.1, 0.3, 0.75), (0.25, 0.5, 0.95), "Satin", bevel=0.02)
    b.box((0.3, 0.03, 0.01), (-1.45, 0.42, -0.701), DARK, None, "Matte", bevel=0.0)
    desk = b.to_object("LibrarianDesk")
    s = L.MeshBuilder()
    s.box((0.95, 0.2, 0.012), (0, 0, -0.006), (0.95, 0.95, 0.92), None, "Matte", bevel=0.003)
    s.to_object("Sign_Documentaliste", desk, (0, 0.8, -0.326))
    s = L.MeshBuilder()
    s.box((0.36, 0.12, 0.004), (0, 0, -0.002), (1.0, 1.0, 0.97), None, "Matte", bevel=0.0)
    s.to_object("Sign_Retour", desk, (-1.45, 0.28, -0.702))
    return desk


def build_globe():
    b = L.MeshBuilder()
    b.box((0.7, 0.8, 0.45), (0, 0.4, 0), WOOD_LO, WOOD_HI, "Satin", bevel=0.015)
    b.box((0.6, 0.3, 0.01), (0, 0.45, -0.226), (0.5, 0.3, 0.18), WOOD_LO, "Satin", bevel=0.003)
    b.cylinder(0.08, 0.11, 0.03, (0, 0.815, 0), DARK, (0.3, 0.3, 0.35), "Satin", segments=20)
    b.cylinder(0.012, 0.012, 0.22, (0, 0.93, 0), (0.85, 0.6, 0.1), (1.0, 0.85, 0.3), "Metal", segments=8)
    b.torus(0.225, 0.01, (0, 1.25, 0), (0.85, 0.6, 0.1), (1.0, 0.85, 0.3), "Metal", rot=(90, 0, 20), segments=32,
            sides=6)
    b.sphere((0.2, 0.2, 0.2), (0, 1.25, 0), (0.1, 0.35, 0.85), (0.35, 0.65, 1.0), "Glossy", segments=24, rings=12)
    for (dx, dy, dz, r) in ((0.6, 0.5, -0.6, 0.09), (-0.7, 0.2, -0.5, 0.08), (0.1, -0.5, -0.85, 0.07),
                            (-0.3, 0.75, 0.55, 0.08), (0.8, -0.2, 0.5, 0.07)):
        n = math.sqrt(dx * dx + dy * dy + dz * dz)
        b.sphere((r, r, r), (dx / n * 0.15, 1.25 + dy / n * 0.15, dz / n * 0.15), (0.2, 0.65, 0.25),
                 (0.5, 0.85, 0.3), "Satin", segments=12, rings=6)
    return b.to_object("Globe")


def build_plant():
    b = L.MeshBuilder()
    b.cylinder(0.2, 0.15, 0.35, (0, 0.175, 0), (0.72, 0.32, 0.18), (0.92, 0.52, 0.32), "Satin", segments=20,
               bevel=0.01)
    b.ring(0.215, 0.18, 0.05, (0, 0.34, 0), (0.8, 0.4, 0.22), None, "Satin", segments=20)
    b.cylinder(0.18, 0.18, 0.02, (0, 0.33, 0), (0.25, 0.15, 0.1), None, "Matte", segments=20, bevel=0.0)
    for (x, y, z, r) in ((0, 0.62, 0, 0.24), (0.12, 0.85, 0.05, 0.18), (-0.13, 0.82, -0.04, 0.17),
                         (0.02, 1.02, -0.02, 0.15), (0.15, 0.6, -0.12, 0.13), (-0.12, 0.6, 0.13, 0.13)):
        b.sphere((r, r * 1.1, r), (x, y, z), (0.08, 0.42, 0.15), (0.35, 0.82, 0.3), "Satin", segments=14, rings=7)
    return b.to_object("Plant")


def build_printer():
    b = L.MeshBuilder()
    b.box((0.7, 0.03, 0.5), (0, 0.7, 0), (0.55, 0.58, 0.62), (0.7, 0.72, 0.76), "Satin", bevel=0.008)
    for sx in (-1, 1):
        for sz in (-1, 1):
            b.cylinder(0.015, 0.015, 0.69, (0.32 * sx, 0.345, 0.22 * sz), METAL_LO, METAL_HI, "Metal", segments=10)
    # Multifonction compacte : corps blanc, capot de scanner sombre, ecran tactile, bac de sortie
    b.box((0.5, 0.2, 0.4), (0, 0.815, 0), WHITE_LO, WHITE_HI, "Satin", bevel=0.03)
    b.box((0.48, 0.03, 0.38), (0, 0.928, 0), (0.16, 0.16, 0.2), (0.3, 0.3, 0.36), "Satin", bevel=0.012)
    b.box((0.36, 0.03, 0.008), (0, 0.752, -0.199), DARK, None, "Matte", bevel=0.0)
    b.box((0.32, 0.01, 0.12), (0, 0.742, -0.25), WHITE_LO, WHITE_HI, "Satin", bevel=0.004)
    b.box((0.22, 0.004, 0.2), (0.01, 0.749, -0.22), (0.98, 0.98, 0.98), None, "Matte", rot=(0, 5, 0), bevel=0.0)
    b.box((0.1, 0.045, 0.006), (0.17, 0.875, -0.2), (0.02, 0.02, 0.04), (0.1, 0.1, 0.16), "Glossy", bevel=0.002)
    b.box((0.012, 0.012, 0.006), (0.17, 0.838, -0.2), (1, 0.1, 0.1), None, "EmitRed", bevel=0.0)
    printer = b.to_object("Printer")
    s = L.MeshBuilder()
    s.box((0.26, 0.12, 0.003), (0, 0, -0.0015), (1.0, 0.95, 0.45), None, "Matte", bevel=0.0)
    s.to_object("Sign_Panne", printer, (-0.05, 0.83, -0.201), (0, 0, 4))
    return printer


def build_magazine_rack():
    b = L.MeshBuilder()
    for side in (-1, 1):
        b.box((0.04, 1.0, 0.35), (0.6 * side, 0.5, 0), WOOD_LO, WOOD_HI, "Satin", bevel=0.008)
    b.box((1.16, 1.0, 0.02), (0, 0.5, 0.165), (0.5, 0.3, 0.18), WOOD_LO, "Satin", bevel=0.0)
    mag_colors = [(0.95, 0.3, 0.2), (0.2, 0.6, 1.0), (1.0, 0.85, 0.2), (0.3, 0.85, 0.4), (0.9, 0.4, 0.8),
                  (1.0, 0.6, 0.15)]
    k = 0
    for row, y in enumerate((0.12, 0.45, 0.78)):
        b.box((1.16, 0.02, 0.3), (0, y, 0), WOOD_LO, WOOD_HI, "Satin", bevel=0.004)
        b.box((1.16, 0.06, 0.02), (0, y + 0.03, -0.15), WOOD_LO, WOOD_HI, "Satin", bevel=0.004)
        for i in range(4):
            col = mag_colors[k % len(mag_colors)]
            k += 1
            b.box((0.22, 0.28, 0.008), (-0.42 + 0.28 * i, y + 0.15, -0.08), tuple(c * 0.7 for c in col), col,
                  "Glossy", rot=(-15, 0, 0), bevel=0.0)
    return b.to_object("MagazineRack")


def build_trash_bin():
    b = L.MeshBuilder()
    b.ring(0.17, 0.16, 0.4, (0, 0.2, 0), (0.1, 0.4, 0.25), (0.2, 0.6, 0.35), "Satin", segments=20)
    b.cylinder(0.165, 0.165, 0.012, (0, 0.006, 0), (0.1, 0.35, 0.2), None, "Satin", segments=20, bevel=0.0)
    b.torus(0.168, 0.012, (0, 0.4, 0), (0.15, 0.5, 0.3), None, "Satin", segments=20, sides=6)
    b.sphere((0.06, 0.05, 0.06), (0.03, 0.06, 0.02), (0.9, 0.9, 0.85), None, "Matte", segments=10, rings=5)
    return b.to_object("TrashBin")


def _rot_y(x: float, z: float, deg: float) -> tuple:
    a = math.radians(deg)
    return (x * math.cos(a) + z * math.sin(a), -x * math.sin(a) + z * math.cos(a))


def school_chair(b, pos, rot_y, lo, hi):
    """Chaise de college (meme gabarit que celle du poste PC), avant vers -Z avant rotation."""
    px, pz = pos

    def at(x, y, z):
        dx, dz = _rot_y(x, z, rot_y)
        return (px + dx, y, pz + dz)

    b.box((0.44, 0.04, 0.42), at(0, 0.43, 0), lo, hi, "Glossy", rot=(0, rot_y, 0), bevel=0.015)
    b.box((0.42, 0.32, 0.03), at(0, 0.74, 0.22), lo, hi, "Glossy", rot=(8, rot_y, 0), bevel=0.012)
    for side in (-1, 1):
        b.cylinder(0.012, 0.012, 0.3, at(0.17 * side, 0.6, 0.215), METAL_LO, METAL_HI, "Metal", segments=10,
                   bevel=0.0)
        for depth in (-1, 1):
            b.cylinder(0.014, 0.014, 0.41, at(0.19 * side, 0.205, 0.17 * depth), METAL_LO, METAL_HI, "Metal",
                       segments=10, bevel=0.0)


def build_reading_table():
    b = L.MeshBuilder()
    b.cylinder(0.62, 0.62, 0.04, (0, 0.73, 0), WOOD_LIGHT_LO, WOOD_LIGHT_HI, "Satin", segments=40, bevel=0.012)
    b.ring(0.625, 0.6, 0.03, (0, 0.73, 0), (0.15, 0.55, 0.4), (0.25, 0.7, 0.5), "Satin", segments=40)
    b.cylinder(0.05, 0.05, 0.7, (0, 0.36, 0), METAL_LO, METAL_HI, "Metal", segments=12)
    b.cylinder(0.3, 0.32, 0.03, (0, 0.015, 0), (0.2, 0.2, 0.25), None, "Satin", segments=28)
    chair_cols = [((0.08, 0.3, 0.85), (0.3, 0.55, 1.0)), ((0.95, 0.4, 0.05), (1.0, 0.6, 0.2)),
                  ((0.1, 0.6, 0.25), (0.3, 0.85, 0.4)), ((0.85, 0.1, 0.15), (1.0, 0.35, 0.3))]
    for k in range(4):
        a = 45 + 90 * k
        x, z = math.sin(math.radians(a)) * 0.8, math.cos(math.radians(a)) * 0.8
        school_chair(b, (x, z), a, *chair_cols[k])
    # Livres ouverts et pile oubliee sur la table
    b.box((0.36, 0.02, 0.25), (0.15, 0.76, 0.1), (0.95, 0.95, 0.9), None, "Matte", rot=(0, 20, 0), bevel=0.004)
    b.box((0.02, 0.025, 0.25), (0.15, 0.765, 0.1), (0.9, 0.2, 0.2), None, "Satin", rot=(0, 20, 0), bevel=0.0)
    for k, col in enumerate(((0.15, 0.45, 0.95), (1.0, 0.8, 0.1), (0.6, 0.25, 0.85))):
        b.box((0.22, 0.045, 0.16), (-0.2, 0.775 + 0.045 * k, -0.15), tuple(c * 0.65 for c in col), col, "Satin",
              rot=(0, 15 * k - 10, 0), bevel=0.005)
    return b.to_object("ReadingTable")


def main():
    L.reset_scene()
    build_shell()
    build_bookshelf("Bookshelf", 7)
    build_bookshelf("BookshelfB", 42)
    build_clock()
    build_librarian_desk()
    build_globe()
    build_plant()
    build_printer()
    build_magazine_rack()
    build_trash_bin()
    build_reading_table()
    L.save_blend("cdi_props")
    L.export_roots()
    # Dans le .blend, les props sont alignes a cote de la salle pour etre editables.
    roots = [o for o in bpy.context.scene.objects if o.parent is None and o.name != "CdiRoomShell"]
    for i, r in enumerate(roots):
        r.location = L.g(9.0 + 2.5 * (i % 3), 0, -4.0 + 3.0 * (i // 3))
    L.save_blend("cdi_props")


main()
