"""Bibliotheque commune des scripts de construction Blender de Larp It.

Ce module n'est pas lance seul : il est importe par les scripts build_*.py et
export_all.py du meme dossier.

Conventions (a lire avant de retoucher un .blend) :
- 1 unite = 1 metre, echelle toujours appliquee (aucun objet n'a de scale).
- Les positions des scripts sont ecrites en coordonnees GODOT (x droite, y haut,
  z vers l'arriere) puis converties par g() : on peut ainsi reprendre telles
  quelles les cotes des scenes .tscn.
- Consequence : dans Blender, l'AVANT des modeles est +Y (vue arriere, Ctrl+Pave1).
  L'exporteur glTF envoie -Y Blender vers +Z Godot ; pour que l'avant arrive en -Z
  dans Godot (convention du projet), il faut donc modeler l'avant vers +Y.
- Les degrades sont dans un attribut de couleur par coin "Color" (lineaire),
  branche sur le Base Color de chaque materiau : meme rendu dans Blender et Godot.
- Origines au sol, au centre de l'emprise (sauf objets muraux : centre du dos).
"""

import math
import os
import re

import bmesh
import bpy
from mathutils import Matrix, Vector

REPO = os.path.abspath(os.path.join(os.path.dirname(__file__), "..", ".."))
BLEND_DIR = os.path.join(REPO, "assets", "models", "blend")
GLB_DIR = os.path.join(REPO, "assets", "models")
FONT_DIR = os.path.join(REPO, "assets", "fonts")

# Angle au-dela duquel une arete reste vive : les biseaux (30 deg par segment)
# et les spheres low-poly restent lisses, les faces planes restent nettes.
SHARP_ANGLE = math.radians(40.0)


# ---------------------------------------------------------------------------
# Conversions Godot -> Blender
# ---------------------------------------------------------------------------

def g(x: float, y: float, z: float) -> Vector:
    """Point Godot (x, y, z) vers Blender."""
    return Vector((x, -z, y))


def gsize(sx: float, sy: float, sz: float) -> Vector:
    """Dimensions Godot (largeur, hauteur, profondeur) vers Blender."""
    return Vector((sx, sz, sy))


def grot(rx: float = 0.0, ry: float = 0.0, rz: float = 0.0) -> Matrix:
    """Rotation Godot en degres (ordre YXZ de Godot) vers matrice Blender.

    Axe X Godot = X Blender, Y Godot = Z Blender, Z Godot = -Y Blender.
    """
    return (Matrix.Rotation(math.radians(ry), 4, "Z")
            @ Matrix.Rotation(math.radians(rx), 4, "X")
            @ Matrix.Rotation(math.radians(-rz), 4, "Y"))


def gxform(pos=(0.0, 0.0, 0.0), rot=(0.0, 0.0, 0.0)) -> Matrix:
    return Matrix.Translation(g(*pos)) @ grot(*rot)


def srgb_to_linear(c: float) -> float:
    if c <= 0.04045:
        return c / 12.92
    return ((c + 0.055) / 1.055) ** 2.4


def lin(color) -> tuple:
    """Couleur sRGB (r, g, b) 0..1 vers RGBA lineaire pour l'attribut de couleur."""
    return (srgb_to_linear(color[0]), srgb_to_linear(color[1]), srgb_to_linear(color[2]), 1.0)


def snake(name: str) -> str:
    return re.sub(r"(?<!^)(?=[A-Z])", "_", name).lower()


# ---------------------------------------------------------------------------
# Scene et materiaux
# ---------------------------------------------------------------------------

def reset_scene() -> None:
    bpy.ops.wm.read_factory_settings(use_empty=True)


