"""Dessine les curseurs de souris du jeu : formes epaisses, contour encre, ombre portee indigo.

Usage (depuis la racine du depot) : py tools/build_cursors.py
Chaque curseur est un SVG autonome de 64 x 64 dans assets/ui/cursors/, retouchable dans Inkscape.
Le .import n'est ecrit que s'il manque (Godot y ajoute son uid ensuite).
Les points chauds sont reportes a la main dans assets/ui/cursor_theme.tres : HOTSPOTS ci-dessous
sert de reference, garder les deux d'accord si une forme bouge.

Principe de dessin : chaque piece est tracee trois fois. D'abord l'ombre (decalee, translucide),
puis le contour (la meme piece epaissie en encre), puis le remplissage. Comme tous les contours
passent avant tous les remplissages, les pieces qui se touchent fusionnent en une seule silhouette
sans trait parasite a la jonction (main, curseurs avec badge).
"""
import os
import sys

root = sys.argv[1] if len(sys.argv) > 1 else "."

# Meme reglages que les icones d'applications (sans compression VRAM, sinon
# Input.set_custom_mouse_cursor refuse la texture), sauf : svg/scale a 1 pour que
# 1 unite SVG = 1 pixel du curseur (points chauds exacts), et pas de mipmaps (inutiles
# pour un curseur materiel, toujours affiche a sa taille native).
IMPORT = """[remap]

importer="texture"
type="CompressedTexture2D"

[deps]

source_file="res://%s"

[params]

compress/mode=0
compress/high_quality=false
compress/lossy_quality=0.7
compress/uastc_level=0
compress/rdo_quality_loss=0.0
compress/hdr_compression=1
compress/normal_map=0
compress/channel_pack=0
mipmaps/generate=false
mipmaps/limit=-1
roughness/mode=0
roughness/src_normal=""
process/channel_remap/red=0
process/channel_remap/green=1
process/channel_remap/blue=2
process/channel_remap/alpha=3
process/fix_alpha_border=true
process/premult_alpha=false
process/normal_map_invert_y=false
process/hdr_as_srgb=false
process/hdr_clamp_exposure=false
process/size_limit=0
detect_3d/compress_to=1
svg/scale=1.0
editor/scale_with_editor_scale=false
editor/convert_colors_with_editor_theme=false
"""

SIZE = 64
INK = "#171A21"  # encre de l'interface (0.09, 0.10, 0.13)
WHITE = "#FFFFFF"
SHADOW = "#1E1250"  # meme ombre indigo profond que le logo
SHADOW_OPACITY = 0.45
SHADOW_OFFSET = (2, 3)
OUTLINE = 3.5  # epaisseur du contour encre, de chaque cote de la piece
C = 30.5  # centre des formes symetriques : decale vers le haut a gauche pour laisser la place a l'ombre

DEFS = """  <defs>
    <linearGradient id="acc" x1="0" y1="0" x2="0" y2="1">
      <stop offset="0" stop-color="#8B85FF"/><stop offset="1" stop-color="#5B43F0"/>
    </linearGradient>
    <linearGradient id="red" x1="0" y1="0" x2="0" y2="1">
      <stop offset="0" stop-color="#FF6B6B"/><stop offset="1" stop-color="#D91A2A"/>
    </linearGradient>
    <linearGradient id="sand" x1="0" y1="0" x2="1" y2="1">
      <stop offset="0" stop-color="#DC42A8"/><stop offset="1" stop-color="#FF855C"/>
    </linearGradient>
  </defs>
"""


def fill(el, color):
    """Piece pleine : `el` est une balise SVG sans style ni fermeture, ex. '<path d="..."'."""
    return ("fill", el, color, 0.0)


def stroke(el, color, width):
    """Piece tracee au trait (anneau, barre) : le contour l'entoure des deux cotes."""
    return ("stroke", el, color, width)


