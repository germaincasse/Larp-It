"""Construit assets/models/blend/throwables.blend et exporte un .glb par objet racine :
microphone, tomato, tomato_splat, rose, paper_ball, banana (dans assets/models/).

Commande (depuis la racine du depot) :
  "C:/Program Files (x86)/Steam/steamapps/common/Blender/blender.exe" --background --factory-startup --python tools/blender/build_throwables.py

Le micro de l'orateur et les objets que le public lui lance. Tailles volontairement
grossies : ils doivent se lire de loin, en plein vol.
  Microphone  0.24 m, origine au milieu du manche (la ou la main le tient), +Y vers la boule
  Tomato      0.20 m de diametre, origine au centre
  TomatoSplat eclaboussure de 0.7 m a plat (plan XZ, normale +Y), 2 cm d'epaisseur,
              origine au centre, a la base (decor de la capsule Steam)
  assets/images/decals/tomato_splat_*.png : textures du decal de tache laisse en jeu
              (scenes/talk/tomato_splat.tscn), coulures et pepins comme le modele
  assets/icons/throw/splat.svg : tache plein ecran du joueur touche en pleine tete
  Rose        0.45 m, tige le long de +Y, fleur en haut, origine a mi-hauteur
  PaperBall   0.16 m, origine au centre
  Banana      peau de banane ouverte, posee a plat (queue vers +Y) : 0.29 x 0.12 x 0.27 m,
              origine sur l'axe de la base, a mi-hauteur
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


SPLAT_TEX = 512
SPLAT_TEX_DIR = os.path.join(L.REPO, "assets", "images", "decals")


def splat_pieces(rnd: random.Random) -> list:
    """Morceaux de la tache vue de dessus, dans le carre [-1, 1] : des capsules effilees
    (ax, ay, bx, by, rayon en a, rayon en b), une boule quand a == b. Un coeur bosse, des
    coulures de longueurs inegales (certaines finies par une goutte), des gouttes isolees."""
    pieces = [(0.0, 0.0, 0.0, 0.0, 0.48, 0.48)]
    for k in range(7):
        a = math.tau * k / 7.0 + rnd.uniform(-0.35, 0.35)
        d = rnd.uniform(0.1, 0.24)
        r = rnd.uniform(0.26, 0.36)
        pieces.append((math.cos(a) * d, math.sin(a) * d, math.cos(a) * d, math.sin(a) * d, r, r))
    count = 10
    for k in range(count):
        a = math.tau * (k + rnd.uniform(-0.35, 0.35)) / count
        reach = rnd.uniform(0.42, 0.56) if k % 3 == 1 else rnd.uniform(0.52, 0.78)
        bend = rnd.uniform(-0.12, 0.12)
        root, tip = rnd.uniform(0.11, 0.15), rnd.uniform(0.038, 0.056)
        # Coulure legerement courbe : deux capsules, la seconde deviee de `bend`
        mid = 0.25 + (reach - 0.25) * 0.55
        p0 = (math.cos(a) * 0.25, math.sin(a) * 0.25)
        p1 = (math.cos(a) * mid, math.sin(a) * mid)
        p2 = (math.cos(a + bend) * reach, math.sin(a + bend) * reach)
        r_mid = root * 0.55 + tip * 0.45
        pieces.append((p0[0], p0[1], p1[0], p1[1], root, r_mid))
        pieces.append((p1[0], p1[1], p2[0], p2[1], r_mid, tip))
        if rnd.random() < 0.7:
            # Goutte au bout, un peu plus grosse que le col
            blob = rnd.uniform(0.062, 0.095)
            end = reach + blob * 0.35
            pieces.append((math.cos(a + bend) * end, math.sin(a + bend) * end,
                           math.cos(a + bend) * end, math.sin(a + bend) * end, blob, blob))
        # Gouttes projetees au-dela, entre les coulures, parfois etirees dans le sens du jet
        b_a = a + math.tau / count / 2.0 + rnd.uniform(-0.12, 0.12)
        if rnd.random() < 0.75:
            d = rnd.uniform(0.62, 0.92)
            r = rnd.uniform(0.022, 0.055)
            stretch = rnd.uniform(0.0, 0.06)
            pieces.append((math.cos(b_a) * d, math.sin(b_a) * d, math.cos(b_a) * (d + stretch),
                           math.sin(b_a) * (d + stretch), r, r * 0.7))
    return pieces


def build_tomato_splat_textures():
    """Textures du decal de tache (scenes/talk/tomato_splat.tscn) : couleur avec alpha,
    normales (convention OpenGL, Y vers le haut de l'image) et ORM (brillance humide).
    Calculees ici plutot que dessinees : la forme reste reglable dans ce script."""
    import bpy
    import numpy as np

    rnd = random.Random(23)
    n = SPLAT_TEX
    ys, xs = np.mgrid[0:n, 0:n].astype(np.float64)
    u = (xs + 0.5) / n * 2.0 - 1.0
    v = (ys + 0.5) / n * 2.0 - 1.0
    field = np.zeros((n, n))
    for (ax, ay, bx, by, ra, rb) in splat_pieces(rnd):
        # Point le plus proche sur le segment ab, rayon interpole le long du segment
        dx, dy = bx - ax, by - ay
        length2 = dx * dx + dy * dy
        t = np.clip(((u - ax) * dx + (v - ay) * dy) / length2, 0.0, 1.0) if length2 > 1e-9 else 0.0
        r = ra + (rb - ra) * t
        d2 = ((u - ax - dx * t) ** 2 + (v - ay - dy * t) ** 2) / (r * r)
        c = np.where(d2 < 1.0, (1.0 - d2) ** 2, 0.0)
        # Moitie somme (les morceaux fusionnent), moitie maximum (pas de bourrelet aux jonctions)
        field = 0.5 * (field + c + np.maximum(field, c))
    threshold = 0.32
    gy, gx = np.gradient(field)
    grad = np.maximum(np.hypot(gx, gy), 1e-6)
    # Bord anti-crenele sur un pixel : distance au seuil divisee par la pente du champ
    edge = (field - threshold) / grad
    alpha = np.clip(edge + 0.5, 0.0, 1.0)
    inside = np.clip(field - threshold, 0.0, None)
    # Epaisseur : bombee sur les bords (tension de surface), plate au coeur
    height = 1.0 - np.exp(-inside * 5.0)
    # Pulpe : petites bosses et pepins dans le coeur epais
    pulp = np.zeros((n, n))
    seeds = np.zeros((n, n))
    for _ in range(28):
        a, d = rnd.uniform(0.0, math.tau), rnd.uniform(0.0, 0.3)
        cx, cy, r = math.cos(a) * d, math.sin(a) * d, rnd.uniform(0.04, 0.09)
        d2 = ((u - cx) ** 2 + (v - cy) ** 2) / (r * r)
        pulp += np.where(d2 < 1.0, (1.0 - d2) ** 2, 0.0) * rnd.uniform(0.4, 1.0)
    for _ in range(11):
        a, d = rnd.uniform(0.0, math.tau), rnd.uniform(0.04, 0.3)
        cx, cy = math.cos(a) * d, math.sin(a) * d
        rot = rnd.uniform(0.0, math.pi)
        du, dv = u - cx, v - cy
        pu = du * math.cos(rot) + dv * math.sin(rot)
        pv = -du * math.sin(rot) + dv * math.cos(rot)
        d2 = (pu / 0.028) ** 2 + (pv / 0.016) ** 2
        seeds = np.maximum(seeds, np.clip(1.5 - d2 * 1.5, 0.0, 1.0))
    core = np.clip(inside * 1.6, 0.0, 1.0)
    pulp = np.clip(pulp, 0.0, 1.0) * core
    seeds *= core
    relief = height * 0.9 + pulp * 0.25 + seeds * 0.12

    def toward(color, target, t):
        t = t[..., None]
        return color * (1.0 - t) + np.array(target) * t

    # Rouge sombre sur le liseret, rouge vif dans l'epaisseur, pulpe orangee, pepins jaunes
    rim = np.clip(edge / 6.0, 0.0, 1.0)
    color = toward(np.full((n, n, 3), (0.42, 0.0, 0.01)), (0.78, 0.04, 0.03), rim)
    color = toward(color, (0.9, 0.1, 0.05), np.clip(height * 1.3, 0.0, 1.0) * 0.8)
    color = toward(color, (0.98, 0.3, 0.1), pulp * 0.75)
    color = toward(color, (1.0, 0.86, 0.45), seeds)
    rgba = np.dstack([color, alpha])

    hy, hx = np.gradient(relief)
    strength = n / 18.0
    nx, ny, nz = -hx * strength, hy * strength, np.ones((n, n))
    length = np.sqrt(nx * nx + ny * ny + nz * nz)
    normal = np.dstack([nx / length * 0.5 + 0.5, ny / length * 0.5 + 0.5, nz / length * 0.5 + 0.5,
                        np.ones((n, n))])
    # ORM : occlusion pleine, rugosite basse (aspect mouille), pas de metal
    orm = np.dstack([np.ones((n, n)), 0.28 - seeds * 0.1, np.zeros((n, n)), np.ones((n, n))])

    os.makedirs(SPLAT_TEX_DIR, exist_ok=True)
    outputs = (("tomato_splat_albedo", rgba, "sRGB"), ("tomato_splat_normal", normal, "Non-Color"),
               ("tomato_splat_orm", orm, "Non-Color"))
    for name, pixels, colorspace in outputs:
        img = bpy.data.images.new(name, n, n, alpha=True)
        img.colorspace_settings.name = colorspace
        # Blender range les lignes de bas en haut : on retourne le tableau (ligne 0 = haut)
        img.pixels.foreach_set(np.flipud(pixels).astype(np.float32).ravel())
        path = os.path.join(SPLAT_TEX_DIR, name + ".png")
        img.filepath_raw = path
        img.file_format = "PNG"
        img.save()
        bpy.data.images.remove(img)
        print("[larp] png :", path)


def build_face_splat_svg():
    """Tache sur l'ecran du joueur touche en pleine tete (assets/icons/throw/splat.svg,
    teintee en rouge par le HUD) : contour organique a coulures, gouttes autour, degrade
    de gris pour le relief. Vectoriel pour rester net en plein ecran."""
    rnd = random.Random(5)
    size, c = 256.0, 128.0
    lobes = []
    count = 9
    for k in range(count):
        a = math.tau * (k + rnd.uniform(-0.3, 0.3)) / count
        lobes.append((a, rnd.uniform(0.18, 0.42) if k % 3 else rnd.uniform(0.08, 0.16), rnd.uniform(0.08, 0.12)))
    phases = [rnd.uniform(0.0, math.tau) for _ in range(3)]

    def radius(a):
        r = 0.36 + 0.025 * math.sin(3 * a + phases[0]) + 0.018 * math.sin(5 * a + phases[1]) \
            + 0.008 * math.sin(11 * a + phases[2])
        for (la, amp, width) in lobes:
            d = (a - la + math.pi) % math.tau - math.pi
            r += amp * math.exp(-(d / width) ** 2)
        return r * c * 0.92

    pts = []
    for i in range(240):
        a = math.tau * i / 240
        r = radius(a)
        pts.append("%.1f %.1f" % (c + math.cos(a) * r, c + math.sin(a) * r))
    shapes = ['<path d="M%s Z" fill="url(#g)" stroke="#9a9a9a" stroke-width="2.5" stroke-linejoin="round"/>'
              % " L".join(pts)]
    # Goutte ronde au bout de chaque longue coulure, puis gouttes isolees entre elles
    for (la, amp, width) in lobes:
        if amp < 0.17:
            continue
        r = radius(la) - 3.0
        blob = 4.0 + amp * 14.0
        shapes.append('<circle cx="%.1f" cy="%.1f" r="%.1f" fill="url(#g)" stroke="#9a9a9a" stroke-width="2"/>'
                      % (c + math.cos(la) * r, c + math.sin(la) * r, blob))
    for k in range(count):
        a = (lobes[k][0] + lobes[(k + 1) % count][0] + (math.tau if k == count - 1 else 0.0)) / 2.0
        a += rnd.uniform(-0.1, 0.1)
        d = min(radius(a) + rnd.uniform(14.0, 30.0), c - 8.0)
        rx = rnd.uniform(2.5, 6.0)
        shapes.append('<ellipse cx="%.1f" cy="%.1f" rx="%.1f" ry="%.1f" transform="rotate(%.1f %.1f %.1f)" '
                      'fill="url(#g)"/>' % (c + math.cos(a) * d, c + math.sin(a) * d, rx * 1.5, rx,
                                            math.degrees(a), c + math.cos(a) * d, c + math.sin(a) * d))
    svg = ('<svg xmlns="http://www.w3.org/2000/svg" width="%d" height="%d" viewBox="0 0 %d %d">\n'
           '  <defs><radialGradient id="g" gradientUnits="userSpaceOnUse" cx="%.0f" cy="%.0f" r="%.0f">'
           '<stop offset="0" stop-color="#ffffff"/><stop offset="0.45" stop-color="#f4f4f4"/>'
           '<stop offset="1" stop-color="#c4c4c4"/></radialGradient></defs>\n  %s\n</svg>\n'
           % (size, size, size, size, c, c, c, "\n  ".join(shapes)))
    path = os.path.join(L.REPO, "assets", "icons", "throw", "splat.svg")
    with open(path, "w", encoding="utf-8", newline="\n") as f:
        f.write(svg)
    print("[larp] svg :", path)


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


PEEL_YELLOW = (0.99, 0.84, 0.14)
PEEL_YELLOW_LO = (0.9, 0.66, 0.07)
PEEL_CREAM = (1.0, 0.95, 0.76)
# Sommet de la base, la ou sort la queue
PEEL_TOP = 0.075


def lerp_table(table, t):
    for (t0, v0), (t1, v1) in zip(table, table[1:]):
        if t0 <= t <= t1:
            return v0 + (v1 - v0) * (t - t0) / (t1 - t0)
    return table[-1][1]


def prim_peel_strip(a_deg: float, reach: float, lift: float, nu: int = 26, nv: int = 6) -> bmesh.types.BMesh:
    """Laniere de peau qui part du haut de la base, retombe en arc jusqu'au sol et releve le
    bout. Coordonnees Godot converties en Blender ; couche d'entiers "side" par face : 0 =
    dehors (jaune), 1 = dedans (creme), 2 = tranche."""
    a = math.radians(a_deg)
    radial = Vector((math.sin(a), 0.0, -math.cos(a)))
    across = Vector((math.cos(a), 0.0, math.sin(a)))
    # Arc de Bezier (distance a l'axe, hauteur) : sort de la base en montant un peu, puis
    # tombe et s'etale a plat. Le bout se releve : on voit le dedans creme, comme une peau.
    ctrl = ((0.022, 0.052), (0.072, 0.08), (0.105 * reach, 0.006), (0.155 * reach, 0.006))
    widths = [(0.0, 0.05), (0.3, 0.068), (0.62, 0.062), (0.9, 0.04)]
    thick = 0.0055

    def center(u):
        k = 1.0 - u
        d = k ** 3 * ctrl[0][0] + 3 * k * k * u * ctrl[1][0] + 3 * k * u * u * ctrl[2][0] + u ** 3 * ctrl[3][0]
        y = k ** 3 * ctrl[0][1] + 3 * k * k * u * ctrl[1][1] + 3 * k * u * u * ctrl[2][1] + u ** 3 * ctrl[3][1]
        t = min(max((u - 0.76) / 0.24, 0.0), 1.0)
        return radial * (d + lift * 0.3 * t * t) + Vector((0.0, y + lift * t * t, 0.0))

    def half_width(u):
        # Bout arrondi en demi-cercle : un bout carre ou creuse se lit comme une morsure
        if u <= 0.9:
            return lerp_table(widths, u) / 2.0
        e = (u - 0.9) / 0.1
        return max(widths[-1][1] / 2.0 * math.sqrt(max(1.0 - e * e, 0.0)), 0.0025)

    bm = bmesh.new()
    side = bm.faces.layers.int.new("side")
    outer, inner = [], []
    for i in range(nu + 1):
        # Pas plus fin vers le bout, pour l'arrondi
        u = 1.0 - (1.0 - i / nu) ** 1.3
        c = center(u)
        tangent = center(min(u + 0.01, 1.0)) - center(max(u - 0.01, 0.0))
        normal = across.cross(tangent).normalized()
        half = half_width(u)
        # Section bombee : les bords se rabattent vers le dedans (morceau du tube du fruit).
        # Le bout s'aplatit : vu de face, une gouttiere y dessinerait une encoche.
        flat = min(max((u - 0.78) / 0.22, 0.0), 1.0)
        cup = 0.011 * (1.0 - 0.45 * u) * (1.0 - flat * flat)
        row_o, row_i = [], []
        for j in range(nv + 1):
            v = -1.0 + 2.0 * j / nv
            p = c + across * (v * half) - normal * (cup * v * v)
            q = p - normal * thick
            row_o.append(bm.verts.new(L.g(p.x, p.y, p.z)))
            row_i.append(bm.verts.new(L.g(q.x, q.y, q.z)))
        outer.append(row_o)
        inner.append(row_i)
    for i in range(nu):
        for j in range(nv):
            bm.faces.new((outer[i][j], outer[i + 1][j], outer[i + 1][j + 1], outer[i][j + 1]))[side] = 0
            bm.faces.new((inner[i][j + 1], inner[i + 1][j + 1], inner[i + 1][j], inner[i][j]))[side] = 1
        for j in (0, nv):
            bm.faces.new((outer[i][j], inner[i][j], inner[i + 1][j], outer[i + 1][j]))[side] = 2
    for i in (0, nu):
        for j in range(nv):
            bm.faces.new((outer[i][j], outer[i][j + 1], inner[i][j + 1], inner[i][j]))[side] = 2
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces[:])
    return bm


def strip_side(strip: bmesh.types.BMesh, keep) -> bmesh.types.BMesh:
    """Copie d'une laniere reduite aux faces dont la couche "side" passe le filtre `keep`."""
    part = strip.copy()
    layer = part.faces.layers.int["side"]
    bmesh.ops.delete(part, geom=[f for f in part.faces if not keep(f[layer])], context="FACES")
    return part


