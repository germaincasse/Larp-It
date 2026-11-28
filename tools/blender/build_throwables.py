"""Construit assets/models/blend/throwables.blend et exporte un .glb par objet racine :
microphone, tomato, tomato_splat, rose, paper_ball, banana (dans assets/models/).

Commande (depuis la racine du depot) :
  "C:/Program Files (x86)/Steam/steamapps/common/Blender/blender.exe" --background --factory-startup --python tools/blender/build_throwables.py

Le micro de l'orateur et les objets que le public lui lance. Tailles volontairement
grossies : ils doivent se lire de loin, en plein vol.
  Microphone  0.24 m, origine au milieu du manche (la ou la main le tient), +Y vers la boule
  Tomato      0.20 m de diametre, origine au centre
  TomatoSplat eclaboussure de 0.7 m a plat (plan XZ, normale +Y), 2 cm d'epaisseur,
              origine au centre, a la base
  Rose        0.45 m, tige le long de +Y, fleur en haut, origine a mi-hauteur
  PaperBall   0.16 m, origine au centre
  Banana      0.28 m, couchee le long de X, origine au centre
"""

import math
import os
import random
import sys

import bmesh
from mathutils import Matrix, Vector

sys.path.append(os.path.dirname(os.path.abspath(__file__)))
import larp_lib as L  # noqa: E402

RED_LO = (0.72, 0.04, 0.03)
RED_HI = (1.0, 0.16, 0.1)
GREEN_LO = (0.1, 0.42, 0.13)
GREEN_HI = (0.25, 0.68, 0.22)
SPLAT_H = 0.02


def build_microphone():
    b = L.MeshBuilder()
    # Manche : plus fin en bas, il s'evase vers la tete
    b.lathe([(0.0, -0.094), (0.013, -0.094), (0.017, -0.089), (0.0165, -0.06), (0.019, 0.03), (0.021, 0.074),
             (0.0245, 0.084), (0.0245, 0.093), (0.018, 0.098), (0.0, 0.098)], (0, 0, 0), (0.025, 0.025, 0.03),
            (0.13, 0.13, 0.15), "Satin", segments=18)
    b.cylinder(0.012, 0.012, 0.0035, (0, -0.09575, 0), (0.45, 0.46, 0.5), None, "Metal", segments=14, bevel=0.0)
    b.ring(0.0185, 0.015, 0.007, (0, -0.07, 0), (0.85, 0.08, 0.1), None, "Satin", segments=18)
    b.ring(0.0255, 0.02, 0.006, (0, 0.089, 0), (0.5, 0.51, 0.56), (0.75, 0.76, 0.8), "Metal", segments=18)

    # Boule grillagee : damier de deux gris, ceinture claire a l'equateur
    segments, rings, radius = 16, 8, 0.0275

    def grille(face):
        c = face.calc_center_median()
        u = int((math.atan2(c.y, c.x) % math.tau) / math.tau * segments)
        v = int(math.acos(max(-1.0, min(1.0, c.z / c.length))) / math.pi * rings)
        return (0.66, 0.67, 0.72) if (u + v) % 2 == 0 else (0.36, 0.37, 0.42)

    b.add(L.prim_sphere(radius, segments=segments, rings=rings), L.gxform((0, 0.115, 0)), (0.5, 0.5, 0.55), None,
          "Metal", grille)
    b.ring(0.0285, 0.025, 0.005, (0, 0.115, 0), (0.78, 0.79, 0.84), None, "Metal", segments=18)
    return b.to_object("Microphone")


