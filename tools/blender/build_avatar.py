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
        Hats                             cap, propeller(/Blades), cone, tophat, crown, party, pan, headphones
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


def main():
    L.reset_scene()
    root = L.empty("Avatar", None, (0, 0, 0), size=0.3)
    build_pawn(root)
    L.save_blend("avatar")
    L.export_roots()


main()