def render_piece(piece, layer, scale=1.0):
    kind, el, color, width = piece
    # Le contour garde la meme epaisseur a l'ecran meme dans un groupe reduit (badges).
    out = 2.0 * OUTLINE / scale
    if layer == "fill":
        if kind == "fill":
            return '%s fill="%s"/>' % (el, color)
        return '%s fill="none" stroke="%s" stroke-width="%g" stroke-linecap="round"/>' % (el, color, width)
    paint = INK if layer == "outline" else SHADOW
    if kind == "fill":
        return '%s fill="%s" stroke="%s" stroke-width="%g" stroke-linejoin="round"/>' % (el, paint, paint, out)
    return '%s fill="none" stroke="%s" stroke-width="%g" stroke-linecap="round" stroke-linejoin="round"/>' % (
        el, paint, width + out)


def group(pieces, transform="", details="", scale=1.0):
    """Un groupe de pieces qui partagent la meme silhouette, avec des details par-dessus."""
    return {"pieces": pieces, "transform": transform, "details": details, "scale": scale}


def transform_attr(g):
    return ' transform="%s"' % g["transform"] if g["transform"] else ""


def svg(groups):
    lines = ['<svg xmlns="http://www.w3.org/2000/svg" width="%d" height="%d" viewBox="0 0 %d %d">' % (SIZE, SIZE, SIZE, SIZE), DEFS]
    # Ombre de tous les groupes en premier, dans un seul calque translucide : l'opacite
    # de groupe evite que les recouvrements de pieces s'assombrissent.
    lines.append('  <g opacity="%g" transform="translate(%g %g)">' % (SHADOW_OPACITY, SHADOW_OFFSET[0], SHADOW_OFFSET[1]))
    for g in groups:
        lines.append("    <g%s>" % transform_attr(g))
        lines += ["      " + render_piece(p, "shadow", g["scale"]) for p in g["pieces"]]
        lines.append("    </g>")
    lines.append("  </g>")
    # Ensuite chaque groupe complet (contour puis remplissage puis details) : un badge
    # dessine apres la fleche passe devant elle, son contour la decoupe proprement.
    for g in groups:
        lines.append("  <g%s>" % transform_attr(g))
        lines += ["    " + render_piece(p, "outline", g["scale"]) for p in g["pieces"]]
        lines += ["    " + render_piece(p, "fill", g["scale"]) for p in g["pieces"]]
        if g["details"]:
            lines.append("    " + g["details"])
        lines.append("  </g>")
    lines.append("</svg>\n")
    return "\n".join(lines)


def at_center(extra=""):
    return ("translate(%g %g) %s" % (C, C, extra)).strip()


# --- Fleche -------------------------------------------------------------------
# Pointe en (7, 6) : le contour arrondi la repousse vers (5.6, 2.8), le premier pixel opaque
# de la pointe est donc (5, 3), c'est le point chaud.
ARROW_D = "M7 6 L7 46 L17 37 L24 53 L31 50 L24.5 35.5 L37 35.5 Z"
# Queue de la fleche, coloree en accent : la touche fun, sans toucher a la lisibilite de la pointe.
ARROW_TAIL = '<path d="M17 37 L24 53 L31 50 L24.5 35.5 Z" fill="url(#acc)"/>'


def arrow_group():
    return group([fill('<path d="%s"' % ARROW_D, WHITE)], details=ARROW_TAIL)


# --- Main qui pointe ----------------------------------------------------------
def hand_group():
    pieces = [
        fill('<rect x="19" y="5" width="10" height="32" rx="5"', WHITE),  # index tendu
        fill('<rect x="13" y="26" width="35" height="23" rx="9"', WHITE),  # paume
        fill('<rect x="28" y="22" width="8" height="14" rx="4"', WHITE),  # majeur replie
        fill('<rect x="35.5" y="24" width="8" height="13" rx="4"', WHITE),  # annulaire
        fill('<rect x="42" y="26.5" width="7" height="12" rx="3.5"', WHITE),  # auriculaire
        fill('<ellipse cx="14" cy="36" rx="7.5" ry="5" transform="rotate(-35 14 36)"', WHITE),  # pouce
        fill('<rect x="16" y="47" width="29" height="10" rx="3"', "url(#acc)"),  # manchette
    ]
    # Plis des doigts : quelques traits encre pour lire la main, sans charger le dessin.
    details = ('<g fill="none" stroke="%s" stroke-width="2" stroke-linecap="round">'
               '<path d="M29 29 L29 35"/><path d="M36 28 L36 34"/><path d="M43 30 L43 34.5"/>'
               '<path d="M19.5 39 Q23 41.5 26 39"/></g>' % INK)
    # Decalage d'un demi-pixel : l'axe de l'index (x = 24) tombe au milieu du pixel 24,
    # le point chaud vise donc exactement le bout du doigt au lieu d'une frontiere de pixels.
    return group(pieces, transform="translate(0.5 0)", details=details)


