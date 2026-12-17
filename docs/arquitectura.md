# Arquitectura del proyecto

Cómo está organizado el juego, qué reglas seguimos al agregar cosas y cómo entra cada sistema que tenemos planeado, en especial el multijugador.

El proyecto es la fusión de dos juegos: uno de skate en primera persona y un simulador de dron FPV. Corre en Godot 4.7 con GodotPhysics3D a 120 ticks por segundo (Jolt rompe el wallride; el porqué está en [tests/README.md](../tests/README.md)).

Qué es el juego, qué se siente y qué evitamos está en [identidad.md](identidad.md).

## Mapa de carpetas

| Carpeta | Qué tiene | Depende de |
|---|---|---|
| `core/` | Piezas transversales que no saben de skate ni de vuelo: capas de física (`layers.gd`), qué se patina de cada superficie (`surface.gd`), qué terreno se pisa (`ground.gd`), interacción (`interaction/`), la cadena de puntos (`tricks/`) y el contorno para encontrar objetos (`outline.gd`). Acá irán vida, stamina e inventario. | nada |
| `player/` | El jugador: `player.gd`, la física del skate (`skate_ground_physics.gd`), la máquina de estados (`state_machine/`), los trucos (`tricks/`), el equilibrio del grind (`grind_balance.gd`), lo que le hace cada terreno (`ground_effects.gd`) y la patineta (`skateboard/`). | `core/` |
| `drone/` | El dron: física y `drone.gd`, controlador de vuelo, cámara FPV y su señal de video (`fpv_camera/`), radio, las maniobras que reconoce (`maneuvers/`) y su HUD de vuelo (`hud/`). | `core/`, `player/` (solo para saber quién es su piloto) |
| `game/` | Lo que une las piezas en una partida. Hoy, `PilotRig`: un participante con su jugador, su dron y su radio, `TrickHud`, los puntos en pantalla, y hasta dónde se puede ir: `PlayZone`, el área de juego, y `PlayerLimits`, que devuelve al jugador si sale de ella o se cae a un pozo. | `player/`, `drone/` |
| `levels/` | `level.gd` (lo común a todos los niveles), `level_catalog.gd` (qué niveles hay, para el selector del menú), el sandbox y los demás niveles, el nivel base para empezar otros (`template/`), las piezas para bocetar (`blocks/`), los props y los cielos. Cómo armar un nivel está en [niveles.md](niveles.md). | `game/`, `gui/` |
| `gui/` | Menús, pantalla de arranque, tema visual. El estilo y cómo armar una pantalla nueva están en [interfaz.md](interfaz.md). | autoloads |
| `autoloads/` | Servicios globales: ajustes, audio, controles, gráficos, transición de escenas, herramientas de debug. | — |
| `assets/` | Arte, audio, fuentes, shaders y materiales. Sin lógica. | — |
| `asset_import/` | El script que procesa los modelos `.glb` del dron cuando Godot los importa. | — |
| `localization/` | `translations.csv`, con español e inglés. | — |
| `addons/` | Herramientas del editor; el juego no las usa. Hoy, el panel para armar niveles con las piezas (`level_pieces/`). | `levels/blocks/` |
| `tests/` | Pruebas que corren el juego sin ventana y, en `editor/`, las de las herramientas del editor. Godot no importa esta carpeta. | — |
| `docs/` | Este documento y [pendientes.md](pendientes.md). Godot tampoco la importa. | — |

La regla de dependencias es la tabla leída de arriba hacia abajo: `core/` no conoce a nadie, las entidades conocen a `core/`, `game/` conoce a las entidades y los niveles conocen a `game/`. Un nivel nunca nombra a `Player` ni a `Drone`.

## Cómo se arma una partida

