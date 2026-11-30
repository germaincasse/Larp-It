#!/bin/sh
# Bannieres de sections de la page Steam, dans les 10 langues du jeu : carte en degrade,
# tuile icone Lucide, titre en contours de police (glyphs.gd) : Archivo Black pour l'alphabet
# latin, Inter pour le cyrillique, Noto Sans pour le chinois, le japonais et le coreen.
# Sorties dans art/steam/ : banner_<nom>[.<langue>].svg et .png (fixes) et .gif (anime : les
# lettres sautent en vague, l'icone se dandine ; animate_banners.gd). Anglais sans suffixe.
# Lancer depuis la racine du depot : sh tools/capsule/banners.sh
P=$(pwd); O=$P/art/steam
G="${GODOT:-/c/Program Files (x86)/Steam/steamapps/common/Godot Engine/godot.windows.opt.tools.64.exe}"
T=$(mktemp -d)
SH="#1E1250"; GREEN="#40FF59"

# Police courante (FONT, WGHT : axe "wght" d'une police variable, vide sinon).
# Glyphes de $1 dans la police courante -> fichier $(gfile "$1") : une ligne "glyph" par lettre,
# puis largeur et etendue verticale (glyphes a 200 px).
gfile() { echo "$T/$(printf '%s|%s|%s' "$FONT" "$WGHT" "$1" | md5sum | cut -c1-16).txt"; }
glyphs_of() { "$G" --headless --script "$P/tools/capsule/glyphs.gd" -- "$FONT" "$1" 200 "$(gfile "$1")" $WGHT 2>&1 | grep "glyphe absent"; }
glyphs() { grep glyph "$(gfile "$1")" | sed 's/<!-- glyph -->//' | tr -d '\n'; }
metric() { sed -n "s/.*$2 \([-0-9.]*\).*/\1/p" "$(gfile "$1")"; }
icon() { grep -E '^\s*<(path|circle|rect|line|polyline|polygon|ellipse)' "$P/assets/icons/lucide/$1.svg"; }
# Titres remplis en "nonzero" : les polices variables (Inter, Noto) gardent des contours qui se
# chevauchent dans un meme glyphe, qu'un remplissage "evenodd" percerait.
# Lettres du texte $1, une par groupe anime {{<$2> i}} : ombre decalee de $3 puis lettre de couleur $4.
letters() {
  grep glyph "$(gfile "$1")" | sed 's/<!-- glyph -->//' | awk -v tag="$2" -v sh="$SH" -v dy="$3" -v col="$4" '
    { printf "    <g transform=\"{{%s %d}}\"><path d=\"%s\" transform=\"translate(0 %s)\" fill=\"%s\"/><path d=\"%s\" fill=\"%s\"/></g>\n", tag, NR - 1, $0, dy, sh, $0, col }'
}
# Echelle du texte $1 : $2 au plus, reduite pour tenir dans $3 px. Ligne de base pour que le
# texte soit centre sur la hauteur $4 a cette echelle $5.
fit() { awk "BEGIN{s = $2; w = $(metric "$1" width); if (w * s > $3) s = $3 / w; print s}"; }
base() { awk "BEGIN{print $2 - $3 * ($(metric "$1" top) + $(metric "$1" bottom)) / 2}"; }
# Chip "IT_" du logo, coin gauche en x = $1 (repere du groupe titre ; glyphes IT en Archivo Black)
chip() {
  cx=$(awk "BEGIN{print $1 + 95}")
  cat <<EOF
  <g transform="{{R 4 1.5 $cx 128}}"><g transform="translate($(awk "BEGIN{print $1 - 700}") 0) rotate(-5 795 128)">
    <rect x="700" y="72" width="190" height="132" rx="26" fill="$SH" stroke="$SH" stroke-width="8"/>
    <rect x="700" y="62" width="190" height="132" rx="26" fill="url(#chip)" stroke="#FFFFFF" stroke-width="8"/>
    <path transform="translate(712 172) scale(0.62)" d="$IT" fill="$GREEN" fill-rule="evenodd"/>
    <rect x="852" y="162" width="32" height="10" rx="3" fill="$GREEN"/>
  </g></g>
EOF
}

