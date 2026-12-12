"""Construit assets/models/blend/cdi_props.blend et exporte un .glb par objet racine :
cdi_room_shell, binder_shelf, storage_cabinet, wall_clock, kitchenette, water_cooler,
lounge, ping_pong_table, desk_divider, plant, printer, trash_bin (dans assets/models/).

La salle des PC est un open space de bureau (le fichier garde son nom historique "CDI").

Commande (depuis la racine du depot) :
  "C:/Program Files (x86)/Steam/steamapps/common/Blender/blender.exe" --background --factory-startup --python tools/blender/build_cdi_props.py
  (ajouter "-- Kitchenette WaterCooler" pour n'exporter que ces objets)

Les objets "Poster_*" et "Sign_*" sont des supports vierges : scenes/world/cdi_room.tscn
pose un Label3D devant chacun (le texte reste editable dans Godot). Leur avant (-Z Godot)
regarde la salle. Le tableau blanc fait pareil (texte au feutre en Label3D). Les meubles
ont leur avant vers -Z et sont tournes dans la scene. CdiRoomShell : interieur de x -7 a 7,
z -5.5 a 5.5, plafond a 3.2 m.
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
# Baies du mur de droite : bas, haut, demi-largeur (le mur y est vraiment ouvert, la ville
# est dans scenes/world/city_view.gd).
WIN_BOTTOM, WIN_TOP, WIN_HALF = 0.5, 2.8, 1.0
# Porte du mur avant (x de son centre) et hauteur de l'ouverture.
DOOR_X = -5.0
DOOR_H = 2.05
# Passage du mur de gauche vers la salle des serveurs (build_server_room.py) : z de son centre,
# demi-largeur ; meme hauteur que la porte.
PASSAGE_Z = 3.0
PASSAGE_HALF = 0.6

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
GREY_LO = (0.55, 0.57, 0.6)
GREY_HI = (0.74, 0.76, 0.79)
DARK = (0.08, 0.08, 0.1)
WALL_LO = (0.84, 0.85, 0.88)
WALL_HI = (0.95, 0.95, 0.97)
ACCENT_LO = (0.24, 0.24, 0.5)   # mur du fond, indigo
ACCENT_HI = (0.34, 0.34, 0.66)
FABRIC_LO = (0.3, 0.33, 0.55)
FABRIC_HI = (0.4, 0.43, 0.68)

LEG_HI = (0.25, 0.25, 0.3)  # haut des pieds sombres (pietement de la table de ping-pong)


def shade(color, k=0.72):
    """Bas du degrade d'une petite piece : sa couleur assombrie. Le haut garde la couleur
    d'origine, pour que l'objet reste reconnaissable vu de dessus (direction artistique :
    toute piece a son degrade vertical, comme les classeurs)."""
    return tuple(c * k for c in color)


BINDER_COLORS = [
    (0.15, 0.3, 0.75), (0.12, 0.12, 0.15), (0.85, 0.15, 0.15), (0.55, 0.57, 0.6), (0.15, 0.6, 0.3),
    (0.95, 0.75, 0.1),
]

# (id, position du centre sur le mur, rotation Y, taille, couleur du papier)
POSTERS = [
    ("Teamwork", (-1.95, 1.75, -ROOM_Z), 180, (0.7, 0.95), (0.07, 0.07, 0.09)),
    ("Hydrate", (1.95, 2.3, -ROOM_Z), 180, (0.8, 0.45), (0.55, 0.9, 1.0)),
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

    # Moquette en dalles, plafond en dalles
    b = L.MeshBuilder()
    cx, cz = 28, 22
    c1, c2 = (0.36, 0.4, 0.48), (0.31, 0.35, 0.43)
    b.add(L.prim_grid(ROOM_X * 2, ROOM_Z * 2, cx, cz), L.gxform(), c1, mat="Matte",
          face_colors=lambda f: c1 if ((f.index % cx) + (f.index // cx)) % 2 == 0 else c2)
    b.to_object("Floor", root)

    b = L.MeshBuilder()
    t1, t2 = (0.95, 0.95, 0.93), (0.88, 0.88, 0.87)
    cx2, cz2 = 23, 18
    b.add(L.prim_grid(ROOM_X * 2, ROOM_Z * 2, cx2, cz2), L.gxform((0, ROOM_H, 0), (180, 0, 0)), t1, mat="Matte",
          face_colors=lambda f: t1 if ((f.index % cx2) + (f.index // cx2)) % 2 == 0 else t2)
    b.to_object("Ceiling", root)

    # Murs gris clair, mur du fond indigo, plinthe sombre
    b = L.MeshBuilder()
    plinth = (0.18, 0.19, 0.23)
    walls = [
        ((ROOM_X * 2 + 0.4, ROOM_H + 0.1, 0.2), (0, ROOM_H / 2, -ROOM_Z - 0.1), "z", -1),
        ((ROOM_X * 2 + 0.4, ROOM_H + 0.1, 0.2), (0, ROOM_H / 2, ROOM_Z + 0.1), "z", 1),
        ((0.2, ROOM_H + 0.1, ROOM_Z * 2), (-ROOM_X - 0.1, ROOM_H / 2, 0), "x", -1),
        ((0.2, ROOM_H + 0.1, ROOM_Z * 2), (ROOM_X + 0.1, ROOM_H / 2, 0), "x", 1),
    ]
    door_x0, door_x1 = DOOR_X - 0.475, DOOR_X + 0.475  # ouverture de la porte vers l'aile de bureaux
    for size, pos, axis, sign in walls:
        back = axis == "z" and sign < 0
        lo, hi = (ACCENT_LO, ACCENT_HI) if back else (WALL_LO, WALL_HI)
        if axis == "z" and sign > 0:
            x0, x1, z = -ROOM_X - 0.2, ROOM_X + 0.2, pos[2]
            b.box((door_x0 - x0, size[1], 0.2), ((x0 + door_x0) / 2, pos[1], z), lo, hi, "Matte", bevel=0.0)
            b.box((x1 - door_x1, size[1], 0.2), ((door_x1 + x1) / 2, pos[1], z), lo, hi, "Matte", bevel=0.0)
            top = ROOM_H + 0.1 - DOOR_H
            b.box((door_x1 - door_x0, top, 0.2), (DOOR_X, DOOR_H + top / 2, z), lo, hi, "Matte", bevel=0.0)
            for (a, c) in ((-ROOM_X, door_x0), (door_x1, ROOM_X)):
                b.box((c - a, 0.1, 0.03), ((a + c) / 2, 0.05, ROOM_Z - 0.02), plinth, None, "Satin", bevel=0.0)
            continue
        if axis == "x" and sign > 0:
            # Mur des baies : allege, linteau et trumeaux autour des ouvertures
            x, y0, y1 = pos[0], pos[1] - size[1] / 2, pos[1] + size[1] / 2
            for (a, c) in ((y0, WIN_BOTTOM), (WIN_TOP, y1)):
                b.box((0.2, c - a, ROOM_Z * 2), (x, (a + c) / 2, 0), lo, hi, "Matte", bevel=0.0)
            edges = [-ROOM_Z] + [e for z in WINDOWS_Z for e in (z - WIN_HALF, z + WIN_HALF)] + [ROOM_Z]
            for a, c in zip(edges[::2], edges[1::2]):
                b.box((0.2, WIN_TOP - WIN_BOTTOM, c - a), (x, (WIN_BOTTOM + WIN_TOP) / 2, (a + c) / 2), lo, hi,
                      "Matte", bevel=0.0)
            b.box((0.03, 0.1, ROOM_Z * 2), (ROOM_X - 0.02, 0.05, 0), plinth, None, "Satin", bevel=0.0)
            continue
        if axis == "x":
            # Mur de gauche : ouvert vers la salle des serveurs, entre ses deux montants
            top = ROOM_H + 0.1 - DOOR_H
            for (a, c) in ((-ROOM_Z, PASSAGE_Z - PASSAGE_HALF), (PASSAGE_Z + PASSAGE_HALF, ROOM_Z)):
                b.box((0.2, size[1], c - a), (pos[0], pos[1], (a + c) / 2), lo, hi, "Matte", bevel=0.0)
                b.box((0.03, 0.1, c - a), (-ROOM_X + 0.02, 0.05, (a + c) / 2), plinth, None, "Satin", bevel=0.0)
            b.box((0.2, top, PASSAGE_HALF * 2), (pos[0], DOOR_H + top / 2, PASSAGE_Z), lo, hi, "Matte", bevel=0.0)
            continue
        b.box(size, pos, lo, hi, "Matte", bevel=0.0)
        b.box((ROOM_X * 2, 0.1, 0.03), (0, 0.05, sign * (ROOM_Z - 0.02)), plinth, None, "Satin", bevel=0.0)
    b.to_object("Walls", root)

    # Grandes baies (mur de droite) sur la ville : vitrage transparent, chassis alu
    b = L.MeshBuilder()
    glass = L.MeshBuilder()
    bottom, top, half = WIN_BOTTOM, WIN_TOP, WIN_HALF
    yc = (bottom + top) / 2
    for z in WINDOWS_Z:
        glass.box((0.012, top - bottom, half * 2), (ROOM_X + 0.03, yc, z), (1, 1, 1), None, "WindowGlass",
                  bevel=0.0)
        for y in (bottom, top):
            b.box((0.1, 0.06, half * 2 + 0.12), (ROOM_X - 0.04, y, z), ALU_LO, ALU_HI, "Metal", bevel=0.008)
        for dz in (-half, 0.0, half):
            b.box((0.1, top - bottom, 0.06), (ROOM_X - 0.04, yc, z + dz), ALU_LO, ALU_HI, "Metal", bevel=0.008)
        b.box((0.22, 0.03, half * 2 + 0.2), (ROOM_X - 0.1, bottom - 0.03, z), WHITE_LO, WHITE_HI, "Satin",
              bevel=0.008)
    b.to_object("Windows", root)
    glass.to_object("WindowGlass", root)

    # Porte (mur avant), fermee dans son chambranle
    b = L.MeshBuilder()
    dx, dz = DOOR_X, ROOM_Z
    lz = dz + 0.03
    # descend sous le sol : sinon on voit le vide (la ville) entre le bord du sol et le battant
    b.box((0.95, DOOR_H + 0.1, 0.05), (dx, (DOOR_H - 0.1) / 2, lz), (0.7, 0.42, 0.25), (0.88, 0.58, 0.36), "Satin",
          bevel=0.01)
    b.box((0.42, 0.6, 0.06), (dx, 1.55, lz), (0.55, 0.75, 0.9), (0.75, 0.88, 1.0), "Glossy", bevel=0.0)
    for side in (-1, 1):
        b.box((0.13, 0.025, 0.03), (dx + 0.33, 1.0, lz + 0.045 * side), METAL_LO, METAL_HI, "Metal", bevel=0.008)
    for side in (-1, 1):
        b.box((0.08, 2.12, 0.07), (dx + 0.515 * side, 1.06, dz - 0.03), WHITE_LO, WHITE_HI, "Satin", bevel=0.01)
    b.box((1.11, 0.08, 0.07), (dx, 2.12, dz - 0.03), WHITE_LO, WHITE_HI, "Satin", bevel=0.01)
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

    build_whiteboard(root)

    # Supports d'affiches
    for pid, pos, rot_y, size, paper in POSTERS:
        b = L.MeshBuilder()
        w, h = size
        # Papier legerement plus sombre en bas, comme le tableau blanc : en aplat, les
        # affiches ressortaient comme des decoupes sur les murs degrades.
        b.box((w, h, 0.006), (0, 0, -0.003), shade(paper, 0.8), paper, "Matte", bevel=0.0)
        for px in (-1, 1):
            for py in (-1, 1):
                b.cylinder(0.012, 0.012, 0.01, (px * (w / 2 - 0.035), py * (h / 2 - 0.035), -0.008),
                           (0.9, 0.15, 0.15), None, "Glossy", rot=(90, 0, 0), segments=8)
        b.to_object("Poster_" + pid, root, pos, (0, rot_y, 0))
    return root


def build_whiteboard(root):
    """Tableau blanc du mur du fond : le texte au feutre est un Label3D de la scene (moitie
    gauche) ; a droite, un graphique en barres qui monte, et des feutres sur l'auget."""
    b = L.MeshBuilder()
    w, h, yc, z = 2.6, 1.25, 1.6, -ROOM_Z + 0.02  # la salle est vers +Z : le dessin est en z + ...
    b.box((w, h, 0.02), (0, yc, z), (0.93, 0.94, 0.95), (0.99, 0.99, 1.0), "Glossy", bevel=0.0)
    for sy in (-1, 1):
        b.box((w + 0.06, 0.03, 0.04), (0, yc + sy * (h / 2 + 0.015), z + 0.005), ALU_LO, ALU_HI, "Metal",
              bevel=0.006)
    for sx in (-1, 1):
        b.box((0.03, h + 0.06, 0.04), (sx * (w / 2 + 0.015), yc, z + 0.005), ALU_LO, ALU_HI, "Metal", bevel=0.006)
    b.box((1.0, 0.025, 0.08), (0.4, yc - h / 2 - 0.04, z + 0.04), ALU_LO, ALU_HI, "Metal", bevel=0.006)
    for k, col in enumerate(((0.1, 0.25, 0.85), (0.85, 0.12, 0.12), (0.1, 0.6, 0.25))):
        b.cylinder(0.011, 0.011, 0.13, (0.1 + 0.18 * k, yc - h / 2 - 0.015, z + 0.045), col, None, "Glossy",
                   rot=(0, 0, 90), segments=8, bevel=0.0)
    # Graphique : axes noirs, barres colorees de plus en plus hautes, fleche rouge
    gx, gy = 0.35, yc - 0.42
    ink = (0.05, 0.05, 0.08)
    b.box((0.85, 0.012, 0.004), (gx + 0.42, gy, z + 0.012), ink, None, "Matte", bevel=0.0)
    b.box((0.012, 0.75, 0.004), (gx, gy + 0.37, z + 0.012), ink, None, "Matte", bevel=0.0)
    for k, (hh, col) in enumerate(((0.18, (0.1, 0.25, 0.85)), (0.32, (0.1, 0.6, 0.25)),
                                   (0.48, (0.1, 0.25, 0.85)), (0.66, (0.1, 0.6, 0.25)))):
        b.box((0.11, hh, 0.003), (gx + 0.14 + 0.19 * k, gy + hh / 2 + 0.01, z + 0.012), col, None, "Matte",
              bevel=0.0)
    b.box((0.85, 0.014, 0.003), (gx + 0.44, gy + 0.42, z + 0.014), (0.85, 0.12, 0.12), None, "Matte",
          rot=(0, 0, 38), bevel=0.0)
    # Pointe de fleche : deux traits qui repartent du bout de la ligne, a +/-28 degres
    tip_x, tip_y = gx + 0.44 + 0.425 * math.cos(math.radians(38)), gy + 0.42 + 0.425 * math.sin(math.radians(38))
    for side in (1, -1):
        a = 38 + 180 + 28 * side
        b.box((0.13, 0.014, 0.003), (tip_x + 0.06 * math.cos(math.radians(a)), tip_y + 0.06 * math.sin(math.radians(a)),
                                     z + 0.014), (0.85, 0.12, 0.12), None, "Matte", rot=(0, 0, a), bevel=0.0)
    b.to_object("Whiteboard", root)