```
Pantalla de arranque → Menú principal → Selector de niveles → SceneTransition → Nivel
                                                                                  │
Level (levels/level.gd)          cielo, pausa, ayuda de teclas, calentamiento de shaders
 ├─ WorldEnvironment, luz, Map…  el mundo
 └─ PilotRig (game/)             un participante
     ├─ Player                   se mueve con teclado y mouse
     ├─ Drone + FPVCamera        se vuela con joystick o radio
     ├─ AnalogVideo              ensucia la vista del dron según la distancia al jugador
     ├─ RadioController          lee los sticks y se los pasa al dron
     └─ TrickHud, PlayerLimits   solo el participante local: puntos, zona de juego y pozos
```

- **`Level`** es lo que comparten todos los niveles. Busca al participante local (`local_rig`) y lo usa para la ayuda de teclas y el calentamiento. Un nivel con reglas propias extiende esta clase.
- **`PilotRig`** decide qué vista está en pantalla (`toggle_view`) y empareja al dron con su piloto. El jugador y el dron se simulan los dos siempre.
- **`Player`** lee su entrada solo por `action_pressed()`, `action_just_pressed()` e `input_axis()`. Con la vista en el dron esas funciones devuelven "nada" y el cuerpo sigue simulándose.

## Reglas al agregar cosas

1. **Nada asume que es único.** Ni `get_first_node_in_group("player")` ni `$Player` en código de juego. Se usa el vínculo de pertenencia: `Drone.pilot`, `WorldBoard.board_owner`, el `by` que llega en una interacción, o `Level.local_rig` para la interfaz local.
2. **Lo que es de la pantalla local se pregunta con `PilotRig.is_local()`.** Cámara, HUD, entrada, sonido de interfaz, mouse.
3. **Capas de física por nombre.** `Layers.TERRAIN`, no `1 << 7`. Una capa nueva se agrega en Project Settings y en `core/layers.gd`.
4. **Todo texto visible es una clave de traducción** en `localization/translations.csv`, en orden alfabético, con español e inglés. Las herramientas del editor (`addons/`) no se traducen: van en español.
5. **Un archivo, una clase, el mismo nombre:** `world_board.gd` es `WorldBoard`. La escena va al lado de su script.
6. **Componentes antes que herencia.** Lo que varias entidades van a compartir (ser interactuable, tener vida) es un nodo hijo con señales, no una clase base.
7. **Los autoloads son servicios, no estado de la partida.** El estado de una partida vive en el nivel y en los participantes.
8. **Valores de movimiento ajustables:** `@export` en `Player` y una fila en `DebugTools.TUNABLES`, así se tocan jugando con `Tab`.
9. **Idioma del código:** español en `player/`, `core/`, `game/`, `levels/`, `addons/`, `tests/` y `docs/`; inglés en lo heredado del simulador (`drone/`, `gui/`, casi todos los autoloads). No se mezclan dentro de un archivo.
10. **Cada cambio de física o de juego pasa por la batería de `tests/`**, y cada mecánica nueva trae su prueba.

## Interacción

`core/interaction/` tiene dos piezas:

- **`Interactable`**: un `Area3D` que se le agrega a cualquier objeto. Tiene el cartel (`prompt_key`), quién lo puede usar (`filter`) y cuándo (`condition`). Emite `interacted(by)`.
- **`Interactor`**: el sensor del jugador. Elige lo que está de frente y cerca, sin exigir mirar al piso; lo que está pegado entra aunque esté de espaldas; lo que queda detrás de una pared no.

Hoy lo usan el dron (se guarda con `E` si está desarmado, y con `E` se deja en el piso) y la patineta caída. Un objeto nuevo necesita un `Interactable` hijo y conectarse a su señal; no hay que tocar al jugador.

## Sticks del dron y calibración

Todo lo que vuela o muestra los sticks los lee con `Controls.get_channel()`: el `RadioController`, el transmisor y el dron del menú de controles, la revisión de la calibración. Devuelve de -1 a 1, positivo arriba (acelerador, pitch) o a la derecha (yaw, roll).