# Materiaux partages : la couleur vient toujours de l'attribut "Color".
MATERIALS = {
    "Matte": {"roughness": 0.8},
    "Satin": {"roughness": 0.55},
    "Glossy": {"roughness": 0.25, "specular": 0.7},
    "Metal": {"roughness": 0.35, "metallic": 0.35},
    "Velvet": {"roughness": 1.0},
    # Surface teintee par joueur : remplacee a l'import Godot par
    # res://assets/materials/bean_body.tres (voir avatar.glb.import).
    "BeanBody": {"roughness": 0.3, "specular": 0.6},
    # Lettres et moquette TED : legere emission pour garder leur rouge sous les projecteurs.
    "Letters": {"roughness": 0.3, "specular": 0.3, "emission": (1.0, 0.05, 0.05), "strength": 0.5},
    "LettersWhite": {"roughness": 0.4, "specular": 0.3, "emission": (1.0, 1.0, 1.0), "strength": 0.25},
    "CarpetRed": {"roughness": 1.0, "specular": 0.0, "emission": (0.7, 0.02, 0.05), "strength": 0.3},
    "EmitNeon": {"roughness": 0.5, "emission": (1.0, 0.98, 0.92), "strength": 4.0},
    "EmitSky": {"roughness": 0.5, "emission": (0.78, 0.9, 1.0), "strength": 1.6},
    # Vitre des baies : remplacee a l'import par window_glass.tres (transparente).
    "WindowGlass": {"roughness": 0.05},
    "EmitPurple": {"roughness": 0.5, "emission": (0.75, 0.25, 1.0), "strength": 4.0},
    "EmitCyan": {"roughness": 0.5, "emission": (0.2, 0.85, 1.0), "strength": 3.0},
    "EmitGreen": {"roughness": 0.5, "emission": (0.2, 1.0, 0.35), "strength": 3.0},
    "EmitRed": {"roughness": 0.5, "emission": (1.0, 0.1, 0.08), "strength": 5.0},
    "EmitWarm": {"roughness": 0.5, "emission": (1.0, 0.75, 0.45), "strength": 3.0},
}


def get_material(name: str) -> bpy.types.Material:
    mat = bpy.data.materials.get(name)
    if mat is not None:
        return mat
    spec = MATERIALS[name]
    mat = bpy.data.materials.new(name)
    nt = mat.node_tree
    bsdf = nt.nodes.get("Principled BSDF")
    attr = nt.nodes.new("ShaderNodeVertexColor")
    attr.layer_name = "Color"
    attr.location = (-300, 200)
    nt.links.new(attr.outputs["Color"], bsdf.inputs["Base Color"])
    bsdf.inputs["Roughness"].default_value = spec.get("roughness", 0.7)
    bsdf.inputs["Metallic"].default_value = spec.get("metallic", 0.0)
    bsdf.inputs["Specular IOR Level"].default_value = spec.get("specular", 0.5)
    if "emission" in spec:
        e = spec["emission"]
        bsdf.inputs["Emission Color"].default_value = (e[0], e[1], e[2], 1.0)
        bsdf.inputs["Emission Strength"].default_value = spec["strength"]
    return mat


# ---------------------------------------------------------------------------
# Primitives (chacune dans un bmesh temporaire, centree sur l'origine)
# ---------------------------------------------------------------------------

def _bevel_sharp(bm: bmesh.types.BMesh, offset: float, segments: int = 2) -> None:
    if offset <= 0.0:
        return
    edges = [e for e in bm.edges if len(e.link_faces) == 2 and e.calc_face_angle(0.0) > math.radians(50.0)]
    if edges:
        bmesh.ops.bevel(bm, geom=edges, offset=offset, offset_type="OFFSET", segments=segments,
                        profile=0.5, affect="EDGES", clamp_overlap=True)


def prim_box(size: Vector, bevel: float = 0.0) -> bmesh.types.BMesh:
    bm = bmesh.new()
    bmesh.ops.create_cube(bm, size=1.0)
    for v in bm.verts:
        v.co = Vector((v.co.x * size.x, v.co.y * size.y, v.co.z * size.z))
    _bevel_sharp(bm, min(bevel, min(size) * 0.45))
    return bm


def prim_rounded_slab(width: float, height: float, thickness: float, radius: float,
                      corner_segments: int = 6, flat: bool = False, bevel: float = 0.0) -> bmesh.types.BMesh:
    """Plaque aux coins arrondis (ecran, telephone, trackpad). Debout par defaut : largeur
    en X, hauteur en Z Blender, epaisseur en Y Blender. flat=True : couchee, epaisseur en
    Z Blender et `height` devient la profondeur."""
    bm = bmesh.new()
    r = max(min(radius, width / 2.0 - 1e-4, height / 2.0 - 1e-4), 1e-4)
    outline = []
    for (cx, cy, start) in ((width / 2.0 - r, height / 2.0 - r, 0.0), (-width / 2.0 + r, height / 2.0 - r, 90.0),
                            (-width / 2.0 + r, -height / 2.0 + r, 180.0), (width / 2.0 - r, -height / 2.0 + r, 270.0)):
        for k in range(corner_segments + 1):
            a = math.radians(start + 90.0 * k / corner_segments)
            outline.append((cx + math.cos(a) * r, cy + math.sin(a) * r))
    half = thickness / 2.0

    def place(u, v, w):
        return (u, v, w) if flat else (u, w, v)

    lo = [bm.verts.new(place(u, v, -half)) for (u, v) in outline]
    hi = [bm.verts.new(place(u, v, half)) for (u, v) in outline]
    count = len(outline)
    bm.faces.new(lo)
    bm.faces.new(hi)
    for i in range(count):
        j = (i + 1) % count
        bm.faces.new((lo[i], lo[j], hi[j], hi[i]))
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces[:])
    _bevel_sharp(bm, min(bevel, thickness * 0.45))
    return bm


