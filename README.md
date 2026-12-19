# Proyecto SD

Plataformas en primera persona con skate y dron FPV. De uno a cuatro pilotos se reparten las tareas para abrir la salida de cada bloque. Todos tienen su propia tabla y su propio dron. Al salir del cuarto bloque empieza otra vuelta.

![Cuatro pilotos en la piscina, frente a la placa de skate y el aro del dron](docs/capturas/bloques_coop.png)

## Cómo entrar

Abrí `project.godot` con **Godot 4.7** y ejecutá el proyecto con **F5**. Las piezas y texturas necesarias de Kenney están en el repositorio. La primera importación puede tardar.

Elegí la forma, el color y el rostro de tu criatura. **Girar** muestra las cuatro vistas. La selección se guarda en `user://config/creature.cfg`.

- **Crear sala** inicia la partida de inmediato. Con **Esc** el anfitrión puede consultar su IP local. Si aparece más de una, usá la de la red compartida.
- **Unirse por IP** conecta con el anfitrión. Usen la misma versión del juego y la misma red local o una VPN que permita comunicación entre equipos. El puerto es **UDP 27147**. Para probar dos instancias en la misma PC usá `127.0.0.1`.
- **Jugar en solitario** permite hacer todo el circuito sin conectar a nadie.

En red el menú de pausa deja la partida en marcha. Un invitado puede entrar a mitad de una sala o retirarse sin que los demás pierdan el avance. Si sale el anfitrión, todos vuelven al menú. La partida dura lo que dura la sesión.

![Menú de sala y selección de personaje](docs/capturas/creature_mixer.png)

## Primera vuelta

| Bloque | Cómo se abre la salida |
|---|---|
| Piscina | Pasá en skate por la placa naranja y llevá un dron armado al aro azul. Cada uno habilita un puente. Saltá entre las plataformas y recogé las tres memorias con **E**. |
| Parque del castillo | Sumá **600 puntos en 45 segundos** entre todos. El primer truco o aro pone en marcha el reloj. Un ollie vale 100, un aro de dron 150, los otros trucos de skate 200 y una maniobra de dron 250. Cada aro cuenta una vez por intento. Si se acaba el tiempo, el próximo acierto reinicia el evento. |
| Galería | Derribá a los tres guardianes con piedras. Entrar en un círculo rojo te devuelve al inicio del bloque. |
| El foso | Llegá de A a B saltando entre las plataformas o aprovechando el riel. |

Cuando se abre la puerta, **reúnanse en el pasillo**. La compuerta se cierra detrás del último piloto. El juego libera el mapa anterior, prepara el próximo y abre la puerta de adelante. Caer durante el recorrido conserva los objetivos cumplidos por el equipo.

## Controles de teclado

| Acción | Control |
|---|---|
| Moverse y mirar | WASD y mouse |
| Impulso, agacharse y salto | Shift, Ctrl y Espacio |
| Subir o bajar de la tabla | X. En skate mantené Espacio para cargar el salto y soltalo para despegar. |
| Interactuar | E para agarrar una SD, la tabla caída o el dron desarmado. Con el dron guardado, E lo deja en el piso. |
| Lanzar piedra | Clic izquierdo o Q |
| Alternar vista | C |
| Armar el dron con teclado | En vista FPV mantené S, pulsá Enter y soltá S. El dron empieza en modo Posición. |
| Volar sin mando conectado | W y S para altura, flechas para avanzar y desplazarse, A y D para girar. |
| Volver al piloto | C. Con Retroceso das por perdido el dron y vuelve a tus manos después de recargarse. |

En **Ayuda** están los modos de vuelo y los trucos. **Opciones** permite configurar mando o emisora.

## Crear cubos en Godot

En la vista 3D, abrí **Piezas → Nuevo…** o probá [Primer salto](levels/loop/cubos/primer_salto.tscn) con **F6**. Elegí **Genérico** y hacé clic en el mapa para dejar una nota de diseño. El [manual de cubos](docs/niveles.md#crear-un-cubo) explica las plantillas, los objetivos y cómo sumar el nivel al circuito cooperativo.

## Para seguir desarrollando

- [Identidad del juego](docs/identidad.md) y [arquitectura del cooperativo](docs/arquitectura.md#multijugador).
- [Pruebas de física, recorrido y conexión entre dos procesos](tests/README.md).
- La campaña anterior quedó en [`develop` en el commit `a59afbc`](https://github.com/linkinmjs/Proyecto-SD/tree/a59afbc). Sus escenas y el sandbox siguen disponibles para pruebas desde el editor.
- Arte de Kenney. Se incluyen las licencias originales de [Creature Mixer Pack](assets/kenney/creature/License.txt), [Retro Textures Liminal](assets/kenney/liminal/License.txt) y [Retro Textures Fantasy](assets/kenney/fantasy/License.txt).
