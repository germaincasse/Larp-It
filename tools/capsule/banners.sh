#!/bin/sh
# Bannieres de sections de la page Steam (art/steam/banner_*.svg/png) : carte en degrade,
# tuile icone Lucide, titre en Archivo Black (contours tires de la police par glyphs.gd).
# Lancer depuis la racine du depot : sh tools/capsule/banners.sh
P=$(pwd); O=$P/art/steam
G="${GODOT:-/c/Program Files (x86)/Steam/steamapps/common/Godot Engine/godot.windows.opt.tools.64.exe}"
T=$(mktemp -d)
FONT="$P/assets/fonts/ArchivoBlack-Regular.ttf"
SH="#1E1250"; GREEN="#40FF59"; K=0.72   # K : echelle du titre (glyphes a 200 px)

# $1 texte -> $T/$1.txt (une ligne "glyph" par lettre, puis la largeur)
glyphs_of() { "$G" --headless --script "$P/tools/capsule/glyphs.gd" -- "$FONT" "$1" 200 "$T/$1.txt" > /dev/null 2>&1; }
glyphs() { grep glyph "$T/$1.txt" | sed 's/<!-- glyph -->//' | tr -d '\n'; }
width() { sed -n 's/.*width \([0-9.]*\).*/\1/p' "$T/$1.txt"; }
icon() { grep -E '^\s*<(path|circle|rect|line|polyline|polygon|ellipse)' "$P/assets/icons/lucide/$1.svg"; }

# $1 nom  $2 titre  $3 couleur haut  $4 couleur bas  $5 icone  $6 couleur titre  $7 extra (chip IT)  $8 decalage x (vide : centre)
banner() {
  glyphs_of "$2"
  ic=$(icon "$5")
  dx=${8:-$(awk "BEGIN{printf \"%d\", 621 - (288 + $(width "$2") * $K) / 2}")}
  cat > "$O/banner_$1.svg" <<EOF
<svg xmlns="http://www.w3.org/2000/svg" xmlns:xlink="http://www.w3.org/1999/xlink" width="1232" height="264" viewBox="0 0 1232 264">
  <defs>
    <linearGradient id="g" x1="0" y1="0" x2="1" y2="1">
      <stop offset="0" stop-color="$3"/><stop offset="1" stop-color="$4"/>
    </linearGradient>
    <linearGradient id="chip" x1="0" y1="0" x2="0" y2="1">
      <stop offset="0" stop-color="#3A4150"/><stop offset="1" stop-color="#11141B"/>
    </linearGradient>
    <clipPath id="card"><rect x="10" y="10" width="1212" height="236" rx="44"/></clipPath>
    <path id="t" d="$(glyphs "$2")"/>
  </defs>
  <rect x="10" y="20" width="1212" height="236" rx="44" fill="$SH" stroke="$SH" stroke-width="8"/>
  <rect x="10" y="10" width="1212" height="236" rx="44" fill="url(#g)"/>
  <g clip-path="url(#card)">
    <g transform="translate(980 -30) rotate(-12 144 144) scale(13)" fill="none" stroke="#FFFFFF" stroke-opacity="0.12" stroke-width="2" stroke-linecap="round" stroke-linejoin="round">
$ic
    </g>
  </g>
  <rect x="10" y="10" width="1212" height="236" rx="44" fill="none" stroke="#FFFFFF" stroke-width="8"/>
  <g transform="translate($dx 0)">
  <rect x="52" y="62" width="152" height="152" rx="38" fill="$SH"/>
  <rect x="52" y="52" width="152" height="152" rx="38" fill="#FFFFFF"/>
  <g transform="translate(76 76) scale(4.33)" fill="none" stroke="$4" stroke-width="2" stroke-linecap="round" stroke-linejoin="round">
$ic
  </g>
  <g transform="translate(236 178) scale($K)" fill-rule="evenodd">
    <use xlink:href="#t" transform="translate(0 14)" fill="$SH"/>
    <use xlink:href="#t" fill="$6"/>
  </g>
$7
  </g>
</svg>
EOF
  echo "$O/banner_$1.svg $O/banner_$1.png"
}

# chip "IT_" du logo, apres WING (largeur 611*K = 440)
glyphs_of IT
CHIP=$(cat <<EOF
  <g transform="rotate(-5 795 128)">
    <rect x="700" y="72" width="190" height="132" rx="26" fill="$SH" stroke="$SH" stroke-width="8"/>
    <rect x="700" y="62" width="190" height="132" rx="26" fill="url(#chip)" stroke="#FFFFFF" stroke-width="8"/>
    <path transform="translate(712 172) scale(0.62)" d="$(glyphs IT)" fill="$GREEN" fill-rule="evenodd"/>
    <rect x="852" y="162" width="32" height="10" rx="3" fill="$GREEN"/>
  </g>
EOF
)

# banner_intro.svg (titre sur deux lignes) est fait a la main.
LIST=$(
  banner sabotage SABOTAGE "#3A4150" "#11141B" skull "$GREEN" "" 41
  banner wing_it WING "#FFB25C" "#F2552C" timer "#FFFFFF" "$CHIP" 143
  banner present PRESENT "#FF8AC2" "#DB2C7B" presentation "#FFFFFF" "" 101
  banner vote VOTE "#9A7BFF" "#5B34D9" trophy "#FFFFFF" "" 261
  banner level_up "LEVEL UP" "#FFD84D" "#F29A0C" crown "#FFFFFF"
  banner suspect SUSPECT "#FF6B6B" "#C21839" scan-eye "#FFFFFF"
)
"$G" --headless --path "$P" --script "$P/tools/capsule/raster.gd" -- 1 "$O/banner_intro.svg" "$O/banner_intro.png" $LIST 2>&1 | grep -- "->"
rm -rf "$T"
