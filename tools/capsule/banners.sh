#!/bin/sh
# Bannieres de sections de la page Steam : carte en degrade, tuile icone Lucide, titre en
# Archivo Black (contours tires de la police par glyphs.gd).
# Sorties dans art/steam/ : banner_<nom>.svg et .png (fixes) et banner_<nom>.gif (anime :
# les lettres sautent en vague, l'icone se dandine ; animate_banners.gd).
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
# Lettres du texte $1, une par groupe anime {{<$2> i}} : ombre decalee de $3 puis lettre de couleur $4.
letters() {
  grep glyph "$T/$1.txt" | sed 's/<!-- glyph -->//' | awk -v tag="$2" -v sh="$SH" -v dy="$3" -v col="$4" '
    { printf "    <g transform=\"{{%s %d}}\"><path d=\"%s\" transform=\"translate(0 %s)\" fill=\"%s\"/><path d=\"%s\" fill=\"%s\"/></g>\n", tag, NR - 1, $0, dy, sh, $0, col }'
}
# Chip "IT_" du logo, coin gauche en x = $1 (repere du groupe titre)
chip() {
  cx=$(awk "BEGIN{print $1 + 95}")
  cat <<EOF
  <g transform="{{R 4 1.5 $cx 128}}"><g transform="translate($(awk "BEGIN{print $1 - 700}") 0) rotate(-5 795 128)">
    <rect x="700" y="72" width="190" height="132" rx="26" fill="$SH" stroke="$SH" stroke-width="8"/>
    <rect x="700" y="62" width="190" height="132" rx="26" fill="url(#chip)" stroke="#FFFFFF" stroke-width="8"/>
    <path transform="translate(712 172) scale(0.62)" d="$(glyphs IT)" fill="$GREEN" fill-rule="evenodd"/>
    <rect x="852" y="162" width="32" height="10" rx="3" fill="$GREEN"/>
  </g></g>
EOF
}

# Gabarit $T/banner_$1.svg (avec les {{...}} de l'animation), puis la version fixe dans art/steam.
fixed() { sed 's/{{[^}]*}}/translate(0 0)/g' "$T/banner_$1.svg" > "$O/banner_$1.svg"; }

# $1 nom  $2 titre  $3 couleur haut  $4 couleur bas  $5 icone  $6 couleur titre  $7 "chip" pour le chip IT_
banner() {
  glyphs_of "$2"
  ic=$(icon "$5")
  w=$(awk "BEGIN{print $(width "$2") * $K}")
  extra=""; [ "$7" = chip ] && extra=214
  dx=$(awk "BEGIN{printf \"%d\", 621 - (288 + $w + ${extra:-0}) / 2}")
  cat > "$T/banner_$1.svg" <<EOF
<svg xmlns="http://www.w3.org/2000/svg" xmlns:xlink="http://www.w3.org/1999/xlink" width="1232" height="264" viewBox="0 0 1232 264">
  <defs>
    <linearGradient id="g" x1="0" y1="0" x2="1" y2="1">
      <stop offset="0" stop-color="$3"/><stop offset="1" stop-color="$4"/>
    </linearGradient>
    <linearGradient id="chip" x1="0" y1="0" x2="0" y2="1">
      <stop offset="0" stop-color="#3A4150"/><stop offset="1" stop-color="#11141B"/>
    </linearGradient>
    <clipPath id="card"><rect x="10" y="10" width="1212" height="236" rx="44"/></clipPath>
  </defs>
  <rect x="10" y="20" width="1212" height="236" rx="44" fill="$SH" stroke="$SH" stroke-width="8"/>
  <rect x="10" y="10" width="1212" height="236" rx="44" fill="url(#g)"/>
  <g clip-path="url(#card)"><g transform="{{R 6 0 1124 114}}">
    <g transform="translate(980 -30) rotate(-12 144 144) scale(13)" fill="none" stroke="#FFFFFF" stroke-opacity="0.12" stroke-width="2" stroke-linecap="round" stroke-linejoin="round">
$ic
    </g>
  </g></g>
  <rect x="10" y="10" width="1212" height="236" rx="44" fill="none" stroke="#FFFFFF" stroke-width="8"/>
  <g transform="translate($dx 0)">
  <rect x="52" y="62" width="152" height="152" rx="38" fill="$SH"/>
  <g transform="{{R 9 0.6 128 128}}">
  <rect x="52" y="52" width="152" height="152" rx="38" fill="#FFFFFF"/>
  <g transform="translate(76 76) scale(4.33)" fill="none" stroke="$4" stroke-width="2" stroke-linecap="round" stroke-linejoin="round">
$ic
  </g>
  </g>
  <g transform="translate(236 178) scale($K)" fill-rule="evenodd">
$(letters "$2" L 14 "$6")
  </g>
$([ "$7" = chip ] && chip "$(awk "BEGIN{print 236 + $w + 24}")")
  </g>
</svg>
EOF
  fixed "$1"
  echo "$1"
}

