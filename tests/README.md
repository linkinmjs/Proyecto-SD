# Tests headless

Probes que corren el juego sin ventana (`godot --headless`) sobre una copia temporal del proyecto y miden posición, velocidad y estado del jugador en el sandbox. Sirven para verificar cambios de física sin abrir el editor. Son el port de los probes de `tomy` (el juego de skate original).

```bash
# desde la raíz del proyecto (GODOT_BIN apunta al ejecutable de consola de Godot 4.7)
GODOT_BIN="C:/Users/Mauri/Godot/Godot_4.7/Godot_v4.7-stable_win64_console.exe" \
  tests/run_headless.sh tests/suite.gd tests/halfpipe.gd tests/grind.gd tests/wallride.gd tests/landing.gd tests/camera.gd tests/regressions.gd tests/slopes.gd tests/interaction.gd tests/participants.gd tests/calibracion.gd tests/tricks.gd tests/maneuvers.gd tests/drone_signal.gd tests/blocks.gd tests/round_pieces.gd tests/ground.gd tests/limits.gd tests/level_menu.gd
```

| Probe | Qué verifica |
|---|---|
| `suite.gd` | Escena (el sandbox, un `Level`), autoloads y su orden, participante local con su dron y su radio, vista en el jugador, suelo exterior, geometría de los bloques (raycasts, también la torre y el arco para el dron), teleports a los `debug_spawn`, panel de debug (overrides que sobreviven a F2), respawn tras caer, barra baja (parado choca, agachado pasa). |
| `halfpipe.gd` | Conservación de energía en la transición, drop-in suave y empujado, salida por el labio y aterrizaje en la pared, salto en la pared. |
| `grind.gd` | API de `GrindRail`, enganche desde el aire, recorrido exacto sobre la curva, salto con cooldown, no engancha desde el piso, riel inclinado. |
| `landing.gd` | Aterrizar conserva la velocidad tangencial (pared del tubo y plano), dip y shake de cámara, a pie sin frenar. |
| `wallride.gd` | Muro marcado vs sin marcar: enganche de costado desde el aire con gravedad reducida, de frente tumba, salto desde la pared, desde el piso es pared común, llegar abajo apaga el ride. |
| `camera.gd` | Nodo `Tilt`: el input direccional no cambia, inclinación entre 20° y 45° en la pared, vuelve a nivel en 1 s, el yaw sigue funcionando. |
| `regressions.gd` | Bugs arreglados (cámara bajo techo, reinicio agachado, yaw tras caída, dirección de F1, agachado cayendo pasa por InAir, caerse de la tabla en el aire termina en el piso). |
| `slopes.gd` | Pendientes sin marcar contra la tabla de `docs/pendientes.md`: a pie (sin dificultad, con dificultad, no se sube), skate parado subiendo y bajando, parado sin input y agachado, en las cuatro rampas del sandbox (9°, 24°, 39°, 65°) y dos que arma el probe (55°, 80°). Imprime las velocidades medidas. |
| `interaction.gd` | Acción `interact` (E): el dron se enfoca de frente y cerca, se guarda y se deja en el piso delante del jugador (hacia un costado si hay una pared), guardado no se arma ni se puede ver por su cámara, armado no se agarra, no se agarra de espaldas ni a través de una pared, "traer el dron" lo apoya a 2,5 m, y la patineta caída la levanta solo su dueño. |
| `participants.gd` | Dos `PilotRig` en el mismo nivel, uno local y uno con autoridad de red ajena: el remoto no se queda con la cámara, la entrada, el HUD ni `DebugTools`; el teclado, el cambio de vista y el armado solo afectan al local; cada uno agarra solo su dron y pierde solo su patineta; si el remoto se va, el local sigue jugando. |
| `calibracion.gd` | Asistente de calibración de los ejes de vuelo con ejes simulados (sin mando real): un gamepad estándar da el mapeo por defecto y una radio AETR (roll 0, pitch 1, acelerador 2, yaw 3, acelerador que arranca abajo, sticks que descansan en -0.05 como una DJI) queda con cada canal en su eje y su signo; un toque corto, un eje quieto en una punta y un eje ya asignado no se toman; al soltar los sticks mide su centro, pero no si hay uno sostenido; en la revisión el `RadioController` ya recibe la calibración nueva: en reposo, con un roce o con un eje sin datos el dron no recibe nada, las puntas siguen dando ±1 y "Invertir" da vuelta el canal; guardar escribe `InputMap.cfg` con el centro y cancelar deja el mapeo de antes; el archivo se lee por nombre de clave; la radio DJI con sus dos nombres (y GUID) es el mismo mando; desde el menú de controles el transmisor anima el paso, muestra los sticks quietos al soltarlos y vuelve a copiarlos. |
| `tricks.gd` | Cadena de puntos (suma x cantidad, repetidos, cobrar, perder); truco de aire según la dirección; aterrizar a mitad del giro tumba y no cuenta; ollie, big air, 50-50, boardslide y wallride; un truco apenas despega no le corta la altura al salto; equilibrio del grind: sin tocar nada se cae, apretar siempre para un lado también, y un jugador simulado que corrige con demora aguanta más. |
| `maneuvers.gd` | Maniobras del dron con trayectorias armadas a mano (las que tiene que reconocer y las que no: medio flip, curva con la nariz adelante, caer nivelado, correcciones al azar) y con el dron volando con los sticks simulados: flips, roll, giro de yaw y power loop. La cadena del dron se pierde al chocar y se cobra al desarmar, y el HUD suma las dos. |
| `drone_signal.gd` | Contorno del dron: solo en la vista del jugador y con el dron lejos, aparece de a poco, no está en la vista del dron ni con el dron guardado. Video análogo: solo en la vista del dron, señal entera hasta `clear_range`, perdida desde `lost_range`, ráfagas espaciadas cerca y mucho más seguidas lejos. La patineta suelta lleva el mismo contorno y parpadea. |
| `blocks.gd` | Piezas para bocetar niveles: en una misma caja se patina solo la cara marcada, también girada; grind y slide solo en los bordes marcados, y si el borde desaparece a mitad de un grind se sigue en el aire; la rampa tiene el ángulo que dice la caja y se sube a pie y en skate; el quarter pipe se entra desde el piso, se vuelve, se sale por el labio y se grindea el coping; un hueco se atraviesa; el dron se apoya y choca; la escena guarda solo lo configurado; el nivel base arranca. |
| `round_pieces.gd` | Tubos, postes, anillos y puentes: tienen la forma que dicen sus medidas y siguen redondos al estirar un solo lado; un poste se choca; el puente se cruza en patineta sin despegarse ni un instante y, muy rápido, despega de verdad; al tubo se entra desde el piso y debajo de un arco alto se camina; un hueco redondo se abre por cualquier cara y el dron lo atraviesa; la escena guarda solo lo configurado; refrescar no acumula nodos; y el panel las mide bien. |
| `ground.gd` | Terrenos donde no se patina (agua, pasto, escombros): a pie se cruzan más lento, también a los saltos; en patineta se frena con su inercia, se guarda sola sin caerse y no se puede sacar hasta salir; empujar, saltar o agacharse no lo evita; una franja corta se pasa con velocidad; lo que sobresale queda seco; se saltan y se grindea un riel por encima; acompañan una rampa; la escena guarda solo el tipo y el tamaño; y cada capa se exporta a glTF como una sola malla. |
| `limits.gd` | Lo que devuelve al jugador a su punto de aparición. Pozos: al tocarlos, a pie, en patineta o cayendo, se reaparece como se estaba y se pierde la cadena de trucos sin sumar la caída; un hueco en el piso del nivel base lleva al abismo; donde no hay nada también se vuelve. Zona: afuera corre la cuenta regresiva, volver la corta, al llegar a 0 se reaparece; la altura no cuenta, dos zonas que se tocan valen como una, aparecer afuera no dispara nada, la pausa la detiene y mirar por el dron no. La escena guarda solo lo configurado. |
| `level_menu.gd` | Selector de niveles: el catálogo encuentra solo cada `levels/<nombre>/<nombre>.tscn` y deja afuera las demás carpetas, en orden natural y con el sandbox al final; los nombres con y sin traducción; «Jugar» abre el selector, con un botón por nivel y el foco en el último jugado; «Volver» regresa al menú y elegir uno arranca la carga. |
| `speed_trace.gd` | Escribe la velocidad por tick en escenarios fijos (`trace_out.txt` en la copia; el runner imprime la ruta). Guardar la salida antes de un cambio de física y compararla después: en plano debe ser idéntica tick a tick. |

