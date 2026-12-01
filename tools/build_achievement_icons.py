"""Compose les icones des succes Steam : badge arrondi en degrade + pictogramme Lucide blanc.

Usage (depuis la racine du depot) : py tools/build_achievement_icons.py [racine] [--sheet planche.png]
Sortie : art/steam/achievements/<NOM>.jpg (debloque) et <NOM>_locked.jpg (gris), 256 x 256,
le format demande par Steamworks. Les noms d'API sont ceux de scripts/achievements.gd.

Seul Pillow est necessaire : les SVG Lucide (traits seulement) sont relus et traces ici,
sans moteur SVG (path M/L/H/V/C/S/Q/T/A/Z, circle, rect, line, polyline, ellipse).
"""
import math
import os
import re
import sys
import xml.etree.ElementTree as ET

from PIL import Image, ImageDraw, ImageFilter

SIZE = 256
SS = 4  # sur-echantillonnage : on trace en 1024 puis on reduit (bords lisses)
ICON_BOX = 124  # cote du pictogramme dans l'icone finale, en pixels
BADGE = 204  # cote du badge
BADGE_RADIUS = 56
OUTLINE = "#1E1250"  # contour sombre du logo LARP IT
SKY_TOP, SKY_BOTTOM = "#4D33B8", "#1A124D"  # fond de art/steam/page_background.svg

# nom d'API : (pictogramme Lucide ou "tomato", couleur du haut, couleur du bas)
# Les couleurs viennent du jeu : logo (rouge, vert), fond de la page Steam, couleurs des joueurs.
ACHIEVEMENTS = {
    "FIRST_TALK": ("mic", "#FF8AC2", "#DB2C7B"),  # Mic Check
    "FIRST_GAME": ("clock", "#6FA8FF", "#2F5BE0"),  # Clocked In
    "WINNER": ("trophy", "#FFD95A", "#F08A0B"),  # Employee of the Month
    "SHERLOCK": ("search", "#4FE3E3", "#0E8F9E"),  # Sherlock
    "MASTER_LARPER": ("venetian-mask", "#A985FF", "#5B33D6"),  # Master Larper
    "HACKER": ("bug", "#5CF27A", "#13A548"),  # Script Kiddie (vert du logo)
    "TOMATO_MAGNET": ("tomato", "#FF6B5B", "#D91A2A"),  # Tomato Magnet (rouge du logo)
    "SHARPSHOOTER": ("circle-dot", "#FFAA6B", "#E8551F"),  # Sharpshooter
    "ARTIST": ("pencil", "#C8F25C", "#5FA312"),  # Visual Aid
    "HAT_COLLECTOR": ("graduation-cap", ("#7848EE", "#DC42A8", "#FF855C")),  # Hat Trick
}

# Pas de tomate chez Lucide : dessinee ici dans la meme grille de 24, au meme trait.
TOMATO = [
    ("ellipse", {"cx": "12", "cy": "14.6", "rx": "9", "ry": "7.4"}),  # plus large que haute
    ("path", {"d": "M12 7.2V4.2q0-1.6 1.8-2.2"}),  # queue recourbee : pas une bombe
    ("path", {"d": "M12 7.2 7.4 5.6M12 7.2l4.6-1.6M12 7.2 9 10M12 7.2l3 2.8"}),  # collerette en etoile
    ("path", {"d": "M6.6 15.2a5 5 0 0 1 2.2-3.6"}),  # reflet
]
# Une cible : le cercle du milieu de circle-dot est ajoute ici.
EXTRA = {"circle-dot": [("circle", {"cx": "12", "cy": "12", "r": "5.5"})]}


# --- Lecture des formes SVG ------------------------------------------------------

class _Scanner:
    """Lit les nombres d'un attribut d, y compris les drapeaux d'arc colles ("0 0 1.5.5")."""

    NUMBER = re.compile(r"[-+]?(?:\d*\.\d+|\d+\.?)(?:[eE][-+]?\d+)?")

    def __init__(self, text):
        self.text = text
        self.pos = 0

    def _skip(self):
        while self.pos < len(self.text) and self.text[self.pos] in " ,\t\r\n":
            self.pos += 1

    def has_number(self):
        self._skip()
        return self.pos < len(self.text) and (self.text[self.pos] in "+-." or self.text[self.pos].isdigit())

    def command(self):
        self._skip()
        if self.pos < len(self.text) and self.text[self.pos].isalpha():
            self.pos += 1
            return self.text[self.pos - 1]
        return None

    def number(self):
        self._skip()
        match = self.NUMBER.match(self.text, self.pos)
        if not match:
            raise ValueError("nombre attendu en %d : %s" % (self.pos, self.text))
        self.pos = match.end()
        return float(match.group())

    def flag(self):
        self._skip()
        self.pos += 1
        return self.text[self.pos - 1] == "1"