def prim_cylinder(r_top: float, r_bottom: float, height: float, segments: int = 24,
                  bevel: float = 0.0) -> bmesh.types.BMesh:
    bm = bmesh.new()
    bmesh.ops.create_cone(bm, cap_ends=True, cap_tris=False, segments=segments,
                          radius1=r_bottom, radius2=r_top, depth=height)
    if r_top > 0.0 and r_bottom > 0.0:
        _bevel_sharp(bm, min(bevel, height * 0.45, min(r_top, r_bottom) * 0.45))
    return bm


def prim_ring(r_out: float, r_in: float, height: float, segments: int = 24) -> bmesh.types.BMesh:
    """Tube epais (anneau) : murs exterieur et interieur, visible des deux cotes."""
    bm = bmesh.new()
    rows = []
    for (r, z) in ((r_out, -height / 2), (r_out, height / 2), (r_in, height / 2), (r_in, -height / 2)):
        row = []
        for i in range(segments):
            a = math.tau * i / segments
            row.append(bm.verts.new((math.cos(a) * r, math.sin(a) * r, z)))
        rows.append(row)
    for k in range(4):
        r0 = rows[k]
        r1 = rows[(k + 1) % 4]
        for i in range(segments):
            j = (i + 1) % segments
            bm.faces.new((r0[i], r0[j], r1[j], r1[i]))
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces[:])
    return bm


def prim_sphere(rx: float, ry: float = None, rz: float = None, segments: int = 20, rings: int = 10,
                hemisphere: bool = False) -> bmesh.types.BMesh:
    """Ellipsoide de demi-axes Blender (rx, ry, rz). Hemisphere : moitie haute fermee."""
    ry = rx if ry is None else ry
    rz = rx if rz is None else rz
    bm = bmesh.new()
    bmesh.ops.create_uvsphere(bm, u_segments=segments, v_segments=rings, radius=1.0)
    if hemisphere:
        doomed = [v for v in bm.verts if v.co.z < -1e-4]
        bmesh.ops.delete(bm, geom=doomed, context="VERTS")
        for v in bm.verts:
            if abs(v.co.z) < 1e-4:
                v.co.z = 0.0
        boundary = [e for e in bm.edges if e.is_boundary]
        bmesh.ops.holes_fill(bm, edges=boundary, sides=0)
    for v in bm.verts:
        v.co = Vector((v.co.x * rx, v.co.y * ry, v.co.z * rz))
    return bm


def prim_capsule(radius: float, height: float, segments: int = 20) -> bmesh.types.BMesh:
    """Capsule verticale de hauteur totale `height` (calottes comprises)."""
    bm = bmesh.new()
    # Nombre impair d'anneaux : pas d'anneau a l'equateur, la bande centrale devient le cylindre.
    bmesh.ops.create_uvsphere(bm, u_segments=segments, v_segments=11, radius=radius)
    half = max(height / 2.0 - radius, 0.0)
    for v in bm.verts:
        v.co.z += half if v.co.z > 0.0 else -half
    return bm


def prim_lathe(profile: list, segments: int = 24) -> bmesh.types.BMesh:
    """Surface de revolution autour de l'axe vertical. `profile` = [(rayon, hauteur), ...]
    de bas en haut ; un rayon nul ferme le volume par un sommet unique."""
    bm = bmesh.new()
    rings = []
    for (r, z) in profile:
        if r <= 1e-6:
            rings.append([bm.verts.new((0.0, 0.0, z))])
            continue
        ring = []
        for i in range(segments):
            a = math.tau * i / segments
            ring.append(bm.verts.new((math.cos(a) * r, math.sin(a) * r, z)))
        rings.append(ring)
    for k in range(len(rings) - 1):
        r0, r1 = rings[k], rings[k + 1]
        for i in range(segments):
            j = (i + 1) % segments
            if len(r0) == 1:
                bm.faces.new((r0[0], r1[j], r1[i]))
            elif len(r1) == 1:
                bm.faces.new((r0[i], r0[j], r1[0]))
            else:
                bm.faces.new((r0[i], r0[j], r1[j], r1[i]))
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces[:])
    return bm