def build_banana():
    """Peau de banane vide posee a plat : petite base d'ou sort la queue, trois lanieres qui
    retombent autour. Elle doit se lire d'un coup d'oeil au sol (elle fait glisser)."""
    b = L.MeshBuilder()
    # Lanieres d'inegales longueurs, pas tout a fait a 120 degres : une vraie peau jetee
    strips = [prim_peel_strip(a, reach, lift) for (a, reach, lift) in
              ((8.0, 1.0, 0.022), (128.0, 0.88, 0.014), (241.0, 1.08, 0.03))]
    # Base : le bout de la peau reste entier, il se resserre vers la queue
    base = L.prim_lathe([(0.0, 0.036), (0.02, 0.037), (0.029, 0.044), (0.033, 0.053), (0.031, 0.062),
                         (0.025, 0.069), (0.016, 0.074), (0.0, PEEL_TOP)], 14)
    stem = L.prim_tube([L.g(*p) for p in ((0.0, 0.066, 0.0), (0.002, 0.084, 0.0), (0.008, 0.099, 0.0),
                                          (0.017, 0.11, 0.0))], [0.0105, 0.0095, 0.0085, 0.0085], 8)
    cut = L.prim_cylinder(0.0075, 0.0085, 0.004, 10, 0.0)
    # Origine au centre de la boite englobante, sur l'axe de la base : la peau tourne sur
    # elle-meme en vol comme l'ancienne banane.
    zs = [v.co.z for part in strips + [base, stem] for v in part.verts]
    low, high = min(zs), max(zs)
    drop = Matrix.Translation((0.0, 0.0, -(low + high) / 2.0))
    # Chaque laniere en deux pieces a degrade (dehors jaune, dedans et tranche creme) plutot
    # qu'une couleur par face : les sommets restent partages, le .glb reste leger.
    for strip in strips:
        b.add(strip_side(strip, lambda side: side == 0), drop, PEEL_YELLOW_LO, PEEL_YELLOW, "Satin")
        b.add(strip_side(strip, lambda side: side != 0), drop, tuple(c * 0.9 for c in PEEL_CREAM), PEEL_CREAM,
              "Satin")
        strip.free()
    b.add(base, drop, PEEL_YELLOW_LO, PEEL_YELLOW, "Satin")
    b.add(stem, drop, (0.5, 0.44, 0.15), (0.34, 0.25, 0.09), "Satin")
    # Bout coupe de la queue, plus sombre
    tip = Vector((0.017, 0.11, 0.0)) - Vector((0.008, 0.099, 0.0))
    b.add(cut, drop @ L.gxform((0.017, 0.11, 0.0)) @ Vector((0.0, 0.0, 1.0)).rotation_difference(
        L.g(*tip).normalized()).to_matrix().to_4x4(), (0.16, 0.1, 0.05), None, "Satin")
    return b.to_object("Banana")


def main():
    L.reset_scene()
    build_microphone()
    build_tomato()
    build_tomato_splat()
    build_tomato_splat_textures()
    build_face_splat_svg()
    build_rose()
    build_paper_ball()
    build_banana()
    L.layout_roots(0.6)
    L.save_blend("throwables")
    L.export_roots()


main()