def build_binder_shelf():
    """Etagere metal ouverte pleine de classeurs (meme gabarit que l'ancienne bibliotheque :
    1.2 x 2.0 x 0.35 m, avant vers -Z)."""
    rng = random.Random(7)
    root = L.MeshBuilder()
    for side in (-1, 1):
        root.box((0.03, 2.0, 0.35), (0.585 * side, 1.0, 0), GREY_LO, GREY_HI, "Metal", bevel=0.005)
    root.box((1.2, 0.03, 0.35), (0, 1.985, 0), GREY_LO, GREY_HI, "Metal", bevel=0.005)
    root.box((1.14, 1.97, 0.02), (0, 0.985, 0.165), (0.4, 0.42, 0.45), GREY_LO, "Metal", bevel=0.0)
    levels = (0.08, 0.52, 0.96, 1.40)
    for y in levels:
        root.box((1.14, 0.025, 0.33), (0, y, 0), GREY_LO, GREY_HI, "Metal", bevel=0.004)
    shelf = root.to_object("BinderShelf")
    # Chaque classeur et chaque boite est un objet a part "Grab_..." : la scene en fait un
    # objet qu'on prend et qu'on lance (scenes/world/cdi_room.gd). Origine au centre.
    for y in levels:
        x = -0.56
        if rng.random() < 0.45:
            # Boites d'archives en carton
            for _ in range(2):
                b = L.MeshBuilder()
                b.box((0.26, 0.26, 0.3), (0, 0, 0), (0.62, 0.46, 0.28), (0.78, 0.6, 0.38), "Matte", bevel=0.006)
                b.box((0.12, 0.06, 0.003), (0, 0.0575, -0.151), (1, 1, 0.97), None, "Matte", bevel=0.0)
                b.to_object("Grab_ArchiveBox", shelf, (x + 0.13, y + 0.0125 + 0.13, -0.01))
                x += 0.27
        col = rng.choice(BINDER_COLORS)
        while x < 0.5:
            if rng.random() < 0.25:
                col = rng.choice(BINDER_COLORS)
            w = 0.075
            if x + w > 0.56:
                break
            lo = tuple(c * 0.7 for c in col)
            b = L.MeshBuilder()
            b.box((w, 0.31, 0.28), (0, 0, 0), lo, col, "Satin", bevel=0.005)
            b.box((w * 0.7, 0.09, 0.003), (0, 0.0325, -0.141), (1, 1, 0.97), None, "Matte", bevel=0.0)
            b.cylinder(0.011, 0.011, 0.003, (0, -0.0975, -0.141), (0.9, 0.9, 0.9), None, "Metal",
                       rot=(90, 0, 0), segments=8, bevel=0.0)
            b.to_object("Grab_Binder", shelf, (x + w / 2, y + 0.0125 + 0.155, -0.02))
            x += w + 0.003
    return shelf