def prim_torus(major: float, minor: float, segments: int = 32, sides: int = 10,
               arc_deg: float = 360.0) -> bmesh.types.BMesh:
    """Tore (ou arc de tore) dans le plan XY Blender, autour de l'axe Z Blender."""
    bm = bmesh.new()
    closed = arc_deg >= 359.9
    count = segments if closed else segments + 1
    rings = []
    for i in range(count):
        a = math.radians(arc_deg) * i / segments
        center = Vector((math.cos(a) * major, math.sin(a) * major, 0.0))
        radial = Vector((math.cos(a), math.sin(a), 0.0))
        ring = []
        for j in range(sides):
            b = math.tau * j / sides
            ring.append(bm.verts.new(center + radial * (math.cos(b) * minor) + Vector((0, 0, math.sin(b) * minor))))
        rings.append(ring)
    for i in range(segments):
        r0 = rings[i]
        r1 = rings[(i + 1) % count]
        for j in range(sides):
            k = (j + 1) % sides
            bm.faces.new((r0[j], r1[j], r1[k], r0[k]))
    if not closed:
        bm.faces.new(rings[0][::-1])
        bm.faces.new(rings[-1])
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces[:])
    return bm


def prim_tube(points: list, radii: list, sides: int = 8) -> bmesh.types.BMesh:
    """Tube le long d'une ligne brisee de points Blender, un rayon par point (tige, banane).
    Un rayon nul ferme le tube par un sommet unique."""
    bm = bmesh.new()
    pts = [Vector(p) for p in points]
    count = len(pts)
    normal = None
    rings = []
    for i, p in enumerate(pts):
        tangent = (pts[min(i + 1, count - 1)] - pts[max(i - 1, 0)]).normalized()
        if normal is None:
            helper = Vector((0, 0, 1)) if abs(tangent.z) < 0.9 else Vector((1, 0, 0))
            normal = tangent.cross(helper).normalized()
        else:
            # Transport parallele : le repere suit la courbe sans vriller.
            normal = (normal - tangent * normal.dot(tangent)).normalized()
        binormal = tangent.cross(normal)
        if radii[i] <= 1e-6:
            rings.append([bm.verts.new(p)])
            continue
        ring = []
        for k in range(sides):
            a = math.tau * k / sides
            ring.append(bm.verts.new(p + (normal * math.cos(a) + binormal * math.sin(a)) * radii[i]))
        rings.append(ring)
    for k in range(count - 1):
        r0, r1 = rings[k], rings[k + 1]
        for i in range(sides):
            j = (i + 1) % sides
            if len(r0) == 1 and len(r1) == 1:
                continue
            if len(r0) == 1:
                bm.faces.new((r0[0], r1[i], r1[j]))
            elif len(r1) == 1:
                bm.faces.new((r0[i], r0[j], r1[0]))
            else:
                bm.faces.new((r0[i], r0[j], r1[j], r1[i]))
    for ring in (rings[0], rings[-1]):
        if len(ring) > 1:
            bm.faces.new(ring)
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces[:])
    return bm


def prim_text(text: str, font_file: str, size: float, depth: float, bevel: float = 0.0,
              offset: float = 0.0) -> bmesh.types.BMesh:
    """Texte en relief, posé debout, lisible depuis l'avant (+Y Blender = -Z Godot),
    centre en X et base a z = 0. `offset` epaissit les lettres (contour)."""
    curve = bpy.data.curves.new("TmpText", type="FONT")
    curve.body = text
    curve.font = bpy.data.fonts.load(os.path.join(FONT_DIR, font_file), check_existing=True)
    curve.size = size
    curve.offset += offset
    curve.extrude = depth / 2.0
    curve.bevel_depth = bevel
    curve.bevel_resolution = 2
    curve.align_x = "CENTER"
    curve.resolution_u = 6
    obj = bpy.data.objects.new("TmpText", curve)
    bpy.context.scene.collection.objects.link(obj)
    deps = bpy.context.evaluated_depsgraph_get()
    mesh = bpy.data.meshes.new_from_object(obj.evaluated_get(deps))
    bm = bmesh.new()
    bm.from_mesh(mesh)
    bpy.data.objects.remove(obj)
    bpy.data.curves.remove(curve)
    bpy.data.meshes.remove(mesh)
    # Le texte est a plat (lisible depuis +Z Blender) : on le redresse face a +Y.
    bmesh.ops.rotate(bm, verts=bm.verts[:], cent=(0, 0, 0), matrix=Matrix.Rotation(math.radians(90), 3, "X"))
    bmesh.ops.rotate(bm, verts=bm.verts[:], cent=(0, 0, 0), matrix=Matrix.Rotation(math.radians(180), 3, "Z"))
    zmin = min(v.co.z for v in bm.verts)
    xs = [v.co.x for v in bm.verts]
    xmid = (min(xs) + max(xs)) / 2.0
    for v in bm.verts:
        v.co.z -= zmin
        v.co.x -= xmid
    bmesh.ops.remove_doubles(bm, verts=bm.verts[:], dist=1e-5)
    return bm