- **Sin calibración** lee las acciones de vuelo con el mapeo del proyecto (Mode 2 de un gamepad).
- **Con calibración** (`CalibrationMenu`) lee el eje del mando directo. Por canal se guarda el eje, el signo y, para yaw, pitch y roll, el centro: dónde descansa el stick suelto. No todos los mandos descansan en 0 (una radio DJI queda en -0.05), y sin el centro el dron gira solo. Alrededor del centro hay una banda muerta de `CENTER_DEADBAND`.
- Godot da 0 justo para un eje hasta que el mando manda su primer valor, y una radio quieta no manda nada hasta que se mueve el stick. Por eso el centro se mide al final de la calibración, y un eje en 0 justo cuenta como en reposo.
- La calibración va en `InputMap.cfg`, en la sección del GUID del mando. El GUID de SDL lleva una suma del nombre, y Windows no siempre le da el mismo nombre al mando (la radio DJI aparece como "DJI HID Interface" o como "HID Interface"), así que los GUID se comparan sin esa parte (`Controls.same_controller()`).

## Señal de video y contorno del dron

`PilotRig` mide en cada cuadro la distancia entre el jugador y su dron, y con eso maneja dos cosas:

- **`AnalogVideo`** (`drone/fpv_camera/`): la vista del dron pasa por un video análogo. Con buena señal la imagen es blanda, tiene grano leve y una ráfaga de interferencia cada 4 a 10 s. Desde `clear_range` (100 m) la señal empeora con la distancia y en `lost_range` (300 m) queda casi solo nieve. Solo cambia la imagen: los sticks responden a cualquier distancia. Cubre también el HUD de vuelo, que viaja en la misma señal; los trucos, la ayuda de teclas y los menús van en capas de arriba y quedan limpios.
- **`Outline`** (`core/outline.gd`): el contorno que late, el mismo componente de la patineta suelta. El del dron solo está en la vista del jugador, aparece entre `outline_from` (5 m) y `outline_full` (8 m) y no atraviesa paredes. Para marcar otro objeto alcanza con agregarle un nodo `Outline` hijo; si está hecho de muchas piezas chicas, con `silhouette_only`.

Los valores de los dos se tocan en el inspector, en `game/pilot_rig.tscn`.

## Trucos, maniobras y puntos

Tres piezas separadas, para poder tocar una sin las otras:

1. **Reconocer.** `SkateTrickDetector` (en el jugador) y `ManeuverDetector` (en el dron) miran qué pasó y lo nombran. El del skate usa los estados y señales de `Player`. El del dron usa solo su movimiento, no los sticks: sirve igual en cualquier modo de vuelo y se le pueden pasar trayectorias armadas a mano (`track()`).
2. **Puntuar y encadenar.** `TrickChain` (en `core/tricks/`) no sabe de skate ni de vuelo. Hay una por jugador y una por dron.
3. **Mostrar.** `TrickHud` observa las dos cadenas y muestra la del último evento. El total es la suma.

### Qué se reconoce

| Skate (`SkateTricks`) | Cómo |
|---|---|
| Kickflip, heelflip, pop shove-it, 360 flip | Espacio en el aire: solo o con W, con D, con A, con S. Cuenta al terminar el giro; aterrizar antes es caída |
| Ollie | Salto limpio que aterriza sin otro truco |
| Big air | Más de 1,5 s en el aire (un salto cargado en plano dura 1,3) |
| 50-50 / boardslide | Riel entrando derecho / cruzado más de `GRIND_BOARDSLIDE_ANGLE_DEG` (30°). Suma por segundo |
| Wallride | Más de 0,2 s sobre el muro. Suma por segundo |

| Dron (`DroneManeuvers`) | Cómo |
|---|---|
| Front flip, back flip, roll | Pasar cabeza abajo y volver, con las dos mitades sobre el mismo eje |
| Power loop | Un back flip que sube al menos 2,5 m y vuelve a bajar |
| Split-S / Immelmann | Medio roll y media vuelta hacia abajo / media vuelta hacia arriba y medio roll |
| Giro 360 | Una vuelta de yaw sin estar volando en círculo |
| Órbita | Una vuelta cerrada y redonda con la nariz hacia el centro (radio de 1,5 a 40 m) |
| Picada | 10 m o más cayendo con la nariz abajo |

