"""Construit assets/models/blend/avatar.blend et exporte assets/models/avatar.glb.

Commande (depuis la racine du depot) :
  "C:/Program Files (x86)/Steam/steamapps/common/Blender/blender.exe" --background --factory-startup --python tools/blender/build_avatar.py

Le personnage est un pion de messagerie instantanee : une tete spherique posee sur un
corps en cloche, d'un seul volume, sans membres ni visage. Origine = centre de la base,
au sol ; avant = -Z Godot (+Y Blender).

Hierarchie (les noms sont lus par scenes/world/avatar.gd, ne pas les renommer) :
  Avatar
    Body (pivot a la base)              corps en cloche, se penche vers le regard
      Head (pivot au centre de la tete) sphere ; tourne et s'incline avec le regard
        Hats                             cap, propeller(/Blades), cone, tophat, crown, party, pan, headphones,
                                         chef, cowboy, pirate, detective, viking, witch, wizard, halo,
                                         beanie, hardhat, beret, graduate, santa, bunny, jester, captain,
                                         unicorn, devil, mushroom, duck, fez
      LaserPivot (hauteur d'epaule)      tourne avec le regard
        LaserPointer/LaserTip            pointeur qui flotte a droite du corps
      PhonePivot (hauteur de poitrine)   tourne avec le regard (lacet seulement)
        Phone                            telephone qui flotte devant le pion, ecran vers la tete
Les surfaces "BeanBody" sont teintees par joueur dans Godot (bean_body.tres).
"""

import math
import os
import sys

sys.path.append(os.path.dirname(os.path.abspath(__file__)))
import larp_lib as L  # noqa: E402
import bmesh  # noqa: E402
from mathutils import Matrix, Vector  # noqa: E402

# Cotes de reference (metres, reprises dans avatar.gd et les CameraPoint des scenes)
HEAD_Y = 0.89       # centre de la tete au-dessus de la base
HEAD_R = 0.25
LASER_Y = 0.6       # hauteur d'epaule du pointeur
PHONE_Y = 0.54      # hauteur de poitrine du telephone
PHONE_AHEAD = 0.40  # distance du telephone devant l'axe du corps
S = HEAD_R / 0.27   # les chapeaux ont ete dessines pour un crane de 0.27 m

# Profil de la cloche (rayon, hauteur) de bas en haut : base plate au bord arrondi,
# flancs qui se resserrent, epaules arrondies. Rayon de base 0.295 : le pion tient entre
# les accoudoirs des fauteuils (0.31 m) et devant le dossier des chaises.
BODY_PROFILE = [
    (0.0, 0.0), (0.25, 0.0), (0.285, 0.015), (0.295, 0.05), (0.29, 0.12), (0.27, 0.25),
    (0.235, 0.40), (0.195, 0.53), (0.155, 0.62), (0.1, 0.685), (0.0, 0.71),
]

BEAN_LOW = (0.6, 0.6, 0.66)     # bas du degrade (multiplie par la couleur joueur)
BEAN_HIGH = (1.0, 1.0, 1.0)
WHITE = (1.0, 1.0, 1.0)


def build_pawn(root):
    b = L.MeshBuilder()
    b.lathe(BODY_PROFILE, (0, 0, 0), BEAN_LOW, BEAN_HIGH, "BeanBody", segments=28)
    body = b.to_object("Body", root)
    b = L.MeshBuilder()
    # La tete prolonge le degrade du corps (du gris clair en bas au blanc en haut).
    b.sphere((HEAD_R, HEAD_R, HEAD_R), (0, 0, 0), (0.85, 0.85, 0.88), BEAN_HIGH, "BeanBody", segments=28, rings=14)
    head = b.to_object("Head", body, (0, HEAD_Y, 0))
    hats = L.empty("Hats", head, (0, 0, 0))
    build_hats(hats)

    pivot = L.empty("LaserPivot", body, (0, LASER_Y, 0))
    b = L.MeshBuilder()
    b.cylinder(0.018, 0.018, 0.22, (0, 0, 0), (0.15, 0.15, 0.18), (0.35, 0.35, 0.4), "Metal", rot=(90, 0, 0),
               segments=12)
    b.sphere((0.024, 0.024, 0.024), (0, 0, -0.11), (1, 0.1, 0.1), None, "EmitRed", segments=12, rings=6)
    laser = b.to_object("LaserPointer", pivot, (0.38, 0, -0.08))
    L.empty("LaserTip", laser, (0, 0, -0.13), size=0.03)

    # Telephone : il flotte devant la poitrine, bascule vers l'arriere pour que son ecran
    # (+Z de l'objet) regarde le centre de la tete, comme un telephone qu'on lit.
    phone_pivot = L.empty("PhonePivot", body, (0, PHONE_Y, 0))
    tilt = math.degrees(math.atan2(HEAD_Y - PHONE_Y, PHONE_AHEAD))
    L.build_phone("Phone", phone_pivot, (0, 0, -PHONE_AHEAD), (-tilt, 0, 0))
    return body


# ---------------------------------------------------------------------------
# Outils des chapeaux. Coordonnees Godot, dessinees pour un crane de 0.27 m centre a
# l'origine (recalees par S a l'export). Chaque piece deborde un peu dans sa voisine ou
# dans le crane : aucun jour entre deux morceaux, aucune piece qui flotte.
# ---------------------------------------------------------------------------

WHITE_LO, WHITE_HI = (0.86, 0.87, 0.9), (1.0, 1.0, 1.0)
GOLD_LO, GOLD_HI = (0.85, 0.5, 0.05), (1.0, 0.85, 0.25)


def smooth(t: float) -> float:
    t = min(max(t, 0.0), 1.0)
    return t * t * (3.0 - 2.0 * t)


def around(a_deg, r, y):
    """Point a l'angle a (0 = devant, -Z Godot ; sens horaire vu de dessus) sur un cercle."""
    a = math.radians(a_deg)
    return (math.sin(a) * r, y, -math.cos(a) * r)


def gp(co) -> Vector:
    """Point Blender vers Godot (inverse de L.g)."""
    return Vector((co.x, co.z, -co.y))


def deform(bm, fn):
    """Deplace chaque sommet d'une piece : fn(Vector Godot) -> Vector Godot."""
    for v in bm.verts:
        p = fn(gp(v.co))
        v.co = L.g(p.x, p.y, p.z)
    return bm


def rounded(profile, bevel=0.012, steps=3):
    """Arrondit les angles d'un profil de lathe [(rayon, hauteur), ...] : biseaux lisses au
    lieu d'aretes vives. Un point (r, y, b) impose son propre rayon d'arrondi b."""
    pts = [Vector((p[0], p[1])) for p in profile]
    out = [(pts[0].x, pts[0].y)]
    for i in range(1, len(pts) - 1):
        p, a, c = pts[i], pts[i - 1], pts[i + 1]
        bev = profile[i][2] if len(profile[i]) > 2 else bevel
        d = min(bev, (a - p).length * 0.45, (c - p).length * 0.45)
        if d < 1e-5:
            out.append((p.x, p.y))
            continue
        p0 = p + (a - p).normalized() * d
        p1 = p + (c - p).normalized() * d
        for k in range(steps + 1):
            t = k / steps
            q = p0 * ((1 - t) ** 2) + p * (2 * (1 - t) * t) + p1 * (t * t)
            out.append((q.x, q.y))
    out.append((pts[-1].x, pts[-1].y))
    return out


def dome(r, h, y0, steps=8):
    """Quart d'ellipse du bord (r, y0) au sommet (0, y0 + h), pour une calotte en lathe."""
    pts = [(r * math.cos(math.pi / 2 * k / steps), y0 + h * math.sin(math.pi / 2 * k / steps)) for k in range(steps)]
    return pts + [(0.0, y0 + h)]


def lathe(profile, segments=32):
    return L.prim_lathe(profile, segments)


def ribs(bm, count, amp, weight=None):
    """Cotes verticales (tricot, plis) : module le rayon autour de l'axe vertical.
    weight(Vector Godot) -> 0..1 dose l'effet selon la hauteur."""
    for v in bm.verts:
        r = math.hypot(v.co.x, v.co.y)
        if r < 1e-6:
            continue
        a = math.atan2(v.co.y, v.co.x)
        w = 1.0 if weight is None else weight(gp(v.co))
        k = 1.0 + amp * w * math.cos(count * a)
        v.co.x *= k
        v.co.y *= k
    return bm


def lumps(direction: Vector, seed: float) -> float:
    """Bruit doux et deterministe sur la sphere unite (pompons, fourrure)."""
    d = direction
    return (math.sin(5.0 * d.x + seed) * math.sin(5.0 * d.y + 2.0 * seed) * math.sin(5.0 * d.z + 3.0 * seed)
            + 0.5 * math.sin(9.0 * d.x + 4.0 * seed) * math.sin(9.0 * d.z + seed))


def fluffy(bm, amp=0.14, seed=0.0):
    """Pompon : sphere centree sur l'origine, bosselee."""
    for v in bm.verts:
        if v.co.length > 1e-6:
            v.co *= 1.0 + amp * lumps(v.co.normalized(), seed)
    return bm


def fluffy_torus(bm, major, amp=0.25, seed=0.0):
    """Bordure de fourrure : tore a plat centre sur l'origine, bossele autour de son ame."""
    for v in bm.verts:
        flat = Vector((v.co.x, v.co.y, 0.0))
        if flat.length < 1e-6:
            continue
        core = flat.normalized() * major
        off = v.co - core
        v.co = core + off * (1.0 + amp * lumps(v.co.normalized(), seed))
    return bm


