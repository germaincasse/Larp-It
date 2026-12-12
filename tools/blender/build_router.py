"""Construit assets/models/blend/wifi_router.blend et exporte assets/models/wifi_router.glb :
un des routeurs Wi-Fi caches dans la salle des serveurs (scenes/world/server_room.tscn).

Commande (depuis la racine du depot) :
  "C:/Program Files (x86)/Steam/steamapps/common/Blender/blender.exe" --background --factory-startup --python tools/blender/build_router.py

Repere : dos contre le mur en z = 0, avant vers -Z, origine au centre du boitier. L'ecran est
un support noir : scenes/world/wifi_router.tscn pose deux Label3D devant (mot de passe, chrono). Les
voyants ("Leds") et le bouton ("Button") sont des objets a part : la scene change la couleur
des premiers et enfonce le second.
"""

import os
import sys

sys.path.append(os.path.dirname(os.path.abspath(__file__)))
import larp_lib as L  # noqa: E402

BODY_LO = (0.1, 0.1, 0.13)
BODY_HI = (0.24, 0.24, 0.3)
EDGE_LO = (0.24, 0.24, 0.5)
EDGE_HI = (0.34, 0.34, 0.66)


def build():
    root = L.empty("WifiRouter")
    b = L.MeshBuilder()
    # Platine murale, boitier, liseret indigo (mur du fond de la salle).
    b.slab((0.5, 0.26, 0.03), 0.03, (0, 0, -0.015), (0.45, 0.47, 0.52), (0.7, 0.72, 0.78), "Metal")
    b.slab((0.64, 0.36, 0.08), 0.05, (0, 0, -0.07), BODY_LO, BODY_HI, "Satin", bevel=0.012)
    b.slab((0.58, 0.022, 0.006), 0.01, (0, -0.135, -0.112), EDGE_LO, EDGE_HI, "Glossy")
    # Ecran : cadre et dalle noire.
    b.slab((0.42, 0.2, 0.012), 0.016, (-0.07, 0.04, -0.113), (0.3, 0.31, 0.36), (0.45, 0.46, 0.52), "Metal")
    b.slab((0.395, 0.175, 0.006), 0.01, (-0.07, 0.04, -0.12), (0.01, 0.015, 0.02), (0.03, 0.04, 0.05), "Glossy")
    # Collerette du bouton.
    b.cylinder(0.058, 0.064, 0.016, (0.225, 0.04, -0.116), (0.5, 0.52, 0.56), (0.8, 0.82, 0.88), "Metal",
               rot=(-90, 0, 0), bevel=0.004)
    # Trois antennes articulees.
    for (x, tilt) in ((-0.25, 14), (0.0, 0), (0.25, -14)):
        b.cylinder(0.02, 0.02, 0.04, (x, 0.185, -0.06), BODY_LO, BODY_HI, "Satin", segments=16)
        pivot = L.gxform((x, 0.2, -0.06), (0, 0, tilt))
        part = L.prim_cylinder(0.009, 0.015, 0.34, 14, 0.004)
        b.add(part, pivot @ L.gxform((0, 0.17, 0)), BODY_LO, BODY_HI, "Satin")
    # Bouts de cables sous le boitier, qui rentrent dans la platine.
    for (x, color) in ((-0.2, (0.95, 0.75, 0.1)), (-0.14, (0.15, 0.3, 0.75)), (-0.08, (0.12, 0.12, 0.15))):
        b.tube([(x, -0.15, -0.05), (x, -0.21, -0.045), (x, -0.22, -0.03), (x, -0.22, 0.0)],
               [0.009, 0.009, 0.009, 0.009], (0, 0, 0), tuple(c * 0.72 for c in color), color, "Satin")
    b.to_object("Body", root)

    leds = L.MeshBuilder()
    for k in range(5):
        leds.slab((0.034, 0.014, 0.006), 0.006, (-0.23 + 0.08 * k, -0.095, -0.113), (1, 1, 1), None, "Matte")
    leds.to_object("Leds", root)

    button = L.MeshBuilder()
    button.cylinder(0.04, 0.046, 0.03, (0, 0, 0), (0.6, 0.06, 0.06), (0.95, 0.14, 0.12), "Glossy", rot=(-90, 0, 0),
                    bevel=0.006)
    button.to_object("Button", root, (0.225, 0.04, -0.134))


def main():
    L.reset_scene()
    build()
    L.save_blend("wifi_router")
    L.export_roots()


main()
