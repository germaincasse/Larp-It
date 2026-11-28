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
                                         unicorn, devil, mushroom, duck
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


def build_hats(hats):
    """Chapeaux modeles pour un crane de 0.27 m, recales sur la tete du pion par S."""
    # Casquette
    b = L.MeshBuilder()
    b.sphere((0.285, 0.285, 0.285), (0, 0.02, 0), (0.85, 0.12, 0.15), (1.0, 0.3, 0.28), "Satin", hemisphere=True)
    b.box((0.30, 0.025, 0.20), (0, 0.04, -0.34), (0.75, 0.08, 0.12), None, "Satin", rot=(-10, 0, 0), bevel=0.01)
    b.sphere((0.03, 0.03, 0.03), (0, 0.305, 0), WHITE, None, "Satin", segments=10, rings=6)
    b.to_object("cap", hats, scale=S)

    # Bonnet a helice
    b = L.MeshBuilder()
    b.sphere((0.283, 0.283, 0.283), (0, 0.01, 0), (0.1, 0.35, 0.95), (0.35, 0.6, 1.0), "Satin", hemisphere=True)
    b.ring(0.292, 0.27, 0.05, (0, 0.035, 0), (1.0, 0.8, 0.1), None, "Satin", segments=28)
    b.cylinder(0.012, 0.012, 0.1, (0, 0.33, 0), (0.5, 0.5, 0.55), None, "Metal", segments=8)
    prop = b.to_object("propeller", hats, scale=S)
    b = L.MeshBuilder()
    b.sphere((0.03, 0.03, 0.03), (0, 0, 0), (1.0, 0.85, 0.1), None, "Glossy", segments=10, rings=6)
    b.box((0.17, 0.012, 0.055), (0.095, 0, 0), (1.0, 0.15, 0.2), None, "Glossy", rot=(14, 0, 0), bevel=0.004)
    b.box((0.17, 0.012, 0.055), (-0.095, 0, 0), (0.15, 0.85, 0.3), None, "Glossy", rot=(-14, 0, 0), bevel=0.004)
    b.to_object("Blades", prop, (0, 0.385 * S, 0), scale=S)

    # Cone de chantier
    b = L.MeshBuilder()
    orange_lo, orange_hi = (0.95, 0.35, 0.02), (1.0, 0.55, 0.1)
    b.box((0.42, 0.035, 0.42), (0, 0.245, 0), orange_lo, orange_hi, "Satin", bevel=0.012)
    b.cylinder(0.015, 0.16, 0.5, (0, 0.51, 0), orange_lo, orange_hi, "Satin", segments=24)
    b.cylinder(0.0925, 0.115, 0.08, (0, 0.47, 0), WHITE, None, "Satin", segments=24, bevel=0.0)
    b.to_object("cone", hats, scale=S)

    # Haut-de-forme
    b = L.MeshBuilder()
    noir_lo, noir_hi = (0.05, 0.05, 0.07), (0.2, 0.2, 0.25)
    b.cylinder(0.32, 0.32, 0.025, (0, 0.215, 0), noir_lo, noir_hi, "Satin", segments=32, bevel=0.008)
    b.cylinder(0.205, 0.2, 0.36, (0, 0.40, 0), noir_lo, noir_hi, "Satin", segments=28, bevel=0.015)
    b.cylinder(0.204, 0.203, 0.06, (0, 0.26, 0), (0.85, 0.05, 0.1), None, "Satin", segments=28, bevel=0.0)
    b.to_object("tophat", hats, scale=S)

    # Couronne
    b = L.MeshBuilder()
    gold_lo, gold_hi = (0.85, 0.5, 0.05), (1.0, 0.85, 0.25)
    b.ring(0.215, 0.19, 0.12, (0, 0.2, 0), gold_lo, gold_hi, "Metal", segments=28)
    for k in range(5):
        a = math.radians(72 * k)
        b.cylinder(0.0, 0.045, 0.12, (math.sin(a) * 0.2, 0.32, -math.cos(a) * 0.2), gold_lo, gold_hi, "Metal",
                   segments=10)
    for k, col in ((0, (1.0, 0.1, 0.2)), (1, (0.2, 0.4, 1.0)), (-1, (0.1, 0.9, 0.4))):
        a = math.radians(72 * k)
        b.sphere((0.03, 0.03, 0.03), (math.sin(a) * 0.218, 0.2, -math.cos(a) * 0.218), col, None, "Glossy",
                 segments=10, rings=6)
    b.to_object("crown", hats, scale=S)

    # Chapeau pointu de fete, penche
    b = L.MeshBuilder()
    tilt = math.radians(-15)
    axis_x, axis_y = -math.sin(tilt), math.cos(tilt)

    def along(d):
        return (0.04 + axis_x * d, 0.2 + axis_y * d, 0)

    b.cylinder(0.0, 0.15, 0.42, along(0.21), (1.0, 0.3, 0.65), (1.0, 0.55, 0.85), "Satin", rot=(0, 0, -15))
    b.cylinder(0.118, 0.13, 0.04, along(0.07), (1.0, 0.9, 0.2), None, "Satin", rot=(0, 0, -15), bevel=0.0)
    b.cylinder(0.064, 0.077, 0.04, along(0.22), (0.3, 0.9, 1.0), None, "Satin", rot=(0, 0, -15), bevel=0.0)
    b.sphere((0.055, 0.055, 0.055), along(0.43), WHITE, (1.0, 0.95, 0.6), "Matte", segments=12, rings=6)
    b.to_object("party", hats, scale=S)

    # Casserole renversee
    b = L.MeshBuilder()
    b.cylinder(0.22, 0.22, 0.15, (0, 0.24, 0), (0.55, 0.57, 0.62), (0.85, 0.87, 0.92), "Metal", segments=28,
               bevel=0.02)
    b.ring(0.235, 0.205, 0.025, (0, 0.17, 0), (0.5, 0.52, 0.58), None, "Metal", segments=28)
    b.box((0.05, 0.03, 0.30), (0, 0.25, 0.37), (0.08, 0.08, 0.1), (0.2, 0.2, 0.22), "Satin", bevel=0.012)
    b.to_object("pan", hats, scale=S)

    # Casque audio
    b = L.MeshBuilder()
    cyan_lo, cyan_hi = (0.05, 0.6, 0.75), (0.2, 0.9, 1.0)
    b.torus(0.30, 0.024, (0, 0, 0), (0.1, 0.1, 0.12), (0.25, 0.25, 0.3), "Satin", rot=(90, 0, 0), arc_deg=180,
            segments=20, sides=8)
    for side in (-1, 1):
        b.cylinder(0.11, 0.11, 0.08, (0.29 * side, 0, 0), cyan_lo, cyan_hi, "Glossy", rot=(0, 0, 90), bevel=0.02)
    b.cylinder(0.008, 0.008, 0.2, (-0.3, -0.12, -0.12), (0.1, 0.1, 0.12), None, "Satin", rot=(55, 0, 0),
               segments=8, bevel=0.0)
    b.sphere((0.025, 0.025, 0.025), (-0.3, -0.18, -0.2), (0.1, 0.1, 0.12), None, "Satin", segments=8, rings=4)
    b.to_object("headphones", hats, scale=S)

    build_level_hats(hats)