def prim_grid(size_x: float, size_y: float, cells_x: int, cells_y: int) -> bmesh.types.BMesh:
    """Plan horizontal subdivise, normale vers +Z Blender (le haut)."""
    bm = bmesh.new()
    verts = []
    for j in range(cells_y + 1):
        row = []
        for i in range(cells_x + 1):
            row.append(bm.verts.new((-size_x / 2 + size_x * i / cells_x, -size_y / 2 + size_y * j / cells_y, 0.0)))
        verts.append(row)
    for j in range(cells_y):
        for i in range(cells_x):
            f = bm.faces.new((verts[j][i], verts[j][i + 1], verts[j + 1][i + 1], verts[j + 1][i]))
            f.index = j * cells_x + i
    return bm


# ---------------------------------------------------------------------------
# Assemblage : plusieurs primitives colorees -> un seul objet maillage
# ---------------------------------------------------------------------------

class MeshBuilder:
    """Accumule des primitives (chacune avec son degrade et son materiau) dans un maillage."""

    def __init__(self) -> None:
        self.bm = bmesh.new()
        self.color = self.bm.loops.layers.float_color.new("Color")
        self.materials: list = []

    def _mat_index(self, name: str) -> int:
        if name not in self.materials:
            self.materials.append(name)
        return self.materials.index(name)

    def add(self, part: bmesh.types.BMesh, matrix: Matrix, bottom, top=None, mat: str = "Matte",
            face_colors=None) -> None:
        """Ajoute `part` transforme par `matrix`. Degrade vertical bottom -> top calcule
        sur la hauteur propre de la piece (avant rotation), ou couleurs par face."""
        top = bottom if top is None else top
        zs = [v.co.z for v in part.verts]
        zmin, zmax = min(zs), max(zs)
        span = max(zmax - zmin, 1e-6)
        cb, ct = lin(bottom), lin(top)
        mi = self._mat_index(mat)
        vmap = {}
        for v in part.verts:
            vmap[v] = self.bm.verts.new(matrix @ v.co)
        for f in part.faces:
            try:
                nf = self.bm.faces.new([vmap[v] for v in f.verts])
            except ValueError:
                continue
            nf.material_index = mi
            nf.smooth = True
            for loop, src in zip(nf.loops, f.loops):
                if face_colors is not None:
                    loop[self.color] = lin(face_colors(f))
                else:
                    t = (src.vert.co.z - zmin) / span
                    loop[self.color] = tuple(cb[k] + (ct[k] - cb[k]) * t for k in range(4))
        part.free()

    # Raccourcis en coordonnees Godot ------------------------------------------------
    def box(self, size, pos, bottom, top=None, mat="Matte", rot=(0, 0, 0), bevel=0.01):
        self.add(prim_box(gsize(*size), bevel), gxform(pos, rot), bottom, top, mat)

    def slab(self, size, radius, pos, bottom, top=None, mat="Matte", rot=(0, 0, 0), bevel=0.0, flat=False,
             corner_segments=6):
        """Plaque aux coins arrondis. Debout : size = (largeur, hauteur, epaisseur) Godot ;
        flat=True (couchee) : size = (largeur, epaisseur, profondeur) Godot."""
        if flat:
            width, thickness, height = size
        else:
            width, height, thickness = size
        self.add(prim_rounded_slab(width, height, thickness, radius, corner_segments, flat, bevel),
                 gxform(pos, rot), bottom, top, mat)

    def cylinder(self, r_top, r_bottom, height, pos, bottom, top=None, mat="Matte", rot=(0, 0, 0),
                 segments=24, bevel=0.005):
        self.add(prim_cylinder(r_top, r_bottom, height, segments, bevel), gxform(pos, rot), bottom, top, mat)

    def ring(self, r_out, r_in, height, pos, bottom, top=None, mat="Matte", rot=(0, 0, 0), segments=24):
        self.add(prim_ring(r_out, r_in, height, segments), gxform(pos, rot), bottom, top, mat)

    def sphere(self, radii, pos, bottom, top=None, mat="Matte", rot=(0, 0, 0), segments=20, rings=10,
               hemisphere=False):
        """radii = demi-axes Godot (x, y, z)."""
        rx, ry, rz = radii
        self.add(prim_sphere(rx, rz, ry, segments, rings, hemisphere), gxform(pos, rot), bottom, top, mat)

    def capsule(self, radius, height, pos, bottom, top=None, mat="Matte", rot=(0, 0, 0), segments=20):
        self.add(prim_capsule(radius, height, segments), gxform(pos, rot), bottom, top, mat)

    def torus(self, major, minor, pos, bottom, top=None, mat="Matte", rot=(0, 0, 0), arc_deg=360.0,
              segments=32, sides=10):
        """Tore a plat (plan horizontal Godot) avant rotation."""
        self.add(prim_torus(major, minor, segments, sides, arc_deg), gxform(pos, rot), bottom, top, mat)

    def text(self, text, font_file, size, depth, pos, bottom, top=None, mat="Matte", rot=(0, 0, 0), bevel=0.0,
             offset=0.0):
        self.add(prim_text(text, font_file, size, depth, bevel, offset), gxform(pos, rot), bottom, top, mat)

    def lathe(self, profile, pos, bottom, top=None, mat="Matte", rot=(0, 0, 0), segments=24):
        self.add(prim_lathe(profile, segments), gxform(pos, rot), bottom, top, mat)

    def tube(self, points, radii, pos, bottom, top=None, mat="Matte", rot=(0, 0, 0), sides=8, face_colors=None):
        """Tube le long de `points` Godot (relatifs a `pos`), un rayon par point."""
        self.add(prim_tube([g(*p) for p in points], radii, sides), gxform(pos, rot), bottom, top, mat, face_colors)

    def to_object(self, name: str, parent=None, pos=(0, 0, 0), rot=(0, 0, 0), scale: float = 1.0) -> bpy.types.Object:
        """`scale` agit sur la geometrie (appliquee), jamais sur l'objet : son echelle reste 1."""
        if abs(scale - 1.0) > 1e-6:
            bmesh.ops.scale(self.bm, vec=(scale, scale, scale), verts=self.bm.verts[:])
        mesh = bpy.data.meshes.new(name)
        self.bm.normal_update()
        self.bm.to_mesh(mesh)
        self.bm.free()
        for mname in self.materials:
            mesh.materials.append(get_material(mname))
        attr = mesh.color_attributes.get("Color")
        if attr is not None:
            mesh.color_attributes.active_color = attr
            mesh.color_attributes.render_color_index = mesh.color_attributes.find("Color")
        mesh.shade_smooth()
        mesh.set_sharp_from_angle(angle=SHARP_ANGLE)
        obj = bpy.data.objects.new(name, mesh)
        _link(obj, parent, pos, rot)
        return obj