def build_tomato():
    b = L.MeshBuilder()
    # Profil : une boule un peu aplatie, creusee en haut autour du pedoncule
    profile = [(0.0, -0.086)]
    for k in range(1, 14):
        phi = math.radians(-90.0 + 180.0 * k / 14.0)
        r = 0.1 * math.cos(phi) ** 0.8
        profile.append((r, 0.086 * math.sin(phi) - 0.013 * math.exp(-(r / 0.035) ** 2)))
    profile.append((0.0, 0.073))
    body = L.prim_lathe(profile, 30)
    # Cinq lobes peu marques : une tomate, pas une balle
    for v in body.verts:
        lobe = 1.0 + 0.03 * math.cos(5.0 * math.atan2(v.co.y, v.co.x))
        v.co.x *= lobe
        v.co.y *= lobe
    b.add(body, L.gxform((0, 0, 0)), RED_LO, RED_HI, "Glossy")
    # Pedoncule : cinq sepales en etoile et une queue
    for k in range(5):
        a = 72.0 * k
        rad = math.radians(a)
        b.sphere((0.012, 0.004, 0.032), (math.sin(rad) * 0.028, 0.079, math.cos(rad) * 0.028), GREEN_LO, GREEN_HI,
                 "Satin", rot=(12, a, 0), segments=8, rings=6)
    b.cylinder(0.007, 0.011, 0.034, (0, 0.089, 0), (0.08, 0.34, 0.1), GREEN_LO, "Satin", segments=8, bevel=0.002)
    return b.to_object("Tomato")


def prim_splat(outline: list, mean_radius: float) -> bmesh.types.BMesh:
    """Flaque bombee : `outline` = contour (x, y) Blender autour de l'origine, base a z = 0.
    Les anneaux interieurs se rapprochent d'un cercle : le bombe reste lisse sous les coulures."""
    bm = bmesh.new()
    levels = ((0.0, 1.0, 0.0), (0.12, 0.95, SPLAT_H * 0.6), (0.35, 0.82, SPLAT_H), (1.0, 0.42, SPLAT_H * 0.93))
    rings = []
    for (blend, shrink, z) in levels:
        ring = []
        for (x, y) in outline:
            length = math.hypot(x, y)
            k = (length + (mean_radius - length) * blend) * shrink / length
            ring.append(bm.verts.new((x * k, y * k, z)))
        rings.append(ring)
    count = len(outline)
    for r0, r1 in zip(rings, rings[1:]):
        for i in range(count):
            j = (i + 1) % count
            bm.faces.new((r0[i], r0[j], r1[j], r1[i]))
    top = bm.verts.new((0.0, 0.0, SPLAT_H * 0.9))
    for i in range(count):
        bm.faces.new((rings[-1][i], rings[-1][(i + 1) % count], top))
    bm.faces.new(rings[0][::-1])
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces[:])
    return bm


