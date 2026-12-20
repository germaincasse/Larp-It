#!/bin/bash
# Filme un ou plusieurs plans de director.gd en 1080p60 : tools/trailer/film.sh SORTIE plan [plan...]
# Godot ecrit un AVI (image par image, son compris), coupe ici au top "ACTION" puis compresse.
# APPDATA pointe ailleurs : le profil du joueur n'est jamais touche.
set -e
GODOT="${GODOT:-/c/Program Files (x86)/Steam/steamapps/common/Godot Engine/godot.windows.opt.tools.64.exe}"
cd "$(dirname "$0")/../.."
OUT="$1"; shift
mkdir -p "$OUT/appdata"
for shot in "$@"; do
	APPDATA="$(cygpath -w "$OUT/appdata")" "$GODOT" --path . --write-movie "$(cygpath -m "$OUT")/$shot.avi" --fixed-fps 60 \
		--resolution 1920x1080 --position "${POSITION:-200,60}" res://tools/trailer/${SCENE:-director}.tscn \
		-- --shot="$shot" --port=$((20000 + RANDOM % 9000)) --no-steam --no-grab --lang=en --name=pigeonfacts --no-music $EXTRA > "$OUT/$shot.log" 2>&1 || true
	start=$(grep -oP '^ACTION \K\d+' "$OUT/$shot.log" | head -1)
	[ -n "$start" ] || { echo "$shot: pas de top ACTION, voir $OUT/$shot.log"; continue; }
	ffmpeg -y -v error -ss "$(awk "BEGIN{print $start/60}")" -i "$OUT/$shot.avi" -c:v libx264 -crf 12 -preset fast -pix_fmt yuv420p \
		-c:a pcm_s16le "$OUT/$shot.mov"
	rm "$OUT/$shot.avi"
	echo "$shot: $(ffprobe -v error -show_entries stream=width,height,nb_frames -of csv=p=0 "$OUT/$shot.mov" | head -1)"
done