### Cómo puntúa la cadena

- Vale la **suma de los puntos por la cantidad de trucos**. Los puntos de cada uno están en los catálogos.
- Repetir un truco en la misma cadena rinde 100 %, 75 %, 50 %, 25 % y 10 % (`TrickChain.REPEAT_FACTORS`).
- Se **cobra** si pasa `window` sin otro truco (2 s en skate, 4 s en el dron), al bajarse de la tabla o al desarmar. En el aire, en un riel o a mitad de una maniobra el tiempo no corre.
- Se **pierde** al caerse o al chocar el dron (un cambio de velocidad de más de 3 m/s en un tick: los motores no llegan a 1).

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

## Multijugador

Es el objetivo más importante a futuro, así que la estructura ya está pensada para eso. Lo que sigue es qué opciones hay, cuál recomiendo y qué falta.

### Opciones de conexión

| Opción | Cómo se juega | A favor | En contra |
|---|---|---|---|
| **Anfitrión + invitados por IP** (ENet, lo que trae Godot) | Uno crea la partida, los demás se conectan a su IP | Gratis, sin servicios externos, lo más rápido de tener andando | Fuera de la red local hay que abrir un puerto o usar una VPN |
| **Anfitrión + invitados por Steam** (GodotSteam) | Invitación desde la lista de amigos | Sin abrir puertos, salas e invitaciones resueltas | Requiere publicar en Steam y que todos lo tengan |
| **Servidor dedicado** | Todos se conectan a un servidor nuestro | El servidor manda: sirve para rankings confiables y partidas públicas | Cuesta plata y mantenimiento; hay que reescribir el movimiento con predicción |
| **Servicio en la nube solo para lo asincrónico** (por ejemplo Firebase) | No hay partida compartida en vivo | Tablas de tiempos, fantasmas de recorridos, salas | No sirve para ver a otro jugador moverse en tiempo real |

**Recomendación:** empezar con anfitrión + invitados por ENet. Es lo mismo que después se enchufa a Steam cambiando solo la capa de conexión, y alcanza para probar todo el juego en red local.

### Quién manda sobre qué

- **Cada jugador simula a su propio personaje y a su propio dron**, y les cuenta a los demás dónde están. La física del skate y la del dron son finas y sensibles al retraso: si las resolviera el anfitrión, todos los invitados sentirían el control con demora.
- **El anfitrión manda sobre el mundo compartido:** enemigos, objetos para juntar, aros de una carrera, vida.

El costo de este reparto es que un jugador podría hacer trampa con su propia posición. Para jugar entre amigos no importa. Si algún día hay rankings públicos, se validan los tiempos en el anfitrión o se pasa a servidor dedicado.

### Qué ya está preparado

- Un participante es un `PilotRig`, y `is_local()` sale de la autoridad de red del nodo. Sin red siempre es el local.
- Un participante remoto no tiene cámara, HUD, entrada ni radio, y su cuerpo se dibuja para los demás.
- El nivel no conoce a `Player` ni a `Drone`.
- Dron y patineta tienen dueño; nada barre "todas las tablas del nivel".
- `DebugTools` toma solo al jugador local.
- Toda interacción pasa por `Interactable.interact(by)`: es un solo punto para convertir en mensaje de red.

`tests/participants.gd` pone dos participantes en el mismo nivel, uno con autoridad ajena, y verifica todo lo anterior.

### Qué falta, en orden

