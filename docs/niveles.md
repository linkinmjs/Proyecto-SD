# Bocetar niveles

Cómo armar un nivel de prueba desde el editor de Godot con piezas que ya traen la grilla, la colisión y lo que se puede patinar.

## Empezar un nivel

1. En Sistema de Archivos, clic derecho sobre `levels/template/level_template.tscn` → **Nueva escena heredada**.
2. Guardarla en su carpeta: `levels/mi_nivel/mi_nivel.tscn`.
3. Poner las piezas dentro del nodo `Blocks`.
4. **F6** la corre directo, sin pasar por el menú.

El nivel base trae el piso (arriba en `y = 0`), la luz, el cielo y un `PilotRig` con el jugador y el dron. Como el nivel nuevo es heredado, recibe solo lo que se le agregue más adelante al base.

Para saltar a un lugar desde el panel de debug (`Tab`), agregar un `Marker3D` en `DebugSpawns` y sumarlo al grupo `debug_spawn`.

## Las piezas

Se arrastran desde Sistema de Archivos a la vista 3D.

| Pieza | Archivo | Qué es |
|---|---|---|
| **Block** | `levels/blocks/block.tscn` | Caja: pared, cajón, plataforma, cordón |
| **Ramp** | `levels/blocks/ramp.tscn` | Rampa recta. Sube del frente hacia atrás; el inspector muestra el ángulo |
| **QuarterPipe** | `levels/blocks/quarter_pipe.tscn` | Curva que nace en el piso, con plataforma atrás |
| **HalfPipe** | `levels/blocks/half_pipe.tscn` | Medio tubo. Las medidas se cambian en el inspector |
| **GrindRail** | `levels/props/grind_rail/grind_rail.tscn` | Riel suelto. Se mueven sus nodos `Start` y `End` (clic derecho → Hijos Editables) |

## Estirar y mover

Block, Ramp y QuarterPipe se estiran arrastrando los **puntos rojos** de cada cara. La cara opuesta queda quieta.

| Para | Hacer |
|---|---|
| Ajustar a 1 m | `Ctrl` mientras se arrastra, o `Y` para dejarlo fijo |
| Estirar parejo para los dos lados | `Alt` mientras se arrastra |
| Apoyar la pieza en el piso | Levantarla y apretar `AvPág` |
| Copiarla | `Ctrl + D` |

**No usar la herramienta de escala:** deforma la colisión. Si una pieza quedó escalada, aparece un aviso amarillo en el árbol.

La grilla tiene una línea cada medio metro y no se estira con la pieza, así que sirve de regla.

## Qué se puede patinar

Cada cara y cada borde de arriba se marcan en el inspector. "Derecha", "izquierda", "atrás" y "frente" son mirando la pieza en la vista frontal del editor (`1` del teclado numérico): derecha es la flecha roja (+X) y frente es la azul (+Z). Si la pieza se gira, las marcas giran con ella.

| Marca | Color | Qué hace |
|---|---|---|
| Cara `Plain` | El que se elija en `color` | Pared, piso o rampa común |
| Cara `Wallride` | Rojo | Se patina de costado llegando desde el aire |
| Cara `Vert` | Violeta | Transición: se patina desde el piso con gravedad real. Es para curvas y rampas; en una pared a 90° se choca |
| Borde con grind y slide | Franja turquesa | Entrando derecho es un grind; cruzado, un slide |

- En la **rampa**, la cara `Front` es la pendiente, y los bordes `Right` y `Left` bajan con ella.
- En el **quarter pipe** la curva es siempre `Vert`, y el borde `Front` es el coping. Marcado, engancha al jugador cuando cae cerca del labio: conviene solo donde se quiera ese truco.
- Si al quarter no le alcanza el largo para llegar al labio, aparece un aviso con la medida que falta.

## Puertas, ventanas y huecos

Agregar otro Block **como hijo** de la pieza y poner su `Operation` en **Subtraction**: lo que ocupa se le saca a la pieza de afuera. Tiene que sobresalir un poco de las dos caras. Los hijos solo cambian la forma; las marcas se ponen en la pieza de afuera.

## Límites

- Son para bocetar y probar. El arte final va en mallas propias, con su capa de física (ver `core/layers.gd`).
- Dos piezas pegadas con el mismo borde marcado son dos rieles: al final del primero se sale al aire.
- Cada pieza calcula su malla al abrir el nivel. Es poco: 200 cajas tardan unos 25 ms y 200 quarter pipes, unos 0,3 s.

## Cómo funciona

- `Block` es un `CSGBox3D` (por eso se estira como cualquier caja de Godot). `Ramp` y `QuarterPipe` son un `Block` con una parte recortada.
- **Superficie.** El jugador pregunta con `Surface.layers_of(objeto, normal)` (`core/surface.gd`) qué tocó. Una pieza responde por la cara que mira hacia esa normal; cualquier otro objeto, por su capa de física, como siempre.
- **Bordes.** Al empezar el nivel, cada borde marcado crea un `GrindRail` invisible. En el editor solo se ve la franja.
- **Escena limpia.** Se guarda lo que se configuró y nada más: el material, la colisión, el recorte y los rieles se arman solos.

Una pieza nueva extiende `Block` y redefine lo que cambia: `_cut_profile()` (lo que se le saca a la caja, de perfil), `_edge_line()` (dónde van los bordes), `_front_from()` (qué cuenta como cara de frente) y `_hidden_properties()` (lo que no aplica). `ramp.gd` es el ejemplo más corto.

La prueba es `tests/blocks.gd`.
