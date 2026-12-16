# Bocetar niveles

Cómo armar un nivel de prueba desde el editor de Godot con piezas que ya traen la grilla, la colisión y lo que se puede patinar.

## Empezar un nivel

1. En FileSystem, clic derecho sobre `levels/template/level_template.tscn` → **New Inherited Scene**.
2. Guardarla en su carpeta: `levels/mi_nivel/mi_nivel.tscn`.
3. Poner piezas con el panel **Piezas**, a la izquierda de la vista 3D. Quedan dentro del nodo `Blocks`.
4. **F6** la corre directo, sin pasar por el menú.

El nivel base trae el piso (arriba en `y = 0`), la luz, el cielo y un `PilotRig` con el jugador y el dron. Como el nivel nuevo es heredado, recibe solo lo que se le agregue más adelante al base.

Para saltar a un lugar desde el panel de debug (`Tab`), agregar un `Marker3D` en `DebugSpawns` y sumarlo al grupo `debug_spawn`.

## El panel de piezas

Se muestra y se oculta con el botón **Piezas** de la barra de la vista 3D. Si el botón no está, activar el plugin en **Project → Project Settings → Plugins → Piezas de nivel**.

| Para | Hacer |
|---|---|
| Poner una pieza | Elegirla en **Agregar** y hacer clic en la vista 3D. Una silueta celeste muestra dónde va a quedar |
| Poner varias seguidas | `Shift` + clic |
| Abrir una puerta, una ventana o un paso para el dron | **Hueco** y clic en la cara |
| Marcar una cara | **Wallride** o **Transición** y clic en cada cara. **Normal** le saca la marca |
| Marcar un borde | **Borde** y clic cerca del borde de arriba. Otro clic lo desmarca |
| Soltar la herramienta | `Esc`, o clic otra vez en el botón |
| Cambiar las medidas | Seleccionar la pieza y escribirlas en **Medidas**. Con varias del mismo tipo seleccionadas, cambian todas |

La pieza nueva se apoya en lo que haya debajo del mouse: el piso u otra pieza. Con un clic en una pared, queda pegada a ella. El frente mira hacia la cámara y las esquinas caen en la **Grilla** del panel (0,5 m).

Todo se deshace con `Ctrl + Z`.

## Las piezas

También se pueden arrastrar desde FileSystem a la vista 3D.

| Pieza | Archivo | Qué es |
|---|---|---|
| **Block** | `levels/blocks/block.tscn` | Caja: pared, cajón, plataforma, cordón |
| **Ramp** | `levels/blocks/ramp.tscn` | Rampa recta. Sube del frente hacia atrás; el inspector muestra el ángulo |
| **QuarterPipe** | `levels/blocks/quarter_pipe.tscn` | Curva que nace en el piso, con plataforma atrás |
| **HalfPipe** | `levels/blocks/half_pipe.tscn` | Medio tubo |
| **GrindRail** | `levels/props/grind_rail/grind_rail.tscn` | Riel suelto. Se mueven sus nodos `Start` y `End`. Si no se ven en el árbol: clic derecho en el riel → Editable Children |

## Cambiar el tamaño

Hay tres formas, y dan lo mismo:

- **Los puntos rojos** de cada cara, en Block, Ramp y QuarterPipe. La cara opuesta queda quieta.
- **Las medidas** del panel. Al cambiar el alto, la base queda donde estaba.
- **La herramienta de escala** de Godot (`R`), en todas las piezas. Al soltar el mouse, el panel pasa la escala a medidas y la pieza vuelve a escala 1. En el half-pipe cambia el radio según el alto.

Con los puntos rojos:

| Para | Hacer |
|---|---|
| Ajustar a 1 m | `Ctrl` mientras se arrastra, o `Y` para dejarlo fijo |
| Estirar parejo para los dos lados | `Alt` mientras se arrastra |
| Apoyar la pieza en el piso | Levantarla y apretar `AvPág` |
| Copiarla | `Ctrl + D` |

Con el plugin desactivado, la escala no se convierte y deforma la colisión: la pieza muestra un aviso amarillo en el árbol. Tampoco conviene escalar el nodo `Blocks`.

La grilla tiene una línea cada medio metro y no se estira con la pieza, así que sirve de regla.

## Qué se puede patinar

Cada cara y cada borde de arriba se marcan desde el panel o en el inspector. "Derecha", "izquierda", "atrás" y "frente" son mirando la pieza en la vista frontal del editor (`1` del teclado numérico): derecha es la flecha roja (+X) y frente es la azul (+Z). Si la pieza se gira, las marcas giran con ella.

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

El botón **Hueco** del panel abre uno de lado a lado, que después se mueve y se estira como cualquier pieza. Es otro Block, **hijo** de la pieza y con `Operation` en **Subtraction**: lo que ocupa se le saca a la de afuera. Tiene que sobresalir un poco de las dos caras. Los hijos solo cambian la forma; las marcas se ponen en la pieza de afuera.

## Límites

- Son para bocetar y probar. El arte final va en mallas propias, con su capa de física (ver `core/layers.gd`).
- Dos piezas pegadas con el mismo borde marcado son dos rieles: al final del primero se sale al aire.
- Cada pieza calcula su malla al abrir el nivel. Es poco: 200 cajas tardan unos 25 ms y 200 quarter pipes, unos 0,3 s.

## Cómo funciona

- `Block` es un `CSGBox3D` (por eso se estira como cualquier caja de Godot). `Ramp` y `QuarterPipe` son un `Block` con una parte recortada.
- **Superficie.** El jugador pregunta con `Surface.layers_of(objeto, normal)` (`core/surface.gd`) qué tocó. Una pieza responde por la cara que mira hacia esa normal; cualquier otro objeto, por su capa de física, como siempre.
- **Bordes.** Al empezar el nivel, cada borde marcado crea un `GrindRail` invisible. En el editor solo se ve la franja.
- **Escena limpia.** Se guarda lo que se configuró y nada más: el material, la colisión, el recorte y los rieles se arman solos.
- **Panel.** Es un plugin del editor, en `addons/level_pieces/`; el juego no lo usa. `pieces_panel.gd` son los botones, `piece_shape.gd` sabe las medidas de cada pieza y `level_pieces_plugin.gd` hace los cambios en la escena.
- **Luz en el editor.** El nivel base usa exposición automática, que en el juego se acomoda de a poco. En el editor, el plugin hace que se acomode en el mismo cuadro: si no, la vista 3D se quema un instante cada vez que cambia de tamaño o aparece una pieza grande.

Una pieza nueva extiende `Block` y redefine lo que cambia: `_cut_profile()` (lo que se le saca a la caja, de perfil), `_edge_line()` (dónde van los bordes), `_front_from()` (qué cuenta como cara de frente) y `_hidden_properties()` (lo que no aplica). `ramp.gd` es el ejemplo más corto.

Las pruebas son `tests/blocks.gd` (las piezas en el juego) y `tests/editor/pieces_panel.gd` (el panel).