def empty(name: str, parent=None, pos=(0, 0, 0), rot=(0, 0, 0), size: float = 0.1) -> bpy.types.Object:
    obj = bpy.data.objects.new(name, None)
    obj.empty_display_type = "PLAIN_AXES"
    obj.empty_display_size = size
    _link(obj, parent, pos, rot)
    return obj


def _link(obj, parent, pos, rot) -> None:
    bpy.context.scene.collection.objects.link(obj)
    if parent is not None:
        obj.parent = parent
        obj.matrix_parent_inverse = Matrix.Identity(4)
    obj.matrix_basis = gxform(pos, rot)


# ---------------------------------------------------------------------------
# Accessoires partages entre plusieurs modeles
# ---------------------------------------------------------------------------

# Smartphone dessine a 0.14 x 0.30 x 0.016 m puis agrandi par PHONE_SCALE (un peu plus
# de deux fois la taille reelle, comme le laptop du poste) : il doit se lire a quelques
# metres devant un pion. PHONE_W, PHONE_H et PHONE_T sont les cotes finales.
PHONE_SCALE = 1.15
PHONE_W = 0.14 * PHONE_SCALE
PHONE_H = 0.30 * PHONE_SCALE
PHONE_T = 0.016 * PHONE_SCALE


def build_phone(name: str, parent=None, pos=(0, 0, 0), rot=(0, 0, 0)) -> bpy.types.Object:
    """Smartphone moderne : coque graphite, dalle noire bord a bord, affichage allume
    (une page de notes), bloc photo au dos.

    Repere de l'objet : telephone debout, origine en son centre, ecran vers +Z Godot
    (dos et bloc photo vers -Z). Le meme modele sert au pion (build_avatar.py) et au
    bureau du poste (build_pc_station.py)."""
    b = MeshBuilder()
    w, h, t = 0.14, 0.30, 0.016
    front = t / 2.0
    b.slab((w, h, t), 0.026, (0, 0, 0), (0.09, 0.09, 0.12), (0.26, 0.26, 0.32), "Glossy", bevel=0.004)
    # Dalle de verre noire, puis l'affichage allume un peu en retrait des bords
    b.slab((w - 0.008, h - 0.008, 0.002), 0.023, (0, 0, front + 0.0004), (0.015, 0.015, 0.02), None, "Glossy")
    b.slab((w - 0.02, h - 0.02, 0.001), 0.017, (0, 0, front + 0.0017), (0.42, 0.42, 0.62), (0.62, 0.6, 0.72),
           "EmitSky")
    # Page de notes : un titre colore et quelques lignes de texte
    b.box((0.07, 0.016, 0.0006), (-0.018, 0.105, front + 0.0025), (0.75, 0.25, 0.65), None, "Satin", bevel=0.0)
    for k, width in enumerate((0.094, 0.08, 0.094, 0.06, 0.088, 0.07, 0.04)):
        b.box((width, 0.008, 0.0006), (-0.053 + width / 2.0, 0.07 - 0.026 * k, front + 0.0025), (0.1, 0.1, 0.16),
              None, "Matte", bevel=0.0)
    # Encoche de la camera frontale
    b.cylinder(0.005, 0.005, 0.0008, (0, h / 2.0 - 0.018, front + 0.0025), (0.01, 0.01, 0.015), None, "Glossy",
               rot=(90, 0, 0), segments=12, bevel=0.0)
    # Dos : bloc photo en haut a gauche (vu de dos), deux objectifs et un flash
    back = -t / 2.0
    b.slab((0.066, 0.066, 0.004), 0.016, (0.029, 0.107, back - 0.002), (0.16, 0.16, 0.2), (0.34, 0.34, 0.4),
           "Glossy", bevel=0.0015)
    for (lx, ly) in ((0.043, 0.121), (0.015, 0.093)):
        b.cylinder(0.0155, 0.0155, 0.004, (lx, ly, back - 0.005), (0.55, 0.56, 0.62), (0.85, 0.86, 0.92), "Metal",
                   rot=(90, 0, 0), segments=16, bevel=0.001)
        b.cylinder(0.011, 0.011, 0.002, (lx, ly, back - 0.0072), (0.01, 0.01, 0.03), (0.08, 0.1, 0.22), "Glossy",
                   rot=(90, 0, 0), segments=16, bevel=0.0)
    b.cylinder(0.006, 0.006, 0.002, (0.016, 0.122, back - 0.0045), (1.0, 0.95, 0.75), None, "Satin",
               rot=(90, 0, 0), segments=10, bevel=0.0)
    # Boutons de tranche
    b.box((0.003, 0.03, 0.006), (w / 2.0 + 0.0005, 0.04, 0), (0.2, 0.2, 0.25), None, "Metal", bevel=0.001)
    b.box((0.003, 0.05, 0.006), (-w / 2.0 - 0.0005, 0.05, 0), (0.2, 0.2, 0.25), None, "Metal", bevel=0.001)
    return b.to_object(name, parent, pos, rot, scale=PHONE_SCALE)


