#!/usr/bin/env bash
# Lance la suite avec le Godot 4.7 et le verrou partage "un seul Godot de test a la fois".
# Usage : tests/run.sh [--integration] [--only=nom]
# Variable GODOT : chemin d'un autre binaire (par defaut le 4.7 console).
GODOT="${GODOT:-/c/Users/germa/Documents/Godot/4.7/Godot_v4.7-stable_win64_console.exe}"
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
LOCK="$(cygpath -u "$TEMP")/godot_test.lock"
until mkdir "$LOCK" 2>/dev/null; do sleep 5; done
trap 'rmdir "$LOCK"' EXIT
"$GODOT" --headless --audio-driver Dummy --path "$ROOT" -s res://tests/run_tests.gd -- "$@" 2>&1
