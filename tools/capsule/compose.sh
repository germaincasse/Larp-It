#!/bin/sh
# Compose toutes les images Steam dans art/steam/ : fond facon wallpaper + personnages
# (cast_<format>.png, rendus par capsule.tscn) + logo. Puis rasterise avec raster.gd.
# Lancer depuis la racine du depot : sh tools/capsule/compose.sh
P=$(pwd); O=$P/art/steam
G="${GODOT:-/c/Program Files (x86)/Steam/steamapps/common/Godot Engine/godot.windows.opt.tools.64.exe}"

# personnages : format, largeur, hauteur, recul, hauteur visee (voir capsule.gd)
while read -r n w h d a; do
  "$G" --path "$P" --resolution 640x360 res://tools/capsule/capsule.tscn -- "$O/cast_$n.png" $w $h $d $a 2>&1 | grep "SCRIPT ERROR" -A2
done <<EOF
main 1232 706 7.5 1.98
header 920 430 6.9 2.38
vertical 748 896 10.15 2.45
library 600 900 10.2 2.35
hero 3840 1240 9.06 1.75
EOF

calc() { awk "BEGIN{print $1}"; }
LOGO=$(sed '1d;$d' "$P/assets/ui/logo.svg")                                  # 940 x 230
STACK=$(sed '1d;$d' "$P/assets/ui/logo_icon.svg" | grep -v 'fill="url(#bg)"')  # LARP / IT, boite 19..236 x 52..222

# "?" et "!" en Archivo Black (contours, glyphes a 200 px) pour les bulles
T=$(mktemp -d)
for c in Q:? X:!; do
  "$G" --headless --script "$P/tools/capsule/glyphs.gd" -- "$P/assets/fonts/ArchivoBlack-Regular.ttf" "${c#*:}" 200 "$T/${c%%:*}.txt" > /dev/null 2>&1
done
QM=$(grep glyph "$T/Q.txt" | sed 's/<!-- glyph -->//' | tr -d '\n'); QW=$(sed -n 's/.*width \([0-9.]*\).*/\1/p' "$T/Q.txt")
EX=$(grep glyph "$T/X.txt" | sed 's/<!-- glyph -->//' | tr -d '\n'); EW=$(sed -n 's/.*width \([0-9.]*\).*/\1/p' "$T/X.txt")
rm -rf "$T"

# Rayons de projecteur derriere la scene (repere 1232 x 706), centres sur l'orateur.
RAYS=$(awk 'BEGIN{ for (i = 0; i < 18; i++) { a = (i * 20 - 4) * 3.14159 / 180; b = a + 9 * 3.14159 / 180
  printf "M616 420 L%.0f %.0f L%.0f %.0f Z", 616 + 1500 * cos(a), 420 + 1500 * sin(a), 616 + 1500 * cos(b), 420 + 1500 * sin(b) } }')

# Bulles et trainees posees sur la scene, d'apres cast_<format>.txt (capsule.gd) :
# accusateurs "?", orateur "!", tomates en vol avec trainees. $1 png, $2 largeur.
overlay() {
  [ -n "$1" ] || return 0
  awk -v qm="$QM" -v qw="$QW" -v ex="$EX" -v ew="$EW" -v W="$2" '
  function bubble(x, y, k, rot, inner) {
    printf "  <g transform=\"translate(%d %d) scale(%.3f) rotate(%d)\">\n", x, y, k, rot
    print "    <g fill=\"#1E1250\" transform=\"translate(0 7)\"><ellipse cx=\"0\" cy=\"-66\" rx=\"44\" ry=\"38\"/><path d=\"M-14 -36 L12 -34 L2 -4 Z\"/></g>"
    print "    <g fill=\"#FFFFFF\" stroke=\"#1E1250\" stroke-width=\"6\" stroke-linejoin=\"round\"><path d=\"M-14 -36 L12 -34 L2 -4 Z\"/><ellipse cx=\"0\" cy=\"-66\" rx=\"44\" ry=\"38\"/></g>"
    print "    <path d=\"M-11 -44 L9 -42 L3 -30 Z\" fill=\"#FFFFFF\"/>"
    print inner
    print "  </g>"
  }
  {
    x = $1; y = $2; r = $3; k = $4; side = (x < W / 2) ? -1 : 1
    # bulle hors cadre (capsules etroites) : juste au-dessus de la tete
    if (x + side * 112 * k < 0 || x + side * 112 * k > W) side = 0
    if (r == "suspect")
      bubble(x + side * 62 * k, y + (side ? 50 : 12) * k, k, side * 28, sprintf("    <path transform=\"translate(%.1f -40) scale(0.36)\" d=\"%s\" fill=\"#FF3B5C\" fill-rule=\"evenodd\"/>", -qw * 0.18, qm))
    else if (r == "speaker")
      bubble(x - 84 * k, y + 72 * k, k, -30, sprintf("    <path transform=\"translate(%.1f -40) scale(0.36)\" d=\"%s\" fill=\"#FF9F1C\" fill-rule=\"evenodd\"/>", -ew * 0.18, ex))
    else if (r == "tomato")
      for (i = -1; i <= 1; i++)
        printf "  <line x1=\"%.0f\" y1=\"%.0f\" x2=\"%.0f\" y2=\"%.0f\" stroke=\"#FFFFFF\" stroke-opacity=\"0.85\" stroke-width=\"%.1f\" stroke-linecap=\"round\"/>\n", x + 30 * k, y + (i * 13 - 8) * k, x + (78 - 12 * (i * i)) * k, y + (i * 16 - 22) * k, 5 * k
  }' "$O/${1%.png}.txt"
}

