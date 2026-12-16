#!/usr/bin/env bash
# Corre pruebas de las herramientas del editor, dentro de un editor de verdad, sobre una COPIA
# temporal del proyecto (no toca .godot, user://, los ajustes del editor ni el repo).
#
#   tests/run_editor.sh tests/editor/pieces_panel.gd
#
# Cada prueba es un EditorPlugin que se suma a la copia, simula el mouse y el teclado y termina con
# get_tree().quit(fallas). Necesita una ventana: la abre fuera de la pantalla durante medio minuto.
# SHOTS=<carpeta> guarda ahí las capturas que saque la prueba.
# Godot: variable GODOT_BIN, como en run_headless.sh.
set -uo pipefail

HERE="$(cd "$(dirname "$0")" && pwd)"
PROJECT="$(cd "$HERE/.." && pwd)"
GODOT="${GODOT_BIN:-godot}"
WORK="${TMPDIR:-/tmp}/proyecto-sd-editor-tests"
COPY="$WORK/project"
PROBE="$COPY/addons/_probe"
FILTER="^==|^  |RESULTADO|SCRIPT ERROR|Parse Error"

if [ "$#" -eq 0 ]; then
	echo "Uso: $0 tests/editor/<prueba>.gd [...]" >&2
	exit 2
fi

rm -rf "$WORK"
mkdir -p "$COPY" "$WORK/userdata/Godot" "$WORK/logs"
tar --exclude=./.godot --exclude=./tests --exclude=./.git --exclude=./.claude -cf - -C "$PROJECT" . | tar -xf - -C "$COPY"

USERDATA="$WORK/userdata"
if command -v cygpath >/dev/null 2>&1; then
	USERDATA="$(cygpath -m "$USERDATA")"
fi
export APPDATA="$USERDATA"
export XDG_DATA_HOME="$USERDATA"
export XDG_CONFIG_HOME="$USERDATA"
# Escala del 100 %: si no, depende de la pantalla y cambia dónde cae cada cosa. Lo demás es para que
# ande igual sin el foco: por defecto, el editor baja a 10 cuadros por segundo (la prueba tardaría
# minutos) y no importa nada hasta recuperarlo (no arrancaría nunca).
VERSION="$("$GODOT" --version | grep -oE '^[0-9]+\.[0-9]+')"
cat > "$USERDATA/Godot/editor_settings-$VERSION.tres" <<SETTINGS
[gd_resource type="EditorSettings" format=3]

[resource]
interface/editor/appearance/display_scale = 2
interface/editor/timers/unfocused_low_processor_mode_sleep_usec = 6900
interface/editor/behavior/import_resources_when_unfocused = true
SETTINGS

echo "Importando en $COPY ..."
"$GODOT" --headless --path "$COPY" --import >"$WORK/logs/_import.log" 2>&1 || true

mkdir -p "$PROBE"
printf '[plugin]\n\nname="Prueba"\ndescription=""\nauthor=""\nversion="1"\nscript="probe.gd"\n' > "$PROBE/plugin.cfg"
sed -i 's#^enabled=PackedStringArray(#&"res://addons/_probe/plugin.cfg", #' "$COPY/project.godot"
grep -q '_probe/plugin.cfg' "$COPY/project.godot" || { echo "project.godot no tiene plugins habilitados" >&2; exit 2; }

total=0
for probe in "$@"; do
	name="$(basename "$probe" .gd)"
	[ -f "$probe" ] || { echo "No existe la prueba: $probe" >&2; exit 2; }
	cp "$probe" "$PROBE/probe.gd"
	echo "=== $name"
	# Si no compila, el editor abriría un cartel y se quedaría esperando
	if ! "$GODOT" --headless --path "$COPY" --check-only --script res://addons/_probe/probe.gd >"$WORK/logs/$name.log" 2>&1; then
		grep -E "SCRIPT ERROR|Parse Error" "$WORK/logs/$name.log"
		echo "La prueba no compila"
		total=$((total + 1))
		continue
	fi
	timeout 180 "$GODOT" --editor --path "$COPY" --windowed --resolution 1600x900 --position -6000,0 2>&1 \
		| tee "$WORK/logs/$name.log" | { grep -E "$FILTER" || true; }
	code=${PIPESTATUS[0]}
	[ "$code" -eq 124 ] && echo "El editor se trabó y se cerró a los 3 minutos: ver $WORK/logs/$name.log"
	total=$((total + code))
done
echo "=== fallas totales: $total"
exit "$total"