# ---------------------------------------------------------------------------
# Sauvegarde et export
# ---------------------------------------------------------------------------

def save_blend(name: str) -> str:
    os.makedirs(BLEND_DIR, exist_ok=True)
    gdignore = os.path.join(BLEND_DIR, ".gdignore")
    if not os.path.exists(gdignore):
        open(gdignore, "w").close()
    path = os.path.join(BLEND_DIR, name + ".blend")
    bpy.ops.wm.save_as_mainfile(filepath=path, compress=True)
    print("[larp] blend :", path)
    return path


def _descendants(obj) -> list:
    return [obj] + list(obj.children_recursive)


def export_roots(only=None) -> list:
    """Exporte chaque objet racine du fichier courant vers assets/models/<racine_en_snake>.glb.

    La racine est ramenee temporairement a l'origine : dans le .blend, les objets d'une
    meme famille sont ecartes les uns des autres pour rester lisibles a l'edition.
    `only` : liste de noms de racines a exporter (toutes par defaut).
    """
    os.makedirs(GLB_DIR, exist_ok=True)
    written = []
    roots = [o for o in bpy.context.scene.objects if o.parent is None]
    for root in roots:
        if only is not None and root.name not in only:
            continue
        for o in bpy.context.scene.objects:
            o.select_set(False)
        for o in _descendants(root):
            o.hide_set(False)
            o.select_set(True)
        bpy.context.view_layer.objects.active = root
        saved = root.matrix_world.copy()
        root.matrix_world = Matrix.Identity(4)
        bpy.context.view_layer.update()
        path = os.path.join(GLB_DIR, snake(root.name) + ".glb")
        bpy.ops.export_scene.gltf(
            filepath=path,
            export_format="GLB",
            use_selection=True,
            export_apply=True,
            export_yup=True,
            export_materials="EXPORT",
            export_vertex_color="MATERIAL",
            export_cameras=False,
            export_lights=False,
            export_extras=False,
        )
        root.matrix_world = saved
        patch_import(path)
        written.append(path)
        print("[larp] glb :", path)
    return written