def lens(r, y, thick, lift=0.0):
    """Profil de lathe d'un bord plat ferme (rayon r, epaisseur thick), releve de `lift` au bout."""
    return [(0.0, y), (r * 0.7, y), (r * 0.92, y + lift * 0.35), (r, y + lift), (r, y + lift + thick),
            (r * 0.9, y + thick + lift * 0.3), (r * 0.7, y + thick), (0.0, y + thick)]


def around(a_deg, r, y):
    """Point a l'angle a (0 = devant, -Z Godot ; sens horaire vu de dessus) sur un cercle."""
    a = math.radians(a_deg)
    return (math.sin(a) * r, y, -math.cos(a) * r)


def build_level_hats(hats):
    """Chapeaux debloques par niveau (scripts/cosmetics.gd), memes cotes que build_hats."""
    white_lo, white_hi = (0.86, 0.87, 0.9), (1.0, 1.0, 1.0)
    gold_lo, gold_hi = (0.85, 0.5, 0.05), (1.0, 0.85, 0.25)

    # Toque de chef : bandeau droit, dessus bouffant fait de boules.
    b = L.MeshBuilder()
    b.cylinder(0.2, 0.2, 0.16, (0, 0.25, 0), white_lo, white_hi, "Matte", segments=28, bevel=0.01)
    b.sphere((0.25, 0.13, 0.25), (0, 0.39, 0), white_lo, white_hi, "Matte", segments=24, rings=12)
    for k in range(7):
        b.sphere((0.1, 0.1, 0.1), around(360 / 7 * k, 0.17, 0.37), white_lo, white_hi, "Matte",
                 segments=14, rings=8)
    b.to_object("chef", hats, scale=S)

    # Chapeau de cowboy : bord large releve, calotte creusee, ruban sombre.
    b = L.MeshBuilder()
    tan_lo, tan_hi = (0.5, 0.31, 0.15), (0.72, 0.5, 0.28)
    b.lathe(lens(0.44, 0.17, 0.02, lift=0.08), (0, 0, 0), tan_lo, tan_hi, "Satin", segments=32)
    b.lathe([(0.0, 0.17), (0.205, 0.17), (0.2, 0.3), (0.17, 0.37), (0.08, 0.39), (0.0, 0.355)], (0, 0, 0),
            tan_lo, tan_hi, "Satin", segments=28)
    b.ring(0.21, 0.19, 0.045, (0, 0.215, 0), (0.25, 0.13, 0.07), None, "Satin", segments=28)
    b.to_object("cowboy", hats, scale=S)

    # Tricorne de pirate : calotte basse, trois bords releves en triangle, pointe devant.
    b = L.MeshBuilder()
    noir_lo, noir_hi = (0.06, 0.06, 0.08), (0.18, 0.17, 0.2)
    b.sphere((0.23, 0.17, 0.23), (0, 0.17, 0), noir_lo, noir_hi, "Satin", hemisphere=True)
    wall_h, lean, dist = 0.14, 28.0, 0.19
    out_x, out_y = math.sin(math.radians(lean)), math.cos(math.radians(lean))
    for a in (60, 180, 300):
        base = around(a, dist, 0.15)
        outward = around(a, 1.0, 0.0)
        mid = [base[i] + outward[i] * out_x * wall_h / 2 for i in range(3)]
        mid[1] = base[1] + out_y * wall_h / 2
        top = [base[i] + outward[i] * out_x * wall_h for i in range(3)]
        top[1] = base[1] + out_y * wall_h
        b.box((0.7, wall_h, 0.03), tuple(mid), noir_lo, noir_hi, "Satin", rot=(lean, 180 - a, 0), bevel=0.01)
        b.box((0.7, 0.02, 0.04), tuple(top), gold_lo, gold_hi, "Metal", rot=(lean, 180 - a, 0), bevel=0.006)
    b.to_object("pirate", hats, scale=S)

    # Casquette de detective (deerstalker) : deux visieres, rabats noues sur le dessus.
    b = L.MeshBuilder()
    tweed_lo, tweed_hi = (0.42, 0.33, 0.2), (0.62, 0.5, 0.32)
    b.sphere((0.285, 0.285, 0.285), (0, 0.02, 0), tweed_lo, tweed_hi, "Velvet", hemisphere=True)
    for side in (-1, 1):
        b.box((0.26, 0.022, 0.15), (0, 0.04, 0.32 * side), tweed_lo, None, "Velvet", rot=(12 * side, 0, 0),
              bevel=0.008)
        b.box((0.025, 0.13, 0.19), (0.27 * side, 0.13, 0), tweed_lo, tweed_hi, "Velvet",
              rot=(0, 0, 22 * side), bevel=0.008)
    b.torus(0.03, 0.01, (0.035, 0.31, 0), (0.3, 0.2, 0.1), None, "Satin", rot=(90, 0, 0), segments=12, sides=6)
    b.torus(0.03, 0.01, (-0.035, 0.31, 0), (0.3, 0.2, 0.1), None, "Satin", rot=(90, 0, 0), segments=12, sides=6)
    b.to_object("detective", hats, scale=S)

    # Casque de viking : calotte de metal, bandeau rivete, cornes recourbees.
    b = L.MeshBuilder()
    b.sphere((0.29, 0.29, 0.29), (0, 0.0, 0), (0.45, 0.47, 0.52), (0.75, 0.77, 0.82), "Metal", hemisphere=True)
    b.ring(0.3, 0.27, 0.06, (0, 0.03, 0), (0.6, 0.4, 0.15), (0.8, 0.55, 0.2), "Metal", segments=28)
    for k in range(10):
        b.sphere((0.014, 0.014, 0.014), around(36 * k + 18, 0.3, 0.03), (0.9, 0.85, 0.7), None, "Metal",
                 segments=8, rings=4)
    ivory_lo, ivory_hi = (0.85, 0.78, 0.6), (1.0, 0.97, 0.88)
    for side in (-1, 1):
        b.tube([(0.24 * side, 0.12, 0), (0.36 * side, 0.18, -0.02), (0.44 * side, 0.3, -0.05),
                (0.45 * side, 0.42, -0.07), (0.41 * side, 0.52, -0.08)],
               [0.06, 0.05, 0.036, 0.02, 0.0], (0, 0, 0), ivory_lo, ivory_hi, "Satin", sides=12)
    b.to_object("viking", hats, scale=S)

    # Chapeau de sorciere : grand bord, cone tordu vers l'arriere, ruban et boucle.
    b = L.MeshBuilder()
    witch_lo, witch_hi = (0.07, 0.05, 0.1), (0.22, 0.16, 0.3)
    b.lathe(lens(0.46, 0.17, 0.018, lift=-0.03), (0, 0, 0), witch_lo, witch_hi, "Satin", segments=36)
    b.tube([(0, 0.17, 0), (0, 0.34, 0.01), (0, 0.5, 0.05), (0, 0.62, 0.13), (0, 0.68, 0.24)],
           [0.2, 0.14, 0.085, 0.04, 0.0], (0, 0, 0), witch_lo, witch_hi, "Satin", sides=18)
    b.ring(0.205, 0.18, 0.05, (0, 0.215, 0), (0.45, 0.15, 0.6), None, "Satin", segments=24)
    b.box((0.08, 0.06, 0.015), (0, 0.215, -0.205), gold_lo, gold_hi, "Metal", bevel=0.004)
    b.to_object("witch", hats, scale=S)

    # Chapeau de magicien : cone bleu nuit seme d'etoiles, petit bord, pointe qui retombe.
    b = L.MeshBuilder()
    night_lo, night_hi = (0.08, 0.12, 0.45), (0.25, 0.35, 0.85)
    b.lathe(lens(0.34, 0.16, 0.02, lift=0.0), (0, 0, 0), night_lo, night_hi, "Satin", segments=32)
    path = [(0, 0.16, 0), (0, 0.38, 0), (0, 0.58, 0.03), (0, 0.74, 0.1), (0.03, 0.83, 0.21)]
    radii = [0.23, 0.16, 0.095, 0.045, 0.0]
    b.tube(path, radii, (0, 0, 0), night_lo, night_hi, "Satin", sides=18)
    star = (1.0, 0.9, 0.35)
    for a, t in ((-30, 0.2), (60, 0.35), (170, 0.15), (250, 0.45), (20, 0.6), (120, 0.75)):
        y = 0.16 + t * (0.74 - 0.16)
        r = 0.23 + (0.045 - 0.23) * t + 0.005
        pos = around(a, r, y)
        b.box((0.06, 0.016, 0.012), pos, star, None, "Glossy", rot=(0, 180 - a, 45), bevel=0.0)
        b.box((0.06, 0.016, 0.012), pos, star, None, "Glossy", rot=(0, 180 - a, -45), bevel=0.0)
    b.to_object("wizard", hats, scale=S)

    # Aureole : anneau dore lumineux qui flotte au-dessus de la tete.
    b = L.MeshBuilder()
    b.torus(0.17, 0.024, (0, 0.43, 0), (1.0, 0.85, 0.4), (1.0, 0.95, 0.7), "EmitWarm", rot=(8, 0, 0),
            segments=40, sides=10)
    b.to_object("halo", hats, scale=S)

    build_fun_hats(hats)


