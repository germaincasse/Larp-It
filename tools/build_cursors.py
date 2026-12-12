"""Dessine les curseurs de souris du jeu : ceux des visuels Steam (art/steam/boards/), bleu plat,
gros contour blanc, ombre douce. La fleche est le meme trace que sur la banniere Vote.

Usage (depuis la racine du depot) : py tools/build_cursors.py
Chaque curseur est un SVG autonome de 64 x 64 dans assets/ui/cursors/, retouchable dans Inkscape.
Le .import n'est ecrit que s'il manque (Godot y ajoute son uid ensuite).
Les points chauds sont reportes a la main dans assets/ui/cursor_theme.tres : HOTSPOTS ci-dessous
sert de reference, garder les deux d'accord si une forme bouge.

Principe de dessin : chaque piece est tracee trois fois. D'abord l'ombre (decalee, translucide),
puis le contour (la meme piece epaissie en blanc), puis le remplissage. Comme tous les contours
passent avant tous les remplissages, les pieces qui se touchent fusionnent en une seule silhouette
sans trait parasite a la jonction (main, curseurs avec badge).
"""
import os
import sys

root = sys.argv[1] if len(sys.argv) > 1 else "."

# Importes en DPITexture (et pas en image) : le jeu remplace BLUE par la couleur du joueur
# (CursorTheme.tinted). base_scale a 1 : 1 unite SVG = 1 pixel du curseur (points chauds exacts).
IMPORT = """[remap]

importer="svg"
type="DPITexture"

[deps]

source_file="res://%s"

[params]

base_scale=1.0
saturation=1.0
color_map={}
fix_alpha_border=false
premult_alpha=false
compress=true
"""

SIZE = 64
# Couleurs et reglages releves dans art/steam/boards/Banner-Vote.html.
BLUE = "#4D9DFF"  # remplace en jeu par la couleur du joueur : garder CursorTheme.BLUE d'accord
RED = "#E5333F"
GREEN = "#1FCB5A"
WHITE = "#FFFFFF"
SHADOW = "#0F193C"
SHADOW_OPACITY = 0.45
SHADOW_OFFSET = (0, 3)
SHADOW_BLUR = 3
OUTLINE = 3  # epaisseur du contour blanc, de chaque cote de la piece
C = 30.5  # centre des formes symetriques : decale vers le haut a gauche pour laisser la place a l'ombre


def fill(el, color):
    """Piece pleine : `el` est une balise SVG sans style ni fermeture, ex. '<path d="..."'."""
    return ("fill", el, color, 0.0)


def stroke(el, color, width):
    """Piece tracee au trait (anneau, barre) : le contour l'entoure des deux cotes."""
    return ("stroke", el, color, width)


def render_piece(piece, layer, scale=1.0):
    kind, el, color, width = piece
    if layer == "fill":
        if kind == "fill":
            return '%s fill="%s"/>' % (el, color)
        return '%s fill="none" stroke="%s" stroke-width="%g" stroke-linecap="round"/>' % (el, color, width)
    # Le contour garde la meme epaisseur a l'ecran meme dans un groupe reduit (badges).
    # Sa couleur (blanc, ou celle de l'ombre) vient du calque qui contient la piece.
    out = width + 2.0 * OUTLINE / scale
    return '%s%s stroke-width="%g"/>' % (el, ' fill="none"' if kind == "stroke" else "", out)


def group(pieces, transform="", details="", scale=1.0):
    """Un groupe de pieces qui partagent la meme silhouette, avec des details par-dessus."""
    return {"pieces": pieces, "transform": transform, "details": details, "scale": scale}


def transform_attr(g):
    return ' transform="%s"' % g["transform"] if g["transform"] else ""


def svg(groups):
    lines = ['<svg xmlns="http://www.w3.org/2000/svg" width="%d" height="%d" viewBox="0 0 %d %d">' % (SIZE, SIZE, SIZE, SIZE)]
    lines.append('  <defs><filter id="blur" x="-50%%" y="-50%%" width="200%%" height="200%%"><feGaussianBlur stdDeviation="%g"/></filter></defs>' % SHADOW_BLUR)
    joined = 'fill="%s" stroke="%s" stroke-linecap="round" stroke-linejoin="round"'
    # Ombre de tous les groupes en premier, dans un seul calque translucide : l'opacite
    # de groupe evite que les recouvrements de pieces s'assombrissent.
    lines.append('  <g opacity="%g" filter="url(#blur)" transform="translate(%g %g)" %s>' % (
        SHADOW_OPACITY, SHADOW_OFFSET[0], SHADOW_OFFSET[1], joined % (SHADOW, SHADOW)))
    for g in groups:
        lines.append("    <g%s>" % transform_attr(g))
        lines += ["      " + render_piece(p, "outline", g["scale"]) for p in g["pieces"]]
        lines.append("    </g>")
    lines.append("  </g>")
    # Ensuite chaque groupe complet (contour puis remplissage puis details) : un badge
    # dessine apres la fleche passe devant elle, son contour la decoupe proprement.
    for g in groups:
        lines.append("  <g%s>" % transform_attr(g))
        lines.append("    <g %s>" % (joined % (WHITE, WHITE)))
        lines += ["      " + render_piece(p, "outline", g["scale"]) for p in g["pieces"]]
        lines.append("    </g>")
        lines += ["    " + render_piece(p, "fill") for p in g["pieces"]]
        if g["details"]:
            lines.append("    " + g["details"])
        lines.append("  </g>")
    lines.append("</svg>\n")
    return "\n".join(lines)


