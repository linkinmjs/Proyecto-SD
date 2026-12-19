# Arquitectura del proyecto

El circuito usa la física de la campaña y un flujo de partida nuevo. La sección [Multijugador](#multijugador) describe la sala por IP y el cambio de bloque. Las secciones sobre extracción y campaña corresponden a las escenas históricas.

El proyecto es la fusión de dos juegos: uno de skate en primera persona y un simulador de dron FPV. Corre en Godot 4.7 con GodotPhysics3D a 120 ticks por segundo (Jolt rompe el wallride; el porqué está en [tests/README.md](../tests/README.md)).

Qué es el juego, qué se siente y qué evitamos está en [identidad.md](identidad.md).

## Mapa de carpetas

| Carpeta | Qué tiene | Depende de |
|---|---|---|
| `core/` | Piezas transversales que no saben de skate ni de vuelo: capas de física (`layers.gd`), qué se patina de cada superficie (`surface.gd`), qué terreno se pisa (`ground.gd`), interacción (`interaction/`), la línea de trucos (`tricks/`), el contorno para encontrar objetos (`outline.gd`), las cuentas regresivas (`cooldown.gd`), la cuenta de una órbita (`orbit_scan.gd`) y los sonidos sueltos (`sfx.gd`). Acá irán vida, stamina e inventario. | nada |
| `player/` | El jugador: `player.gd` (también cómo muere), la cámara y los apoyos (`motion.gd`), la física del skate (`skate_ground_physics.gd`), la máquina de estados (`state_machine/`), los trucos (`tricks/`), el equilibrio del grind (`grind_balance.gd`), lo que le hace cada terreno (`ground_effects.gd`), la patineta (`skateboard/`), las piedras (`stone.gd`, `stone_thrower.gd`) y quién lo tiene en la mira (`threats.gd`). | `core/` |
| `drone/` | El dron: física y `drone.gd` (también cómo se rompe y se recarga), controlador de vuelo, cámara FPV y su señal de video (`fpv_camera/`), radio, las maniobras que reconoce (`maneuvers/`) y su HUD de vuelo (`hud/`). | `core/`, `player/` (solo para saber quién es su piloto) |
| `game/` | Lo que une las piezas en una partida: `PilotRig`, un participante con su jugador, su dron y su radio; `Mission`, las memorias y el reloj, con `MissionHud` y la salida (`ExtractionZone`); `SignalCut`, el corte de señal al morir; `Sight`, quién ve a quién; los HUD del participante local (`TrickHud`, `AlertHud`, `InventoryHud`), y hasta dónde se puede ir: `PlayZone`, el área de juego, y `PlayerLimits`, que devuelve al jugador si sale de ella o se cae a un pozo. Las zonas son un `AreaRect`. | `player/`, `drone/` |
| `enemies/` | Lo que mata: el francotirador (`sniper_zone.gd`), la cámara de seguridad, los drones enemigos (`enemy_drone.gd`, la base; `bomb_drone.gd`, el perseguidor; `lure_drone.gd`, el dron bebé) y la explosión (`blast.gd`). | `game/` y lo que conoce `game/` |
| `levels/` | `level.gd` (lo común a todos los niveles, también qué pasa al morir y al extraer), `level_catalog.gd` (qué niveles hay, para el selector del menú), el sandbox y los demás niveles, el nivel base para empezar otros (`template/`), las piezas para bocetar (`blocks/`, también la salida y la compuerta), la fábrica procedural de ciudad (`urban/`), los props (también la memoria SD, los escombros y el cuerpo que se revisan con el dron y el blanco para las piedras) y los cielos. Cómo armar un nivel está en [niveles.md](niveles.md). | `game/`, `gui/` |
| `gui/` | Menús, pantalla de arranque, tema visual. El estilo y cómo armar una pantalla nueva están en [interfaz.md](interfaz.md). | autoloads |
| `autoloads/` | Servicios globales: ajustes, audio, controles, gráficos, transición de escenas, herramientas de debug. | — |
| `assets/` | Arte, audio, fuentes, shaders y materiales. Sin lógica. Los sonidos de `audio/enemies/` y `audio/game/` son provisorios. | — |
| `asset_import/` | El script que procesa los modelos `.glb` del dron cuando Godot los importa. | — |
| `localization/` | `translations.csv`, con español e inglés. | — |
| `addons/` | Herramientas del editor; el juego no las usa. Hoy, el panel para armar niveles con las piezas (`level_pieces/`). | Las piezas que pone: `levels/`, `game/` (las zonas) y `enemies/` |
| `tests/` | Pruebas que corren el juego sin ventana y, en `editor/`, las de las herramientas del editor. Godot no importa esta carpeta. | — |
| `docs/` | Este documento y [pendientes.md](pendientes.md). Godot tampoco la importa. | — |

La regla de dependencias es la tabla leída de arriba hacia abajo: `core/` no conoce a nadie, las entidades (`player/`, `drone/`) conocen a `core/`, `game/` conoce a las entidades, `enemies/` conoce a `game/` y los niveles conocen a `game/`. Hacia arriba, nunca: un nivel no nombra a `Player` ni a `Drone`, y `player/` no conoce a `enemies/`. Cuando algo tiene que avisarle a otra cosa que no conoce, lo hace por un grupo o un método con nombre fijo (ver [Convenciones entre piezas](#convenciones-entre-piezas)): la piedra no sabe qué es una cámara, solo llama a `hit_by_stone()`.

## Cómo se arma una partida

El arranque abre `gui/blocks/lobby.tscn`. Crear una sala, unirse y jugar solo desembocan en `levels/loop/run.tscn`. El anfitrión usa `BlockProgress` y crea un `BlockMap` por vez.

```text
BlockRun (Level)
 ├─ Passage (BlockKit)          extremos del pasillo y compuertas
 ├─ BlockMap                    geometría, activadores, memorias y guardianes
 ├─ BlockHud                    objetivo del equipo y ayuda contextual
 └─ BlockPilot por conexión     apariencia, posición y autoridad
     └─ PilotRig                piloto, tabla, dron y radio
```

### Escenas históricas

```
Pantalla de arranque → Menú principal → Selector de niveles → SceneTransition → Nivel
                                                                                  │
Level (levels/level.gd)          cielo, pausa, ayuda de teclas, calentamiento de shaders, muerte y extracción
 ├─ WorldEnvironment, luz, Map…  el mundo, con sus memorias y sus peligros
 ├─ Mission (game/)              si el nivel se juega por las memorias: el reloj y lo que se consiguió
 ├─ MissionHud, SignalCut        los agrega Level: la partida en pantalla y el corte de señal al morir
 └─ PilotRig (game/)             un participante
     ├─ Player                   se mueve con teclado y mouse
     ├─ Drone + FPVCamera        se vuela con joystick o radio
     ├─ AnalogVideo              ensucia la vista del dron según la distancia al jugador
     ├─ RadioController          lee los sticks y se los pasa al dron
     ├─ TrickHud, PlayerLimits   solo el participante local: trucos, zona de juego y pozos
     └─ AlertHud, InventoryHud   también solo del local: avisos, y patineta, dron y piedra
```

- **`Level`** es lo que comparten todos los niveles. Busca al participante local (`local_rig`) y lo usa para la ayuda de teclas y el calentamiento. Si el nivel tiene un nodo `Mission`, la arranca y decide qué pasa al morir y al extraer (ver [Partida, peligros y muerte](#partida-peligros-y-muerte)). Un nivel con reglas propias extiende esta clase.
- **`PilotRig`** decide qué vista está en pantalla (`toggle_view`) y empareja al dron con su piloto. El jugador y el dron se simulan los dos siempre.
- **`Player`** lee su entrada solo por `action_pressed()`, `action_just_pressed()` e `input_axis()`. Con la vista en el dron, o muerto, esas funciones devuelven "nada" y el cuerpo sigue simulándose.

## Reglas al agregar cosas

1. **Nada asume que es único.** Ni `get_first_node_in_group("player")` ni `$Player` en código de juego. Se usa el vínculo de pertenencia: `Drone.pilot`, `WorldBoard.board_owner`, el `by` que llega en una interacción, o `Level.local_rig` para la interfaz local.
2. **Lo que es de la pantalla local se pregunta con `PilotRig.is_local()`.** Cámara, HUD, entrada, sonido de interfaz, mouse.
3. **Capas de física por nombre.** `Layers.TERRAIN`, no `1 << 7`. Una capa nueva se agrega en Project Settings y en `core/layers.gd`.
4. **Todo texto visible es una clave de traducción** en `localization/translations.csv`, en orden alfabético, con español e inglés. Las herramientas del editor (`addons/`) no se traducen: van en español.
5. **Un archivo, una clase, el mismo nombre:** `world_board.gd` es `WorldBoard`. La escena va al lado de su script.
6. **Componentes antes que herencia.** Lo que varias entidades van a compartir (ser interactuable, tener vida) es un nodo hijo con señales, no una clase base.
7. **Los autoloads son servicios, no estado de la partida.** El estado de una partida vive en el nivel y en los participantes.
8. **Valores de movimiento ajustables:** `@export` en `Player` y una fila en `DebugTools.TUNABLES`, así se tocan jugando con `Tab`.
9. **Idioma del código:** español en `player/`, `core/`, `game/`, `enemies/`, `levels/`, `addons/`, `tests/` y `docs/`; inglés en lo heredado del simulador (`drone/`, `gui/`, casi todos los autoloads). No se mezclan dentro de un archivo.
10. **Cada cambio de física o de juego pasa por la batería de `tests/`**, y cada mecánica nueva trae su prueba.

## Interacción

`core/interaction/` tiene dos piezas:

- **`Interactable`**: un `Area3D` que se le agrega a cualquier objeto. Tiene el cartel (`prompt_key`), quién lo puede usar (`filter`) y cuándo (`condition`). Emite `interacted(by)`.
- **`Interactor`**: el sensor del jugador. Elige lo que está de frente y cerca, sin exigir mirar al piso; lo que está pegado entra aunque esté de espaldas; lo que queda detrás de una pared no.

Hoy lo usan el dron (se guarda con `E` si está desarmado, y con `E` se deja en el piso), la patineta caída y la memoria SD. Un objeto nuevo necesita un `Interactable` hijo y conectarse a su señal; no hay que tocar al jugador.

## Movimiento del jugador

Ver [Movimiento y vuelo](movimiento.md) para controles, valores y recorrido de prueba.

- El `PilotRig` local procesa las entradas pendientes antes del paso de física. `Player` actualiza piso, orientación y dirección. `PlayerStateMachine` resuelve el contacto, consume las pulsaciones pendientes en orden y ejecuta el estado activo. El render actualiza el texto de diagnóstico.
- `FootState` comparte los controles a pie y delega el desplazamiento en `Player.walk_step()`. `SkateState` comparte las órdenes de la tabla y `SkateGroundPhysics` resuelve empuje, giro, frenada y derrape sobre la superficie.
- `PlayerMotion` aplica el balanceo, la respuesta de cámara y el sonido de apoyo. El golpe se calcula con la velocidad normal al piso. El ajuste de movimiento de cámara se guarda en `GameSettings`.
- Cambiar al visor descarta saltos pendientes. Al volver, cada tecla direccional retenida se libera por separado. El personaje sigue sujeto a inercia y gravedad durante el vuelo.

## Sticks del dron y calibración

Todo lo que vuela o muestra los sticks los lee con `Controls.get_channel()`: el `RadioController`, el transmisor y el dron del menú de controles, la revisión de la calibración. Devuelve de -1 a 1, positivo arriba (acelerador, pitch) o a la derecha (yaw, roll).

- **Sin calibración** lee las acciones de vuelo con el mapeo del proyecto (Mode 2 de un gamepad).
- **Con calibración** (`CalibrationMenu`) lee el eje del mando directo. Por canal se guarda el eje, el signo y, para yaw, pitch y roll, el centro: dónde descansa el stick suelto. No todos los mandos descansan en 0 (una radio DJI queda en -0.05), y sin el centro el dron gira solo. Alrededor del centro hay una banda muerta de `CENTER_DEADBAND`.
- Godot da 0 justo para un eje hasta que el mando manda su primer valor, y una radio quieta no manda nada hasta que se mueve el stick. Por eso el centro se mide al final de la calibración, y un eje en 0 justo cuenta como en reposo.
- La calibración va en `InputMap.cfg`, en la sección del GUID del mando. El GUID de SDL lleva una suma del nombre, y Windows no siempre le da el mismo nombre al mando (la radio DJI aparece como "DJI HID Interface" o como "HID Interface"), así que los GUID se comparan sin esa parte (`Controls.same_controller()`).

### Vuelo con teclado

En la vista local del dron (`C`), sin mando conectado ni radio seleccionada, `RadioController` también toma el teclado. Mantené `S` para bajar el acelerador, tocá `Enter` para armar, soltá `S` y subí con `W`. Usá `W/S` para el acelerador, `A/D` para girar la nariz, las flechas verticales para pitch y las horizontales para roll. `M` cambia de modo. El acelerador suelto queda al medio. En Acro eso entrega potencia y hace falta dosificarla.

Al dejar la vista del dron las teclas vuelven al jugador y el acelerador queda al medio. Si el dron estaba armado en Acro u Horizon se iría para arriba sin nadie a los mandos, así que `RadioController` lo pasa a Posición y se queda donde estaba. Al volver a su vista sigue en Posición: con `M` se elige otro modo.

## Física del dron

`Drone._integrate_forces()` lee las velocidades, la gravedad y los contactos de GodotPhysics3D a 120 Hz. Con el dron armado, el controlador y el modelo de fuerzas avanzan en diez subpasos por tick. Al final se devuelven las velocidades al motor, que mueve el cuerpo y resuelve los contactos. El cambio de posición al reaparecer queda fuera de la medición del giróscopo.

Cada hélice toma la velocidad del aire en su propio eje, incluyendo la rotación del chasis y el viento global `Drone.wind_velocity` en m/s. El empuje, el arrastre, el par de reacción y la distancia al centro de masa producen el giro. El efecto suelo usa un rayo por hélice por tick. El motor limita la variación de RPM y mezcla dos muestras de sonido cercanas a su régimen.

`ControlProfile.rate_limits()` comparte los límites de las curvas entre el menú y la carga de ajustes. `tests/flight_envelope.gd` comprueba los extremos, el despegue con distintas masas, el viento lateral, el mando en diagonal y el giro real en Acro.

## Modos de vuelo

`FlightController` pasa los sticks al modo elegido (`drone/flight_controller/flight_mode/`) y cada modo devuelve lo que tienen que hacer los motores.

| Modo | Qué piden los sticks |
|---|---|
| Acro | Velocidad de giro. Vuelo manual con ayuda ante un atasco por contacto |
| Horizon | Inclinación, hasta 35° |
| Speed | Velocidad vista desde la nariz: hasta 10 m/s, y ±5 m/s de subida |
| Posición (`FlightModeTrack`) | Lo mismo, más lento: 5 m/s y ±2,5 m/s. Con los sticks sueltos frena y se queda en ese punto |
| Cine (`FlightModeTrack`) | Entrada progresiva, horizonte estabilizado, objetivo de 2,2 m/s y ±1,2 m/s en vertical |

- **Posición** solo decide a qué velocidad ir; volar a esa velocidad lo hace `FlightModeSpeed.fly_at()`. El punto que sostiene se toma cuando el dron ya frenó, no al soltar el stick: si no, se pasaría y volvería. El lugar y la altura se sostienen por separado, y el acelerador tiene una banda del 10 % alrededor del medio, porque el de una radio no vuelve solo. Tiene sus propios controladores de inclinación (`HOLD_ROLL`, `HOLD_PITCH`), con cuatro veces la fuerza de los de Horizon y Speed: con esa no se despega de una pared.
- En **Cine** se suavizan los mandos antes de calcular la velocidad solicitada. Al centrar los sticks, la traslación empieza a frenar de inmediato. En Cine y Posición, la cámara FPV activa sondea el terreno de frente y hacia abajo durante el vuelo para las cintas laterales.
- **Recuperación** (`FlightModeRecover`) entra sola si un modo estabilizado pasa los 55° de inclinación (`MAX_TILT`), casi siempre por un golpe. Lo endereza con toda la fuerza de los motores y le devuelve el control al piloto, que pierde unos centímetros de altura, o un par de metros si se quedó empujando contra la pared. Apoyado en una pared, los motores mismos lo aprietan y no puede girar: por eso, si en medio segundo no se enderezó, los corta un instante para que se suelte. A los 2 s se rinde y lo desarma (dado vuelta en el piso, por ejemplo).
- **Contacto lateral**. En Speed, Posición y Cine, el controlador limita el empuje hacia la pared y permite alejarse o desplazarse en paralelo. En Acro, `Drone.assist_acro_contact` habilita una ayuda durante el contacto con una pared o con el piso al volcar. Si dura al menos 16 ms, se cortan las revoluciones y se da un impulso normal a la superficie para que los motores tengan espacio para nivelar el dron. Se conserva la velocidad paralela y el daño. La ayuda termina al nivelarse o al desarmar. Girar invertido en el aire sigue siendo manual.
- **Órbita**. Si un `SearchSpot` con `assist_orbit` tiene línea de visión y está encuadrado, ofrece su centro a Posición y Cine. Con sólo roll, el modo calcula la velocidad tangente, la corrección radial y el giro de la nariz. Se mantienen la inercia y los choques.

En el menú de la radio se pueden asignar interruptores a `mode_cine`, `mode_position`, `mode_speed` y `mode_horizon`. `mode_angle` selecciona el mismo control de inclinación limitada de Horizon. Funcionan como la llave de modos de una radio, igual que `arm`: el modo dura mientras el interruptor está puesto y con todos apagados el dron queda en Acro. Si hay más de uno puesto manda el de más ayuda (Cine, Posición, Speed, Horizon), sin importar en qué orden se movieron. Para cambiar de modo con un botón está `cycle_flight_modes`. Mientras se sostiene `altitude_hold` en Speed u Horizon, el dron toma como referencia la altura al pulsarlo. Al soltarlo vuelve a leer el acelerador. Acro sigue siendo manual.

`PilotRig.initial_mode` elige el modo inicial por escena. Los cuatro capítulos arrancan en Posición. El sandbox empieza en Acro. Las pistas 6 y 7 eligen Acro y la 8 elige Posición.

## Señal de video y contorno del dron

`PilotRig` mide en cada cuadro la distancia entre el jugador y su dron, y con eso maneja dos cosas:

- **`AnalogVideo`** (`drone/fpv_camera/`): la vista del dron pasa por un video análogo. Con buena señal la imagen es blanda, tiene grano leve y una ráfaga de interferencia cada 4 a 10 s. Desde `clear_range` (100 m) la señal empeora con la distancia y en `lost_range` (300 m) queda casi solo nieve. Solo cambia la imagen: los sticks responden a cualquier distancia. Cubre también el HUD de vuelo, que viaja en la misma señal; los trucos, la partida, los avisos, el inventario, la ayuda de teclas y los menús van en capas de arriba y quedan limpios.
- **`Outline`** (`core/outline.gd`): el contorno que late, el mismo componente de la patineta suelta. El del dron solo está en la vista del jugador, aparece entre `outline_from` (5 m) y `outline_full` (8 m) y no atraviesa paredes. Para marcar otro objeto alcanza con agregarle un nodo `Outline` hijo; si está hecho de muchas piezas chicas, con `silhouette_only`.

Los valores de los dos se tocan en el inspector, en `game/pilot_rig.tscn`.

## Trucos y maniobras

En el parque, `BlockRun` escucha `TrickFeed.trick_added` para sumar puntos al evento compartido. Fuera del parque sigue funcionando la línea informativa. El sistema se divide en tres piezas.

1. **Reconocer.** `SkateTrickDetector` (en el jugador) y `ManeuverDetector` (en el dron) miran qué pasó y lo nombran. El del skate usa los estados y señales de `Player`. El del dron usa solo su movimiento, no los sticks: sirve igual en cualquier modo de vuelo y se le pueden pasar trayectorias armadas a mano (`track()`).
2. **Juntar.** `TrickFeed` (en `core/tricks/`) es la línea de los últimos trucos y no sabe de skate ni de vuelo. Hay una por jugador y una por dron.
3. **Mostrar.** `TrickHud` observa las dos líneas y muestra la del último truco.

### Qué se reconoce

| Skate (`SkateTricks`) | Cómo |
|---|---|
| Kickflip, heelflip, pop shove-it, 360 flip | Espacio en el aire: solo o con W, con D, con A, con S. Cuenta al terminar el giro; aterrizar antes es caída |
| Ollie | Salto limpio que aterriza sin otro truco |
| Big air | Más de 1,5 s en el aire (un salto cargado en plano dura 1,3) |
| 50-50 / boardslide | Riel entrando derecho / cruzado más de `GRIND_BOARDSLIDE_ANGLE_DEG` (30°). Cuenta los segundos |
| Wallride | Más de 0,2 s sobre el muro. Cuenta los segundos |

| Dron (`DroneManeuvers`) | Cómo |
|---|---|
| Front flip, back flip, roll | Pasar cabeza abajo y volver, con las dos mitades sobre el mismo eje |
| Power loop | Un back flip que sube al menos 2,5 m y vuelve a bajar |
| Split-S / Immelmann | Medio roll y media vuelta hacia abajo / media vuelta hacia arriba y medio roll |
| Giro 360 | Una vuelta de yaw sin estar volando en círculo |
| Órbita | Una vuelta cerrada y redonda con la nariz hacia el centro (radio de 1,5 a 40 m) |
| Picada | 10 m o más cayendo con la nariz abajo |

### La línea de trucos

- En pantalla van los nombres unidos por un «+», los repetidos seguidos juntos («Roll x2») y el último destacado. Si el último se sostiene (grind, wallride), lleva sus segundos al lado.
- Se **vacía sola** si pasa `window` sin otro truco (2,5 s en skate, 4 s en el dron). Sostener un grind o un wallride la mantiene abierta.
- Se **vacía de golpe** (`clear()`) al caerse, al chocar el dron (un cambio de velocidad de más de 3 m/s en un tick: los motores no llegan a 1), cuando el dron sale del mundo (guardado o perdido) o al volver al punto de aparición. Bajarse de la tabla o desarmar no la tocan.
- Al vaciarse, en pantalla se desvanece.

Un truco nuevo es una línea en el catálogo, su nombre en `translations.csv` y, si no es de los que ya se detectan, su regla en el detector. Un truco de aire nuevo solo necesita los dos primeros y una tecla en `SkateTricks.pick_flip`.

### Equilibrio en el grind

`GrindBalance` es un péndulo invertido: cuanto más lejos del centro, más rápido se va hacia ese lado, y la inestabilidad crece con cada segundo. A y D empujan; llegar a un extremo tira al jugador hacia ese lado. Caer descentrado sobre el riel arranca desequilibrado.

Los valores (`GRIND_BALANCE_*`) están en el panel de debug, sección **Equilibrio (grind)**. Lo que más cambia la dificultad es `GRIND_BALANCE_GROWTH`. Segundos que aguanta (mediana de 10 intentos, con 0,25 s de reacción para el jugador simulado):

| `GRIND_BALANCE_GROWTH` | Sin tocar nada | Jugador simulado |
|---|---|---|
| 1,0 | 2,8 | 13,4 |
| **1,5** (actual) | 2,6 | 9,4 |
| 2,0 | 2,3 | 6,9 |
| 2,5 | 2,3 | 6,3 |

El riel largo del sandbox (60 m) dura unos 6 s a velocidad de crucero.

## Partida, peligros y muerte

Cómo armar un nivel con memorias y peligros, con los valores de cada uno, está en [niveles.md](niveles.md#un-nivel-con-memorias). Acá va cómo está hecho.

### La partida

Un nivel con un nodo `Mission` (`game/mission.gd`) se juega por las memorias SD; sin él se recorre libre, como el sandbox. Las reglas:

- Hay que conseguir todas las memorias y extraerlas antes de que se acabe `time_limit` (240 s por defecto). Se extrae quedándose `seconds` (3 s) dentro de una `ExtractionZone` con al menos una memoria encima; salir de la zona corta la cuenta.
- Extraer con algunas las pone a salvo y empieza otra salida, con el reloj entero, por las que faltan. Con todas afuera, el nivel está completo.
- Morir, también porque se acabó el tiempo, pierde todas, hasta las que estaban a salvo. Volver al menú también las olvida.

Cómo está hecho:

- `Level` la arranca con el jugador local (`begin`). `Mission` cuenta lo que está en el grupo `sd_card_source` y a cada memoria le pone de id su ruta desde el nivel (`card_id`). Así sabe cuáles ya están a salvo en la salida siguiente: esas no aparecen, y el lugar que escondía una queda revisado.
- Lo que está a salvo vive en una variable estática de `Mission`, por escena: sobrevive a volver a cargar el nivel, pero no a cerrar el juego.
- El reloj no corre durante la pantalla de carga ni en pausa. `MissionHud` lo muestra arriba al centro, en las dos vistas, con una tarjetita por memoria y cuánto va la extracción.
- `Level` hace lo que se ve. Después de una extracción parcial muestra un aviso y vuelve a cargar el nivel. Con todas afuera permite volver al menú o pasar al capítulo siguiente según `LevelCatalog.CHAPTERS`. Al final de la campaña, o fuera de ella, ofrece repetir. Desde que extrae, el jugador es invulnerable.
- Las memorias sueltas (`SdCard`) las agarra el jugador con `E`, nunca el dron. Las escondidas aparecen al revisar un `SearchSpot` (escombros o un cuerpo) orbitándolo con el dron armado. `OrbitScan` (`core/`) suma el ángulo que el dron recorre alrededor del centro con la nariz hacia adentro, así que quedarse quieto o ir y volver no carga. Uno vacío se corta al cuarto de vuelta: equivocarse cuesta segundos, no la órbita entera.

### Cómo se muere

- `Player.kill(cause)` lo deja `dead` y emite `killed(cause)`. Las causas hoy son `sniper`, `blast` y `time`. No hace nada si ya estaba muerto o si es invulnerable: `invulnerable` lo pone `Level` al extraer, y `debug_invulnerable`, la casilla **Invulnerable** del panel de debug.
- Muerto no lee la entrada ni cambia de vista, y los enemigos dejan de verlo. El cuerpo sigue en el mundo.
- La muerte no se muestra: `Level` vuelve a la vista del jugador y `SignalCut` corta la imagen a nieve, como una señal de video que se pierde, durante `DEATH_SECONDS` (1,8 s). Con partida se vuelve a cargar el nivel; sin partida, el jugador reaparece en su punto de aparición.
- Caerse a un pozo o quedarse afuera de la zona de juego no es morir: `PlayerLimits` lo devuelve al punto de aparición, haya partida o no.

### Daño y recuperación del dron

`Drone.health` va de 1 a 0. El dron guarda las velocidades de los últimos cuatro ticks para medir el golpe antes del frenado por contacto. Sólo cuenta cuánto se acercaba al obstáculo en la dirección de la normal, descontando el movimiento del otro cuerpo. Los roces y aterrizajes hasta `safe_speed` (3 m/s) son inocuos. Por encima de ese umbral la pérdida aumenta hasta `max_impact_damage` (40 % a partir de 17 m/s). Los contactos de los protectores y el chasis dentro de 0,24 s cuentan como un solo golpe.

Después de `repair_delay` (3 s) sin nuevos golpes, recupera 1 / `repair_seconds` de la barra por segundo (10 % por defecto). Guardarlo conserva la avería y el tiempo de espera. Mientras está guardado, `PilotRig` mantiene la reparación en marcha con `tick_repairs`. La barra del inventario se oculta al recuperar el 100 %.

`Drone.break_down()` saca al dron del mundo como cuando se guarda (`stowed`), lo desarma y arranca `recharge`, un `Cooldown` de `recharge_seconds` (12 s). Al terminar, vuelve a las manos de su piloto (`Player.receive_drone`). El dron vuelve con la vida completa. Estas situaciones activan la recarga.

- Cuando los choques acumulados agotan la vida.
- Si lo alcanza un tiro o una explosión (`take_hit`), salvo en medio de un flip o un roll. `ManeuverDetector.is_evading()` da verdadero mientras el dron, ya inclinado más de unos 66°, gira a 150°/s o más, y hasta 0,25 s después.
- Si toca un dron enemigo: lo hace explotar, y la explosión lo alcanza.
- Cayendo 100 m por debajo del punto de aparición de su piloto (`PilotRig.DRONE_LOST_DEPTH`).
- Con Retroceso, que lo da por perdido. Para tenerlo de vuelta sin esperar hay que ir a buscarlo y agarrarlo con `E`.

La recarga la hace correr el `PilotRig` dueño (`tick_recharge`), porque el dron fuera del mundo está detenido. Si se lo estaba mirando por su cámara, la pantalla vuelve al jugador. `InventoryHud` muestra lo que falta.

### Enemigos

Están en `enemies/` y buscan entre **todos** los jugadores vivos y los drones que están en el mundo (`Sight.players()` y `Sight.drones()`), nunca "el jugador". Los tiros y las explosiones siguen siendo letales para el jugador.

- **`SniperZone`**: un `AreaRect` con un nodo hijo `Nest`, el nido. Al que está adentro y a la vista del nido lo apunta, y a los `aim_seconds` dispara y no falla. Sin jugadores a la vista le apunta a un dron en el aire.
- **`SecurityCamera`**: barre de lado a lado con un cono de visión. Si ve a un jugador `notice_seconds`, crea un `BombDrone` en su nodo hijo `DroneSpawn` y lo manda a perseguirlo. Una piedra la deja ciega.
- **`EnemyDrone`**: la base de los drones enemigos: el cuerpo, la mecha y la explosión. No se los derriba: se los hace explotar lejos, con una piedra, con otra explosión o tocándolos con el dron.
- **`BombDrone`**: vigila quieto y persigue al que ve. No usa mapa de navegación: mientras no lo ve, sigue las huellas que fue dejando el jugador, y sube si una pared lo frena. Si pasa `lose_seconds` sin verlo, se queda vigilando donde está.
- **`LureDrone`**: tirado en el piso, repite el llanto de un bebé y explota si un jugador se le acerca.
- **`Blast`**: la explosión. Alcanza a lo que está en el grupo `blast_target`, dentro de su radio y sin una pared de por medio.

Quién ve a quién lo resuelve `Sight` (`game/sight.gd`). Lo que se puede ver dice qué partes suyas asoman (`get_sight_points()`: el pecho y la cabeza del jugador, el centro de un dron) y alcanza con que una quede a la vista. Solo tapa la capa `TERRAIN`. La capa `ENEMY` (9) es la de los drones y las cámaras enemigos: la chocan el dron del jugador y las piedras, y no tapa la vista.

Cada enemigo que tiene a un jugador en la mira lo avisa en cada tick con `player.threats.report(self, clave, nivel)` (`player/threats.gd`); el que deja de avisar se olvida a los 0,1 s. `AlertHud` muestra la amenaza más avanzada con un cartel y un aro que se cierra sobre el centro de la vista. También muestra cuánto va la órbita del dron y sus avisos cortos (`Drone.notice`: «Dron perdido», «Esquivado»).

### Convenciones entre piezas

Lo que no se conoce se habla por grupos y métodos con nombre fijo:

| Grupo o método | Lo tienen | Lo usa |
|---|---|---|
| Grupo `blast_target`, con `on_blast(blast)` y `get_sight_points()` | `Player` (muere), `Drone` (se rompe, salvo en un flip), `EnemyDrone` (explota a los 0,12 s) | `Blast` |
| `hit_by_stone()` | `EnemyDrone` (explota), `SecurityCamera` (queda ciega), `StoneSwitch` (se acciona) | `Stone`, solo en el primer golpe |
| `get_sight_points() -> Array[Vector3]` | `Player`, `Drone`, `EnemyDrone` | `Sight`: los enemigos para ver, las explosiones para alcanzar |
| Grupo `sd_card_source`, con la propiedad `card_id` | `SdCard`, y `SearchSpot` si tiene `has_card` | `Mission`, para contarlas |
| `activate()` | `Gate` | `StoneSwitch`, sobre todo lo que tenga en `opens` |
| `piece_bounds() -> AABB` | Lo que viene con su tamaño: la memoria, los escombros y el cuerpo, el blanco, la cámara, los drones enemigos | El panel de piezas, para apoyarlo y mostrar su silueta |
| Grupos `player` y `drone` | `Player`, `Drone` | `Sight.players()`, `Sight.drones()` |

Una pieza nueva que reacciona a las piedras o a las explosiones solo necesita el método (y el grupo); no hay que tocar a la piedra ni a `Blast`.

### Qué es de cada participante

- **De cada jugador:** si está muerto o es invulnerable, sus amenazas (`threats`) y la recarga de sus piedras (`stones`).
- **De cada dron:** su recarga (`recharge`) y lo que está revisando (`scan`). La recarga la hace correr el `PilotRig` local; en uno remoto no corre.
- **Solo del participante local:** `TrickHud`, `PlayerLimits`, `AlertHud` e `InventoryHud`, en el `PilotRig`, y `MissionHud` y `SignalCut`, en el nivel. Los bordes de las zonas y la radio del francotirador se muestran para el jugador con autoridad en esta máquina.
- **Campaña histórica.** `Mission` sigue al jugador local y guarda las memorias extraídas. El circuito usa `BlockProgress` para compartir el avance del bloque.

## Multijugador

### Conexión y pilotos

`BlockNet` mantiene la conexión ENet a través del cambio de escena. Hay un anfitrión y hasta tres invitados por IP en el puerto UDP 27147. En solitario se usa el par sin conexión de Godot. El estado del circuito vive en el nivel.

Cada invitado se presenta una vez cargado el nivel. El anfitrión le asigna una plaza libre y envía las apariencias y el progreso actual. Si una presentación llega durante la carga del anfitrión, queda en espera. Los mensajes de juego se envían a los participantes ya admitidos. Al desconectarse un invitado se libera su plaza. Al cerrar el anfitrión se vuelve a la pantalla inicial.

`BlockPilot` instancia un `PilotRig` con la autoridad de su dueño. Cada piloto simula su propio cuerpo, skate, dron e inventario. Envía la pose a 20 Hz por un canal ordenado sin reintentos. El anfitrión agrega el identificador del emisor y la retransmite. En las otras máquinas se interpolan posición, altura, giro de la cabeza, tabla y dron. El jugador remoto tiene la simulación desactivada y el dron está congelado. La cámara remota omite las texturas del ojo de pez.

`Creature` compone piezas de 24 × 24 de Kenney. La sala intercambia índices de forma, color y rostro. La cámara de cada máquina calcula el lado visible y si se ve la cara. El cuerpo propio está en la capa 2 para que salga en FPV y quede fuera de la vista en primera persona.

### Objetivos y confianza

El anfitrión resuelve activadores, puntos, tiempo, estado de las SD, guardianes y salida a partir de las posiciones y acciones. Los cambios viajan por un canal fiable. Las memorias se identifican por índice y cuentan una vez aunque las pidan a la vez. El anfitrión comprueba alcance y línea de visión antes de aceptar una recogida o impacto. El número de bloque descarta pedidos atrasados. El número de intento evita sumar un truco del evento anterior.

Esta versión está pensada para un grupo de confianza. Los clientes informan sus poses, trucos e impactos. Las trayectorias de las piedras y las tablas sueltas se simulan localmente. El resultado sobre los guardianes y la pose de la tabla montada se comparten. No hay migración del anfitrión ni descubrimiento de salas.

### Ciclo de vida de los bloques

Las piezas de la sala se generan en `BlockMap.build()`. Para sumar un objetivo, agregá su tipo, nombre y condición de victoria en `BlockProgress`, el recorrido en `BlockMap`, su detección en `BlockRun` y la consigna en `BlockHud` y `translations.csv`. Las reglas de tiempo y puntaje están en `game/blocks/block_progress.gd`.

La entrada está en Z = 0 y la salida en Z = −48. Los dos extremos del pasillo tienen las mismas medidas. Cuando todos entran, la puerta trasera se cierra. Durante los últimos instantes de los 1,25 segundos de espera, `BlockHud` funde la imagen para cubrir el cambio de iluminación. El juego libera la sala anterior y desplaza los pilotos y sus poses remotas 58 metros en Z conservando el impulso, la cámara y el estado de la tabla. Los drones dentro del pasillo cruzan con el jugador. Los que quedaron en la sala vuelven a la zona de lanzamiento. Los guardados o recargándose mantienen su estado.

Los [cubos del editor](niveles.md#crear-un-cubo) usan `CubeLayout`. Al comenzar la partida se forma la lista ordenada de escenas habilitadas. Se instancia el interior elegido dentro de `BlockMap`. Las SD se numeran por orden en el árbol y se sincronizan con la misma máscara que en la piscina. Después de juntarlas, cualquier piloto puede activar la meta. Al ejecutar una escena de cubo con F6 se repite sólo ese cubo y se dibujan las notas `CubeNote`.

Las pruebas `tests/coop.gd` y `tests/coop_network.gd` cubren una vuelta individual y una sesión de dos procesos, respectivamente. Ver [cómo ejecutarlas](../tests/README.md).

## Cómo entra cada sistema planeado

### Vida y stamina
Dos componentes en `core/stats/`: `Health` y `Stamina`, nodos hijos con `changed` y `depleted`. El jugador los lleva; los estados consultan `stamina.try_spend()` para correr, empujar o saltar; el HUD escucha las señales. El dron puede usar el mismo componente como "batería". Los peligros de hoy no lo necesitan: un tiro o una explosión matan de una vez (ver [Cómo se muere](#cómo-se-muere)). En red, la vida la decide el anfitrión.

### Inventario
Hoy `InventoryHud` (`game/`) muestra la patineta, el dron y la piedra, cada uno a mano, en uso o con lo que le falta para volver. `PilotRig` le pasa el estado en cada cuadro, y cada espera es un `Cooldown` (`core/`).

Lo que sigue es `core/inventory/` con `ItemData` (un recurso: id, nombre, ícono, si se apila) e `Inventory` (un nodo en el jugador, con slots y señales). Lo que hoy son variables sueltas pasa a ser slots:

- `Player.carried_drone` → slot del dron.
- `Player.has_board_equipped` → slot de la patineta.
- `Player.stones` → slot de la piedra.
- Insumos (batería, ruedas) → ítems apilables. Una batería recarga el componente de batería del dron; las ruedas modifican los valores de rodadura que ya son ajustables.

Los objetos del mundo para juntar son un `Interactable` más un `ItemData`.

### Aros en secuencia para el dron
Un prop `levels/props/drone_gate/` (un `Area3D` que detecta la capa `drone`) y un nodo `Course` que conoce el orden de los aros, lleva el progreso **por piloto** y el cronómetro, y emite `finished`. El HUD de vuelo muestra el aro siguiente y el tiempo. Como el progreso es por piloto, sirve igual para carreras entre varios.

### Parkour en skate
Es diseño de niveles con los bloques de `levels/blocks/` más el mismo `Course`, con disparadores que detectan la capa `player` en vez de `drone`. El punto de reaparición ya es por jugador (`Player.respawn_transform`), así que un checkpoint solo tiene que actualizarlo.

## Decisiones abiertas

Cosas que encontré en la revisión y que conviene decidir antes de seguir construyendo encima:

- **Teclas repetidas.** `Enter` arma el dron y también es "aceptar" en los menús; hoy se esquiva esperando a que se suelte la tecla al salir de la pausa.
- **Tamaño de `player.gd`.** El HUD, la pose de la tabla y el sonido de rodadura todavía podrían separarse del controlador.
- **`skateboard.tscn` pesa 104 KB** porque tiene la malla adentro; conviene exportarla a un recurso aparte.