# Gabarit $T/$1.svg (avec les {{...}} de l'animation), puis la version fixe dans art/steam.
fixed() { sed 's/{{[^}]*}}/translate(0 0)/g' "$T/$1.svg" > "$O/$1.svg"; }

# $1 fichier  $2 titre  $3 couleur haut  $4 couleur bas  $5 icone  $6 couleur titre  $7 "chip" pour le chip IT_
banner() {
  glyphs_of "$2"
  ic=$(icon "$5")
  room=844; [ "$7" = chip ] && room=630
  k=$(fit "$2" "$(awk "BEGIN{print 0.72 * $KMUL}")" $room)
  w=$(awk "BEGIN{print $(metric "$2" width) * $k}")
  extra=0; [ "$7" = chip ] && extra=214
  dx=$(awk "BEGIN{printf \"%d\", 621 - (288 + $w + $extra) / 2}")
  cat > "$T/$1.svg" <<EOF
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
  <g transform="translate(236 $(base "$2" 128 "$k")) scale($k)" fill-rule="nonzero">
$(letters "$2" L 14 "$6")
  </g>
$([ "$7" = chip ] && chip "$(awk "BEGIN{print 236 + $w + 24}")")
  </g>
</svg>
EOF
  fixed "$1"
  echo "$1"
}

# Banniere d'ouverture, titre sur deux lignes centrees : $1 fichier  $2 ligne 1  $3 ligne 2  $4 icone de fond
banner2() {
  glyphs_of "$2"; glyphs_of "$3"
  ic=$(icon "$4")
  s1=$(fit "$2" "$(awk "BEGIN{print 0.56 * $KMUL}")" 1080)
  s2=$(fit "$3" "$(awk "BEGIN{print 0.36 * $KMUL}")" 1080)
  x1=$(awk "BEGIN{print 616 - $(metric "$2" width) * $s1 / 2}")
  x2=$(awk "BEGIN{print 616 - $(metric "$3" width) * $s2 / 2}")
  cat > "$T/$1.svg" <<EOF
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
  <g fill-rule="nonzero">
    <g transform="translate($x1 $(base "$2" 110 "$s1")) scale($s1)">
$(letters "$2" L 16 "#FFFFFF")
    </g>
    <g transform="translate($x2 $(base "$3" 212 "$s2")) scale($s2)">
$(letters "$3" M 22 "#FFD84D")
    </g>
  </g>
</svg>
EOF
  fixed "$1"
  echo "$1"
}

A=$P/assets/fonts
FONT=$A/ArchivoBlack-Regular.ttf; WGHT=""; glyphs_of IT; IT=$(glyphs IT)