def at_center(extra=""):
    return ("translate(%g %g) %s" % (C, C, extra)).strip()


def lines_in_white(d, width=2.2):
    """Details par-dessus le bleu : plis des doigts, signes des badges."""
    return '<path d="%s" fill="none" stroke="%s" stroke-width="%g" stroke-linecap="round" stroke-linejoin="round"/>' % (d, WHITE, width)


# --- Fleche -------------------------------------------------------------------
# Trace, inclinaison (14 degres) et taille (54 px pour 24 unites) de la banniere Vote.
# La pointe bleue tombe en (7, 4.5) et son contour blanc commence en (5.6, 1.9) : le point
# chaud (6, 3) est entre les deux.
def arrow_group():
    return group([fill('<path d="M1 1 L7.2 21.5 L11.3 12.6 L20.6 9.2 Z"', BLUE)],
                 transform="translate(7 4.5) rotate(14) scale(2.25) translate(-1 -1)", scale=2.25)


# --- Mains --------------------------------------------------------------------
def hand_group():
    pieces = [
        fill('<rect x="19" y="5" width="10" height="34" rx="5"', BLUE),  # index tendu
        fill('<rect x="27" y="22" width="9" height="16" rx="4.5"', BLUE),  # majeur replie
        fill('<rect x="34.5" y="24" width="9" height="16" rx="4.5"', BLUE),  # annulaire
        fill('<rect x="41.5" y="27" width="8" height="16" rx="4"', BLUE),  # auriculaire
        fill('<path d="M19 30 H49.5 V40 C49.5 50 43 55 34 55 C26 55 22 52 18.5 47 L10.5 36.5 C7.5 32.5 12.5 28 16 31.5 L19 34.5 Z"', BLUE),  # paume et pouce
    ]
    # Decalage d'un demi-pixel : l'axe de l'index (x = 24) tombe au milieu du pixel 24,
    # le point chaud vise donc exactement le bout du doigt au lieu d'une frontiere de pixels.
    return group(pieces, transform="translate(0.5 0)",
                 details=lines_in_white("M28.2 28 V36 M35.4 29 V36 M42.4 31 V36.5"))


def grab_group():
    pieces = [
        fill('<rect x="-17" y="-15" width="9" height="20" rx="4.5"', BLUE),
        fill('<rect x="-9" y="-18" width="9.5" height="20" rx="4.7"', BLUE),
        fill('<rect x="-0.5" y="-17" width="9.5" height="20" rx="4.7"', BLUE),
        fill('<rect x="8" y="-13" width="9" height="20" rx="4.5"', BLUE),
        fill('<path d="M-17 -6 H17 V4 C17 14 10 19 1 19 C-8 19 -13 16 -16 10 L-21 2 C-23.5 -2.5 -19 -5.5 -17 -4 Z"', BLUE),
    ]
    return group(pieces, transform=at_center(), details=lines_in_white("M-8.5 -10 V-3 M0 -12 V-3 M8.5 -10 V-3"))


# --- Barre de texte -----------------------------------------------------------
def ibeam_group():
    pieces = [stroke('<path d="M-8 -20 C-3 -20 0 -18.5 0 -15 C0 -18.5 3 -20 8 -20 M0 -15 V15 M-8 20 C-3 20 0 18.5 0 15 C0 18.5 3 20 8 20"', BLUE, 5)]
    return group(pieces, transform=at_center())


# --- Fleches de redimensionnement, de separation, de deplacement --------------
def double_d(half):
    """Double fleche horizontale de demi-longueur `half`, pointes a encoche comme la fleche."""
    wing, notch = half - 14, half - 11
    return "M%g 0 L%g -11 L%g -3.5 L%g -3.5 L%g -11 L%g 0 L%g 11 L%g 3.5 L%g 3.5 L%g 11 Z" % (
        -half, -wing, -notch, notch, wing, half, wing, notch, -notch, -wing)


def double_group(angle):
    # En diagonale la fleche n'occupe que la diagonale du carre : on l'allonge pour
    # qu'elle paraisse aussi grosse que les versions horizontale et verticale.
    half = 24 if angle % 90 == 0 else 28
    return group([fill('<path d="%s"' % double_d(half), BLUE)], transform=at_center("rotate(%g)" % angle))


