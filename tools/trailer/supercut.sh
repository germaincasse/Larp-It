#!/bin/bash
# Monte le supercut des diapositives a partir des plans de slides.gd (SCENE=slides EXTRA=--slides film.sh) :
#   tools/trailer/supercut.sh PLANS SORTIE.mp4     ecrit aussi SORTIE_no_music.mp4 (les bruits du jeu seuls)
# Tout est en temps de "Hard Boiled" (126 a la minute), comme edit.py : il se glisse dans le trailer sur un temps.
# Une ligne par plan : plan, repere (MARK dans son journal), decalage en s, duree en temps, coup de zoom a la coupe.
set -e
PLANS="$1"; OUT="$2"; TMP="$PLANS/cuts"
SFX="$(cd "$(dirname "$0")/../.." && pwd)/assets/audio/sfx"
CUTS="
blob open 0.05 2 0
blob title 0.28 2 0.04
blob body 0.80 3 0
search query 0.15 2 0.04
search grid 0.22 2 0.04
search drop 0.05 1 0.05
search resize 0.10 2 0
search huge -0.30 2 0.05
search colors -0.05 3 0.08
titles emu 0.25 2 0.06
titles emu_effect 0.50 1 0.06
titles soup 0.25 2 0.06
titles soup_rainbow 0.62 1 0.06
entrances moth 0.25 1.5 0.06
entrances spin 0.42 1.5 0.06
entrances fall 0.42 1.5 0.06
entrances pop 0.42 1 0.06
entrances fax 0.25 1.5 0.06
preview preview 0.10 4 0.05
chaos team 0.10 3 0.06
chaos popups 0.05 4 0.04
panic clock 0.10 2 0.10
panic panic 0.10 2 0.05
panic ready 0.10 1 0.08
slide_stage stage 0.00 8 0.10
"
rm -rf "$TMP"; mkdir -p "$TMP"
# Chaque plan coupe a l'image pres, en parallele ; le son dure pile autant d'images.
echo "$CUTS" | awk 'NF { from = int(beat * 3600 / 126 + 0.5); beat += $4; print NR, $1, $2, $3, int(beat * 3600 / 126 + 0.5) - from, $5 }' > "$TMP/list"
while read -r i clip mark offset frames punch; do
	log="$PLANS/$clip.log"
	start=$(awk -v m="$mark" -v o="$offset" '$1 == "ACTION" { a = $2 } $1 == "MARK" && $2 == m { printf "%.5f", ($3 - a) / 60 + o }' "$log")
	[ -n "$start" ] || { echo "Repere $mark absent de $log"; exit 1; }
	z="(1+$punch*exp(-on/5))"; x="(W-W/$z)/2"; y="(H-H/$z)/2"
	printf '%s\0' "$TMP/$(printf %02d "$i").mov" "$start" "$PLANS/$clip.mov" \
		"[0:v]fps=60,tpad=stop_mode=clone:stop_duration=2,trim=end_frame=$frames,setpts=PTS-STARTPTS,perspective=x0=$x:y0=$y:x1=W-$x:y1=$y:x2=$x:y2=H-$y:x3=W-$x:y3=H-$y:interpolation=cubic:sense=source:eval=frame,scale=in_color_matrix=bt601:out_color_matrix=bt709,format=yuv420p[v];[0:a]aresample=48000,apad,atrim=end_sample=$((frames * 800)),afade=t=in:d=0.004[a]"
done < "$TMP/list" | xargs -0 -n 4 -P 6 bash -c 'ffmpeg -y -v error -ss "$1" -i "$2" -filter_complex "$3" -map "[v]" -map "[a]" -c:v libx264 -crf 8 -preset veryfast -c:a pcm_s16le "$0"'
total=$(awk '{ n += $5 } END { printf "%.5f", n / 60 }' "$TMP/list")
for f in "$TMP"/[0-9]*.mov; do echo "file '$(basename "$f")'"; done > "$TMP/concat.txt"
ffmpeg -y -v error -f concat -i "$TMP/concat.txt" -map 0:v -vf setparams=range=tv:color_primaries=bt709:color_trc=bt709:colorspace=bt709 \
	-c:v libx264 -preset medium -crf 16 -profile:v high "$TMP/picture.mp4" &
# Musique : les couleurs (17e temps) tombent sur le refrain de la mesure 72, mesure de edit.py.
from=$(awk 'BEGIN { print 0.508 + (72 * 4 + 1.72 - 16) * 60 / 126 }')
ffmpeg -y -v error -f concat -i "$TMP/concat.txt" -ss "$from" -t "$total" -i "$SFX/search_music_3.mp3" -filter_complex \
	"[0:a]asplit[s][n];[1:a]aresample=48000,afade=t=in:d=0.02,afade=t=out:st=$(awk "BEGIN { print $total - 1 }"):d=1[m];[s][m]amix=inputs=2:normalize=0,volume=0.6[mix]" \
	-map "[mix]" "$TMP/mix.wav" -map "[n]" "$TMP/no_music.wav"
wait
for name in mix no_music; do
	# Gain unique jusqu'a -14 LUFS, puis limiteur : loudnorm en une passe ecraserait les coups.
	loud=$(ffmpeg -i "$TMP/$name.wav" -af ebur128 -f null - 2>&1 | awk '$1 == "I:" { v = $2 } END { print v }')
	[ "$name" = mix ] && file="$OUT" || file="${OUT%.mp4}_no_music.mp4"
	ffmpeg -y -v error -i "$TMP/picture.mp4" -i "$TMP/$name.wav" -map 0:v -map 1:a -c:v copy \
		-af "volume=$(awk "BEGIN { print -14 - ($loud) }")dB,alimiter=limit=0.8:level=disabled:release=80" -ar 48000 -c:a aac -b:a 320k -movflags +faststart "$file"
	echo "$file: $(ffprobe -v error -show_entries format=duration,size -of csv=p=0 "$file")"
done