def build_storage_cabinet():
    """Grande armoire metal a deux portes (1.2 x 2.0 x 0.35 m, avant vers -Z), cartons dessus."""
    b = L.MeshBuilder()
    b.box((1.2, 1.98, 0.35), (0, 0.99, 0), GREY_LO, GREY_HI, "Satin", bevel=0.01)
    b.box((0.006, 1.86, 0.004), (0, 1.0, -0.176), (0.25, 0.26, 0.3), None, "Matte", bevel=0.0)
    for side in (-1, 1):
        b.box((0.02, 0.22, 0.025), (0.05 * side, 1.05, -0.185), METAL_LO, METAL_HI, "Metal", bevel=0.006)
        for y in (0.4, 1.0, 1.6):
            b.box((0.4, 0.01, 0.003), (0.3 * side, y + 0.25, -0.176), (0.5, 0.52, 0.56), None, "Matte", bevel=0.0)
    b.cylinder(0.016, 0.016, 0.01, (0.0, 1.25, -0.18), METAL_LO, METAL_HI, "Metal", rot=(90, 0, 0), segments=10)
    cabinet = b.to_object("StorageCabinet")
    for k, (x, w) in enumerate(((-0.32, 0.4), (0.18, 0.36))):
        c = L.MeshBuilder()
        c.box((w, 0.2, 0.3), (0, 0, 0), (0.62, 0.46, 0.28), (0.78, 0.6, 0.38), "Matte", bevel=0.006)
        c.to_object("Grab_Carton", cabinet, (x, 2.08, 0), (0, 4 - 8 * k, 0))
    return cabinet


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
    # 16h25 : bientot la fin de la journee. Rotation +Z = sens horaire vu depuis l'avant.
    for name, angle, length, width, z, col in (("HourHand", 132.5, 0.11, 0.022, -0.042, DARK),
                                               ("MinuteHand", 150.0, 0.16, 0.014, -0.046, DARK),
                                               ("SecondHand", 60.0, 0.17, 0.005, -0.05, (0.9, 0.1, 0.1))):
        h = L.MeshBuilder()
        h.box((width, length, 0.004), (0, length / 2 - 0.02, 0), col, None, "Matte", bevel=0.0)
        h.to_object(name, clock, (0, 0, z), (0, 0, angle))
    return clock