# Banniere d'ouverture, titre sur deux lignes centrees : $1 nom  $2 ligne 1  $3 ligne 2  $4 icone de fond
banner2() {
  glyphs_of "$2"; glyphs_of "$3"
  ic=$(icon "$4")
  # echelles : 0.56 et 0.36, reduites si la ligne depasse 1080 px
  s1=$(awk "BEGIN{s = 0.56; w = $(width "$2"); if (w * s > 1080) s = 1080 / w; print s}")
  s2=$(awk "BEGIN{s = 0.36; w = $(width "$3"); if (w * s > 1080) s = 1080 / w; print s}")
  x1=$(awk "BEGIN{print 616 - $(width "$2") * $s1 / 2}")
  x2=$(awk "BEGIN{print 616 - $(width "$3") * $s2 / 2}")
  cat > "$T/banner_$1.svg" <<EOF
<svg xmlns="http://www.w3.org/2000/svg" xmlns:xlink="http://www.w3.org/1999/xlink" width="1232" height="312" viewBox="0 0 1232 312">
  <defs>
    <linearGradient id="g" x1="0" y1="0" x2="1" y2="1">
      <stop offset="0" stop-color="#7848EE"/><stop offset="0.6" stop-color="#DC42A8"/><stop offset="1" stop-color="#FF855C"/>
    </linearGradient>
    <clipPath id="card"><rect x="10" y="10" width="1212" height="280" rx="48"/></clipPath>
  </defs>
  <rect x="10" y="22" width="1212" height="280" rx="48" fill="$SH" stroke="$SH" stroke-width="8"/>
  <rect x="10" y="10" width="1212" height="280" rx="48" fill="url(#g)"/>
  <g clip-path="url(#card)"><g transform="{{R 6 0 1092 152}}">
    <g transform="translate(900 -40) rotate(-12 192 192) scale(15)" fill="none" stroke="#FFFFFF" stroke-opacity="0.12" stroke-width="2" stroke-linecap="round" stroke-linejoin="round">
$ic
    </g>
  </g></g>
  <rect x="10" y="10" width="1212" height="280" rx="48" fill="none" stroke="#FFFFFF" stroke-width="8"/>
  <g fill-rule="evenodd">
    <g transform="translate($x1 150) scale($s1)">
$(letters "$2" L 16 "#FFFFFF")
    </g>
    <g transform="translate($x2 238) scale($s2)">
$(letters "$3" M 22 "#FFD84D")
    </g>
  </g>
</svg>
EOF
  fixed "$1"
  echo "$1"
}

glyphs_of IT
LIST=$(
  banner2 intro "THE IMPROV" "SOCIAL DEDUCTION GAME" drama
  banner suspect SUSPECT "#FF6B6B" "#C21839" scan-eye "#FFFFFF"
  banner sabotage SABOTAGE "#3A4150" "#11141B" skull "$GREEN"
  banner wing_it WING "#FFB25C" "#F2552C" timer "#FFFFFF" chip
  banner spin_it SPIN "#4FD1C5" "#2B6CB0" dices "#FFFFFF" chip
  banner present PRESENT "#FF8AC2" "#DB2C7B" presentation "#FFFFFF"
  banner vote VOTE "#9A7BFF" "#5B34D9" trophy "#FFFFFF"
  banner level_up "LEVEL UP" "#FFD84D" "#F29A0C" crown "#FFFFFF"
)
ARGS=""; GIFS=""
for n in $LIST; do ARGS="$ARGS $O/banner_$n.svg $O/banner_$n.png"; GIFS="$GIFS $T/banner_$n.svg $O/banner_$n.gif"; done
"$G" --headless --path "$P" --script "$P/tools/capsule/raster.gd" -- 1 $ARGS 2>&1 | grep -- "->"
# GIF a 3/4 de la taille (924 px de large) : nettete correcte, poids raisonnable
"$G" --headless --path "$P" --script "$P/tools/capsule/animate_banners.gd" -- 0.75 $GIFS 2>&1 | grep -e "->" -e "SCRIPT ERROR" -e "Parse Error"
rm -rf "$T"