def squash(bm, sx=1.0, sy=1.0, sz=1.0):
    """Ecrase une piece le long de ses axes Godot avant placement (aplatir un tore, une oreille)."""
    for v in bm.verts:
        v.co = Vector((v.co.x * sx, v.co.y * sz, v.co.z * sy))
    return bm


def aligned(pos, normal, spin=0.0) -> Matrix:
    """Repere pose sur une surface : l'axe Z Blender de la piece suit `normal` (Godot)."""
    n = L.g(*normal).normalized()
    q = Vector((0.0, 0.0, 1.0)).rotation_difference(n)
    return Matrix.Translation(L.g(*pos)) @ q.to_matrix().to_4x4() @ Matrix.Rotation(spin, 4, "Z")


def sheet(fn, nu, nv, thick, closed_u=False):
    """Feuille epaisse (visiere, bord de chapeau) : fn(u, v) -> Vector Godot, u et v dans
    [0, 1]. L'epaisseur part sous la face dP/du x dP/dv."""
    count_u = nu if closed_u else nu + 1
    grid = [[fn(i / nu, j / nv) for j in range(nv + 1)] for i in range(count_u)]

    def at(i, j):
        if closed_u:
            i %= count_u
        else:
            i = min(max(i, 0), count_u - 1)
        return grid[i][min(max(j, 0), nv)]

    bm = bmesh.new()
    top, bottom = [], []
    for i in range(count_u):
        row_t, row_b = [], []
        for j in range(nv + 1):
            du = at(i + 1, j) - at(i - 1, j)
            dv = at(i, j + 1) - at(i, j - 1)
            n = du.cross(dv)
            n = n.normalized() if n.length > 1e-9 else Vector((0.0, 1.0, 0.0))
            p = grid[i][j]
            q = p - n * thick
            row_t.append(bm.verts.new(L.g(p.x, p.y, p.z)))
            row_b.append(bm.verts.new(L.g(q.x, q.y, q.z)))
        top.append(row_t)
        bottom.append(row_b)
    spans = count_u if closed_u else count_u - 1
    for i in range(spans):
        k = (i + 1) % count_u
        for j in range(nv):
            bm.faces.new((top[i][j], top[k][j], top[k][j + 1], top[i][j + 1]))
            bm.faces.new((bottom[i][j + 1], bottom[k][j + 1], bottom[k][j], bottom[i][j]))
        for j in (0, nv):
            bm.faces.new((top[i][j], bottom[i][j], bottom[k][j], top[k][j]))
    if not closed_u:
        for i in (0, count_u - 1):
            for j in range(nv):
                bm.faces.new((top[i][j], top[i][j + 1], bottom[i][j + 1], bottom[i][j]))
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces[:])
    return bm


def loop_tube(points, radius, sides=6):
    """Tube ferme le long d'une boucle de points Godot (lisere au bord d'un chapeau)."""
    bm = bmesh.new()
    pts = [L.g(*p) for p in points]
    n = len(pts)
    rings = []
    for i in range(n):
        t = (pts[(i + 1) % n] - pts[i - 1]).normalized()
        helper = Vector((0.0, 0.0, 1.0)) if abs(t.z) < 0.9 else Vector((1.0, 0.0, 0.0))
        nrm = t.cross(helper).normalized()
        bi = t.cross(nrm)
        rings.append([bm.verts.new(pts[i] + (nrm * math.cos(math.tau * k / sides) + bi * math.sin(math.tau * k / sides))
                                   * radius) for k in range(sides)])
    for i in range(n):
        r0, r1 = rings[i], rings[(i + 1) % n]
        for k in range(sides):
            j = (k + 1) % sides
            bm.faces.new((r0[k], r0[j], r1[j], r1[k]))
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces[:])
    return bm


def prim_star(r_out, r_in, thick, points=5):
    """Etoile en relief, a plat dans le plan XY Blender (normale +Z)."""
    bm = bmesh.new()
    rows = []
    for z in (-thick / 2.0, thick / 2.0):
        rows.append([bm.verts.new((math.cos(math.pi / 2 + math.pi * k / points) * (r_out if k % 2 == 0 else r_in),
                                   math.sin(math.pi / 2 + math.pi * k / points) * (r_out if k % 2 == 0 else r_in), z))
                     for k in range(points * 2)])
    lo, hi = rows
    c_lo = bm.verts.new((0.0, 0.0, -thick / 2.0))
    c_hi = bm.verts.new((0.0, 0.0, thick / 2.0))
    m = len(lo)
    for k in range(m):
        j = (k + 1) % m
        bm.faces.new((c_hi, hi[k], hi[j]))
        bm.faces.new((c_lo, lo[j], lo[k]))
        bm.faces.new((lo[k], lo[j], hi[j], hi[k]))
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces[:])
    return bm


def put(b, bm, lo, hi=None, mat="Satin", pos=(0, 0, 0), rot=(0, 0, 0), face_colors=None):
    b.add(bm, L.gxform(pos, rot), lo, hi, mat, face_colors)


def put_m(b, bm, matrix, lo, hi=None, mat="Satin", face_colors=None):
    b.add(bm, matrix, lo, hi, mat, face_colors)


def shade(color, t, low=0.78):
    """Couleur assombrie en bas (t = 0) : le degrade des pieces a couleurs par face."""
    k = low + (1.0 - low) * min(max(t, 0.0), 1.0)
    return (color[0] * k, color[1] * k, color[2] * k)


def face_angle(face) -> float:
    """Angle (0 = devant, sens horaire vu de dessus, en degres 0..360) du centre d'une face."""
    c = gp(face.calc_center_median())
    return math.degrees(math.atan2(c.x, -c.z)) % 360.0


def headband(b, color):
    """Serre-tete aplati en arc d'une oreille a l'autre (oreilles de lapin, corne de licorne)."""
    band = squash(L.prim_torus(0.283, 0.013, 28, 8, 180.0), sy=1.9)
    put(b, band, shade(color, 0.6), color, "Glossy", pos=(0, 0, -0.02), rot=(90, 0, 0))
    for side in (-1, 1):
        b.sphere((0.016, 0.016, 0.026), (0.283 * side, 0.0, -0.02), shade(color, 0.6), color, "Glossy",
                 segments=10, rings=6)


def visor(th_max, r_in, r_join, reach, y0, droop, curl, power=1.3):
    """Visiere : demi-lune devant (angle +-th_max), du dedans de la calotte (r_in) jusqu'a
    r_join + reach * cos(angle)^power ; elle plonge de `droop` par metre et ses cotes
    retombent de `curl`."""
    def fn(u, v):
        th = math.radians(-th_max + 2.0 * th_max * u)
        r_out = r_join + reach * max(math.cos(th), 0.0) ** power
        r = r_in + (r_out - r_in) * v
        y = y0 - max(r - r_join, 0.0) * droop - curl * math.sin(th) ** 2 * v ** 1.5
        return Vector((math.sin(th) * r, y, -math.cos(th) * r))
    return fn


# Bascule vers l'arriere (degres) des chapeaux qui descendaient sur les yeux de l'emoji
# (retour client : casquettes et autres). Rotation de l'objet autour du centre de la tete
# (origine de Hats), en tangage : le chapeau glisse vers l'arriere en restant colle au
# crane, au lieu d'etre translate. Angle minimal pour que, de face a hauteur des yeux,
# aucune piece ne descende sous ~26 degres au-dessus de l'horizontale du centre de la tete
# (haut des yeux les plus grands : clown, lunettes du nerd, yeux au ciel), plus 2 degres de
# marge. Mesure et verification : scenes/dev/hat_gallery.tscn (planches de face et de
# profil). Les chapeaux absents du tableau ne bougent pas.
HAT_PITCH = {
    "beanie": 20, "cap": 26, "captain": 6, "cowboy": 3, "detective": 24, "hardhat": 23,
    "jester": 26, "mushroom": 4, "propeller": 27, "viking": 30, "witch": 3, "wizard": 3,
}


def build_hats(hats):
    """Les 29 chapeaux (scripts/cosmetics.gd), un objet par chapeau sous Hats."""
    for build in (hat_cap, hat_propeller, hat_cone, hat_tophat, hat_crown, hat_party, hat_pan, hat_headphones,
                  hat_chef, hat_cowboy, hat_pirate, hat_detective, hat_viking, hat_witch, hat_wizard, hat_halo,
                  hat_beanie, hat_hardhat, hat_beret, hat_graduate, hat_santa, hat_bunny, hat_jester, hat_captain,
                  hat_unicorn, hat_devil, hat_mushroom, hat_duck, hat_fez):
        build(hats)
    # Rotation portee par l'objet (pas appliquee au maillage) : elle reste lisible et
    # reglable dans le .blend, et l'helice (Blades) tourne autour de l'axe incline.
    for hat in hats.children:
        pitch = HAT_PITCH.get(hat.name, 0)
        if pitch:
            hat.matrix_basis = L.grot(pitch, 0, 0) @ hat.matrix_basis


# ---------------------------------------------------------------------------
# Chapeaux
# ---------------------------------------------------------------------------

