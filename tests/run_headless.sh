#!/usr/bin/env bash
# Corre uno o más probes headless sobre una COPIA temporal del proyecto (no toca .godot, user:// ni el repo).
#
#   tests/run_headless.sh tests/suite.gd tests/halfpipe.gd tests/grind.gd tests/wallride.gd tests/landing.gd tests/camera.gd tests/regressions.gd
#
# Cada probe es un script `extends Node` que se registra como autoload (después de DebugTools), espera
# physics_frames, teletransporta al jugador con DebugTools, simula input y termina con get_tree().quit(fallas).
# La escena principal del juego es la placa de arranque: el sandbox se pasa por línea de comandos.
# Godot: variable GODOT_BIN (p. ej. ".../Godot_v4.7-stable_win64_console.exe") o `godot` en el PATH.
set -uo pipefail

HERE="$(cd "$(dirname "$0")" && pwd)"
PROJECT="$(cd "$HERE/.." && pwd)"
GODOT="${GODOT_BIN:-godot}"
WORK="${TMPDIR:-/tmp}/proyecto-sd-headless-tests"
COPY="$WORK/project"
SCENE="res://levels/sandbox/sandbox.tscn"
FILTER="^==|^METRICA|^  |^t[0-9]|RESULTADO|SCRIPT ERROR|Parse Error|^[a-z_]+: "

if [ "$#" -eq 0 ]; then
	echo "Uso: $0 tests/<probe>.gd [...]" >&2
	exit 2
fi

rm -rf "$WORK"
mkdir -p "$COPY" "$WORK/userdata" "$WORK/logs"
tar --exclude=./.godot --exclude=./tests --exclude=./.git --exclude=./.claude -cf - -C "$PROJECT" . | tar -xf - -C "$COPY"
mkdir -p "$COPY/tests/support"
cp "$HERE/.gdignore" "$COPY/tests/"
cp "$HERE/support/simulation.gd" "$COPY/tests/support/"

# user:// (ajustes del juego, logs) y los datos del editor van a la carpeta temporal: el juego real
# puede estar abierto y los probes arrancan siempre con los ajustes por defecto.
# Windows lee APPDATA; Linux, XDG_DATA_HOME.
USERDATA="$WORK/userdata"
if command -v cygpath >/dev/null 2>&1; then
	USERDATA="$(cygpath -m "$USERDATA")"
fi
export APPDATA="$USERDATA"
export XDG_DATA_HOME="$USERDATA"

# Opcional, para aislar causas (solo cambia la copia): PHYSICS_ENGINE="GodotPhysics3D" | "Jolt Physics", PHYSICS_TICKS=60
for setting in "common/physics_ticks_per_second=${PHYSICS_TICKS:-}" "3d/physics_engine=\"${PHYSICS_ENGINE:-}\""; do
	key="${setting%%=*}"
	value="${setting#*=}"
	if [ -n "${value//\"/}" ]; then
		grep -q "^$key=" "$COPY/project.godot" || { echo "project.godot no tiene $key" >&2; exit 2; }
		sed -i "s#^$key=.*#$key=$value#" "$COPY/project.godot"
		echo "Override en la copia: $key=$value"
	fi
done

# La importación headless a veces se corta a mitad de camino sin avisar (y los probes corren igual,
# con escenas rotas). Se da por buena solo si cada .import tiene su archivo generado; si no, se repite.
import_complete() {
	local dest
	while IFS= read -r dest; do
		[ -f "$COPY/${dest#res://}" ] || return 1
	done < <(grep -rhoE --include='*.import' '^path="res://\.godot/imported/[^"]+"' "$COPY" | sed -E 's/^path="//; s/"$//')
	return 0
}

echo "Importando en $COPY ..."
for attempt in 1 2 3; do
	"$GODOT" --headless --path "$COPY" --import >"$WORK/logs/_import.log" 2>&1 || true
	import_complete && break
	echo "La importación quedó incompleta (intento $attempt de 3)"
done
if ! import_complete; then
	echo "La importación no terminó: ver $WORK/logs/_import.log" >&2
	exit 2
fi

render_args=()
if [ -n "${RENDER_FPS:-}" ]; then
	[[ "$RENDER_FPS" =~ ^[1-9][0-9]*$ ]] || { echo "RENDER_FPS debe ser un entero positivo" >&2; exit 2; }
	render_args=(--fixed-fps "$RENDER_FPS")
fi

total=0
for probe in "$@"; do
	name="$(basename "$probe" .gd)"
	if [ -f "$probe" ]; then
		src="$probe"
	elif [ -f "$PROJECT/$probe" ]; then
		src="$PROJECT/$probe"
	elif [ -f "$HERE/$(basename "$probe")" ]; then
		src="$HERE/$(basename "$probe")"
	else
		echo "No existe el probe: $probe" >&2
		exit 2
	fi
	cp "$src" "$COPY/_probe.gd"
	sed -i '/^_Probe=/d' "$COPY/project.godot"
	sed -i 's#^DebugTools=.*#&\n_Probe="*res://_probe.gd"#' "$COPY/project.godot"
	echo "=== $name"
	if [ "$name" = "coop_network" ]; then
		# Perfiles independientes y tiempo real para los dos pares ENet.
		mkdir -p "$WORK/userdata/guest"
		"$GODOT" --headless --path "$COPY" "$SCENE" -- host >"$WORK/logs/host.log" 2>&1 &
		host_pid=$!
		APPDATA="$USERDATA/guest" XDG_DATA_HOME="$USERDATA/guest" "$GODOT" --headless --path "$COPY" "$SCENE" -- guest >"$WORK/logs/guest.log" 2>&1
		guest_code=$?
		wait "$host_pid"
		total=$((total + $? + guest_code))
		cat "$WORK/logs/host.log" "$WORK/logs/guest.log" | tee "$WORK/logs/$name.log" | grep -E "$FILTER" || true
		continue
	fi
	# Salida completa en $WORK/logs/<probe>.log; en pantalla solo checks, resultados y errores de script
	"$GODOT" --headless --path "$COPY" "${render_args[@]}" "$SCENE" 2>&1 | tee "$WORK/logs/$name.log" | { grep -E "$FILTER" || true; }
	code=${PIPESTATUS[0]}
	total=$((total + code))
done
echo "=== fallas totales: $total"
exit "$total"