# langue | police | graisse | echelle (les ideogrammes sont plus hauts que des capitales)
#   | ouverture (2 lignes) | suspect | sabotage | improviser | roue | scene | vote | niveau
LIST=$(while IFS='|' read -r lang font wght kmul intro1 intro2 sus sab wing spin pres vote lvl; do
  FONT=$A/$font; WGHT=$wght; KMUL=$kmul
  suf=".$lang"; ch=""; [ "$lang" = en ] && suf="" && ch=chip
  banner2 "banner_intro$suf" "$intro1" "$intro2" drama
  banner "banner_suspect$suf" "$sus" "#FF6B6B" "#C21839" scan-eye "#FFFFFF"
  banner "banner_sabotage$suf" "$sab" "#3A4150" "#11141B" skull "$GREEN"
  banner "banner_wing_it$suf" "$wing" "#FFB25C" "#F2552C" timer "#FFFFFF" $ch
  banner "banner_spin_it$suf" "$spin" "#4FD1C5" "#2B6CB0" dices "#FFFFFF" $ch
  banner "banner_present$suf" "$pres" "#FF8AC2" "#DB2C7B" presentation "#FFFFFF"
  banner "banner_vote$suf" "$vote" "#9A7BFF" "#5B34D9" trophy "#FFFFFF"
  banner "banner_level_up$suf" "$lvl" "#FFD84D" "#F29A0C" crown "#FFFFFF"
done <<'EOF'
en|ArchivoBlack-Regular.ttf||1|THE IMPROV|SOCIAL DEDUCTION GAME|SUSPECT|SABOTAGE|WING|SPIN|PRESENT|VOTE|LEVEL UP
fr|ArchivoBlack-Regular.ttf||1|LE JEU D'IMPRO|ET DE DÉDUCTION SOCIALE|SUSPECT|SABOTAGE|IMPROVISE|LA ROUE|SUR SCÈNE|VOTE|MONTE DE NIVEAU
de|ArchivoBlack-Regular.ttf||1|DAS IMPRO-SPIEL|MIT SOCIAL DEDUCTION|VERDACHT|SABOTAGE|IMPROVISIEREN|GLÜCKSRAD|AUF DIE BÜHNE|ABSTIMMUNG|AUFSTEIGEN
es|ArchivoBlack-Regular.ttf||1|EL JUEGO DE IMPRO|Y DEDUCCIÓN SOCIAL|SOSPECHA|SABOTAJE|IMPROVISA|LA RULETA|AL ESCENARIO|VOTACIÓN|SUBE DE NIVEL
pt_BR|ArchivoBlack-Regular.ttf||1|O JOGO DE IMPROVISO|E DEDUÇÃO SOCIAL|SUSPEITA|SABOTAGEM|IMPROVISE|A ROLETA|NO PALCO|VOTAÇÃO|SUBA DE NÍVEL
pl|ArchivoBlack-Regular.ttf||1|GRA IMPROWIZACJI|I DEDUKCJI SPOŁECZNEJ|PODEJRZENIA|SABOTAŻ|IMPROWIZUJ|KOŁO|NA SCENĘ|GŁOSOWANIE|AWANS
ru|Inter-Variable.ttf|900|1|ИМПРОВИЗАЦИЯ|И СОЦИАЛЬНАЯ ДЕДУКЦИЯ|ПОДОЗРЕНИЯ|САБОТАЖ|ИМПРОВИЗИРУЙ|КОЛЕСО|НА СЦЕНУ|ГОЛОСОВАНИЕ|НОВЫЙ УРОВЕНЬ
zh_CN|NotoSansSC-Variable.ttf|900|0.8|即兴表演|社交推理游戏|怀疑|破坏|即兴发挥|转盘|登台|投票|升级
ja|NotoSansJP-Variable.ttf|900|0.8|即興 × 正体隠匿|推理ゲーム|疑惑|妨害|アドリブ|ルーレット|ステージへ|投票|レベルアップ
ko|NotoSansKR-Variable.ttf|900|0.8|즉흥 연기|소셜 추리 게임|의심|방해|애드리브|룰렛|무대로|투표|레벨 업
EOF
)
echo "$LIST" | grep -v "^banner_" | head
LIST=$(echo "$LIST" | grep "^banner_")
ARGS=""; GIFS=""
for n in $LIST; do ARGS="$ARGS $O/$n.svg $O/$n.png"; GIFS="$GIFS $T/$n.svg $O/$n.gif"; done
"$G" --headless --path "$P" --script "$P/tools/capsule/raster.gd" -- 1 $ARGS 2>&1 | grep -c -- "-> 0" | sed 's/$/ PNG/'
# GIF a 3/4 de la taille (924 px de large) : nettete correcte, poids raisonnable
"$G" --headless --path "$P" --script "$P/tools/capsule/animate_banners.gd" -- 0.75 $GIFS 2>&1 | grep -e "->" -e "SCRIPT ERROR" -e "Parse Error"
rm -rf "$T"