def hat_cap(hats):
    """Casquette : calotte a six pans cousus, bouton, visiere courbe."""
    b = L.MeshBuilder()
    lo, hi = (0.78, 0.1, 0.13), (1.0, 0.32, 0.28)
    put(b, lathe([(0.0, 0.02)] + dome(0.289, 0.286, 0.02, 9), 36), lo, hi)
    for k in range(6):
        a = 60 * k + 30
        pts = [around(a, 0.294 * math.cos(math.radians(e)), 0.02 + 0.291 * math.sin(math.radians(e)))
               for e in (6, 25, 45, 62, 76, 86)]
        b.tube(pts, [0.0045] * len(pts), (0, 0, 0), shade(lo, 0.4), None, "Satin", sides=4)
    b.sphere((0.034, 0.018, 0.034), (0, 0.302, 0), lo, hi, "Satin", segments=12, rings=6)
    b.torus(0.289, 0.009, (0, 0.026, 0), shade(lo, 0.3), lo, "Satin", segments=36, sides=6)
    put(b, sheet(visor(80, 0.24, 0.27, 0.2, 0.035, 0.22, 0.05), 18, 5, 0.016), shade(lo, 0.4), lo)
    b.to_object("cap", hats, scale=S)


def hat_propeller(hats):
    """Bonnet a helice : six quartiers de couleur, petite visiere, tige et helice (Blades tourne)."""
    b = L.MeshBuilder()
    colors = ((0.95, 0.18, 0.2), (1.0, 0.8, 0.12), (0.16, 0.45, 1.0))

    def wedge(face):
        c = face.calc_center_median()
        return shade(colors[int(face_angle(face) // 60) % 3], (c.z - 0.01) / 0.29, 0.7)

    put(b, lathe([(0.0, 0.01)] + dome(0.286, 0.29, 0.01, 9), 36), (1, 1, 1), face_colors=wedge)
    b.torus(0.287, 0.014, (0, 0.022, 0), (0.85, 0.6, 0.05), (1.0, 0.85, 0.2), "Satin", segments=36, sides=6)
    put(b, sheet(visor(60, 0.24, 0.27, 0.1, 0.03, 0.25, 0.02), 12, 4, 0.014), (0.1, 0.3, 0.8), (0.2, 0.45, 1.0))
    b.cylinder(0.034, 0.04, 0.02, (0, 0.298, 0), (0.85, 0.6, 0.05), (1.0, 0.85, 0.2), "Satin", segments=14,
               bevel=0.005)
    b.cylinder(0.011, 0.011, 0.09, (0, 0.34, 0), (0.5, 0.5, 0.55), (0.8, 0.8, 0.85), "Metal", segments=8)
    prop = b.to_object("propeller", hats, scale=S)
    b = L.MeshBuilder()
    b.sphere((0.03, 0.022, 0.03), (0, 0, 0), (1.0, 0.75, 0.1), (1.0, 0.92, 0.4), "Glossy", segments=12, rings=6)
    b.slab((0.17, 0.012, 0.058), 0.026, (0.1, 0, 0), (0.85, 0.1, 0.15), (1.0, 0.3, 0.3), "Glossy", rot=(14, 0, 0),
           flat=True, bevel=0.004)
    b.slab((0.17, 0.012, 0.058), 0.026, (-0.1, 0, 0), (0.1, 0.7, 0.3), (0.3, 0.9, 0.4), "Glossy", rot=(-14, 0, 0),
           flat=True, bevel=0.004)
    b.to_object("Blades", prop, (0, 0.385 * S, 0), scale=S)


def hat_cone(hats):
    """Cone de chantier : socle carre aux coins ronds, cone creux au sommet, bandes reflechissantes."""
    b = L.MeshBuilder()
    lo, hi = (0.95, 0.33, 0.02), (1.0, 0.56, 0.12)
    b.slab((0.42, 0.034, 0.42), 0.07, (0, 0.245, 0), lo, hi, "Satin", flat=True, bevel=0.01)
    r_base, r_top, y_base, y_top = 0.168, 0.032, 0.29, 0.745

    def r_at(y):
        return r_base + (r_top - r_base) * (y - y_base) / (y_top - y_base)

    put(b, lathe(rounded([(0.0, 0.255), (0.182, 0.255), (0.178, 0.268), (r_base, y_base), (r_top, y_top),
                          (0.02, y_top), (0.0, y_top - 0.03)], 0.01), 28), lo, hi)
    for (y1, y2) in ((0.43, 0.51), (0.565, 0.605)):
        put(b, lathe([(r_at(y1) - 0.004, y1), (r_at(y1) + 0.004, y1 + 0.004), (r_at(y2) + 0.004, y2 - 0.004),
                      (r_at(y2) - 0.004, y2)], 28), WHITE_LO, WHITE_HI)
    b.to_object("cone", hats, scale=S)


def hat_tophat(hats):
    """Haut-de-forme : bord releve sur les cotes, cylindre cintre, ruban et noeud."""
    b = L.MeshBuilder()
    lo, hi = (0.05, 0.05, 0.07), (0.22, 0.22, 0.27)

    def brim(u, v):
        th = math.tau * u
        s2, c2 = math.sin(th) ** 2, math.cos(th) ** 2
        r = 0.19 + (0.31 + 0.015 * c2 - 0.19) * v
        y = 0.2 + 0.05 * s2 * v ** 2.2 - 0.012 * c2 * v ** 1.5
        return Vector((math.sin(th) * r, y, -math.cos(th) * r))

    put(b, sheet(brim, 48, 5, 0.018, closed_u=True), lo, hi)
    b.add(loop_tube([tuple(brim(i / 48, 1.0) - Vector((0.0, 0.009, 0.0))) for i in range(48)], 0.0095),
          Matrix.Identity(4), lo, None, "Satin")
    put(b, lathe(rounded([(0.0, 0.195), (0.205, 0.195), (0.197, 0.38), (0.212, 0.575, 0.02), (0.0, 0.583)], 0.01),
                 32), lo, hi)
    red_lo, red_hi = (0.62, 0.04, 0.08), (0.9, 0.1, 0.14)
    put(b, lathe([(0.19, 0.205), (0.2075, 0.21), (0.2035, 0.288), (0.188, 0.293)], 32), red_lo, red_hi)
    for dz in (-1, 1):
        put_m(b, L.prim_sphere(0.032, 0.02, 0.009, 12, 6), aligned((-0.21, 0.25, 0.032 * dz), (-1, 0, 0.25 * dz)),
              red_lo, red_hi)
    b.sphere((0.012, 0.018, 0.014), (-0.212, 0.25, 0), red_lo, red_hi, "Satin", segments=10, rings=6)
    b.to_object("tophat", hats, scale=S)


def hat_crown(hats):
    """Couronne : bandeau moulure, fleurons a perles, pierres serties, coussin de velours, croix."""
    b = L.MeshBuilder()
    put(b, lathe([(0.0, 0.16)] + dome(0.202, 0.15, 0.16, 7), 28), (0.5, 0.02, 0.08), (0.8, 0.08, 0.15), "Velvet")
    ring = rounded([(0.2, 0.14), (0.222, 0.14), (0.226, 0.152), (0.218, 0.162), (0.218, 0.238), (0.226, 0.248),
                    (0.222, 0.262), (0.2, 0.262)], 0.006, 1)
    put(b, lathe(ring + [ring[0]], 32), GOLD_LO, GOLD_HI, "Metal")
    gems = ((1.0, 0.1, 0.2), (0.15, 0.4, 1.0), (0.1, 0.85, 0.4))
    for k in range(5):
        a0 = 72 * k

        def point(u, v, a0=a0):
            th = a0 + (u - 0.5) * 34.0
            h = 0.12 * (1.0 - abs(2.0 * u - 1.0)) ** 1.4 + 0.014
            return Vector(around(th, 0.213 + 0.008 * v, 0.252 + h * v))

        put(b, sheet(point, 10, 4, 0.011), GOLD_LO, GOLD_HI, "Metal")
        b.sphere((0.021, 0.021, 0.021), around(a0, 0.22, 0.392), WHITE_LO, WHITE_HI, "Glossy", segments=10, rings=6)
        b.sphere((0.013, 0.013, 0.013), around(a0 + 36, 0.222, 0.272), WHITE_LO, WHITE_HI, "Glossy", segments=8,
                 rings=4)
        n = around(a0, 1.0, 0.0)
        pos = around(a0, 0.219, 0.2)
        col = gems[k % 3]
        put_m(b, L.prim_sphere(0.024, 0.029, 0.012, 10, 5), aligned(pos, n), shade(col, 0.4), col, "Glossy")
        put_m(b, L.prim_torus(0.027, 0.0055, 12, 4), aligned(pos, n), GOLD_LO, GOLD_HI, "Metal")
    b.sphere((0.032, 0.032, 0.032), (0, 0.33, 0), GOLD_LO, GOLD_HI, "Metal", segments=12, rings=8)
    b.box((0.016, 0.07, 0.016), (0, 0.385, 0), GOLD_LO, GOLD_HI, "Metal", bevel=0.004)
    b.box((0.05, 0.016, 0.016), (0, 0.395, 0), GOLD_LO, GOLD_HI, "Metal", bevel=0.004)
    b.to_object("crown", hats, scale=S)


def hat_party(hats):
    """Chapeau pointu de fete, penche : pois de couleur, collerette ondulee, pompon."""
    b = L.MeshBuilder()
    pink_lo, pink_hi = (1.0, 0.3, 0.65), (1.0, 0.58, 0.85)
    h, r0 = 0.43, 0.152
    m = L.gxform((0.04, 0.2, 0), (0, 0, -15))
    put_m(b, lathe(rounded([(0.0, 0.0), (r0, 0.0), (0.0, h)], 0.008), 28), m, pink_lo, pink_hi)
    dots = ((0.3, 1.0, 0.95), (1.0, 0.9, 0.2), (0.45, 0.95, 0.4), (1.0, 1.0, 1.0))
    for k, (a, t) in enumerate(((20, 0.15), (95, 0.22), (170, 0.12), (250, 0.2), (320, 0.13), (60, 0.45),
                                (200, 0.48), (300, 0.5), (130, 0.68))):
        y = h * t
        r = r0 * (1.0 - t)
        d = Vector(around(a, 1.0, 0.0))
        pos = d * r + Vector((0, y, 0))
        nrm = (d * h + Vector((0, r0, 0))).normalized()
        size = 0.026 * (1.0 - t * 0.5)
        col = dots[k % 4]
        put_m(b, L.prim_sphere(size, size, 0.007, 10, 5), m @ aligned(tuple(pos), tuple(nrm)), shade(col, 0.5),
              col, "Glossy")
    frill = L.prim_torus(r0 + 0.004, 0.017, 42, 6)
    for v in frill.verts:
        a = math.atan2(v.co.y, v.co.x)
        v.co.z += 0.009 * math.sin(14 * a)
    put_m(b, frill, m @ L.gxform((0, 0.014, 0)), (1.0, 0.75, 0.1), (1.0, 0.95, 0.4))
    put_m(b, fluffy(L.prim_sphere(0.056, 0.056, 0.056, 16, 8), 0.12, 1.3), m @ L.gxform((0, h + 0.012, 0)),
          (0.92, 0.92, 0.95), (1.0, 1.0, 1.0), "Velvet")
    b.to_object("party", hats, scale=S)


def hat_pan(hats):
    """Casserole renversee : fond bombe a cercles, levre roulee, queue rivetee en bakelite."""
    b = L.MeshBuilder()
    lo, hi = (0.52, 0.54, 0.6), (0.86, 0.88, 0.93)
    put(b, lathe(rounded([(0.0, 0.17), (0.215, 0.17), (0.222, 0.3), (0.0, 0.322)], 0.03), 36), lo, hi, "Metal")
    b.torus(0.225, 0.012, (0, 0.174, 0), lo, None, "Metal", segments=36, sides=8)
    for r in (0.07, 0.13):
        b.torus(r, 0.0035, (0, 0.319 - r * 0.07, 0), shade(lo, 0.3), None, "Metal", segments=28, sides=4)
    b.box((0.075, 0.06, 0.03), (0, 0.265, 0.226), lo, hi, "Metal", bevel=0.008)
    for dx in (-0.022, 0.022):
        b.sphere((0.009, 0.009, 0.006), (dx, 0.278, 0.211), hi, None, "Metal", segments=8, rings=4)
    b.cylinder(0.024, 0.026, 0.05, (0, 0.27, 0.255), lo, hi, "Metal", rot=(90 - 8, 0, 0), segments=12, bevel=0.004)
    b.slab((0.06, 0.03, 0.27), 0.026, (0, 0.293, 0.4), (0.07, 0.07, 0.09), (0.2, 0.2, 0.23), "Satin",
           rot=(-8, 0, 0), flat=True, bevel=0.008)
    b.cylinder(0.011, 0.011, 0.034, (0, 0.307, 0.5), (0.02, 0.02, 0.025), None, "Matte", rot=(-8, 0, 0),
               segments=10, bevel=0.0)
    b.to_object("pan", hats, scale=S)


def hat_headphones(hats):
    """Casque audio : arceau rembourre, coulisses, coques et coussinets, micro sur perche."""
    b = L.MeshBuilder()
    dark_lo, dark_hi = (0.08, 0.08, 0.1), (0.25, 0.25, 0.3)
    cyan_lo, cyan_hi = (0.05, 0.55, 0.72), (0.25, 0.9, 1.0)
    band = squash(L.prim_torus(0.3, 0.02, 28, 8, 180.0), sy=1.7)
    put(b, band, dark_lo, dark_hi, "Satin", rot=(90, 0, 0))
    b.sphere((0.12, 0.02, 0.038), (0, 0.276, 0), (0.15, 0.15, 0.18), (0.3, 0.3, 0.35), "Velvet", segments=16,
             rings=8)
    for side in (-1, 1):
        b.box((0.018, 0.1, 0.04), (0.305 * side, 0.07, 0), (0.45, 0.46, 0.5), (0.75, 0.76, 0.8), "Metal",
              bevel=0.006)
        rot = (0, 0, -90 * side)
        cup = lathe(rounded([(0.0, 0.0), (0.1, 0.0), (0.116, 0.05), (0.1, 0.08), (0.0, 0.082)], 0.014), 24)
        put(b, cup, cyan_lo, cyan_hi, "Glossy", pos=(0.262 * side, -0.01, 0), rot=rot)
        put(b, L.prim_torus(0.084, 0.026, 24, 8), (0.12, 0.12, 0.14), (0.22, 0.22, 0.26), "Velvet",
            pos=(0.262 * side, -0.01, 0), rot=rot)
        b.cylinder(0.072, 0.075, 0.012, (0.346 * side, -0.01, 0), dark_lo, dark_hi, "Glossy", rot=rot,
                   segments=24, bevel=0.004)
        b.torus(0.05, 0.005, (0.353 * side, -0.01, 0), (0.7, 0.95, 1.0), None, "Glossy", rot=rot, segments=20,
                sides=4)
    b.tube([(-0.33, -0.05, -0.05), (-0.31, -0.1, -0.15), (-0.25, -0.14, -0.23), (-0.16, -0.155, -0.275),
            (-0.1, -0.155, -0.285)], [0.008] * 5, (0, 0, 0), dark_lo, None, "Satin", sides=6)
    b.sphere((0.03, 0.026, 0.026), (-0.085, -0.155, -0.288), (0.1, 0.1, 0.12), (0.2, 0.2, 0.24), "Velvet",
             segments=12, rings=6)
    b.to_object("headphones", hats, scale=S)


def hat_chef(hats):
    """Toque de chef : bandeau plisse, dessus bouffant en sept lobes."""
    b = L.MeshBuilder()
    put(b, ribs(lathe(rounded([(0.0, 0.16), (0.203, 0.16), (0.206, 0.31), (0.0, 0.31)], 0.012, 2), 42), 21, 0.022),
        WHITE_LO, WHITE_HI, "Matte")
    puff = lathe(rounded([(0.0, 0.28), (0.19, 0.28), (0.262, 0.31), (0.288, 0.37), (0.278, 0.43), (0.22, 0.475),
                          (0.11, 0.494), (0.0, 0.485)], 0.03, 2), 42)

    def lobes(p):
        a = math.atan2(p.x, -p.z)
        w = smooth((p.y - 0.29) / 0.06)
        r = math.hypot(p.x, p.z)
        k = 1.0 + 0.085 * math.cos(7 * a) * w
        top = smooth((p.y - 0.43) / 0.05) * (1.0 - min(r / 0.25, 1.0) * 0.3)
        return Vector((p.x * k, p.y - 0.018 * (1.0 - math.cos(7 * a)) * top, p.z * k))

    put(b, deform(puff, lobes), WHITE_LO, WHITE_HI, "Matte")
    b.to_object("chef", hats, scale=S)


def hat_cowboy(hats):
    """Chapeau de cowboy : bord releve sur les cotes, calotte pincee, ruban et boucle."""
    b = L.MeshBuilder()
    lo, hi = (0.5, 0.31, 0.15), (0.74, 0.52, 0.3)

    def brim(u, v):
        th = math.tau * u
        s2, c2 = math.sin(th) ** 2, math.cos(th) ** 2
        r = 0.19 + (0.43 + 0.03 * c2 - 0.19) * v
        k = max(v - 0.25, 0.0) / 0.75
        y = 0.17 + 0.14 * s2 * k ** 2.2 - 0.035 * c2 * k ** 1.5
        return Vector((math.sin(th) * r, y, -math.cos(th) * r))

    put(b, sheet(brim, 56, 6, 0.018, closed_u=True), lo, hi)
    b.add(loop_tube([tuple(brim(i / 56, 1.0) - Vector((0.0, 0.009, 0.0))) for i in range(56)], 0.0105),
          Matrix.Identity(4), shade(lo, 0.3), lo, "Satin")
    crown = lathe(rounded([(0.0, 0.165), (0.212, 0.165), (0.205, 0.3), (0.185, 0.37), (0.12, 0.395),
                           (0.0, 0.392)], 0.03, 2), 36)

    def pinch(p):
        top = smooth((p.y - 0.3) / 0.08)
        front = min(max(-p.z / 0.2, 0.0), 1.0)
        return Vector((p.x * (1.0 - 0.2 * front * top), p.y - 0.055 * top * math.exp(-(p.x / 0.07) ** 2), p.z))

    put(b, deform(crown, pinch), lo, hi)
    put(b, lathe([(0.2, 0.172), (0.2135, 0.177), (0.2125, 0.226), (0.199, 0.231)], 36), (0.22, 0.11, 0.06),
        (0.32, 0.17, 0.09))
    b.box((0.01, 0.04, 0.034), (0.216, 0.2, 0), (0.7, 0.72, 0.76), (0.95, 0.95, 1.0), "Metal", bevel=0.003)
    b.to_object("cowboy", hats, scale=S)


def hat_pirate(hats):
    """Tricorne : calotte basse, bord releve en triangle (une pointe devant), galon dore,
    cocarde a tete de mort sur le cote gauche."""
    b = L.MeshBuilder()
    lo, hi = (0.06, 0.06, 0.08), (0.2, 0.19, 0.23)
    put(b, lathe([(0.0, 0.13)] + dome(0.235, 0.2, 0.13, 8), 32), lo, hi)
    wall = 0.15

    def edge_r(th):
        d = (th % (math.tau / 3.0)) - math.pi / 3.0
        return 0.275 / math.cos(d) ** 0.62

    def brim(u, v):
        th = math.tau * u
        r_edge = edge_r(th)
        a = (0.2, 0.135)
        c = (r_edge + 0.005, 0.13)
        e = (r_edge + 0.035, 0.135 + wall)
        r = a[0] * (1 - v) ** 2 + 2 * c[0] * v * (1 - v) + e[0] * v * v
        y = a[1] * (1 - v) ** 2 + 2 * c[1] * v * (1 - v) + e[1] * v * v
        return Vector((math.sin(th) * r, y, -math.cos(th) * r))

    put(b, sheet(brim, 60, 6, 0.016, closed_u=True), lo, hi)
    b.add(loop_tube([tuple(brim(i / 60, 1.0) - Vector((0.0, 0.004, 0.0))) for i in range(60)], 0.012),
          Matrix.Identity(4), GOLD_LO, GOLD_HI, "Metal")
    # Cocarde sur le pan avant gauche, tete de mort au milieu
    th = math.radians(300)
    p = brim(300 / 360, 0.72)
    n = (math.sin(th), 0.25, -math.cos(th))
    base = Vector(n).normalized() * 0.01 + p
    pos = tuple(base)
    put_m(b, ribs(L.prim_cylinder(0.045, 0.045, 0.012, 24, 0.0), 12, 0.12), aligned(pos, n), (0.04, 0.04, 0.05),
          (0.15, 0.15, 0.18), "Satin")
    put_m(b, L.prim_sphere(0.022, 0.02, 0.012, 12, 6), aligned(tuple(base + Vector(n).normalized() * 0.008), n),
          WHITE_LO, WHITE_HI, "Satin")
    for spin in (45, -45):
        put_m(b, L.prim_capsule(0.006, 0.07, 6), aligned(tuple(base + Vector(n).normalized() * 0.005), n)
              @ Matrix.Rotation(math.radians(spin), 4, "Z") @ Matrix.Rotation(math.radians(90), 4, "X"),
              WHITE_LO, WHITE_HI, "Satin")
    b.to_object("pirate", hats, scale=S)


def hat_detective(hats):
    """Deerstalker : tweed a carreaux, visieres devant et derriere, rabats noues sur le dessus."""
    b = L.MeshBuilder()
    tweed = ((0.55, 0.44, 0.28), (0.6, 0.49, 0.32))

    def check(face):
        c = face.calc_center_median()
        cell = int(face_angle(face) // 20) + int((c.z - 0.02) // 0.05)
        return shade(tweed[cell % 2], (c.z - 0.02) / 0.29, 0.72)

    put(b, lathe([(0.0, 0.02)] + dome(0.288, 0.285, 0.02, 9), 36), (1, 1, 1), mat="Velvet", face_colors=check)
    lo, hi = shade(tweed[0], 0.3), tweed[1]
    for rot_y in (0, 180):
        put(b, sheet(visor(52, 0.24, 0.272, 0.13, 0.04, 0.35, 0.03), 12, 4, 0.015), lo, hi, "Velvet",
            rot=(0, rot_y, 0))

    def crown_r(y):
        return 0.288 * math.cos(math.asin(min(max((y - 0.02) / 0.285, -1.0), 1.0))) + 0.009

    for side in (-1, 1):
        def flap(u, v, side=side):
            th = math.radians(90 * side + (u - 0.5) * 76)
            y_bottom = 0.045 + 0.05 * (2.0 * u - 1.0) ** 2
            y = y_bottom + (0.215 - y_bottom) * v
            r = crown_r(y)
            return Vector((math.sin(th) * r, y, -math.cos(th) * r))

        put(b, sheet(flap, 10, 5, 0.012), lo, hi, "Velvet")
        ribbon = [(crown_r(y) * side, y, 0) for y in (0.2, 0.245, 0.275, 0.295)] + [(0.0, 0.314, 0)]
        b.tube(ribbon, [0.009] * 5, (0, 0, 0), (0.3, 0.2, 0.1), None, "Satin", sides=6)
        b.torus(0.026, 0.008, (0.03 * side, 0.318, 0), (0.3, 0.2, 0.1), (0.42, 0.3, 0.16), "Satin",
                rot=(90, 0, 25 * side), segments=12, sides=5)
    b.sphere((0.014, 0.012, 0.012), (0, 0.312, 0), (0.3, 0.2, 0.1), None, "Satin", segments=8, rings=4)
    b.to_object("detective", hats, scale=S)


def hat_viking(hats):
    """Casque de viking : calotte a croisillons rivetes, bandeau, cornes serties d'une bague."""
    b = L.MeshBuilder()
    steel_lo, steel_hi = (0.45, 0.47, 0.52), (0.78, 0.8, 0.85)
    bronze_lo, bronze_hi = (0.58, 0.38, 0.13), (0.82, 0.58, 0.22)
    put(b, lathe([(0.0, 0.0)] + dome(0.29, 0.3, 0.0, 10), 32), steel_lo, steel_hi, "Metal")
    put(b, lathe(rounded([(0.278, -0.004), (0.303, 0.0), (0.303, 0.066), (0.278, 0.07)], 0.008, 2), 40),
        bronze_lo, bronze_hi, "Metal")
    for a in (0, 90):
        pts = [around(a, 0.297 * math.cos(math.radians(e)), 0.307 * math.sin(math.radians(e)))
               for e in range(14, 170, 12)]
        b.tube(pts, [0.016] * len(pts), (0, 0, 0), bronze_lo, bronze_hi, "Metal", sides=6)
        for e in (32, 58, 122, 148):
            er = math.radians(e)
            b.sphere((0.011, 0.011, 0.011), around(a, 0.31 * math.cos(er), 0.32 * math.sin(er)),
                     (0.9, 0.85, 0.7), None, "Metal", segments=8, rings=4)
    for k in range(12):
        b.sphere((0.012, 0.012, 0.012), around(30 * k + 15, 0.305, 0.033), (0.9, 0.85, 0.7), None, "Metal",
                 segments=8, rings=4)
    b.cylinder(0.0, 0.032, 0.05, (0, 0.322, 0), bronze_lo, bronze_hi, "Metal", segments=12)
    ivory_lo, ivory_hi = (0.85, 0.77, 0.58), (1.0, 0.97, 0.88)
    for side in (-1, 1):
        pts = [(0.24 * side, 0.12, 0), (0.32 * side, 0.15, -0.01), (0.4 * side, 0.21, -0.03), (0.45 * side, 0.3, -0.05),
               (0.46 * side, 0.39, -0.07), (0.44 * side, 0.47, -0.08), (0.4 * side, 0.53, -0.08)]
        b.tube(pts, [0.062, 0.056, 0.047, 0.037, 0.027, 0.015, 0.0], (0, 0, 0), ivory_lo, ivory_hi, "Satin", sides=14)
        put_m(b, L.prim_torus(0.06, 0.014, 18, 6), aligned((0.272 * side, 0.131, -0.004), (side * 0.93, 0.36, -0.04)),
              bronze_lo, bronze_hi, "Metal")
    b.to_object("viking", hats, scale=S)


def hat_witch(hats):
    """Chapeau de sorciere : bord ondule, cone froisse qui casse vers l'arriere, ruban et boucle."""
    b = L.MeshBuilder()
    lo, hi = (0.07, 0.05, 0.1), (0.24, 0.17, 0.32)

    def brim(u, v):
        th = math.tau * u
        r = 0.19 + (0.46 + 0.015 * math.sin(5 * th) - 0.19) * v
        y = 0.17 - 0.035 * v ** 1.5 + 0.012 * math.sin(5 * th + 0.7) * v ** 2
        return Vector((math.sin(th) * r, y, -math.cos(th) * r))

    put(b, sheet(brim, 60, 6, 0.016, closed_u=True), lo, hi)
    # Base du cone et ruban plus larges que le crane (0.27) a leur hauteur, inclinaison
    # HAT_PITCH comprise : la tete ne passe pas au travers au-dessus du bord.
    b.tube([(0, 0.15, 0), (0, 0.28, 0.005), (0, 0.38, 0.02), (0, 0.46, 0.05), (-0.012, 0.54, 0.09),
            (0, 0.6, 0.15), (0.02, 0.63, 0.22), (0.04, 0.62, 0.29)],
           [0.235, 0.17, 0.13, 0.1, 0.072, 0.048, 0.025, 0.0], (0, 0, 0), lo, hi, "Satin", sides=20)
    put(b, lathe([(0.212, 0.178), (0.226, 0.183), (0.196, 0.248), (0.182, 0.252)], 32), (0.4, 0.12, 0.55),
        (0.55, 0.2, 0.7))
    m = L.gxform((0, 0.216, -0.214), (-25, 0, 0))
    for (size, pos) in (((0.07, 0.013, 0.01), (0, 0.025, 0)), ((0.07, 0.013, 0.01), (0, -0.025, 0)),
                        ((0.013, 0.06, 0.01), (0.029, 0, 0)), ((0.013, 0.06, 0.01), (-0.029, 0, 0))):
        put_m(b, L.prim_box(L.gsize(*size), 0.003), m @ L.gxform(pos), GOLD_LO, GOLD_HI, "Metal")
    b.to_object("witch", hats, scale=S)


def hat_wizard(hats):
    """Chapeau de magicien : cone bleu nuit seme d'etoiles et d'une lune, pointe qui retombe."""
    b = L.MeshBuilder()
    lo, hi = (0.08, 0.12, 0.45), (0.27, 0.37, 0.88)

    def brim(u, v):
        th = math.tau * u
        r = 0.17 + (0.34 - 0.17) * v
        y = 0.16 - 0.02 * v + 0.008 * math.sin(6 * th) * v ** 2
        return Vector((math.sin(th) * r, y, -math.cos(th) * r))

    put(b, sheet(brim, 48, 4, 0.018, closed_u=True), lo, hi)
    path = [(0, 0.16, 0), (0, 0.3, 0), (0, 0.44, 0.01), (0, 0.58, 0.04), (0, 0.7, 0.09), (0.02, 0.79, 0.16),
            (0.06, 0.83, 0.24), (0.1, 0.8, 0.3)]
    radii = [0.23, 0.19, 0.15, 0.11, 0.072, 0.042, 0.02, 0.0]
    b.tube(path, radii, (0, 0, 0), lo, hi, "Satin", sides=20)
    put(b, lathe([(0.213, 0.165), (0.232, 0.17), (0.226, 0.214), (0.208, 0.219)], 32), GOLD_LO, GOLD_HI, "Metal")

    def on_cone(a, y):
        for i in range(len(path) - 1):
            if path[i][1] <= y <= path[i + 1][1]:
                t = (y - path[i][1]) / (path[i + 1][1] - path[i][1])
                c = Vector(path[i]).lerp(Vector(path[i + 1]), t)
                r = radii[i] + (radii[i + 1] - radii[i]) * t
                slope = (radii[i] - radii[i + 1]) / (path[i + 1][1] - path[i][1])
                d = Vector(around(a, 1.0, 0.0))
                return c + d * r, (d + Vector((0, slope, 0))).normalized()
        raise ValueError(y)

    star = (1.0, 0.9, 0.35)
    for a, y, size in ((-30, 0.27, 0.036), (60, 0.36, 0.03), (165, 0.25, 0.034), (250, 0.44, 0.028),
                       (15, 0.52, 0.024), (120, 0.6, 0.02), (290, 0.3, 0.03)):
        pos, n = on_cone(a, y)
        put_m(b, prim_star(size, size * 0.45, 0.008), aligned(tuple(pos + n * 0.002), tuple(n), math.radians(a * 0.7)),
              shade(star, 0.5), star, "Glossy")
    pos, n = on_cone(205, 0.43)
    put_m(b, squash(L.prim_torus(0.03, 0.01, 14, 6, 220.0), sy=0.6), aligned(tuple(pos + n * 0.002), tuple(n), 0.6),
          shade(star, 0.5), star, "Glossy")
    b.to_object("wizard", hats, scale=S)


def hat_halo(hats):
    """Aureole : anneau dore lumineux, section ovale, qui flotte au-dessus de la tete."""
    b = L.MeshBuilder()
    put(b, squash(L.prim_torus(0.17, 0.024, 48, 12), sy=0.7), (1.0, 0.85, 0.4), (1.0, 0.95, 0.7), "EmitWarm",
        pos=(0, 0.43, 0), rot=(8, 0, 0))
    b.to_object("halo", hats, scale=S)


def hat_beanie(hats):
    """Bonnet tricote : calotte a cotes, revers epais, pompon."""
    b = L.MeshBuilder()
    teal_lo, teal_hi = (0.05, 0.43, 0.48), (0.17, 0.72, 0.74)
    yel_lo, yel_hi = (0.95, 0.68, 0.15), (1.0, 0.88, 0.45)
    put(b, ribs(lathe([(0.0, 0.07)] + dome(0.288, 0.262, 0.07, 9), 48), 24, 0.014), teal_lo, teal_hi, "Velvet")
    cuff = rounded([(0.265, 0.035), (0.297, 0.042), (0.304, 0.1), (0.297, 0.158), (0.265, 0.165)], 0.022, 2)
    put(b, ribs(lathe(cuff, 48), 24, 0.016), yel_lo, yel_hi, "Velvet")
    put(b, fluffy(L.prim_sphere(0.076, 0.076, 0.076, 18, 10), 0.13, 0.4), yel_lo, yel_hi, "Velvet",
        pos=(0, 0.36, 0))
    b.to_object("beanie", hats, scale=S)


def hat_hardhat(hats):
    """Casque de chantier : coque a nervures, visiere devant, lisere, pastille a croix verte."""
    b = L.MeshBuilder()
    lo, hi = (0.95, 0.68, 0.05), (1.0, 0.88, 0.28)
    shell = lathe([(0.0, 0.03)] + dome(0.285, 0.282, 0.03, 10), 36)
    put(b, deform(shell, lambda p: Vector((p.x, p.y, p.z * 1.06))), lo, hi, "Glossy")
    # Nervure centrale : elle part au-dessus de la pastille du front
    for dx, rad, start in ((0.0, 0.014, 62), (-0.075, 0.009, 14), (0.075, 0.009, 14)):
        rr = math.sqrt(0.285 ** 2 - dx * dx)
        pts = [(dx, 0.03 + 0.282 * rr / 0.285 * math.sin(math.radians(e)) + 0.004,
                -math.cos(math.radians(e)) * rr * 1.06 * 1.015) for e in range(start, 170, 12)]
        radii = [rad * 0.6] + [rad] * (len(pts) - 2) + [rad * 0.6]
        b.tube(pts, radii, (0, 0, 0), lo, hi, "Glossy", sides=6)

    def brim(u, v):
        th = math.tau * u
        front = max(math.cos(th), 0.0) ** 2
        r_out = 0.325 + 0.075 * front
        r = 0.27 + (r_out - 0.27) * v
        y = 0.035 + 0.006 * v - 0.014 * front * v ** 2
        return Vector((math.sin(th) * r, y, -math.cos(th) * r * (1.06 if v == 0.0 else 1.0)))

    put(b, sheet(brim, 48, 4, 0.014, closed_u=True), lo, hi, "Glossy")
    b.add(loop_tube([tuple(brim(i / 48, 1.0) + Vector((0.0, -0.004, 0.0))) for i in range(48)], 0.01),
          Matrix.Identity(4), lo, None, "Glossy")
    # Pastille au front, sous la nervure centrale
    e, a = math.radians(36), 0.0
    n = (math.sin(a) * math.cos(e), math.sin(e), -math.cos(a) * math.cos(e))
    pos = (0.285 * n[0], 0.03 + 0.282 * n[1], 0.285 * 1.06 * n[2])
    put_m(b, L.prim_cylinder(0.048, 0.048, 0.008, 20, 0.0), aligned(pos, n), WHITE_LO, WHITE_HI, "Glossy")
    green = (0.1, 0.65, 0.25)
    for sx, sy in ((0.055, 0.016), (0.016, 0.055)):
        put_m(b, L.prim_box(Vector((sx, sy, 0.006)), 0.0), aligned(tuple(Vector(pos) + Vector(n) * 0.004), n),
              green, None, "Glossy")
    b.to_object("hardhat", hats, scale=S)


def hat_beret(hats):
    """Beret penche : bandeau roule, galette bouffante, petite queue."""
    b = L.MeshBuilder()
    lo, hi = (0.45, 0.06, 0.1), (0.72, 0.13, 0.19)
    b.torus(0.205, 0.017, (0, 0.19, 0), shade(lo, 0.5), lo, "Velvet", segments=32, sides=8)
    # La jupe descend sous le bandeau : penchee, la galette ne decolle jamais du bandeau
    body = lathe(rounded([(0.0, -0.06), (0.196, -0.06), (0.2, -0.005), (0.24, 0.015), (0.305, 0.045),
                          (0.312, 0.066), (0.27, 0.096), (0.14, 0.117), (0.0, 0.12)], 0.03, 2), 36)
    m = L.gxform((0.012, 0.19, 0), (0, 0, -10))
    put_m(b, body, m, lo, hi, "Velvet")
    put_m(b, L.prim_cylinder(0.007, 0.012, 0.045, 8, 0.0), m @ L.gxform((0, 0.135, 0)), lo, hi, "Velvet")
    b.to_object("beret", hats, scale=S)


def hat_graduate(hats):
    """Toque de diplome : calotte, plateau carre aux coins adoucis, bouton, cordon et gland."""
    b = L.MeshBuilder()
    lo, hi = (0.04, 0.04, 0.06), (0.17, 0.17, 0.21)
    put(b, lathe(rounded([(0.0, 0.16), (0.207, 0.16), (0.207, 0.3), (0.0, 0.3)], 0.012), 32), lo, hi)
    b.slab((0.5, 0.022, 0.5), 0.014, (0, 0.307, 0), lo, hi, "Satin", rot=(0, 45, 0), flat=True, bevel=0.005)
    b.sphere((0.028, 0.014, 0.028), (0, 0.32, 0), GOLD_LO, GOLD_HI, "Metal", segments=12, rings=6)
    b.tube([(0, 0.322, 0), (0.15, 0.323, 0), (0.33, 0.323, 0), (0.352, 0.314, 0), (0.36, 0.285, 0),
            (0.362, 0.225, 0)], [0.007] * 6, (0, 0, 0), GOLD_LO, GOLD_HI, "Metal", sides=6)
    b.cylinder(0.016, 0.018, 0.03, (0.362, 0.215, 0), GOLD_LO, GOLD_HI, "Metal", segments=10, bevel=0.004)
    put(b, ribs(L.prim_cylinder(0.018, 0.034, 0.09, 16, 0.0), 8, 0.14), GOLD_LO, GOLD_HI, "Metal",
        pos=(0.362, 0.155, 0))
    b.to_object("graduate", hats, scale=S)


def hat_santa(hats):
    """Bonnet du pere Noel : cone mou qui retombe, bordure et pompon en fourrure."""
    b = L.MeshBuilder()
    red_lo, red_hi = (0.68, 0.04, 0.07), (0.96, 0.16, 0.16)
    b.tube([(0, 0.15, 0), (0, 0.26, 0.01), (0.01, 0.36, 0.04), (0.05, 0.44, 0.09), (0.12, 0.48, 0.15),
            (0.19, 0.46, 0.21), (0.24, 0.4, 0.25)], [0.245, 0.212, 0.168, 0.12, 0.078, 0.048, 0.026], (0, 0, 0),
           red_lo, red_hi, "Velvet", sides=20)
    put(b, fluffy_torus(L.prim_torus(0.248, 0.05, 40, 10), 0.248, 0.22, 0.7), WHITE_LO, WHITE_HI, "Velvet",
        pos=(0, 0.17, 0))
    put(b, fluffy(L.prim_sphere(0.068, 0.068, 0.068, 16, 9), 0.13, 2.1), WHITE_LO, WHITE_HI, "Velvet",
        pos=(0.25, 0.375, 0.26))
    b.to_object("santa", hats, scale=S)


def hat_bunny(hats):
    """Oreilles de lapin sur serre-tete : oreilles plates, interieur rose, la droite cassee."""
    b = L.MeshBuilder()
    headband(b, (0.95, 0.55, 0.75))
    for side in (-1, 1):
        flop = side > 0
        pts = [(0.0, 0.0, 0.0), (0.005, 0.07, 0.0), (0.01, 0.15, 0.0), (0.008, 0.22, 0.0)]
        pts += [(0.04, 0.28, 0.0), (0.1, 0.3, 0.0)] if flop else [(0.0, 0.29, 0.0), (-0.012, 0.34, 0.0)]
        pts = [(x * side, y, z) for (x, y, z) in pts]
        radii = [0.026, 0.062, 0.07, 0.062, 0.045, 0.012]
        m = L.gxform((0.1 * side, 0.255, -0.02), (0, 0, -12 * side))
        outer = squash(L.prim_tube([L.g(*p) for p in pts], radii, 14), sz=0.38)
        put_m(b, outer, m, WHITE_LO, WHITE_HI, "Velvet")
        inner = squash(L.prim_tube([L.g(*p) for p in pts[1:]], [r * 0.6 for r in radii[1:]], 12), sz=0.3)
        put_m(b, inner, m @ L.gxform((0, 0.01, -0.019)), (1.0, 0.55, 0.68), (1.0, 0.72, 0.8), "Velvet")
    b.to_object("bunny", hats, scale=S)


def hat_jester(hats):
    """Bonnet de bouffon : calotte arlequin, bandeau a losanges, trois pointes a grelots."""
    b = L.MeshBuilder()
    purple, red = (0.5, 0.14, 0.68), (0.85, 0.12, 0.2)

    def halves(face):
        c = face.calc_center_median()
        return shade(purple if c.x < 0 else red, (c.z - 0.02) / 0.29, 0.72)

    put(b, lathe([(0.0, 0.02)] + dome(0.287, 0.285, 0.02, 9), 36), (1, 1, 1), face_colors=halves)

    def diamonds(face):
        return GOLD_HI if int(face_angle(face) // 15) % 2 == 0 else shade(GOLD_LO, 0.4)

    put(b, L.prim_torus(0.288, 0.03, 48, 8), (1, 1, 1), pos=(0, 0.04, 0), face_colors=diamonds)
    tips = (
        (90, (0.95, 0.75, 0.1), (1.0, 0.9, 0.3), [(0.08, 0.26), (0.2, 0.36), (0.33, 0.39), (0.43, 0.34),
                                                  (0.47, 0.25), (0.47, 0.2)]),
        (270, (0.75, 0.08, 0.18), (0.95, 0.25, 0.3), [(0.08, 0.26), (0.2, 0.36), (0.33, 0.39), (0.43, 0.34),
                                                      (0.47, 0.25), (0.47, 0.2)]),
        (180, (0.4, 0.1, 0.55), (0.6, 0.22, 0.78), [(0.04, 0.27), (0.1, 0.4), (0.19, 0.48), (0.3, 0.48),
                                                    (0.37, 0.42), (0.39, 0.36)]),
    )
    for a, c_lo, c_hi, prof in tips:
        d = around(a, 1.0, 0.0)
        pts = [(d[0] * r, y, d[2] * r) for (r, y) in prof]
        b.tube(pts, [0.11, 0.085, 0.06, 0.04, 0.025, 0.014], (0, 0, 0), c_lo, c_hi, "Satin", sides=12)
        end = prof[-1]
        bell = (d[0] * end[0], end[1] - 0.045, d[2] * end[0])
        b.sphere((0.04, 0.04, 0.04), bell, GOLD_LO, GOLD_HI, "Metal", segments=12, rings=8)
        b.box((0.05, 0.008, 0.012), (bell[0], bell[1] - 0.012, bell[2]), (0.25, 0.15, 0.02), None, "Metal",
              rot=(0, -a, 0), bevel=0.0)
    b.to_object("jester", hats, scale=S)


def hat_captain(hats):
    """Casquette de capitaine : dessus blanc releve devant, bandeau marine, jugulaire doree,
    visiere vernie, insigne sur le bandeau."""
    b = L.MeshBuilder()
    navy_lo, navy_hi = (0.05, 0.08, 0.22), (0.13, 0.19, 0.4)
    # Bandeau un peu plus large que le crane a sa hauteur : la visiere y prend racine sans jour
    band_r = 0.222
    put(b, lathe(rounded([(0.0, 0.15), (band_r, 0.15), (band_r, 0.245), (0.0, 0.245)], 0.01), 36), navy_lo,
        navy_hi)
    top = lathe(rounded([(0.0, 0.235), (0.205, 0.235), (0.3, 0.29), (0.31, 0.315), (0.24, 0.335), (0.0, 0.34)],
                        0.025, 2), 36)

    def lift(p):
        return Vector((p.x, p.y + 0.025 * max(-p.z, 0.0) / 0.3 * smooth((p.y - 0.24) / 0.06), p.z))

    put(b, deform(top, lift), WHITE_LO, WHITE_HI)
    cord_y = 0.176
    cord = L.prim_torus(band_r + 0.005, 0.0065, 24, 6, 140.0)
    put_m(b, cord, Matrix.Translation(L.g(0, cord_y, 0)) @ Matrix.Rotation(math.radians(20), 4, "Z"), GOLD_LO,
          GOLD_HI, "Metal")
    for a in (20, 160):
        ar = math.radians(a)
        b.sphere((0.012, 0.012, 0.012), (math.cos(ar) * (band_r + 0.006), cord_y, -math.sin(ar) * (band_r + 0.006)),
                 GOLD_LO, GOLD_HI, "Metal", segments=8, rings=4)
    put(b, sheet(visor(72, 0.2, band_r, 0.135, 0.158, 0.35, 0.02, 1.2), 14, 4, 0.014), (0.03, 0.03, 0.04),
        (0.16, 0.16, 0.19), "Glossy")
    badge = (0, 0.214, -band_r)
    put_m(b, L.prim_sphere(0.03, 0.025, 0.009, 14, 6), aligned(badge, (0, 0, -1)), GOLD_LO, GOLD_HI, "Metal")
    for side in (-1, 1):
        put_m(b, L.prim_sphere(0.026, 0.01, 0.006, 10, 5),
              aligned((0.032 * side, 0.208, -band_r), (0, 0, -1), math.radians(35 * side)), GOLD_LO, GOLD_HI, "Metal")
    put_m(b, L.prim_sphere(0.012, 0.012, 0.006, 10, 5), aligned((0, 0.214, -band_r - 0.008), (0, 0, -1)), navy_lo,
          navy_hi, "Satin")
    b.to_object("captain", hats, scale=S)


def hat_unicorn(hats):
    """Corne de licorne torsadee sur serre-tete, ruban rose enroule, bague et petite fleur."""
    b = L.MeshBuilder()
    headband(b, (0.75, 0.6, 1.0))
    height, base = 0.41, 0.079
    profile = [(0.0, 0.0)] + [(base * (1.0 - k / 12.0) + 0.003, height * k / 12.0) for k in range(12)] + \
        [(0.0, height)]
    horn = lathe(profile, 24)
    pearl_lo, pearl_hi, pink = (1.0, 0.9, 0.72), (1.0, 0.98, 0.9), (1.0, 0.55, 0.8)
    # Torsade a deux filets : 2a - 42z ; le ruban suit le creux d'un des filets
    for v in horn.verts:
        r = math.hypot(v.co.x, v.co.y)
        if r < 1e-6:
            continue
        a = math.atan2(v.co.y, v.co.x)
        k = 1.0 + 0.07 * math.cos(2 * a - v.co.z * 42.0)
        v.co.x *= k
        v.co.y *= k
    m = L.gxform((0.0, 0.235, -0.05), (-20, 0, 0))
    put_m(b, horn, m, pearl_lo, pearl_hi, "Glossy")
    pts, radii = [], []
    for k in range(31):
        z = 0.035 + 0.31 * k / 30
        a = 21.0 * z + math.pi / 2
        r = base * (1.0 - z / height) * 0.95 + 0.004
        pts.append((math.cos(a) * r, math.sin(a) * r, z))
        radii.append(0.009 * (1.0 - 0.6 * k / 30))
    put_m(b, L.prim_tube([Vector(p) for p in pts], radii, 6), m, shade(pink, 0.5), pink, "Glossy")
    put_m(b, L.prim_torus(0.08, 0.016, 20, 6), m @ L.gxform((0, 0.03, 0)), shade(pink, 0.5), pink, "Glossy")
    pos, n = Vector((0.205, 0.205, -0.02)), Vector((0.7, 0.7, -0.15)).normalized()
    for k in range(5):
        a = math.tau * k / 5
        put_m(b, L.prim_sphere(0.022, 0.013, 0.006, 10, 5), aligned(tuple(pos + n * 0.012), tuple(n), a)
              @ Matrix.Translation((0.018, 0.0, 0.0)), shade(pink, 0.5), pink, "Velvet")
    b.sphere((0.01, 0.01, 0.01), tuple(pos + n * 0.018), (1.0, 0.85, 0.2), None, "Glossy", segments=8, rings=4)
    b.to_object("unicorn", hats, scale=S)


def hat_devil(hats):
    """Cornes de diable qui sortent du crane, recourbees vers l'interieur."""
    b = L.MeshBuilder()
    for side in (-1, 1):
        pts = [(0.1 * side, 0.2, -0.04), (0.15 * side, 0.27, -0.05), (0.19 * side, 0.34, -0.05),
               (0.2 * side, 0.41, -0.04), (0.18 * side, 0.47, -0.02), (0.14 * side, 0.51, 0.0)]
        b.tube(pts, [0.056, 0.048, 0.038, 0.027, 0.015, 0.0], (0, 0, 0), (0.55, 0.02, 0.05), (0.98, 0.15, 0.12),
               "Glossy", sides=14)
    b.to_object("devil", hats, scale=S)


def hat_mushroom(hats):
    """Champignon : chapeau rouge au bord roule, lamelles creme dessous, pois en relief."""
    b = L.MeshBuilder()
    rx, ry, y0 = 0.4, 0.24, 0.12
    cap = [(0.383, 0.106), (0.402, 0.125)] + [(rx * math.cos(math.radians(e)), y0 + ry * math.sin(math.radians(e)))
                                             for e in range(8, 90, 9)] + [(0.0, y0 + ry)]
    put(b, lathe(rounded(cap, 0.012, 2), 36), (0.72, 0.05, 0.05), (0.96, 0.16, 0.12), "Glossy")

    def gills(face):
        c = face.calc_center_median()
        tone = (0.96, 0.9, 0.78) if int(face_angle(face) // 7.5) % 2 == 0 else (0.86, 0.78, 0.64)
        return shade(tone, (c.z - 0.11) / 0.04, 0.85)

    put(b, lathe([(0.0, 0.14), (0.386, 0.108), (0.37, 0.122), (0.0, 0.16)], 48), (1, 1, 1), mat="Matte",
        face_colors=gills)
    for a, e, size in ((0, 28, 0.06), (70, 42, 0.05), (140, 24, 0.055), (200, 46, 0.06), (260, 26, 0.05),
                       (320, 50, 0.045), (30, 70, 0.05), (180, 74, 0.045), (110, 62, 0.04), (285, 66, 0.04),
                       (235, 12, 0.035), (95, 14, 0.035)):
        ea, aa = math.radians(e), math.radians(a)
        pos = (rx * math.cos(ea) * math.sin(aa), y0 + ry * math.sin(ea), -rx * math.cos(ea) * math.cos(aa))
        n = (math.cos(ea) / rx * math.sin(aa), math.sin(ea) / ry, -math.cos(ea) / rx * math.cos(aa))
        put_m(b, L.prim_sphere(size, size, 0.012, 12, 4), aligned(pos, n, aa), WHITE_LO, WHITE_HI, "Matte")
    b.to_object("mushroom", hats, scale=S)


def hat_duck(hats):
    """Canard en plastique pose sur la tete : queue relevee, ailes, bec en deux, yeux brillants."""
    b = L.MeshBuilder()
    lo, hi = (1.0, 0.72, 0.05), (1.0, 0.93, 0.32)
    body = L.prim_sphere(0.2, 0.24, 0.13, 22, 12)

    def tail(p):
        back = smooth(p.z / 0.24)
        return Vector((p.x * (1.0 - 0.35 * back * back), p.y + 0.1 * back * back * (0.6 + p.y / 0.26), p.z))

    put(b, deform(body, tail), lo, hi, "Glossy", pos=(0, 0.33, 0.03))
    for side in (-1, 1):
        put_m(b, L.prim_sphere(0.1, 0.06, 0.03, 14, 7), aligned((0.168 * side, 0.36, 0.07), (side, 0.35, 0),
                                                              math.radians(-20 * side)), lo, hi, "Glossy")
    b.sphere((0.115, 0.11, 0.11), (0, 0.49, -0.12), lo, hi, "Glossy", segments=18, rings=10)
    orange = (1.0, 0.45, 0.05)
    b.sphere((0.06, 0.02, 0.068), (0, 0.48, -0.226), shade(orange, 0.5), orange, "Glossy", rot=(-6, 0, 0),
             segments=14, rings=6)
    b.sphere((0.046, 0.014, 0.05), (0, 0.459, -0.213), shade(orange, 0.3), orange, "Glossy", segments=12, rings=6)
    for side in (-1, 1):
        b.sphere((0.018, 0.018, 0.018), (0.052 * side, 0.52, -0.203), (0.03, 0.03, 0.04), None, "Glossy",
                 segments=10, rings=5)
        b.sphere((0.006, 0.006, 0.006), (0.056 * side, 0.528, -0.218), (1, 1, 1), None, "Glossy", segments=6,
                 rings=3)
    b.tube([(0, 0.59, -0.12), (0.0, 0.625, -0.11), (0.02, 0.64, -0.085)], [0.016, 0.01, 0.0], (0, 0, 0), lo, hi,
           "Glossy", sides=8)
    b.to_object("duck", hats, scale=S)


def hat_fez(hats):
    """Fez : tronc de cone en feutre bordeaux au dessus plat, bouton, cordon noir qui passe
    par-dessus le bord et pompon qui pend contre le flanc droit."""
    b = L.MeshBuilder()
    lo, hi = (0.3, 0.02, 0.05), (0.56, 0.05, 0.1)
    black_lo, black_hi = (0.025, 0.025, 0.03), (0.15, 0.15, 0.17)
    # Le bord du bas (rayon 0.206 a 0.165) reste dans le crane : le fez s'enfonce un peu au
    # lieu de flotter, et le cone, moins pentu que la sphere, en sort vers 0.178 (41 degres
    # au-dessus de l'horizontale, loin des yeux) sans que la tete le traverse plus haut.
    y_b, r_b, y_t, r_t = 0.165, 0.206, 0.47, 0.16

    def r_at(y):
        return r_b + (r_t - r_b) * (y - y_b) / (y_t - y_b)

    # Penche vers la droite en tournant autour du centre de la tete (comme HAT_PITCH) : le
    # bord garde son ajustement au crane et le flanc du pompon devient presque vertical.
    m = L.grot(0, 0, -7)
    put_m(b, lathe(rounded([(0.0, y_b), (r_b, y_b), (r_t, y_t, 0.024), (0.0, y_t + 0.003)], 0.012, 3), 40), m,
          lo, hi, "Velvet")
    put_m(b, L.prim_sphere(0.024, 0.024, 0.011, 14, 6), m @ L.gxform((0, y_t + 0.004, 0)), black_lo, black_hi,
          "Satin")
    # Cordon : du bouton au bord, puis colle au flanc (le cone s'evase vers le bas : un cordon
    # tombe a la verticale entrerait dans le feutre)
    a = 100
    cord = [around(a, 0.0, y_t + 0.012), around(a, 0.06, y_t + 0.012), around(a, r_t - 0.022, y_t + 0.01),
            around(a, r_t - 0.002, y_t + 0.002), around(a, r_t + 0.009, y_t - 0.016)]
    cord += [around(a, r_at(y) + 0.009, y) for y in (y_t - 0.045, y_t - 0.08, y_t - 0.11)]
    put_m(b, L.prim_tube([m @ L.g(*p) for p in cord], [0.0075] * len(cord), 6), Matrix.Identity(4), black_lo,
          black_hi, "Satin")
    # Pompon : noeud puis fils evases, l'axe le long du flanc, pose contre le feutre
    wall = tuple((Vector(around(a, r_t, y_t)) - Vector(around(a, r_b, y_b))).normalized())
    knot_y, length = y_t - 0.125, 0.12
    put_m(b, L.prim_cylinder(0.014, 0.019, 0.028, 12, 0.004), m @ aligned(around(a, r_at(knot_y) + 0.02, knot_y), wall),
          black_lo, black_hi, "Satin")
    mid_y = knot_y - 0.012 - length / 2.0
    put_m(b, ribs(L.prim_cylinder(0.019, 0.034, length, 16, 0.0), 9, 0.14),
          m @ aligned(around(a, r_at(mid_y) + 0.036, mid_y), wall), black_lo, black_hi, "Satin")
    b.to_object("fez", hats, scale=S)


def main():
    L.reset_scene()
    root = L.empty("Avatar", None, (0, 0, 0), size=0.3)
    build_pawn(root)
    L.save_blend("avatar")
    L.export_roots()


main()