def build_tomato_splat():
    rnd = random.Random(11)
    b = L.MeshBuilder()
    count = 96
    phases = [rnd.uniform(0.0, math.tau) for _ in range(2)]
    # Sept coulures aux bouts ronds, reparties autour de la flaque
    lobes = [(math.tau * (k + rnd.uniform(-0.25, 0.25)) / 7.0, rnd.uniform(0.3, 0.75), rnd.uniform(0.17, 0.26))
             for k in range(7)]

    def body_radius(a):
        r = 0.55 + 0.05 * math.sin(2 * a + phases[0]) + 0.04 * math.sin(3 * a + phases[1])
        for (la, amp, width) in lobes:
            delta = (a - la + math.pi) % math.tau - math.pi
            r += amp * math.exp(-(delta / width) ** 2)
        return r

    raw = [(math.cos(math.tau * i / count) * body_radius(math.tau * i / count),
            math.sin(math.tau * i / count) * body_radius(math.tau * i / count)) for i in range(count)]
    xs, ys = [p[0] for p in raw], [p[1] for p in raw]
    scale = 0.7 / max(max(xs) - min(xs), max(ys) - min(ys))
    cx, cy = (max(xs) + min(xs)) / 2.0, (max(ys) + min(ys)) / 2.0
    # Le contour est recentre sur son emprise : `shift` ramene un point de la flaque dans ce repere
    shift = (-cx * scale, -cy * scale)
    outline = [(x * scale + shift[0], y * scale + shift[1]) for (x, y) in raw]
    mean_radius = 0.55 * scale

    def pulp(face):
        c = face.calc_center_median()
        if c.z > SPLAT_H * 0.85 and (c.to_2d() - Vector(shift)).length < mean_radius * 0.5:
            return (0.98, 0.26, 0.1)
        return (0.88, 0.07, 0.04) if c.z > SPLAT_H * 0.5 else (0.7, 0.03, 0.03)

    body = prim_splat([(x - shift[0], y - shift[1]) for (x, y) in outline], mean_radius)
    for v in body.verts:
        v.co.x += shift[0]
        v.co.y += shift[1]
    b.add(body, Matrix.Identity(4), RED_LO, RED_HI, "Glossy", pulp)

    def place(a, dist, y):
        """Point a `dist` du coeur de la flaque dans la direction a, en coordonnees Godot."""
        return (math.cos(a) * dist + shift[0], y, -(math.sin(a) * dist + shift[1]))

    # Gouttes projetees entre les coulures
    for k in range(7):
        a = (lobes[k][0] + lobes[(k + 1) % 7][0] + (math.tau if k == 6 else 0.0)) / 2.0 + rnd.uniform(-0.12, 0.12)
        dist = body_radius(a) * scale + rnd.uniform(0.05, 0.1)
        size = rnd.uniform(0.016, 0.034)
        pos = place(a, dist, 0.0)
        if max(abs(pos[0]), abs(pos[2])) + size > 0.35:
            continue
        b.sphere((size, 0.016, size * rnd.uniform(0.8, 1.25)), pos, (0.7, 0.03, 0.03), (0.92, 0.1, 0.06), "Glossy",
                 rot=(0, math.degrees(a), 0), segments=10, rings=6, hemisphere=True)
    # Pepins
    for _ in range(9):
        b.sphere((0.013, 0.0035, 0.008), place(rnd.uniform(0.0, math.tau), rnd.uniform(0.02, mean_radius * 0.42),
                                               SPLAT_H * 0.9),
                 (0.98, 0.84, 0.42), (1.0, 0.93, 0.6), "Satin", rot=(0, rnd.uniform(0, 360), 0), segments=8, rings=4)
    return b.to_object("TomatoSplat")


def build_rose():
    b = L.MeshBuilder()
    # Tige legerement courbe, de y -0.225 a la base de la fleur
    stem = [(0.012 * math.sin(t * math.pi), -0.225 + 0.37 * t, 0.0) for t in (0.0, 0.2, 0.4, 0.6, 0.8, 1.0)]
    b.tube(stem, [0.0075, 0.0075, 0.007, 0.007, 0.0065, 0.0065], (0, 0, 0), GREEN_LO, GREEN_HI, "Satin", sides=8)
    # Deux feuilles, de part et d'autre de la tige, vrillees pour se voir de partout
    for (yaw, y, tilt, roll) in ((25, -0.085, 32, 35), (205, 0.0, 38, -35)):
        reach = 0.052
        # Le centre de la feuille est a `reach` de la tige, le long de son grand axe (Blender -> Godot)
        along = L.grot(roll, yaw, tilt) @ Vector((reach, 0.0, 0.0))
        b.sphere((reach, 0.005, 0.026), (0.011 + along.x, y + along.z, -along.y), GREEN_LO, GREEN_HI, "Satin",
                 rot=(roll, yaw, tilt), segments=12, rings=6)
    # Calice vert sous la fleur
    b.cylinder(0.03, 0.008, 0.03, (0, 0.152, 0), GREEN_LO, GREEN_HI, "Satin", segments=10, bevel=0.003)
    # Fleur : un coeur serre et sombre, cinq petales releves, cinq petales ouverts
    b.sphere((0.027, 0.043, 0.027), (0, 0.182, 0), (0.42, 0.01, 0.04), (0.66, 0.03, 0.07), "Velvet", segments=12,
             rings=8)
    for k in range(5):
        a = 72.0 * k
        rad = math.radians(a)
        b.sphere((0.03, 0.035, 0.009), (math.sin(rad) * 0.027, 0.18, math.cos(rad) * 0.027), (0.66, 0.03, 0.06),
                 (0.92, 0.09, 0.13), "Velvet", rot=(16, a, 0), segments=10, rings=6)
        a += 36.0
        rad = math.radians(a)
        b.sphere((0.036, 0.03, 0.009), (math.sin(rad) * 0.044, 0.168, math.cos(rad) * 0.044), (0.8, 0.04, 0.08),
                 (1.0, 0.16, 0.2), "Velvet", rot=(42, a, 0), segments=10, rings=6)
    return b.to_object("Rose")