# $1 W  $2 H  $3 png des personnages ou ""  $4 calque logo ou ""  $5 assombrissement 0..1
svg() {
  cast=""; [ -n "$3" ] && cast="<image x=\"0\" y=\"0\" width=\"$1\" height=\"$2\" xlink:href=\"data:image/png;base64,$(base64 -w0 "$O/$3")\"/>"
  rays=""; [ -n "$3" ] && rays="<path d=\"$RAYS\" fill=\"#FFFFFF\" opacity=\"0.07\"/>"
  cat <<EOF
<svg xmlns="http://www.w3.org/2000/svg" xmlns:xlink="http://www.w3.org/1999/xlink" width="$1" height="$2" viewBox="0 0 $1 $2">
  <defs>
    <linearGradient id="sky" x1="0" y1="0" x2="0" y2="1">
      <stop offset="0" stop-color="#4D33B8"/><stop offset="1" stop-color="#1A124D"/>
    </linearGradient>
    <radialGradient id="glow" cx="0.5" cy="0.5" r="0.5">
      <stop offset="0" stop-color="#FF8CC8" stop-opacity="0.85"/><stop offset="0.45" stop-color="#FF8C52" stop-opacity="0.35"/><stop offset="1" stop-color="#FF8C52" stop-opacity="0"/>
    </radialGradient>
  </defs>
  <rect width="$1" height="$2" fill="url(#sky)"/>
  <g transform="scale($(calc "$1 / 1232") $(calc "$2 / 706"))">
    $rays
    <ellipse cx="616" cy="380" rx="560" ry="330" fill="url(#glow)"/>
    <path d="M0 470 C200 420 380 440 560 470 C760 505 980 450 1232 410 L1232 706 L0 706 Z" fill="#784AED"/>
    <path d="M0 540 C220 500 420 520 640 545 C860 570 1040 520 1232 500 L1232 706 L0 706 Z" fill="#DC42A8"/>
    <path d="M0 610 C240 580 460 600 680 620 C900 640 1080 610 1232 590 L1232 706 L0 706 Z" fill="#FF855C"/>
  </g>
  $cast
$(overlay "$3" "$1")
  <g transform="scale($(calc "$1 / 1232") $(calc "$2 / 706"))">
    <path d="M0 668 C260 650 520 660 760 676 C960 690 1100 676 1232 664 L1232 706 L0 706 Z" fill="#291A6B"/>
  </g>
  <rect width="$1" height="$2" fill="#0B0820" opacity="$5"/>
$4
</svg>
EOF
}
# logo horizontal de largeur $1, coin haut-gauche ($2, $3)
logo() { echo "  <g transform=\"translate($2 $3) scale($(calc "$1 / 940"))\">"; echo "$LOGO"; echo "  </g>"; }
# logo empile de largeur $1, coin haut-gauche de la boite ($2, $3)
stack() { s=$(calc "$1 / 217"); echo "  <g transform=\"translate($(calc "$2 - 19 * $s") $(calc "$3 - 52 * $s")) scale($s)\">"; echo "$STACK"; echo "  </g>"; }

svg 1232 706 cast_main.png     "$(logo 940 146 14)" 0            > "$O/capsule_main.svg"
svg 920 430  cast_header.png   "$(logo 700 110 16)" 0            > "$O/capsule_header.svg"
svg 462 174  ""                "$(logo 430 16 30)" 0             > "$O/capsule_small.svg"
svg 748 896  cast_vertical.png "$(stack 500 124 34)" 0            > "$O/capsule_vertical.svg"
svg 600 900  cast_library.png  "$(stack 440 80 34)" 0            > "$O/library_capsule.svg"
svg 3840 1240 cast_hero.png    "" 0                              > "$O/library_hero.svg"
svg 1438 810 ""                "" 0.35                           > "$O/page_background.svg"
# icone d'application : carre plein (Steam remplace la transparence par du noir)
sed 's|<rect x="4" y="4" width="248" height="248" rx="58"|<rect x="0" y="0" width="256" height="256"|' "$P/assets/ui/logo_icon.svg" > "$O/app_icon.svg"

R="$P/tools/capsule/raster.gd"
"$G" --headless --path "$P" --script "$R" -- 1 \
  "$O/capsule_main.svg" "$O/capsule_main.png" "$O/capsule_header.svg" "$O/capsule_header.png" \
  "$O/capsule_small.svg" "$O/capsule_small.png" "$O/capsule_vertical.svg" "$O/capsule_vertical.png" \
  "$O/library_capsule.svg" "$O/library_capsule.png" "$O/library_hero.svg" "$O/library_hero.png" \
  "$O/page_background.svg" "$O/page_background.png" 2>&1 | grep -- "->"
"$G" --headless --path "$P" --script "$R" -- 1.3617 "$P/assets/ui/logo.svg" "$O/library_logo.png" 2>&1 | grep -- "->"
"$G" --headless --path "$P" --script "$R" -- 2 "$P/assets/ui/logo_icon.svg" "$O/shortcut_icon.png" 2>&1 | grep -- "->"
"$G" --headless --path "$P" --script "$R" -- 0.71875 "$O/app_icon.svg" "$O/app_icon.jpg" 2>&1 | grep -- "->"