# --- Barre de texte -----------------------------------------------------------
def ibeam_group():
    pieces = [
        fill('<rect x="-3" y="-19" width="6" height="38" rx="2"', WHITE),
        fill('<rect x="-10" y="-23" width="20" height="6" rx="3"', "url(#acc)"),
        fill('<rect x="-10" y="17" width="20" height="6" rx="3"', "url(#acc)"),
    ]
    return group(pieces, transform=at_center())


# --- Doubles fleches de redimensionnement ------------------------------------
CENTER_DOT = '<circle cx="0" cy="0" r="3" fill="url(#acc)"/>'


def double_d(half):
    """Double fleche horizontale de demi-longueur `half`, tetes de 12 de long et 22 de large."""
    b = half - 12
    return "M%g 0 L%g -11 L%g -4 L%g -4 L%g -11 L%g 0 L%g 11 L%g 4 L%g 4 L%g 11 Z" % (
        -half, -b, -b, b, b, half, b, b, -b, -b)


def double_group(angle):
    # En diagonale la fleche n'occupe que la diagonale du carre : on l'allonge pour
    # qu'elle paraisse aussi grosse que les versions horizontale et verticale.
    half = 25 if angle % 90 == 0 else 31
    return group([fill('<path d="%s"' % double_d(half), WHITE)], transform=at_center("rotate(%g)" % angle), details=CENTER_DOT)


# --- Deplacement --------------------------------------------------------------
MOVE_D = ("M0 -25 L9 -15 L4 -15 L4 -4 L15 -4 L15 -9 L25 0 L15 9 L15 4 L4 4 L4 15 L9 15 "
          "L0 25 L-9 15 L-4 15 L-4 4 L-15 4 L-15 9 L-25 0 L-15 -9 L-15 -4 L-4 -4 L-4 -15 L-9 -15 Z")


def move_group():
    details = '<circle cx="0" cy="0" r="6" fill="url(#acc)" stroke="%s" stroke-width="2"/>' % INK
    return group([fill('<path d="%s"' % MOVE_D, WHITE)], transform=at_center(), details=details)


# --- Interdit -----------------------------------------------------------------
def forbidden_group():
    pieces = [
        fill('<circle cx="0" cy="0" r="20"', WHITE),
        stroke('<circle cx="0" cy="0" r="20"', "url(#red)", 7),
    ]
    # La barre reste a l'interieur de l'anneau : pas besoin de contour, elle se detache sur le blanc.
    details = '<path d="M-13 -13 L13 13" stroke="#E5202B" stroke-width="7" stroke-linecap="round"/>'
    return group(pieces, transform=at_center(), details=details)


# --- Sablier (attente) --------------------------------------------------------
GLASS_D = ("M-12 -20 L12 -20 C12 -7 3 -4 3 0 C3 4 12 7 12 20 L-12 20 "
           "C-12 7 -3 4 -3 0 C-3 -4 -12 -7 -12 -20 Z")
SAND = ('<path d="M-7.5 -12 L7.5 -12 C6 -6 2 -4 0 -1.5 C-2 -4 -6 -6 -7.5 -12 Z" fill="url(#sand)"/>'
        '<path d="M0 -1.5 L0 9" stroke="#E8559A" stroke-width="1.6" stroke-linecap="round"/>'
        '<path d="M-9.5 17 C-8 11 -3 8.5 0 8.5 C3 8.5 8 11 9.5 17 Z" fill="url(#sand)"/>')