def build_kitchenette():
    """Coin cafe : meubles bas et hauts sur 3.2 m, evier, machine a cafe, micro-ondes, tasses,
    et le frigo au bout (+X local). Origine au sol, au centre du plan de travail ; profondeur
    0.6 m (dos en z +0.3), avant vers -Z."""
    b = L.MeshBuilder()
    w = 3.2
    b.box((w, 0.1, 0.52), (0, 0.05, 0.04), (0.18, 0.19, 0.23), None, "Satin", bevel=0.0)
    b.box((w, 0.78, 0.58), (0, 0.49, 0.01), WHITE_LO, WHITE_HI, "Satin", bevel=0.008)
    doors = 5
    for k in range(doors + 1):
        x = -w / 2 + w * k / doors
        if 0 < k < doors:
            b.box((0.006, 0.74, 0.003), (x, 0.49, -0.281), (0.6, 0.62, 0.66), None, "Matte", bevel=0.0)
        if k < doors:
            b.box((0.16, 0.018, 0.025), (x + w / doors / 2, 0.82, -0.295), METAL_LO, METAL_HI, "Metal", bevel=0.005)
    b.box((w + 0.04, 0.04, 0.62), (0, 0.9, 0.0), (0.16, 0.16, 0.19), (0.3, 0.3, 0.34), "Glossy", bevel=0.006)
    # Credence en carreaux turquoise
    b.box((w, 0.55, 0.01), (0, 1.195, 0.295), (0.6, 0.82, 0.84), (0.72, 0.9, 0.92), "Glossy", bevel=0.0)
    # Evier et robinet
    b.box((0.55, 0.008, 0.38), (-0.8, 0.922, 0.02), ALU_LO, ALU_HI, "Metal", bevel=0.004)
    b.box((0.47, 0.004, 0.3), (-0.8, 0.927, 0.02), (0.3, 0.31, 0.34), (0.4, 0.41, 0.45), "Metal", bevel=0.0)
    b.cylinder(0.016, 0.02, 0.26, (-0.8, 1.05, 0.22), ALU_LO, ALU_HI, "Metal", segments=10)
    b.torus(0.08, 0.013, (-0.8, 1.18, 0.14), ALU_LO, ALU_HI, "Metal", rot=(90, 90, 0), arc_deg=180, segments=12,
            sides=6)
    # Meubles hauts
    b.box((w, 0.7, 0.35), (0, 1.82, 0.125), WHITE_LO, WHITE_HI, "Satin", bevel=0.008)
    for k in range(doors + 1):
        x = -w / 2 + w * k / doors
        if 0 < k < doors:
            b.box((0.006, 0.66, 0.003), (x, 1.82, -0.051), (0.6, 0.62, 0.66), None, "Matte", bevel=0.0)
        if k < doors:
            b.box((0.16, 0.018, 0.025), (x + w / doors / 2, 1.51, -0.065), METAL_LO, METAL_HI, "Metal", bevel=0.005)
    # Frigo au bout, post-it colles dessus
    fx = w / 2 + 0.33
    b.box((0.6, 1.85, 0.6), (fx, 0.925, 0.0), (0.82, 0.84, 0.87), WHITE_HI, "Satin", bevel=0.02)
    b.box((0.58, 0.008, 0.004), (fx, 1.25, -0.302), (0.55, 0.57, 0.6), None, "Matte", bevel=0.0)
    for y in (0.85, 1.55):
        b.box((0.025, 0.3, 0.03), (fx - 0.24, y, -0.315), METAL_LO, METAL_HI, "Metal", bevel=0.008)
    for (nx, ny, col) in ((0.05, 1.6, (1.0, 0.92, 0.3)), (0.15, 1.45, (1.0, 0.55, 0.7)), (-0.02, 0.95, (0.55, 0.9, 1.0))):
        b.box((0.09, 0.09, 0.002), (fx + nx, ny, -0.302), col, None, "Matte", rot=(0, 0, 6), bevel=0.0)
    kitchen = b.to_object("Kitchenette")
    # Petits objets poses sur le plan de travail (y 0.92) : objets a part "Grab_..." qu'on
    # prend et qu'on lance (scenes/world/cdi_room.gd). Origine au pied de chacun.
    counter = 0.92
    # Machine a cafe (noire, voyant rouge) avec une tasse sous la buse
    b = L.MeshBuilder()
    b.box((0.3, 0.42, 0.36), (0, 0.21, 0), (0.06, 0.06, 0.08), (0.2, 0.2, 0.24), "Glossy", bevel=0.02)
    b.box((0.2, 0.08, 0.02), (0, 0.34, -0.18), (0.3, 0.3, 0.35), None, "Metal", bevel=0.005)
    b.box((0.02, 0.02, 0.006), (0.11, 0.36, -0.185), (1, 0.1, 0.1), None, "EmitRed", bevel=0.0)
    b.to_object("Grab_CoffeeMachine", kitchen, (0.25, counter, 0.06))
    # Micro-ondes
    b = L.MeshBuilder()
    b.box((0.52, 0.3, 0.36), (0, 0.15, 0), WHITE_LO, (0.92, 0.93, 0.95), "Satin", bevel=0.015)
    b.box((0.34, 0.22, 0.004), (-0.07, 0.15, -0.181), (0.04, 0.04, 0.06), (0.12, 0.12, 0.16), "Glossy", bevel=0.0)
    b.box((0.1, 0.06, 0.004), (0.17, 0.22, -0.181), (0.1, 0.5, 0.2), None, "EmitGreen", bevel=0.0)
    b.to_object("Grab_Microwave", kitchen, (1.05, counter, 0.06))
    # Tasses (dont celle sous la buse), bouilloire
    mugs = [((0.95, 0.3, 0.25), -0.3, -0.1), ((0.2, 0.5, 0.95), -0.2, -0.06), ((1.0, 0.8, 0.15), -0.1, -0.1),
            ((0.95, 0.95, 0.95), 0.0, -0.06), ((0.95, 0.95, 0.95), 0.25, -0.25)]
    for col, x, z in mugs:
        b = L.MeshBuilder()
        # Tasse blanche : bas gris clair (WHITE_LO), pas un gris sale
        b.cylinder(0.04, 0.036, 0.09, (0, 0.045, 0), WHITE_LO if min(col) > 0.9 else shade(col), col, "Glossy",
                   segments=12)
        b.to_object("Grab_Mug", kitchen, (x, counter, z))
    b = L.MeshBuilder()
    b.cylinder(0.08, 0.09, 0.22, (0, 0.11, 0), (0.75, 0.77, 0.8), ALU_HI, "Metal", segments=16)
    b.to_object("Grab_Kettle", kitchen, (-0.35, counter, 0.15))
    return kitchen