1. **Conexión y sala.** Un autoload `Net` (crear partida, unirse, lista de conectados) y su pantalla en el menú.
2. **Aparición de participantes.** Un `MultiplayerSpawner` en el nivel que cree un `PilotRig` por conexión en un punto de aparición, con la autoridad de esa conexión. El rig puesto a mano en el sandbox pasa a crearse igual.
3. **Sincronización.** Un `MultiplayerSynchronizer` en el rig. Del jugador: posición, hacia dónde mira, estado, si va en skate, si está agachado, pose de la tabla. Del dron: posición, rotación, armado, guardado, revoluciones de los motores (para el sonido y las hélices).
4. **Cuerpos remotos sin simular.** El jugador remoto no corre su máquina de estados y el dron remoto queda congelado: los dos se mueven interpolando lo que llega.
5. **Mundo del anfitrión.** Soltar y levantar la patineta, guardar y dejar el dron, y todo lo nuevo (enemigos, objetos, aros) se piden al anfitrión.
6. **Lo que hoy es global y en red no puede serlo:**
   - La pausa detiene todo el árbol: en red solo abre el menú.
   - `Engine.time_scale` del panel de debug: solo sin red.
   - El cielo aleatorio: lo elige el anfitrión.
   - Los ajustes del dron (`QuadSettings`) son de cada máquina y se aplican solo al dron propio.

## Cómo entra cada sistema planeado

### Vida y stamina
Dos componentes en `core/stats/`: `Health` y `Stamina`, nodos hijos con `changed` y `depleted`. El jugador los lleva; los estados consultan `stamina.try_spend()` para correr, empujar o saltar; el HUD escucha las señales. Los enemigos y el dron (como "batería") reutilizan los mismos componentes. En red, la vida la decide el anfitrión.

### Inventario
`core/inventory/` con `ItemData` (un recurso: id, nombre, ícono, si se apila) e `Inventory` (un nodo en el jugador, con slots y señales). Lo que hoy son variables sueltas pasa a ser slots:

- `Player.carried_drone` → slot del dron.
- `Player.has_board_equipped` → slot de la patineta.
- Insumos (batería, ruedas) → ítems apilables. Una batería recarga el componente de batería del dron; las ruedas modifican los valores de rodadura que ya son ajustables.

Los objetos del mundo para juntar son un `Interactable` más un `ItemData`.

### Aros en secuencia para el dron
Un prop `levels/props/drone_gate/` (un `Area3D` que detecta la capa `drone`) y un nodo `Course` que conoce el orden de los aros, lleva el progreso **por piloto** y el cronómetro, y emite `finished`. El HUD de vuelo muestra el aro siguiente y el tiempo. Como el progreso es por piloto, sirve igual para carreras entre varios.

### Parkour en skate
Es diseño de niveles con los bloques de `levels/blocks/` más el mismo `Course`, con disparadores que detectan la capa `player` en vez de `drone`. El punto de reaparición ya es por jugador (`Player.respawn_transform`), así que un checkpoint solo tiene que actualizarlo.

### Enemigos
Carpeta `enemies/`, una capa de física nueva y el componente `Health`. Buscan objetivos entre **todos** los jugadores y drones del nivel, no "el jugador". Los crea el nivel y, en red, los simula el anfitrión.

## Decisiones abiertas

Cosas que encontré en la revisión y que conviene decidir antes de seguir construyendo encima:

- **Modos de vuelo por interruptor.** `mode_horizon`, `mode_angle`, `mode_speed`, `mode_position` y `altitude_hold` se pueden asignar en Controles pero no hacen nada. O se implementan o se sacan de la pantalla.
- **Sonido de aterrizaje.** `SkatingJumpEnd` está cargado en el jugador y nunca suena.
- **Teclas repetidas.** `Enter` arma el dron y también es "aceptar" en los menús; hoy se esquiva esperando a que se suelte la tecla al salir de la pausa.
- **`player.gd` tiene unas 1200 líneas.** Candidatos a salir a su propio archivo: el HUD, la pose visual de la tabla y el sonido.
- **`skateboard.tscn` pesa 104 KB** porque tiene la malla adentro; conviene exportarla a un recurso aparte.