def hourglass_pieces():
    return [
        fill('<path d="%s"' % GLASS_D, WHITE),
        fill('<rect x="-16" y="-26" width="32" height="7" rx="3.5"', "url(#acc)"),
        fill('<rect x="-16" y="19" width="32" height="7" rx="3.5"', "url(#acc)"),
    ]


def wait_group():
    return group(hourglass_pieces(), transform=at_center(), details=SAND)


# --- Badges poses sur la fleche (occupe, aide) -------------------------------
BADGE_SCALE = 0.5
BADGE_AT = (47, 45)


def busy_badge():
    t = "translate(%g %g) scale(%g)" % (BADGE_AT[0], BADGE_AT[1], BADGE_SCALE)
    return group(hourglass_pieces(), transform=t, details=SAND, scale=BADGE_SCALE)


def help_badge():
    t = "translate(%g %g)" % BADGE_AT
    details = ('<g fill="none" stroke="#FFFFFF" stroke-width="3" stroke-linecap="round" stroke-linejoin="round">'
               '<path d="M-3.6 -3.8 C-3.6 -8.6 3.6 -8.6 3.6 -3.8 C3.6 -0.6 0 -0.4 0 2.6"/></g>'
               '<circle cx="0" cy="7" r="1.9" fill="#FFFFFF"/>')
    return group([fill('<circle cx="0" cy="0" r="12"', "url(#acc)")], transform=t, details=details)


# --- Croix de visee -----------------------------------------------------------
def cross_group():
    # Les branches restent hors de l'anneau : si elles le traversaient, leurs contours
    # dessineraient un X encre parasite a l'interieur. Le contour de l'anneau et celui du
    # point se rejoignent et forment une pastille sombre qui fait ressortir le point rouge.
    pieces = [
        stroke('<circle cx="0" cy="0" r="12"', WHITE, 3.5),
        fill('<rect x="-3" y="-26" width="6" height="10" rx="3"', WHITE),
        fill('<rect x="-3" y="16" width="6" height="10" rx="3"', WHITE),
        fill('<rect x="-26" y="-3" width="10" height="6" rx="3"', WHITE),
        fill('<rect x="16" y="-3" width="10" height="6" rx="3"', WHITE),
        fill('<circle cx="0" cy="0" r="3.5"', "url(#red)"),
    ]
    return group(pieces, transform=at_center())


CURSORS = {
    # nom : groupes de pieces, du fond vers l'avant
    "arrow": [arrow_group()],
    "pointing_hand": [hand_group()],
    "ibeam": [ibeam_group()],
    "move": [move_group()],
    "hsize": [double_group(0)],
    "vsize": [double_group(90)],
    "fdiagsize": [double_group(45)],  # haut-gauche vers bas-droite
    "bdiagsize": [double_group(-45)],  # bas-gauche vers haut-droite
    "forbidden": [forbidden_group()],
    "wait": [wait_group()],
    "busy": [arrow_group(), busy_badge()],
    "help": [arrow_group(), help_badge()],
    "cross": [cross_group()],
}

# Point chaud de chaque curseur, en pixels de la texture (reference pour cursor_theme.tres).
HOTSPOTS = {
    "arrow": (5, 3), "busy": (5, 3), "help": (5, 3),
    "pointing_hand": (24, 2),  # bout de l'index, premier rang opaque
}

out_dir = root + "/assets/ui/cursors"
os.makedirs(out_dir, exist_ok=True)
for name, groups in CURSORS.items():
    open("%s/%s.svg" % (out_dir, name), "w", encoding="utf-8", newline="\n").write(svg(groups))
    path = "%s/%s.svg.import" % (out_dir, name)
    if not os.path.exists(path):
        open(path, "w", encoding="utf-8", newline="\n").write(IMPORT % ("assets/ui/cursors/%s.svg" % name))
    hotspot = HOTSPOTS.get(name, (int(C), int(C)))
    print("%-14s point chaud %s" % (name, hotspot))
print("%d curseurs" % len(CURSORS))