def build_water_cooler():
    """Fontaine a eau a bonbonne bleue, avant vers -Z."""
    b = L.MeshBuilder()
    b.box((0.32, 0.95, 0.32), (0, 0.475, 0), WHITE_LO, WHITE_HI, "Satin", bevel=0.02)
    b.box((0.2, 0.012, 0.1), (0, 0.6, -0.2), (0.3, 0.31, 0.34), None, "Satin", bevel=0.004)
    for side, col in ((-1, (0.15, 0.35, 0.95)), (1, (0.9, 0.15, 0.15))):
        b.box((0.035, 0.05, 0.04), (0.06 * side, 0.76, -0.175), col, None, "Glossy", bevel=0.006)
    b.cylinder(0.05, 0.05, 0.18, (0.21, 0.72, 0.0), WHITE_LO, (0.97, 0.98, 0.99), "Satin", segments=12)
    b.cylinder(0.06, 0.03, 0.08, (0, 0.99, 0), (0.55, 0.75, 0.95), None, "Glossy", segments=16)
    b.cylinder(0.14, 0.14, 0.34, (0, 1.2, 0), (0.35, 0.6, 0.95), (0.6, 0.8, 1.0), "Glossy", segments=24, bevel=0.03)
    b.sphere((0.14, 0.05, 0.14), (0, 1.37, 0), (0.6, 0.8, 1.0), None, "Glossy", segments=24, rings=6,
             hemisphere=True)
    return b.to_object("WaterCooler")


