"""Reexporte tous les .blend de assets/models/blend/ en .glb, SANS les reconstruire.

A utiliser apres une retouche manuelle d'un .blend dans Blender :
  "C:/Program Files (x86)/Steam/steamapps/common/Blender/blender.exe" --background --factory-startup --python tools/blender/export_all.py

Pour un seul fichier, ajouter son nom apres -- :
  "C:/Program Files (x86)/Steam/steamapps/common/Blender/blender.exe" --background --factory-startup --python tools/blender/export_all.py -- avatar

Chaque objet racine (sans parent) d'un .blend devient assets/models/<nom_en_snake>.glb.
Attention : relancer un build_*.py ecrase le .blend correspondant (retouches perdues).
"""

import os
import sys

import bpy

sys.path.append(os.path.dirname(os.path.abspath(__file__)))
import larp_lib as L  # noqa: E402


def main():
    only = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
    for fname in sorted(os.listdir(L.BLEND_DIR)):
        if not fname.endswith(".blend"):
            continue
        name = fname[:-len(".blend")]
        if only and name not in only:
            continue
        bpy.ops.wm.open_mainfile(filepath=os.path.join(L.BLEND_DIR, fname))
        print("[larp] export de", fname)
        L.export_roots()


main()
