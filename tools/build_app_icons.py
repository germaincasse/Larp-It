"""Compose les icones d'applications : carre arrondi en degrade + pictogramme Lucide blanc.

Usage (depuis la racine du depot) : py tools/build_app_icons.py
Pour ajouter une application : une ligne dans APPS, puis relancer le script.
Chaque icone est un SVG autonome dans assets/icons/apps/, retouchable dans Inkscape.
"""
import os
import re
import sys

root = sys.argv[1] if len(sys.argv) > 1 else "."

# Reglages d'import Godot ecrits a cote de chaque nouvelle icone (svg/scale = nettete).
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
mipmaps/generate=true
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
svg/scale=%s
editor/scale_with_editor_scale=false
editor/convert_colors_with_editor_theme=false
"""

APPS = {
    # nom : (pictogramme Lucide, couleur du haut, couleur du bas)
    "browser": ("globe", "#4CC2FF", "#2156E8"),
    "notes": ("notebook-pen", "#FFD95A", "#F59A0B"),
    "brief": ("clipboard-list", "#4ADE9A", "#0A9966"),
    "trash": ("trash-2", "#A9B1BF", "#5B6474"),
    "messenger": ("messages-square", "#FF8AC2", "#DB2C7B"),
    "friends": ("users", "#9B8CFF", "#5B43F0"),
    "invite": ("user-plus", "#5EEAD4", "#0E9488"),
    "larp": ("drama", "#FF6B6B", "#D91A2A"),
    "files": ("folder", "#7CC4FF", "#2E7BE6"),
    "settings": ("settings", "#B7BECB", "#687182"),
    "hack": ("skull", "#3A4150", "#11141B"),
    "alert": ("triangle-alert", "#FFB347", "#F0641E"),
    "error": ("circle-x", "#FF7A7A", "#DC2A3A"),
    "info": ("info", "#6FB6FF", "#2A63E8"),
    "download": ("download", "#5BE0A0", "#0C9A6A"),
    "notes_phone": ("sticky-note", "#FFD95A", "#F59A0B"),
    "lock": ("lock", "#FF9A6B", "#E0452B"),
}

TEMPLATE = """<svg xmlns="http://www.w3.org/2000/svg" width="64" height="64" viewBox="0 0 64 64">
  <defs>
    <linearGradient id="g" gradientUnits="userSpaceOnUse" x1="0" y1="0" x2="0" y2="64">
      <stop offset="0" stop-color="%s"/>
      <stop offset="1" stop-color="%s"/>
    </linearGradient>
  </defs>
  <rect x="1" y="1" width="62" height="62" rx="15" fill="url(#g)"/>
  <g transform="translate(14 14) scale(1.5)" fill="none" stroke="#ffffff" stroke-width="2" stroke-linecap="round" stroke-linejoin="round">
%s
  </g>
</svg>
"""

out_dir = root + "/assets/icons/apps"
os.makedirs(out_dir, exist_ok=True)
for name, (glyph, top, bottom) in APPS.items():
    source = open("%s/assets/icons/lucide/%s.svg" % (root, glyph), encoding="utf-8").read()
    inner = re.search(r"<svg[^>]*>(.*)</svg>", source, re.S).group(1).strip("\n")
    inner = "\n".join("  " + line for line in inner.split("\n"))
    open("%s/%s.svg" % (out_dir, name), "w", encoding="utf-8", newline="\n").write(TEMPLATE % (top, bottom, inner))
    path = "%s/%s.svg.import" % (out_dir, name)
    if not os.path.exists(path):
        open(path, "w", encoding="utf-8", newline="\n").write(IMPORT % ("assets/icons/apps/%s.svg" % name, "3.0"))
print("%d icones d'applications" % len(APPS))