def build_lounge():
    """Coin detente : canape trois places (dos en z +0.9, face vers -Z) et table basse
    devant. Origine au sol, entre les deux."""
    b = L.MeshBuilder()
    sz = 0.5
    fab_lo, fab_hi = (0.12, 0.42, 0.5), (0.2, 0.58, 0.66)
    b.box((2.0, 0.3, 0.85), (0, 0.2, sz), fab_lo, fab_hi, "Velvet", bevel=0.03)
    for k in range(3):
        b.box((0.6, 0.13, 0.66), (-0.62 + 0.62 * k, 0.41, sz - 0.07), fab_lo, fab_hi, "Velvet", bevel=0.04)
    b.box((2.0, 0.45, 0.2), (0, 0.6, sz + 0.33), fab_lo, fab_hi, "Velvet", bevel=0.05)
    for side in (-1, 1):
        b.box((0.18, 0.55, 0.85), (0.93 * side, 0.32, sz), fab_lo, fab_hi, "Velvet", bevel=0.05)
        for depth in (-1, 1):
            b.cylinder(0.02, 0.015, 0.06, (0.85 * side, 0.03, sz + 0.33 * depth), DARK, LEG_HI, "Satin", segments=8)
    b.box((0.36, 0.34, 0.12), (-0.62, 0.62, sz + 0.12), (0.95, 0.72, 0.15), (1.0, 0.85, 0.35), "Velvet",
          rot=(-12, 15, 4), bevel=0.05)
    # Table basse, mug et magazine
    tz = -0.55
    b.box((1.0, 0.04, 0.55), (0, 0.42, tz), WOOD_LIGHT_LO, WOOD_LIGHT_HI, "Satin", bevel=0.01)
    for sx in (-1, 1):
        for sz2 in (-1, 1):
            b.cylinder(0.018, 0.018, 0.4, (0.44 * sx, 0.2, tz + 0.22 * sz2), DARK, LEG_HI, "Satin", segments=8)
    b.cylinder(0.04, 0.036, 0.09, (0.25, 0.485, tz - 0.05), shade((0.95, 0.3, 0.25)), (0.95, 0.3, 0.25), "Glossy",
               segments=12)
    b.box((0.3, 0.008, 0.22), (-0.2, 0.444, tz + 0.03), (0.2, 0.5, 0.95), (0.95, 0.95, 0.95), "Glossy",
          rot=(0, 12, 0), bevel=0.0)
    return b.to_object("Lounge")