def _arc(x1, y1, rx, ry, phi, large, sweep, x2, y2):
    """Points d'un arc elliptique SVG (conversion vers le centre, spec SVG F.6.5)."""
    if rx == 0 or ry == 0:
        return [(x2, y2)]
    rx, ry = abs(rx), abs(ry)
    cp, sp = math.cos(math.radians(phi)), math.sin(math.radians(phi))
    dx, dy = (x1 - x2) / 2, (y1 - y2) / 2
    x1p, y1p = cp * dx + sp * dy, -sp * dx + cp * dy
    lam = x1p * x1p / (rx * rx) + y1p * y1p / (ry * ry)
    if lam > 1:
        rx, ry = rx * math.sqrt(lam), ry * math.sqrt(lam)
    num = rx * rx * ry * ry - rx * rx * y1p * y1p - ry * ry * x1p * x1p
    den = rx * rx * y1p * y1p + ry * ry * x1p * x1p
    coef = math.sqrt(max(0.0, num / den)) * (-1 if large == sweep else 1)
    cxp, cyp = coef * rx * y1p / ry, -coef * ry * x1p / rx
    cx = cp * cxp - sp * cyp + (x1 + x2) / 2
    cy = sp * cxp + cp * cyp + (y1 + y2) / 2

    def angle(ux, uy, vx, vy):
        return math.atan2(ux * vy - uy * vx, ux * vx + uy * vy)

    ux, uy = (x1p - cxp) / rx, (y1p - cyp) / ry
    start = angle(1, 0, ux, uy)
    delta = angle(ux, uy, (-x1p - cxp) / rx, (-y1p - cyp) / ry)
    if not sweep and delta > 0:
        delta -= 2 * math.pi
    elif sweep and delta < 0:
        delta += 2 * math.pi
    steps = max(4, int(abs(delta) / (math.pi / 32)) + 1)
    points = []
    for i in range(1, steps + 1):
        t = start + delta * i / steps
        x, y = rx * math.cos(t), ry * math.sin(t)
        points.append((cx + cp * x - sp * y, cy + sp * x + cp * y))
    return points


def _bezier(points, steps=24):
    """Points d'une courbe de Bezier (quadratique ou cubique), sans le point de depart."""
    out = []
    n = len(points) - 1
    for i in range(1, steps + 1):
        t = i / steps
        x = y = 0.0
        for k, (px, py) in enumerate(points):
            c = math.comb(n, k) * (1 - t) ** (n - k) * t ** k
            x, y = x + c * px, y + c * py
        out.append((x, y))
    return out


def path_polylines(d):
    """Polylignes (listes de points) d'un attribut d."""
    scan = _Scanner(d)
    lines, current = [], []
    x = y = start_x = start_y = 0.0
    last_control = None
    cmd = None
    while True:
        new_cmd = scan.command()
        if new_cmd is None:
            if not scan.has_number():
                break
        else:
            cmd = new_cmd
        rel = cmd.islower()
        op = cmd.upper()
        ox, oy = (x, y) if rel else (0.0, 0.0)
        control = None
        if op == "Z":
            if current:
                current.append((start_x, start_y))
            x, y = start_x, start_y
            if current:
                lines.append(current)
            current = []
            continue
        if op == "M":
            if len(current) > 1:
                lines.append(current)
            x, y = ox + scan.number(), oy + scan.number()
            start_x, start_y = x, y
            current = [(x, y)]
            cmd = "l" if rel else "L"  # les paires suivantes sont des lignes
        elif op == "L":
            x, y = ox + scan.number(), oy + scan.number()
            current.append((x, y))
        elif op == "H":
            x = ox + scan.number()
            current.append((x, y))
        elif op == "V":
            y = oy + scan.number()
            current.append((x, y))
        elif op in "CS":
            if op == "C":
                c1 = (ox + scan.number(), oy + scan.number())
            else:
                c1 = (2 * x - last_control[0], 2 * y - last_control[1]) if last_control else (x, y)
            c2 = (ox + scan.number(), oy + scan.number())
            end = (ox + scan.number(), oy + scan.number())
            current += _bezier([(x, y), c1, c2, end])
            control = c2
            x, y = end
        elif op in "QT":
            if op == "Q":
                c1 = (ox + scan.number(), oy + scan.number())
            else:
                c1 = (2 * x - last_control[0], 2 * y - last_control[1]) if last_control else (x, y)
            end = (ox + scan.number(), oy + scan.number())
            current += _bezier([(x, y), c1, end], 16)
            control = c1
            x, y = end
        elif op == "A":
            rx, ry, phi = scan.number(), scan.number(), scan.number()
            large, sweep = scan.flag(), scan.flag()
            end = (ox + scan.number(), oy + scan.number())
            current += _arc(x, y, rx, ry, phi, large, sweep, end[0], end[1])
            x, y = end
        else:
            raise ValueError("commande SVG non geree : " + cmd)
        last_control = control
    if len(current) > 1:
        lines.append(current)
    return lines