Cada probe termina con `RESULTADO ... (N fallas)` y el proceso sale con ese código. La carpeta tiene `.gdignore`: Godot no la importa; el runner copia el probe a la raíz de la copia temporal y lo registra como autoload después de `DebugTools`.

## Cómo corre

- La copia va a `${TMPDIR:-/tmp}/proyecto-sd-headless-tests/project` (sin `.godot`, `.git`, `.claude` ni `tests`); se importa una vez y después corre cada probe. La importación headless a veces se corta sola a mitad de camino: el runner comprueba que cada `.import` tenga su archivo generado, la repite hasta 3 veces y, si no termina, aborta en vez de correr los probes con escenas rotas.
- La escena principal es la placa de arranque, así que el runner pasa el sandbox por línea de comandos: `godot --headless --path <copia> res://levels/sandbox/sandbox.tscn`. No pasa por el menú ni por `Global.load_startup_settings()`.
- `user://` (ajustes, logs) y los datos del editor van a `.../proyecto-sd-headless-tests/userdata` (`APPDATA` en Windows, `XDG_DATA_HOME` en Linux): no se tocan los del juego real y los probes arrancan con los ajustes por defecto.
- En pantalla solo salen los checks, los resultados y los errores de script; la salida completa de cada probe queda en `.../proyecto-sd-headless-tests/logs/<probe>.log` (la importación en `_import.log`).
- Para aislar si una diferencia viene del motor o del tick rate, el runner acepta overrides que solo cambian la copia: `PHYSICS_ENGINE="GodotPhysics3D"` (o `"Jolt Physics"`) y `PHYSICS_TICKS=60`. Por ejemplo `PHYSICS_TICKS=60 tests/run_headless.sh tests/wallride.gd` corre con el tick de tomy.