def build_ping_pong_table():
    """Table de ping-pong (2.74 x 1.525 m, longueur sur X), raquettes et balle posees dessus."""
    b = L.MeshBuilder()
    top = 0.76
    b.box((2.74, 0.03, 1.525), (0, top - 0.015, 0), (0.05, 0.28, 0.45), (0.08, 0.38, 0.6), "Satin", bevel=0.005)
    line = (0.95, 0.95, 0.95)
    for sz in (-1, 1):
        b.box((2.74, 0.003, 0.02), (0, top + 0.0015, sz * 0.7525), line, None, "Matte", bevel=0.0)
    for sx in (-1, 1):
        b.box((0.02, 0.003, 1.525), (sx * 1.36, top + 0.0015, 0), line, None, "Matte", bevel=0.0)
    b.box((2.74, 0.003, 0.006), (0, top + 0.0015, 0), line, None, "Matte", bevel=0.0)
    # Filet et poteaux
    b.box((0.004, 0.14, 1.6), (0, top + 0.07, 0), (0.12, 0.12, 0.15), None, "Matte", bevel=0.0)
    b.box((0.008, 0.02, 1.6), (0, top + 0.145, 0), line, None, "Matte", bevel=0.0)
    for sz in (-1, 1):
        b.cylinder(0.012, 0.012, 0.17, (0, top + 0.07, sz * 0.8), DARK, LEG_HI, "Metal", segments=8)
    # Pietement
    for sx in (-1, 1):
        for sz in (-1, 1):
            b.box((0.05, top - 0.03, 0.05), (sx * 1.1, (top - 0.03) / 2, sz * 0.6), DARK, (0.25, 0.25, 0.3),
                  "Satin", bevel=0.006)
        b.box((0.05, 0.05, 1.25), (sx * 1.1, 0.12, 0), DARK, LEG_HI, "Satin", bevel=0.006)
    table = b.to_object("PingPongTable")
    # Raquettes et balle : objets a part "Grab_..." qu'on prend et qu'on lance (cdi_room.gd)
    for (x, z, ry, col) in ((-0.8, 0.3, 30, (0.85, 0.1, 0.12)), (0.7, -0.35, -140, (0.1, 0.1, 0.12))):
        b = L.MeshBuilder()
        b.cylinder(0.075, 0.075, 0.012, (0, 0.006, 0), shade(col, 0.6), col, "Satin", segments=20, bevel=0.002)
        b.box((0.1, 0.02, 0.03), (0.11, 0.01, 0), WOOD_LO, WOOD_HI, "Satin", bevel=0.006)
        b.to_object("Grab_Paddle", table, (x, top, z), (0, ry, 0))
    b = L.MeshBuilder()
    b.sphere((0.02, 0.02, 0.02), (0, 0, 0), (0.85, 0.38, 0.05), (1.0, 0.64, 0.2), "Glossy", segments=12,
             rings=6)
    b.to_object("Grab_Ball", table, (0.2, top + 0.02, 0.4))
    return table