def _ellipse(cx, cy, rx, ry):
    steps = 96
    return [[(cx + rx * math.cos(2 * math.pi * i / steps), cy + ry * math.sin(2 * math.pi * i / steps)) for i in range(steps + 1)]]


def _rect_path(x, y, w, h, rx):
    if rx <= 0:
        return "M%g %gH%gV%gH%gZ" % (x, y, x + w, y + h, x)
    rx = min(rx, w / 2, h / 2)
    return ("M%g %gH%gA%g %g 0 0 1 %g %gV%gA%g %g 0 0 1 %g %gH%gA%g %g 0 0 1 %g %gV%gA%g %g 0 0 1 %g %gZ" % (
        x + rx, y, x + w - rx, rx, rx, x + w, y + rx, y + h - rx, rx, rx, x + w - rx, y + h,
        x + rx, rx, rx, x, y + h - rx, y + rx, rx, rx, x + rx, y))


def shape_polylines(tag, a):
    """Polylignes d'un element SVG de Lucide."""
    f = lambda key, default="0": float(a.get(key, default))
    if tag == "path":
        return path_polylines(a["d"])
    if tag == "circle":
        return _ellipse(f("cx"), f("cy"), f("r"), f("r"))
    if tag == "ellipse":
        return _ellipse(f("cx"), f("cy"), f("rx"), f("ry"))
    if tag == "rect":
        rx = f("rx", a.get("ry", "0"))
        return path_polylines(_rect_path(f("x"), f("y"), f("width"), f("height"), rx))
    if tag == "line":
        return [[(f("x1"), f("y1")), (f("x2"), f("y2"))]]
    if tag in ("polyline", "polygon"):
        nums = [float(n) for n in re.findall(_Scanner.NUMBER, a["points"])]
        points = list(zip(nums[0::2], nums[1::2]))
        return [points + ([points[0]] if tag == "polygon" else [])]
    return []


def load_icon(lucide_dir, name):
    """Elements (tag, attributs) d'une icone Lucide, ou de la tomate."""
    if name == "tomato":
        return list(TOMATO)
    tree = ET.parse(os.path.join(lucide_dir, name + ".svg"))
    shapes = []
    for element in tree.getroot().iter():
        tag = element.tag.split("}")[-1]
        if tag in ("path", "circle", "ellipse", "rect", "line", "polyline", "polygon"):
            shapes.append((tag, element.attrib))
    return shapes + EXTRA.get(name, [])


def icon_mask(shapes, box, stroke=2.0):
    """Masque (L) du pictogramme trace en traits ronds, dans un carre de `box` pixels."""
    mask = Image.new("L", (box, box), 0)
    draw = ImageDraw.Draw(mask)
    scale = box / 24.0
    width = stroke * scale
    r = width / 2
    for tag, attrs in shapes:
        for line in shape_polylines(tag, attrs):
            pts = [(px * scale, py * scale) for px, py in line]
            for p, q in zip(pts, pts[1:]):
                draw.line([p, q], fill=255, width=max(1, round(width)))
            for px, py in pts:  # bouts et angles arrondis (stroke-linecap/linejoin="round")
                draw.ellipse([px - r, py - r, px + r, py + r], fill=255)
    return mask


# --- Composition -----------------------------------------------------------------

def _rgb(hex_color):
    hex_color = hex_color.lstrip("#")
    return tuple(int(hex_color[i:i + 2], 16) for i in (0, 2, 4))