def split_group(angle):
    pieces = [
        fill('<rect x="-3" y="-19" width="6" height="38" rx="3"', BLUE),
        fill('<path d="M25 0 L11 -10 L14 0 L11 10 Z"', BLUE),
        fill('<path d="M-25 0 L-11 -10 L-14 0 L-11 10 Z"', BLUE),
    ]
    return group(pieces, transform=at_center("rotate(%g)" % angle))


def move_group():
    d = "M-24 0 L-14 -8 L-16 -3 L16 -3 L14 -8 L24 0 L14 8 L16 3 L-16 3 L-14 8 Z"
    pieces = [
        fill('<circle cx="0" cy="0" r="8"', WHITE),  # bouche les jours entre les branches
        fill('<path d="%s"' % d, BLUE),
        fill('<path transform="rotate(90)" d="%s"' % d, BLUE),
    ]
    return group(pieces, transform=at_center())


# --- Interdit -----------------------------------------------------------------
def forbidden_group():
    pieces = [
        fill('<circle cx="0" cy="0" r="18"', WHITE),
        stroke('<circle cx="0" cy="0" r="18"', RED, 7),
        stroke('<path d="M-12 -12 L12 12"', RED, 7),
    ]
    return group(pieces, transform=at_center())


# --- Sablier (attente) --------------------------------------------------------
def hourglass_pieces():
    return [
        fill('<path d="M-12 -19 H12 C12 -7 4 -4 4 0 C4 4 12 7 12 19 H-12 C-12 7 -4 4 -4 0 C-4 -4 -12 -7 -12 -19 Z"', BLUE),
        fill('<rect x="-16" y="-23" width="32" height="7" rx="3.5"', BLUE),
        fill('<rect x="-16" y="16" width="32" height="7" rx="3.5"', BLUE),
    ]


SAND = ('<path d="M-6.5 -10.5 H6.5 C5 -6.5 1.5 -4.5 0 -2 C-1.5 -4.5 -5 -6.5 -6.5 -10.5 Z M-8 13 C-7 8 -3 6.5 0 6.5 C3 6.5 7 8 8 13 Z" '
        'fill="%s" stroke="%s" stroke-width="1.5" stroke-linejoin="round"/>' % (WHITE, WHITE))


def wait_group():
    return group(hourglass_pieces(), transform=at_center(), details=SAND)


# --- Badges poses sur la fleche (occupe, aide, depot possible) ----------------
BADGE_AT = (46, 44.5)


def busy_badge():
    return group(hourglass_pieces(), transform="translate(%g %g) scale(0.55)" % BADGE_AT, details=SAND, scale=0.55)


def round_badge(color, details):
    return group([fill('<circle cx="0" cy="0" r="11"', color)], transform="translate(%g %g)" % BADGE_AT, details=details)


# --- Croix de visee -----------------------------------------------------------
def cross_group():
    # L'anneau reste a jour autour du point : on voit ce qu'on vise.
    pieces = [
        stroke('<circle cx="0" cy="0" r="15"', BLUE, 4),
        stroke('<path d="M0 -24 V-15 M0 24 V15 M-24 0 H-15 M24 0 H15"', BLUE, 4),
        fill('<circle cx="0" cy="0" r="2.5"', BLUE),
    ]
    return group(pieces, transform=at_center())


CURSORS = {
    # nom : groupes de pieces, du fond vers l'avant
    "arrow": [arrow_group()],
    "pointing_hand": [hand_group()],
    "ibeam": [ibeam_group()],
    "drag": [grab_group()],
    "can_drop": [arrow_group(), round_badge(GREEN, lines_in_white("M0 -5 V5 M-5 0 H5", 3.2))],
    "move": [move_group()],
    "hsize": [double_group(0)],
    "vsize": [double_group(90)],
    "fdiagsize": [double_group(45)],  # haut-gauche vers bas-droite
    "bdiagsize": [double_group(-45)],  # bas-gauche vers haut-droite
    "hsplit": [split_group(0)],
    "vsplit": [split_group(90)],
    "forbidden": [forbidden_group()],
    "wait": [wait_group()],
    "busy": [arrow_group(), busy_badge()],
    "help": [arrow_group(), round_badge(BLUE, lines_in_white("M-3.4 -3 C-3.4 -7.4 3.4 -7.4 3.4 -3 C3.4 -0.2 0 0 0 2.2 M0 6.2 V6.3", 2.9))],
    "cross": [cross_group()],
}

# Point chaud de chaque curseur, en pixels de la texture (reference pour cursor_theme.tres).
HOTSPOTS = {
    "arrow": (6, 3), "busy": (6, 3), "help": (6, 3), "can_drop": (6, 3),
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