# Materiau Blender -> materiau Godot impose a l'import. Godot n'active pas toujours
# "vertex color as albedo" sur un materiau glTF partage par plusieurs maillages : on
# remplace donc chaque materiau par une ressource du projet, reglable en un seul endroit.
GODOT_MATERIALS = {
    "BeanBody": "res://assets/materials/bean_body.tres",
    "Matte": "res://assets/materials/model_matte.tres",
    "Satin": "res://assets/materials/model_satin.tres",
    "Glossy": "res://assets/materials/model_glossy.tres",
    "Metal": "res://assets/materials/model_metal.tres",
    "Velvet": "res://assets/materials/model_velvet.tres",
    "Letters": "res://assets/materials/model_letters.tres",
    "LettersWhite": "res://assets/materials/model_letters_white.tres",
    "CarpetRed": "res://assets/materials/model_carpet_red.tres",
    "EmitNeon": "res://assets/materials/model_emit_neon.tres",
    "EmitSky": "res://assets/materials/model_emit_sky.tres",
    "WindowGlass": "res://assets/materials/window_glass.tres",
    "EmitPurple": "res://assets/materials/model_emit_purple.tres",
    "EmitCyan": "res://assets/materials/model_emit_cyan.tres",
    "EmitGreen": "res://assets/materials/model_emit_green.tres",
    "EmitRed": "res://assets/materials/model_emit_red.tres",
    "EmitWarm": "res://assets/materials/model_emit_warm.tres",
}

# Maillages a extraire en ressource a l'import (pour un MeshInstance3D direct dans une scene).
EXTRA_MESHES = {
    "larp_it_letters": {"larp_it_letters_LarpItLetters": "res://assets/models/meshes/larp_it_letters.res"},
}


def write_import_stub(glb_path: str) -> str:
    """Cree le <glb>.import minimal d'un nouveau modele : Godot le complete (uid, chemins,
    autres reglages) a son premier import, en gardant les reglages deja ecrits."""
    imp = glb_path + ".import"
    with open(imp, "w", encoding="utf-8", newline="\n") as f:
        f.write('[remap]\n\nimporter="scene"\nimporter_version=1\ntype="PackedScene"\n\n'
                '[deps]\n\n[params]\n\n_subresources={\n}\n')
    print("[larp] nouveau .import :", imp)
    return imp


def patch_import(glb_path: str) -> bool:
    """Ecrit dans <glb>.import le remplacement des materiaux (et l'extraction de maillage).

    Pour un nouveau .glb, le fichier .import est cree ici (write_import_stub) : un seul
    import Godot suffit ensuite.
    """
    imp = glb_path + ".import"
    if not os.path.exists(imp):
        write_import_stub(glb_path)
    name = os.path.splitext(os.path.basename(glb_path))[0]
    lines = ['"materials": {']
    entries = []
    for mat, path in GODOT_MATERIALS.items():
        entries.append('"%s": {\n"use_external/enabled": true,\n"use_external/fallback_path": "%s",\n'
                       '"use_external/path": "%s"\n}' % (mat, path, path))
    lines.append(",\n".join(entries))
    lines.append("}")
    meshes = EXTRA_MESHES.get(name)
    if meshes:
        # Godot ne reecrit pas un maillage extrait qui existe deja : on le supprime pour
        # que le prochain import le regenere a partir du nouveau .glb.
        for res_path in meshes.values():
            disk = os.path.join(REPO, res_path.replace("res://", "").replace("/", os.sep))
            if os.path.exists(disk):
                os.remove(disk)
        lines[-1] = "},"
        lines.append('"meshes": {')
        lines.append(",\n".join('"%s": {\n"save_to_file/enabled": true,\n"save_to_file/path": "%s"\n}' % (k, v)
                                for k, v in meshes.items()))
        lines.append("}")
    block = "_subresources={\n" + "\n".join(lines) + "\n}"
    text = open(imp, encoding="utf-8").read()
    start = text.find("_subresources=")
    if start < 0:
        return False
    depth = 0
    end = start
    for i in range(text.index("{", start), len(text)):
        if text[i] == "{":
            depth += 1
        elif text[i] == "}":
            depth -= 1
            if depth == 0:
                end = i + 1
                break
    text = text[:start] + block + text[end:]
    with open(imp, "w", encoding="utf-8", newline="\n") as f:
        f.write(text)
    return True


def layout_roots(spacing: float = 3.0) -> None:
    """Ecarte les racines le long de X dans le .blend (l'export les ramene a l'origine)."""
    roots = [o for o in bpy.context.scene.objects if o.parent is None]
    for i, root in enumerate(roots):
        root.location.x += i * spacing