def gradient(size, stops, diagonal=False):
    """Degrade vertical (ou diagonal) entre plusieurs couleurs."""
    w, h = size
    colors = [_rgb(c) for c in stops]
    ramp = Image.new("RGB", (256, 1))
    for i in range(256):
        t = i / 255 * (len(colors) - 1)
        k = min(int(t), len(colors) - 2)
        u = t - k
        ramp.putpixel((i, 0), tuple(round(a + (b - a) * u) for a, b in zip(colors[k], colors[k + 1])))
    if not diagonal:
        return ramp.resize((h, 1)).rotate(-90, expand=True).resize((w, h))
    big = ramp.resize((w * 2, h * 2)).rotate(-45, resample=Image.BICUBIC)
    return big.crop((w // 2, h // 2, w // 2 + w, h // 2 + h))


def compose(shapes, colors):
    """Icone debloquee (RGB, SIZE x SIZE)."""
    s = SIZE * SS
    image = gradient((s, s), [SKY_TOP, SKY_BOTTOM])
    # Halo rose derriere le badge, comme la lueur du fond de la page Steam.
    glow = Image.new("L", (s, s), 0)
    ImageDraw.Draw(glow).ellipse([s * 0.12, s * 0.16, s * 0.88, s * 0.92], fill=110)
    glow = glow.filter(ImageFilter.GaussianBlur(s * 0.08))
    image.paste(Image.new("RGB", (s, s), _rgb("#FF8CC8")), (0, 0), glow)

    badge = BADGE * SS
    radius = BADGE_RADIUS * SS
    x0 = (s - badge) // 2
    y0 = x0 - 4 * SS
    box = [x0, y0, x0 + badge, y0 + badge]
    # Ombre portee sombre (comme le contour du logo), puis badge en degrade borde de blanc.
    shadow = Image.new("L", (s, s), 0)
    ImageDraw.Draw(shadow).rounded_rectangle([x0, y0 + 12 * SS, x0 + badge, y0 + badge + 12 * SS], radius, fill=255)
    image.paste(Image.new("RGB", (s, s), _rgb(OUTLINE)), (0, 0), shadow)
    shape = Image.new("L", (s, s), 0)
    ImageDraw.Draw(shape).rounded_rectangle(box, radius, fill=255)
    stops = list(colors) if isinstance(colors, tuple) else [colors]
    fill = gradient((badge, badge), stops, diagonal=len(stops) > 2)
    image.paste(fill, (x0, y0), shape.crop(box))
    # Reflet doux sur le haut du badge.
    shine = Image.new("L", (s, s), 0)
    ImageDraw.Draw(shine).ellipse([x0 - badge * 0.3, y0 - badge * 0.75, x0 + badge * 1.3, y0 + badge * 0.42], fill=42)
    shine = Image.composite(shine, Image.new("L", (s, s), 0), shape)
    image.paste(Image.new("RGB", (s, s), (255, 255, 255)), (0, 0), shine)
    ImageDraw.Draw(image).rounded_rectangle(box, radius, outline=(255, 255, 255), width=7 * SS)

    # Pictogramme blanc avec son ombre sombre decalee vers le bas.
    icon = ICON_BOX * SS
    mask = icon_mask(shapes, icon)
    ix = (s - icon) // 2
    iy = y0 + (badge - icon) // 2
    dark = Image.new("RGB", (icon, icon), _rgb(OUTLINE))
    image.paste(dark, (ix, iy + 6 * SS), mask.point(lambda v: v * 150 // 255))
    image.paste(Image.new("RGB", (icon, icon), (255, 255, 255)), (ix, iy), mask)
    return image.resize((SIZE, SIZE), Image.LANCZOS)


def stops_of(entry):
    """Couleurs du badge : (haut, bas) ou un tuple de plusieurs couleurs (degrade diagonal)."""
    return entry[1] if isinstance(entry[1], tuple) else (entry[1], entry[2])


def main():
    args = sys.argv[1:]
    sheet_path = None
    if "--sheet" in args:
        i = args.index("--sheet")
        sheet_path = args[i + 1]
        del args[i:i + 2]
    root = args[0] if args else "."
    lucide_dir = os.path.join(root, "assets", "icons", "lucide")
    out_dir = os.path.join(root, "art", "steam", "achievements")
    os.makedirs(out_dir, exist_ok=True)
    built = []
    for api_name, entry in ACHIEVEMENTS.items():
        image = compose(load_icon(lucide_dir, entry[0]), stops_of(entry))
        locked = image.convert("L").convert("RGB")
        image.save(os.path.join(out_dir, api_name + ".jpg"), quality=92, subsampling=0)
        locked.save(os.path.join(out_dir, api_name + "_locked.jpg"), quality=92, subsampling=0)
        built.append((image, locked))
        print("ok", api_name)
    if sheet_path:
        save_sheet(built, sheet_path)


def save_sheet(built, path):
    """Planche de controle : debloquees, grises, puis les deux a 64 px (taille du client Steam)."""
    cols, gap = 5, 12
    rows_big = 2 * ((len(built) + cols - 1) // cols)
    small = 64
    w = cols * (SIZE + gap) + gap
    h = rows_big * (SIZE + gap) + gap + 2 * (small + gap) + gap
    sheet = Image.new("RGB", (w, h), (24, 24, 28))
    for i, (image, locked) in enumerate(built):
        col, row = i % cols, i // cols
        sheet.paste(image, (gap + col * (SIZE + gap), gap + row * (SIZE + gap)))
        sheet.paste(locked, (gap + col * (SIZE + gap), gap + (row + rows_big // 2) * (SIZE + gap)))
        y = gap + rows_big * (SIZE + gap)
        sheet.paste(image.resize((small, small), Image.LANCZOS), (gap + i * (small + gap), y))
        sheet.paste(locked.resize((small, small), Image.LANCZOS), (gap + i * (small + gap), y + small + gap))
    sheet.save(path)
    print("planche", path)


if __name__ == "__main__":
    main()