## Herramientas del editor

Las de `tests/editor/` corren dentro de un editor de verdad, sobre otra copia temporal, y manejan el mouse y el teclado con eventos simulados:

```bash
GODOT_BIN="C:/Users/Mauri/Godot/Godot_4.7/Godot_v4.7-stable_win64_console.exe" \
  tests/run_editor.sh tests/editor/pieces_panel.gd
```

| Prueba | Qué verifica |
|---|---|
| `pieces_panel.gd` | El panel de piezas (`addons/level_pieces/`): poner cada pieza con un clic, apoyada en el piso, encima de otra o contra una pared; marcar una cara y un borde; abrir un hueco, cuadrado o redondo, en una pared y en el piso; cambiar medidas, también de varias a la vez; que la herramienta de escala termine en medidas y la pieza en escala 1; los terrenos, los tubos y los puentes, con las mismas herramientas; una zona de juego, con sus puntos rojos y sin estorbar los clics de adentro; que un hueco no deje un aviso falso en el árbol; deshacer cada paso; que la vista 3D no se queme al cambiar de tamaño ni al seleccionar una pieza; y que se guarde solo lo configurado. |

Necesitan una ventana: el editor se abre fuera de la pantalla durante medio minuto y puede quedarse con el foco. Con `SHOTS=<carpeta>` guardan capturas. La prueba es un `EditorPlugin` que el runner suma a la copia; antes de abrir el editor comprueba que compile, porque si no Godot muestra un cartel y se queda esperando.

## Tick rate

El proyecto corre a **120 ticks/s con GodotPhysics3D**; los probes vienen de tomy (60 ticks/s). Todas las duraciones se escribieron en ticks de 60 Hz y se convierten por tiempo con `ticks(n) = ceil(n * Engine.physics_ticks_per_second / 60)`: `frames(20)` espera 40 ticks, una ventana de "15 ticks" son 30, etc. No se convierte lo que es por tick: los pulsos de input de un tick (press en un tick y release en el siguiente), "el tick siguiente al aterrizaje", la velocidad del tick anterior y las esperas en process frames (`pf()`). `speed_trace.gd` anota un valor por tick real (120 por segundo); para compararla con una traza de tomy, tomar cada 2 valores de acá por cada 1 de allá.

**Por qué no Jolt:** con Jolt, `move_and_slide` no reporta colisiones de deslizamiento cuando el jugador se mueve tangente a una superficie, y `Player._detect_marked_contact()` pierde el muro: `wallride.gd` falla 5 checks (W1 y W4) tanto a 60 como a 100 ticks/s. Para volver a probarlo: `PHYSICS_ENGINE="Jolt Physics" tests/run_headless.sh tests/wallride.gd`.

Para escribir uno nuevo: `extends Node`, esperar `get_tree().physics_frame` (contar en ticks reales o usar `ticks(n)`), usar `DebugTools.teleport_player(marker)` o `Player.respawn()`, simular input con `Input.parse_input_event(InputEventAction)` (genera evento para los estados; el jugador lo lee mientras `Player.input_enabled` esté en true, o sea con la vista en el jugador) y leer `player.player_state_machine.state.name`, `velocity`, `global_position`, `vert_weight`.