def build_desk_divider():
    """Cloison acoustique entre les deux rangees de bureaux, posee sur leurs bords arriere.
    Origine au sol au centre de l'ilot (x de -3.33 a 3.33 m, en z 0)."""
    b = L.MeshBuilder()
    length, bottom, top = 6.65, 0.76, 1.16
    b.box((length, top - bottom, 0.03), (0, (top + bottom) / 2, 0), FABRIC_LO, FABRIC_HI, "Velvet", bevel=0.008)
    b.box((length + 0.02, 0.02, 0.04), (0, top + 0.01, 0), ALU_LO, ALU_HI, "Metal", bevel=0.005)
    for sx in (-1, 1):
        b.box((0.02, top - bottom, 0.04), (sx * (length / 2 + 0.01), (top + bottom) / 2, 0), ALU_LO, ALU_HI,
              "Metal", bevel=0.004)
    return b.to_object("DeskDivider")


def build_plant():
    b = L.MeshBuilder()
    b.cylinder(0.2, 0.15, 0.35, (0, 0.175, 0), (0.72, 0.32, 0.18), (0.92, 0.52, 0.32), "Satin", segments=20,
               bevel=0.01)
    b.ring(0.215, 0.18, 0.05, (0, 0.34, 0), (0.82, 0.42, 0.24), (0.96, 0.58, 0.36), "Satin", segments=20)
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


def build_trash_bin():
    b = L.MeshBuilder()
    b.ring(0.17, 0.16, 0.4, (0, 0.2, 0), (0.1, 0.4, 0.25), (0.2, 0.6, 0.35), "Satin", segments=20)
    b.cylinder(0.165, 0.165, 0.012, (0, 0.006, 0), (0.1, 0.35, 0.2), None, "Satin", segments=20, bevel=0.0)
    b.torus(0.168, 0.012, (0, 0.4, 0), (0.15, 0.5, 0.3), (0.24, 0.66, 0.4), "Satin", segments=20, sides=6)
    b.sphere((0.06, 0.05, 0.06), (0.03, 0.06, 0.02), (0.9, 0.9, 0.85), None, "Matte", segments=10, rings=5)
    return b.to_object("TrashBin")


def main():
    L.reset_scene()
    build_shell()
    build_binder_shelf()
    build_storage_cabinet()
    build_clock()
    build_kitchenette()
    build_water_cooler()
    build_lounge()
    build_ping_pong_table()
    build_desk_divider()
    build_plant()
    build_printer()
    build_trash_bin()
    L.save_blend("cdi_props")
    # Apres "--" : noms des racines a exporter (toutes sinon)
    L.export_roots(sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else None)
    # Dans le .blend, les props sont alignes a cote de la salle pour etre editables.
    roots = [o for o in bpy.context.scene.objects if o.parent is None and o.name != "CdiRoomShell"]
    for i, r in enumerate(roots):
        r.location = L.g(9.0 + 3.5 * (i % 3), 0, -4.0 + 3.0 * (i // 3))
    L.save_blend("cdi_props")


main()