def build_paper_ball():
    rnd = random.Random(5)
    bm = bmesh.new()
    bmesh.ops.create_icosphere(bm, subdivisions=3, radius=1.0)
    # Froissage : de grands creux, puis un bruit fin sur chaque sommet
    dents = [(Vector((rnd.uniform(-1, 1), rnd.uniform(-1, 1), rnd.uniform(-1, 1))).normalized(),
              rnd.uniform(0.12, 0.3)) for _ in range(9)]
    for v in bm.verts:
        direction = v.co.normalized()
        depth = 0.0
        for (axis, amount) in dents:
            angle = direction.angle(axis)
            if angle < 0.6:
                depth = max(depth, amount * (1.0 - angle / 0.6))
        v.co = direction * (1.0 - depth) * rnd.uniform(0.84, 1.0)
    extent = max(max(abs(c) for c in v.co) for v in bm.verts)
    bmesh.ops.scale(bm, vec=(0.08 / extent,) * 3, verts=bm.verts[:])
    bm.faces.index_update()
    shades = {}

    def crumple(face):
        # Chaque facette a son gris : les plis se lisent meme sous une lumiere plate
        if face.index not in shades:
            k = rnd.uniform(0.7, 1.0)
            shades[face.index] = (k, k, min(1.0, k * 1.04))
        return shades[face.index]

    b = L.MeshBuilder()
    b.add(bm, Matrix.Identity(4), (1, 1, 1), None, "Matte", crumple)
    obj = b.to_object("PaperBall")
    # Facettes nettes : du papier froisse, pas une boule lisse
    obj.data.shade_flat()
    return obj


def build_banana():
    b = L.MeshBuilder()
    # Arc de cercle dans le plan XY, bouts releves ; rayon du fruit variable le long de l'arc
    curve = 0.2
    span = math.radians(41.0)
    table = [(-1.0, 0.0), (-0.985, 0.006), (-0.93, 0.011), (-0.8, 0.0165), (-0.5, 0.0195), (0.0, 0.0205),
             (0.45, 0.0195), (0.72, 0.016), (0.82, 0.01), (0.86, 0.0065), (0.985, 0.006), (1.0, 0.0)]

    def radius_at(t):
        for (t0, r0), (t1, r1) in zip(table, table[1:]):
            if t0 <= t <= t1:
                return r0 + (r1 - r0) * (t - t0) / (t1 - t0)
        return 0.0

    # Les points du tableau (changements de section) plus des points reguliers (courbe lisse)
    ts = sorted(set([t for (t, _r) in table] + [round(-0.7 + 0.1 * k, 3) for k in range(14)]))
    radii = [radius_at(t) for t in ts]
    points = [(curve * math.sin(span * t), curve * (1.0 - math.cos(span * t)), 0.0) for t in ts]
    low = min(p[1] - r for p, r in zip(points, radii))
    high = max(p[1] + r for p, r in zip(points, radii))
    half = max(abs(p[0]) for p in points)
    points = [(p[0] * 0.14 / half, p[1] - (low + high) / 2.0, 0.0) for p in points]

    def peel(face):
        x = face.calc_center_median().x
        if x < -0.128:
            return (0.2, 0.13, 0.06)        # bout noirci
        if x > 0.113:
            return (0.42, 0.36, 0.12)       # queue
        return (0.99, 0.84, 0.14) if face.normal.z > -0.2 else (0.93, 0.7, 0.08)

    b.tube(points, radii, (0, 0, 0), (1, 0.85, 0.15), None, "Satin", sides=6, face_colors=peel)
    return b.to_object("Banana")


def main():
    L.reset_scene()
    build_microphone()
    build_tomato()
    build_tomato_splat()
    build_rose()
    build_paper_ball()
    build_banana()
    L.layout_roots(0.6)
    L.save_blend("throwables")
    L.export_roots()


main()