def headband(b, color):
    """Serre-tete en arc d'une oreille a l'autre (oreilles de lapin, corne de licorne)."""
    b.torus(0.285, 0.016, (0, 0, -0.02), color, None, "Glossy", rot=(90, 0, 0), arc_deg=180,
            segments=24, sides=8)


def build_fun_hats(hats):
    """Deuxieme serie de chapeaux par niveau (scripts/cosmetics.gd), memes cotes que build_hats."""
    white_lo, white_hi = (0.86, 0.87, 0.9), (1.0, 1.0, 1.0)
    gold_lo, gold_hi = (0.85, 0.5, 0.05), (1.0, 0.85, 0.25)

    # Bonnet tricote : calotte, revers et pompon.
    b = L.MeshBuilder()
    teal_lo, teal_hi = (0.05, 0.45, 0.5), (0.15, 0.7, 0.72)
    b.sphere((0.29, 0.26, 0.29), (0, 0.075, 0), teal_lo, teal_hi, "Velvet", hemisphere=True)
    b.ring(0.29, 0.25, 0.07, (0, 0.11, 0), (1.0, 0.75, 0.2), (1.0, 0.85, 0.4), "Velvet", segments=28)
    b.sphere((0.07, 0.07, 0.07), (0, 0.355, 0), (1.0, 0.75, 0.2), (1.0, 0.9, 0.5), "Velvet", segments=12, rings=8)
    b.to_object("beanie", hats, scale=S)

    # Casque de chantier : coque jaune, bord, nervure d'avant en arriere.
    b = L.MeshBuilder()
    yel_lo, yel_hi = (0.95, 0.7, 0.05), (1.0, 0.88, 0.25)
    b.sphere((0.29, 0.28, 0.29), (0, 0.03, 0), yel_lo, yel_hi, "Glossy", hemisphere=True)
    b.lathe(lens(0.35, 0.025, 0.02, lift=0.0), (0, 0, 0), yel_lo, None, "Glossy", segments=32)
    b.torus(0.285, 0.022, (0, 0.03, 0), yel_lo, yel_hi, "Glossy", rot=(90, 90, 0), arc_deg=180,
            segments=24, sides=8)
    b.to_object("hardhat", hats, scale=S)

    # Beret penche, avec sa petite queue.
    b = L.MeshBuilder()
    beret_lo, beret_hi = (0.45, 0.06, 0.1), (0.7, 0.12, 0.18)
    b.ring(0.205, 0.18, 0.04, (0, 0.2, 0), beret_lo, None, "Velvet", segments=28)
    b.sphere((0.3, 0.075, 0.3), (0.04, 0.25, 0), beret_lo, beret_hi, "Velvet", rot=(0, 0, -10), segments=28,
             rings=12)
    b.cylinder(0.008, 0.012, 0.05, (0.025, 0.335, 0), beret_lo, None, "Velvet", segments=8, bevel=0.0)
    b.to_object("beret", hats, scale=S)

    # Toque de diplome : calotte, plateau carre, bouton et gland dore.
    b = L.MeshBuilder()
    ink_lo, ink_hi = (0.04, 0.04, 0.06), (0.16, 0.16, 0.2)
    b.cylinder(0.205, 0.205, 0.12, (0, 0.23, 0), ink_lo, ink_hi, "Satin", segments=28, bevel=0.01)
    b.box((0.5, 0.025, 0.5), (0, 0.3, 0), ink_lo, ink_hi, "Satin", rot=(0, 45, 0), bevel=0.006)
    b.sphere((0.025, 0.015, 0.025), (0, 0.315, 0), gold_lo, None, "Metal", segments=10, rings=5)
    b.tube([(0, 0.318, 0), (0.3, 0.318, 0), (0.335, 0.27, 0), (0.34, 0.2, 0)], [0.008, 0.008, 0.008, 0.008],
           (0, 0, 0), gold_lo, gold_hi, "Metal", sides=6)
    b.cylinder(0.012, 0.028, 0.09, (0.34, 0.16, 0), gold_lo, gold_hi, "Metal", segments=10, bevel=0.0)
    b.to_object("graduate", hats, scale=S)

    # Bonnet du pere Noel : cone mou qui retombe, bordure et pompon blancs.
    b = L.MeshBuilder()
    red_lo, red_hi = (0.7, 0.05, 0.08), (0.95, 0.15, 0.15)
    b.tube([(0, 0.16, 0), (0, 0.32, 0.03), (0.05, 0.44, 0.1), (0.15, 0.48, 0.2), (0.24, 0.42, 0.26)],
           [0.24, 0.17, 0.11, 0.06, 0.0], (0, 0, 0), red_lo, red_hi, "Velvet", sides=18)
    b.torus(0.245, 0.05, (0, 0.17, 0), white_lo, white_hi, "Velvet", segments=28, sides=10)
    b.sphere((0.065, 0.065, 0.065), (0.25, 0.4, 0.27), white_lo, white_hi, "Velvet", segments=12, rings=8)
    b.to_object("santa", hats, scale=S)

    # Oreilles de lapin sur serre-tete.
    b = L.MeshBuilder()
    headband(b, (0.95, 0.55, 0.75))
    for side in (-1, 1):
        b.sphere((0.065, 0.2, 0.03), (0.1 * side, 0.46, -0.02), white_lo, white_hi, "Velvet",
                 rot=(0, 0, -12 * side), segments=16, rings=10)
        b.sphere((0.035, 0.15, 0.01), (0.1 * side + 0.008 * side, 0.47, -0.045), (1.0, 0.6, 0.72), None,
                 "Velvet", rot=(0, 0, -12 * side), segments=12, rings=8)
    b.to_object("bunny", hats, scale=S)

    # Bonnet de bouffon : trois pointes molles a grelots.
    b = L.MeshBuilder()
    b.sphere((0.285, 0.285, 0.285), (0, 0.02, 0), (0.45, 0.1, 0.6), (0.6, 0.2, 0.8), "Satin", hemisphere=True)
    b.torus(0.285, 0.03, (0, 0.04, 0), gold_lo, gold_hi, "Satin", segments=28, sides=8)
    for k, a in enumerate((90, 210, 330)):
        d = around(a, 1.0, 0.0)
        col = ((0.95, 0.75, 0.1), (1.0, 0.9, 0.3)) if k % 2 == 0 else ((0.75, 0.1, 0.2), (0.95, 0.25, 0.3))
        pts = [(d[0] * r, y, d[2] * r) for r, y in ((0.1, 0.24), (0.27, 0.38), (0.41, 0.34), (0.46, 0.21))]
        b.tube(pts, [0.11, 0.065, 0.035, 0.012], (0, 0, 0), col[0], col[1], "Satin", sides=12)
        b.sphere((0.04, 0.04, 0.04), (d[0] * 0.46, 0.18, d[2] * 0.46), gold_lo, gold_hi, "Metal",
                 segments=10, rings=6)
    b.to_object("jester", hats, scale=S)

    # Casquette de capitaine : dessus blanc evase, bandeau marine, visiere noire, insigne dore.
    b = L.MeshBuilder()
    navy = (0.06, 0.1, 0.25)
    b.cylinder(0.215, 0.215, 0.08, (0, 0.2, 0), navy, (0.12, 0.18, 0.38), "Satin", segments=28, bevel=0.0)
    b.cylinder(0.3, 0.22, 0.09, (0, 0.285, 0), white_lo, white_hi, "Satin", segments=28, bevel=0.02)
    b.box((0.3, 0.02, 0.14), (0, 0.17, -0.27), (0.05, 0.05, 0.06), (0.15, 0.15, 0.17), "Glossy",
          rot=(-25, 0, 0), bevel=0.008)
    b.sphere((0.035, 0.03, 0.012), (0, 0.21, -0.217), gold_lo, gold_hi, "Metal", segments=12, rings=6)
    b.to_object("captain", hats, scale=S)

    # Corne de licorne torsadee sur serre-tete.
    b = L.MeshBuilder()
    headband(b, (0.75, 0.6, 1.0))
    tilt = math.radians(-20)
    axis = (0.0, math.cos(tilt), math.sin(tilt))
    base = (0.0, 0.24, -0.05)

    def on_horn(t):
        return (base[0] + axis[0] * t, base[1] + axis[1] * t, base[2] + axis[2] * t)

    b.cylinder(0.0, 0.075, 0.4, on_horn(0.2), (1.0, 0.85, 0.6), (1.0, 0.97, 0.85), "Glossy", rot=(-20, 0, 0),
               segments=16)
    for i in range(4):
        t = 0.07 + i * 0.07
        b.torus(0.075 * (1 - t / 0.4) + 0.003, 0.011, on_horn(t), (1.0, 0.55, 0.8), None, "Glossy",
                rot=(-20 + 12, 0, 0), segments=16, sides=6)
    b.to_object("unicorn", hats, scale=S)

    # Cornes de diable qui sortent du crane.
    b = L.MeshBuilder()
    for side in (-1, 1):
        b.tube([(0.11 * side, 0.21, -0.04), (0.16 * side, 0.31, -0.05), (0.17 * side, 0.4, -0.04),
                (0.14 * side, 0.47, -0.02)], [0.05, 0.04, 0.025, 0.0], (0, 0, 0), (0.6, 0.02, 0.05),
               (0.95, 0.12, 0.1), "Glossy", sides=12)
    b.to_object("devil", hats, scale=S)

    # Champignon : chapeau rouge a pois blancs, dessous creme.
    b = L.MeshBuilder()
    b.sphere((0.4, 0.24, 0.4), (0, 0.12, 0), (0.75, 0.06, 0.06), (0.95, 0.15, 0.12), "Glossy", hemisphere=True,
             segments=28, rings=14)
    b.cylinder(0.385, 0.385, 0.02, (0, 0.115, 0), (0.95, 0.9, 0.78), None, "Matte", segments=28, bevel=0.0)
    for a, e in ((0, 25), (70, 40), (140, 22), (200, 45), (260, 28), (320, 50), (30, 70), (180, 75)):
        ea, aa = math.radians(e), math.radians(a)
        pos = (0.4 * math.cos(ea) * math.sin(aa), 0.12 + 0.24 * math.sin(ea), -0.4 * math.cos(ea) * math.cos(aa))
        b.sphere((0.05, 0.05, 0.05), pos, white_lo, white_hi, "Matte", segments=10, rings=6)
    b.to_object("mushroom", hats, scale=S)

    # Canard en plastique pose sur la tete, bec vers l'avant.
    b = L.MeshBuilder()
    duck_lo, duck_hi = (1.0, 0.75, 0.05), (1.0, 0.92, 0.3)
    b.sphere((0.2, 0.13, 0.24), (0, 0.33, 0.03), duck_lo, duck_hi, "Glossy", segments=20, rings=10)
    b.sphere((0.11, 0.11, 0.11), (0, 0.49, -0.12), duck_lo, duck_hi, "Glossy", segments=16, rings=8)
    b.sphere((0.06, 0.022, 0.065), (0, 0.475, -0.23), (1.0, 0.45, 0.05), None, "Glossy", segments=12, rings=6)
    for side in (-1, 1):
        b.sphere((0.016, 0.016, 0.016), (0.05 * side, 0.52, -0.205), (0.05, 0.05, 0.05), None, "Glossy",
                 segments=8, rings=4)
    b.tube([(0, 0.36, 0.22), (0, 0.42, 0.27)], [0.06, 0.0], (0, 0, 0), duck_lo, duck_hi, "Glossy", sides=10)
    b.to_object("duck", hats, scale=S)


def main():
    L.reset_scene()
    root = L.empty("Avatar", None, (0, 0, 0), size=0.3)
    build_pawn(root)
    L.save_blend("avatar")
    L.export_roots()


main()
