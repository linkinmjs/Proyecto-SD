# Crear un cubo

En Godot, abrí la vista **3D → Piezas**. Si querés partir de un ejemplo, elegí **Abrir → Primer Salto**. La [escena de ejemplo](../levels/loop/cubos/primer_salto.tscn) tiene dos islas, una memoria, una nota y una meta. Se puede jugar con **F6**.

1. En **Nuevo…** escribí un nombre y elegí **Piso completo**, **Islas con saltos** o **Sólo entrada y salida**. Elegí el ambiente de piscina, castillo o galería. Al crear el cubo se guarda una escena independiente en `levels/loop/cubos/`.
2. Construí dentro del contorno de **32 × 48 m**. Entrás por el marco turquesa y salís por el dorado. Dejá libres los dos vanos y apoyos a altura cero junto a ellos. El juego agrega las paredes, el techo a 14 m, el fondo de la fosa y las puertas. En el editor podés trabajar desde arriba.
3. Elegí una pieza y hacé clic en el piso. Con **Mayús** podés repetirla, con **Esc** soltás la herramienta y con **Ctrl+Z** deshacés. Ajustá **Grilla** para el encastre y **Medidas** para el tamaño. El campo **Acabado** permite cambiar la textura de bloques y rampas sin perder las marcas de skate.
4. **Meta · B** selecciona el círculo dorado que hay que alcanzar. Movelo con la herramienta de traslación, dejando el nodo `Meta` en la raíz. Con **Agregar SD** podés colocar hasta 31 memorias. Si hay alguna, el equipo tiene que recogerlas todas con **E** antes de llegar a B. Si no hay memorias, basta con llegar a B. Después hay que cruzar el pasillo.
5. **Probar · F6** guarda y juega el cubo en solitario. Al cruzar el pasillo volvés al inicio del mismo cubo. Con **F8** salís de la prueba.

## Dejar una mecánica pendiente

Elegí **Genérico**, hacé clic donde debería ir el objeto y escribí en **Descripción** en el Inspector. Podés usar varias líneas para explicar quién lo activa, qué tiene que pasar y a qué otra pieza afecta.

> TODO: reemplazar esto por una palanca que abra la puerta A.

El menú **Notas** lista los comentarios del cubo. Elegí uno y usá **F** en la vista 3D para centrarlo. Guardá la escena con **Ctrl+S**. La posición y el texto quedan juntos en el archivo `.tscn`, listos para implementar la mecánica. El indicador aparece en el editor y al probar con F6, sin colisión ni efectos en los objetivos. Está oculto en las partidas normales.

![Indicador de una palanca pendiente durante la prueba del cubo](capturas/cubo_nota.png)

## Sumar un cubo a la vuelta

Los cubos nuevos quedan como borradores. En **Ajustes** activá **Incluir en circuito**, guardá y empezá otra partida. Los cubos habilitados aparecen después de las cuatro salas originales, por nombre de archivo. Usá prefijos como `01_patio` y `02_torres` para elegir el orden. Al terminar el último, volvés a la piscina. En red todos necesitan la misma versión del proyecto con los mismos cubos habilitados.

## Niveles de la campaña anterior

Cómo armar un nivel de prueba desde el editor de Godot con piezas que ya traen la grilla, la colisión, lo que se puede patinar y los terrenos donde no se puede.

## Empezar un nivel

1. En FileSystem, clic derecho sobre `levels/template/level_template.tscn` → **New Inherited Scene**.
2. Guardarla en su carpeta: `levels/mi_nivel/mi_nivel.tscn`.
3. Poner piezas con el panel **Piezas**, a la izquierda de la vista 3D. Quedan dentro del nodo `Blocks`.
4. **F6** la corre directo, sin pasar por el menú. En el juego aparece sola en **Jugar**.

El nivel base trae el piso (arriba en `y = 0`), un abismo 20 m más abajo, la luz, el cielo y un `PilotRig` con el jugador y el dron. Como el nivel nuevo es heredado, recibe solo lo que se le agregue más adelante al base. No trae un nodo `Mission`: sin él, el nivel se recorre libre, como el sandbox. Para jugarlo por las memorias, ver [Un nivel con memorias](#un-nivel-con-memorias).

Para saltar a un lugar desde el panel de debug (`Tab`), agregar un `Marker3D` en `DebugSpawns` y sumarlo al grupo `debug_spawn`.

### En el selector de niveles

El menú **Jugar** muestra todo lo que haya en `levels/<nombre>/<nombre>.tscn`: la carpeta y la escena tienen que llamarse igual. No hay que registrar nada.

- Primero aparecen los cuatro capítulos de `LevelCatalog.CHAPTERS`. Las demás escenas siguen el orden natural (`level_2` antes que `level_10`). El sandbox va al final. Ver [recorridos y controles](circuitos.md).
- **Nombre:** sale de la carpeta: `level_3` se muestra como «Nivel 3» y `azotea_norte`, como «Azotea norte». Para ponerle otro, o traducirlo, se agrega la clave `LEVEL_AZOTEA_NORTE` en `localization/translations.csv`.
- **Niveles bloqueados:** hoy están todos abiertos. Lo decide una sola función, `LevelCatalog.is_unlocked()` en `levels/level_catalog.gd`; ahí va la regla para destrabarlos cuando la definamos. El selector ya muestra apagado un nivel bloqueado.

## El panel de piezas

Se muestra y se oculta con el botón **Piezas** de la barra de la vista 3D. Si el botón no está, activar el plugin en **Project → Project Settings → Plugins → Piezas de nivel**.

| Para | Hacer |
|---|---|
| Poner una pieza | Elegirla en **Agregar** y hacer clic en la vista 3D. Una silueta celeste muestra dónde va a quedar |
| Poner varias seguidas | `Shift` + clic |
| Poner agua, pasto o escombros | Elegirlo en **Terrenos** y hacer clic, como cualquier pieza |
| Abrir una puerta, una ventana o un paso para el dron | **Hueco** o **Hueco redondo** y clic en la cara |
| Abrir un pozo | Lo mismo, con clic en el piso |
| Marcar hasta dónde se juega | **Zona** y clic en el piso (ver [Zona de juego y pozos](#zona-de-juego-y-pozos)) |
| Poner una memoria, la salida, algo para revisar con el dron o un blanco | Elegirlo en **Objetivo** y hacer clic (ver [Un nivel con memorias](#un-nivel-con-memorias)) |
| Poner un peligro | Elegirlo en **Peligros** y hacer clic (ver [Peligros](#peligros)) |
| Marcar una cara | **Wallride** o **Transición** y clic en cada cara. **Normal** le saca la marca |
| Marcar un borde | **Borde** y clic cerca del borde de arriba. Otro clic lo desmarca |
| Soltar la herramienta | `Esc`, o clic otra vez en el botón |
| Cambiar las medidas | Seleccionar la pieza y escribirlas en **Medidas**. Con varias del mismo tipo seleccionadas, cambian todas |

La pieza nueva se apoya en lo que haya debajo del mouse: el piso u otra pieza. Con un clic en una pared, queda pegada a ella. El frente mira hacia la cámara y las esquinas caen en la **Grilla** del panel (0,5 m).

Las piezas de **Objetivo** y **Peligros** que no son zonas ni la compuerta vienen con su tamaño: no tienen **Medidas**. Las que tienen un nodo hijo para mover (el nido del francotirador, de dónde sale el dron de la cámara) quedan con los hijos a la vista en el árbol; si se las arrastra desde FileSystem, clic derecho → Editable Children, como el riel.

Todo se deshace con `Ctrl + Z`.

## Ciudad y Urban Asset Factory

En la vista 3D elegí **Piezas → Ciudad**, colocá una pieza y ajustá **Medidas**. Cada botón instancia una escena de `levels/urban/`. También se puede arrastrar la escena desde FileSystem o hacer una escena heredada para guardar una variante propia.

| Pieza | Para qué sirve | Qué ajustar en el inspector |
|---|---|---|
| Vivienda | Limitar la calle y dar referencias de altura | Las medidas definen la cantidad de locales y pisos |
| Casco viejo | Vivienda con portones de arco, celosías y azoteas | `Old Quarter` aplica esta fachada a una vivienda. El daño abre ambientes, quiebra los muros e inclina losas y colisiones |
| Pasaje | Atravesar una manzana en skate o en vuelo | `Opening` fija el ancho y la altura libres desde el piso. `Old Quarter` agrega piedra bicolor y un friso sobre el paso |
| Ventana | Entrar con el dron por encima de un muro bajo | `Opening` ajusta la abertura elevada |
| Parada | Dar cobertura con una marquesina y un asiento | `Glow` tiñe la luminaria y el daño puede quitar el panel trasero |
| Banco | Armar un cordón, una defensa o un borde para patinar | `Grind` sigue el canto delantero que quedó en pie. `Checkpoint` agrega la banda del control militar y, en muros de más de 1 m sin riel, alambre concertina |
| Subida | Acceder a una plataforma desde la cara +Z | La altura y el fondo dan la pendiente. `Grind` activa el labio alto |
| Farol | Marcar una entrada con luz de color | `Glow` cambia la luz y con daño del 75 % se pierde el cabezal |
| Arco | Enmarcar un paso libre o delimitar una cancha | Las medidas separan los postes y el daño recorta el travesaño |

El origen está en el piso y el frente mira a +Z local. `Wallride` habilita el frente y el dorso. Para apoyar una rampa contra una plataforma, igualá sus alturas y arrimá el lado −Z de la rampa al borde de la plataforma.

- **Finish** elige el tono de base. El material compartido distingue hormigón, metal y superficies encendidas.
- **Variation** es la semilla. Dos copias con los mismos parámetros quedan iguales aunque se cierre y vuelva a abrir el nivel.
- **Destruction** va de 0 a 1 y define el deterioro inicial. Las partes estructurales generan su malla y colisión juntas. Los adornos chicos, como los hierros expuestos, quedan libres de colisión. El derrumbe se configura al diseñar el nivel y queda fijo durante la partida.

La escena guarda los parámetros. `UrbanAsset` reconstruye una malla por pieza, las formas de colisión, la luz y los rieles que correspondan. Al agregar otra pieza se puede probar con `tests/urban.gd` y `tests/editor/pieces_panel.gd`.

## Las piezas

También se pueden arrastrar desde FileSystem a la vista 3D.

| Pieza | Archivo | Qué es |
|---|---|---|
| **Block** | `levels/blocks/block.tscn` | Caja: pared, cajón, plataforma, cordón |
| **Ramp** | `levels/blocks/ramp.tscn` | Rampa recta. Sube del frente hacia atrás; el inspector muestra el ángulo |
| **QuarterPipe** | `levels/blocks/quarter_pipe.tscn` | Curva que nace en el piso, con plataforma atrás |
| **HalfPipe** | `levels/blocks/half_pipe.tscn` | Medio tubo |
| **GrindRail** | `levels/props/grind_rail/grind_rail.tscn` | Riel suelto. Se mueven sus nodos `Start` y `End`. Si no se ven en el árbol: clic derecho en el riel → Editable Children |
| **Tube** | `levels/blocks/post.tscn` (Poste), `tube.tscn` (Tubo) y `ring.tscn` (Anillo) | Cilindro macizo o hueco, parado o acostado. Es una sola pieza con tres puntos de partida |
| **Arch** | `levels/blocks/arch.tscn` (Puente) | Arco que se cruza por arriba, de frente a atrás, o por abajo |

### Piezas redondas

- **Tubo, poste y anillo** son la misma pieza con otras medidas. `Pared` es el espesor: con 0 queda macizo. `lying`, en el inspector, lo acuesta.
- **Al tubo acostado** se entra desde el piso, a pie o en patineta, con la pared de 0,1 m que trae. Con más, el borde es un escalón y hay que hundirlo un poco en el piso o ponerle una rampa.
- La sección es siempre un círculo: al estirar un lado, el otro lo sigue.
- **El puente** toma la curva de sus medidas: cuanto más alto y más corto, más empinadas las puntas (el inspector muestra el ángulo). Con el alto mayor que la mitad del largo queda medio círculo sobre dos patas, como un portal. Con `Espesor` 0 es un montículo macizo.
- **Por arriba del puente** la patineta va pegada al arco. Si llega muy rápido, o si el puente es corto y empinado (1 m de alto en 5 de largo), se despega: sirve de rampa. Con las puntas a más de 60°, choca. **Por abajo** se pasa caminando desde unos 2,5 m de alto; el que trae mide 1,2.
- No tienen caras ni bordes para marcar. Para grindear un puente se le agrega un riel.
- **Un poste de luz** es un Poste, otro más fino y acostado como brazo, y una luz de Godot (`OmniLight3D`) en la punta. Hay uno armado en el sandbox.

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

## Terrenos donde no se patina

Agua, pasto y escombros son capas finas que se apoyan sobre el piso. A pie se cruzan, más lento. En patineta las ruedas se clavan: no se puede empujar, doblar ni saltar, la tabla pierde la velocidad que traía y, a paso de hombre, el jugador la guarda solo y sigue caminando. No la puede volver a sacar hasta salir.

| Terreno | Archivo | A pie | Frena la patineta | A 10 m/s rueda |
|---|---|---|---|---|
| **Agua** | `levels/blocks/water.tscn` | 60 % de la velocidad | 14 m/s² | unos 3 m |
| **Pasto** | `levels/blocks/grass.tscn` | 80 % | 12 m/s² | 3,5 m |
| **Escombros** | `levels/blocks/rubble.tscn` | 65 % | 22 m/s² | 2 m |

Para diseñar con ellos:

- **El largo decide.** Una franja de 1 m se pasa con velocidad, perdiendo más de un tercio; una de 5 m obliga a bajarse, salvo corriendo al máximo.
- **No son sólidos.** Se pisa el piso de abajo, y las piezas que se pongan encima también se apoyan ahí. Lo que llega a la altura de la capa o la pasa queda seco: piedras, un camino de bloques o un riel sirven para cruzar, también en patineta.
- **Se pueden saltar** de un borde al otro sin perder velocidad.
- **En una rampa** hay que girarlos con la misma inclinación y apoyarlos sobre la pendiente.
- Se estiran como un Block. El alto por defecto es 0,15 m.

Los valores se tocan jugando, en el panel de debug (`Tab`), sección **Terrenos**. En el sandbox hay una franja de cada uno: teleport **11 Terrenos**.

## Zona de juego y pozos

Las dos cosas terminan igual por ahora: el jugador vuelve a su punto de aparición, como estaba (a pie o en patineta), y se vacía la línea de trucos. No es morir: en un nivel con memorias no pierde las que lleva.

### Zona

Un rectángulo del que no hay que salir. Afuera aparece **VOLVÉ A LA ZONA** con una cuenta regresiva; si llega a 0, reaparece. Si vuelve antes, se corta.

- **Tamaño:** con los puntos rojos del borde, con **Medidas** o con la herramienta de escala. Para seleccionarla, clic en una de sus líneas: un clic adentro elige lo que haya adentro.
- **Tiempo:** `seconds`, en el inspector (5 s).
- **La altura no cuenta:** se puede saltar, volar por una rampa o caer.
- **Formas:** varias zonas que se tocan valen como una sola.
- **En el juego** el borde se ve al acercarse, y entero mientras se está afuera. Un nivel sin zonas no tiene límites, y aparecer afuera no dispara nada: cuenta recién después de haber entrado.

### Pozos

- **Un hueco en el piso ya es un pozo.** El piso del nivel base es una pieza, así que **Hueco** lo atraviesa, y 20 m más abajo está `Abyss`, una capa de oscuridad de 2 km que cubre todo el nivel. Para que la caída sea más corta o más larga, se sube o se baja.
- **Niveles sobre el vacío:** achicando `Floor` desde **Medidas** queda una plataforma, y alrededor, el abismo.
- **A mano:** **Pozo**, en **Límites**, pone la misma oscuridad donde haga falta: el fondo de un hueco, una zanja entre dos bloques. Apenas se la toca, se reaparece.
- Si se cae donde no hay nada, también vuelve: a los 100 m por debajo del punto de aparición.
- El dron que cae 100 m por debajo del punto de aparición del jugador se pierde. Vuelve a sus manos cuando termina de recargarse (12 s).

Para probarlos, en el sandbox: teleport **12 Limites**.

## Un nivel con memorias

Un nivel se juega por las memorias SD si tiene un nodo `Mission`. Para el jugador, las reglas son:

- Conseguir todas las memorias y extraerlas antes de que se acabe el tiempo.
- Extraer con algunas las pone a salvo y empieza otra salida, con el reloj entero, por las que faltan. Las que ya salieron no vuelven a aparecer.
- Morir, también porque se acabó el tiempo, las pierde todas, hasta las que estaban a salvo, y el nivel empieza de cero. Volver al menú también las olvida.

Para armarlo:

1. **La partida.** Clic derecho en la raíz del nivel → **Add Child Node** → `Mission`. En el inspector, `time_limit` es el tiempo de cada salida (240 s por defecto).
2. **La salida.** **Salida**, en **Objetivo**, y clic en el piso donde aparece el jugador: se extrae por donde se entra. Mide 5 × 5 m y se estira como la [zona de juego](#zona). Hay que quedarse adentro `seconds` (3 s) con al menos una memoria encima; salir corta la cuenta. En el juego se ve siempre, como una cortina verde baja. Puede haber más de una.
3. **Las memorias.** **Memoria SD**, en **Objetivo**. Flota girando a 60 cm del piso y la agarra el jugador con `E`; el dron nunca. Cuenta sola: no hay que anotarla en ningún lado.
4. **Las escondidas.** **Escombros SD** y **Cuerpo** esconden una memoria que aparece al revisarlos con el dron. Cuentan igual que una suelta.

### Escombros y cuerpos

**Piezas → Objetivo → Civil** coloca un adulto caído como parte del escenario. Elegí una de tres poses y los colores del abrigo y el pantalón. La figura deja la calle libre y no suma memorias. El mosaico opaco forma parte de la cabeza y se ve desde cualquier ángulo, incluso en FPV. **Cuerpo** usa la misma figura para una búsqueda con el dron.

Para revisar **Escombros SD** o **Cuerpo**, orbitá la pieza con el dron armado. La carga suma el ángulo que el dron recorre alrededor de ellos con la nariz hacia el centro: quedarse quieto o ir y volver no carga, y para el otro lado vale igual.

| | Escombros | Cuerpo |
|---|---|---|
| Archivo | `levels/props/search_spot/rubble_spot.tscn` | `levels/props/search_spot/body_spot.tscn` |
| Hasta dónde se puede orbitar (`orbit_radius`) | 8 m | 6 m |
| Dónde aparece la memoria | 2 m adelante | 1 m adelante |

- **Lugar**. Dejá unos 2,5 m libres entre el borde de la órbita y las paredes. El barrio conserva 11 m de radio y 13,5 m hasta el muro más cercano, con los arcos dentro de ese margen. Con 8 y 9 m quedaba poco espacio para maniobrar.
- **Asistencia de órbita**. Activá `assist_orbit` en el sitio. En Posición, encuadrá el centro dentro del aro y mové sólo el stick lateral. El dron acompaña el giro mientras mantengas el mando. Si soltás, avanzás o girás la nariz, recuperás el control habitual. Una pared que tapa el centro interrumpe la lectura.
- **Vueltas:** `turns` (2). Se orbita desde 0,8 m del centro hasta `orbit_radius`, a no más de 8 m por arriba o por abajo, con la nariz a menos de unos 70° del centro.
- **Salirse** menos de 1 s no cuesta nada; después se descarga a un cuarto de vuelta por segundo.
- **En el juego** un aro en el piso marca hasta dónde se puede orbitar y se va llenando. Aparece cuando el dron llega a 8 m de ese borde. En pantalla se ven las vueltas.
- **Adelante** es el frente de la pieza (+Z, la flecha azul). Ese lugar tiene que quedar libre y a mano del jugador.
- **Vacíos:** con `has_card` apagado son un señuelo. No cuentan, y la revisión se corta al cuarto de vuelta con «Acá no hay nada»: equivocarse cuesta segundos, no la órbita entera.
- Son sólidos y tapan la vista, como un bloque.

Para probar un nivel sin morir está la casilla **Invulnerable** del panel de debug (`Tab`). Tampoco mata el reloj: llega a 0 y se queda ahí, y desde entonces no se puede extraer.

## Peligros

Están en **Peligros**, en el panel, y sus archivos en `enemies/`. Matan de un golpe: con partida, el nivel empieza de nuevo; sin partida, el jugador vuelve a su punto de aparición. Persiguen y apuntan a cualquier jugador, no a uno en particular.

- **Lo que tapa** la vista, los tiros y las explosiones es lo sólido del nivel: bloques, compuertas, escombros y cuerpos para revisar. Los terrenos (agua, pasto, escombros) no tapan nada.
- **Las piedras** (clic izquierdo o `Q`, una cada 4 s) van derecho hasta `STONE_AIM_RANGE` (20 m); más lejos caen antes. Actúan sobre lo primero que tocan: si pegan en el piso y rebotan, ya no sirven. Sus valores están en el panel de debug, sección **Piedras**.
- **El dron del jugador** se pierde si lo alcanza un tiro o una explosión, salvo en medio de un flip o un roll, y vuelve a sus manos a los 12 s.

### Distancias para diseñar

| Qué | Cuánto |
|---|---|
| Jugador a pie / corriendo | 3 / 8 m/s |
| Jugador en patineta / con sprint | 10 / 16 m/s |
| Dron bomba | 8,6 m/s |
| Francotirador: ve | Toda su zona, desde el nido; tira a los 3 s |
| Cámara: ve | 14 m, en un cono de 40° que barre 80° |
| Dron bomba: ve | 12 m, para todos lados |
| Dron bomba: explota | Con el jugador a 1,8 m; alcanza 3,5 m |
| Dron bebé: explota | Con el jugador a 3 m; alcanza 5,5 m |
| Piedra: va derecho | Hasta 20 m |
| Golpes del dron | Hasta 3 m/s de frente, sin daño. Cada golpe más fuerte resta hasta un 40 % de vida |
| Reparación del dron | Empieza a los 3 s sin golpes y recupera 10 puntos porcentuales por segundo, incluso guardado |

### Francotirador

Un rectángulo, como la zona de juego, y un nido: el nodo hijo `Nest`, que se mueve a donde está el tirador (arriba de un edificio, al fondo de una calle). Viene de 12 × 8 m, con el nido a 8 m de alto y 20 m hacia atrás (−Z). Se estira como la zona de juego, y el nido queda donde estaba. En el editor, unas líneas van del nido a las esquinas.

- Al que está adentro, a cualquier altura, y a la vista del nido lo apunta: se ve un láser que se afirma y se oyen tics cada vez más seguidos. A los `aim_seconds` (3 s) dispara y no falla.
- Si lo pierde de vista, la puntería baja una vez y media más rápido de lo que subió. Después de un tiro tarda `reload_seconds` (2 s) en volver a apuntar.
- Adentro de la zona se oye una radio. El borde rojo aparece al acercarse.
- Sin jugadores a la vista le apunta a un dron en el aire (`aims_at_drones`, encendido). Un flip en el momento del tiro lo esquiva.
- **Cómo se pasa:** de una cobertura a otra, cruzando rápido (en patineta se hacen 30 m en 3 s) o mandando el dron adelante para que le tire a él y cruzar mientras recarga. No se lo puede neutralizar.

### Cámara

Barre de lado a lado con un cono de visión que se ve en el juego: amarillo, y cada vez más rojo mientras ve a alguien. Mira hacia su frente (+Z, la flecha azul). El panel la pone a 3 m del piso; hay que girarla y, si hace falta, cambiarle la altura. En el editor se ve el cono con su alcance.

| Parámetro | Por defecto | Qué es |
|---|---|---|
| `sight_range` | 14 m | Hasta dónde ve |
| `fov` | 40° | Qué tan abierto es el cono |
| `tilt` | 20° | Cuánto mira hacia abajo |
| `sweep` | 80° | Cuánto gira de punta a punta. Con 0 queda fija |
| `sweep_seconds`, `pause_seconds` | 4 s, 1 s | Lo que tarda de una punta a la otra y lo que espera en cada una |
| `notice_seconds` | 0,8 s | Lo que tiene que ver al jugador para dar la alarma. Mientras duda, deja de barrer |
| `alarm_seconds` | 8 s | Lo que dura la alarma; después vuelve a vigilar |
| `blind_seconds` | 10 s | Lo que queda ciega por una piedra |

Al dar la alarma crea un dron bomba en su nodo hijo `DroneSpawn` (2,5 m arriba y 1 m adelante) y lo manda a perseguir al jugador, lo esté viendo o no. Mientras ese dron exista no crea otro: le vuelve a mandar el mismo.

**Cómo se pasa:** por fuera del cono, cuando mira para el otro lado o detrás de algo sólido. Una pedrada la deja ciega 10 s; se le pega en una esfera de 0,4 m de radio, más grande que la caja.

### Dron bomba

Vigila quieto en el aire, a la altura donde se lo deja (el panel lo pone a 2,5 m). Zumba, así que se lo oye cerca.

- Ve a `sight_range` (12 m) para todos lados. Si ve a un jugador `notice_seconds` (0,5 s), sale a perseguirlo a `speed` (8,6 m/s).
- Con el jugador a `trigger_distance` (1,8 m) y a la vista enciende la mecha: a los `fuse_seconds` (0,35 s) explota y alcanza `blast_radius` (3,5 m). Con la mecha encendida ya es tarde.
- No usa mapa: pasa por donde pasó el jugador, y si una pared lo frena, sube. Si pasa `lose_seconds` (6 s) sin verlo, se queda vigilando donde está.
- A pie o corriendo alcanza al jugador; en patineta se le escapa.
- **Cómo se neutraliza:** una pedrada lo hace explotar; desde más de 3,5 m, sin peligro. Tocarlo con el dron también, pero el dron se pierde, salvo en medio de un flip. Una explosión cercana lo detona.

### Dron bebé

Un dron envuelto en una manta, tirado en el piso, que repite la grabación del llanto de un bebé; se oye fuerte hasta `cry_reach` (7 m). Si un jugador se le acerca a `trigger_distance` (3 m) sin una pared de por medio, enciende la mecha y a los 0,45 s explota con un radio de 5,5 m: ya no hay tiempo de alejarse.

- La pista es el llanto: se repite siempre igual y suena a parlante. También se lo puede mandar a mirar con el dron.
- **Cómo se neutraliza:** una pedrada desde más de 5,5 m, o tocarlo con el dron, que se pierde salvo en medio de un flip.

### Variantes de enemigos

En **Piezas → Variantes** están las escenas heredadas de `enemies/presets/`. Las originales siguen en **Peligros**. Podés editar una instancia, duplicarla o heredar la escena para compartir la configuración.

| Variante | Configuración |
|---|---|
| Ronda | En `Patrol` cargá puntos locales y dejá libre el tramo de vuelta al primero. Al seleccionar el dron se ven el circuito y los radios. Sin puntos queda vigilando en el lugar. `Patrol Speed` y `Speed` separan la velocidad de ronda de la persecución |
| Vigía | Cámara fija que llama a una Ronda desde `DroneSpawn`. `Reinforcement` acepta otra escena de dron bomba. Si queda vacío sólo emite `alarm_raised` |
| Señuelo | Cambiá `Recording`, el volumen, el alcance y el color de la manta. Dejá la grabación vacía para una trampa silenciosa |
| Cruce | El francotirador prioriza un dron en vuelo. Ajustá los blancos válidos, la prioridad, el tiempo de apuntado, la pérdida de puntería y la recarga |

En ambos drones enemigos se pueden ajustar el disparador, la mecha y el alcance de la explosión, y desactivar por separado el contacto con el dron del jugador y la reacción en cadena. Las señales `acquired`, `lost`, `triggered`, `exploded`, `alarm_raised` y `fired` permiten conectar otros mecanismos del nivel.

### El barrio, cuarto capítulo

Capturas de la maqueta en Godot · [Vista aérea sin niebla](capturas/barrio.png) · [A pie](capturas/nivel_1.png) · [Despegue en FPV](capturas/galeria_fpv.png) · [Mercado](capturas/mercado.png) · [Órbita](capturas/orbita.png)

Abrí `levels/level_1/level_1.tscn` y usá **F6**. El barrio ocupa un área de juego de 120 × 102 m. El nodo `Fondo` prolonga la ciudad con volúmenes simplificados fuera del límite. Conservan sus colisiones para el vuelo. La galería desemboca en un cruce con tres recorridos. Las luces de la terminal reflejan las memorias recuperadas. El reloj da 300 s por salida y se pueden guardar avances parciales.

- Al **oeste**, los toldos rasgados llevan a la memoria del mercado. El llanto delata la trampa. Una pedrada al pulsador abre el atajo bajo el viaducto. Otra patrulla recorre el bazar. Desde ahí se puede volver al cruce o rodear el molino para llegar al mirador.
- Al **este**, un destello da vueltas por el círculo central de la cancha y se apaga cuando empieza la órbita. El sitio de búsqueda pide una vuelta y tiene asistencia. La cámara vigila el acceso a la memoria.
- Al **norte**, las barreras militares cortan la línea de tiro. La subida central y la pasarela en diagonal llevan al mirador. La segunda rampa permite llegar desde la calle de la escuela.

En esta escena el dron arranca en Posición. Se ocultan la ayuda de teclas y el diagnóstico en pantalla. Con `Mission.show_objective_text` desactivado, las barras muestran el avance de la órbita y la extracción sin dar instrucciones de vuelta. Con `Tab` se puede abrir el panel de debug y saltar a las zonas 2 a 8. El punto 7 lleva al mercado y el 8 a la pasarela.

## Puertas, ventanas y huecos

Los botones **Hueco** y **Hueco redondo** del panel abren uno de lado a lado, que después se mueve y se estira como cualquier pieza. Es otra pieza, **hija** de la de afuera y con `Operation` en **Subtraction**: lo que ocupa se le saca a la de afuera. Tiene que sobresalir un poco de las dos caras. Los hijos solo cambian la forma; las marcas se ponen en la pieza de afuera.

Una puerta que se abre de una pedrada son dos piezas de **Objetivo**:

- **Compuerta** (`levels/blocks/gate.tscn`): un bloque de 3 × 3 × 0,3 m que se estira como cualquiera. Cerrada tapa el paso y la vista; al abrirse se hunde en el piso en `open_seconds` (1 s).
- **Blanco** (`levels/props/stone_switch/`): un disco de 0,4 m de radio que mira a su frente. En el inspector, `opens` es la lista de lo que abre. Se acciona una sola vez y se pone verde.

## Límites

- Son para bocetar y probar. El arte final va en mallas propias, con su capa de física (ver `core/layers.gd`).
- Dos piezas pegadas con el mismo borde marcado son dos rieles: al final del primero se sale al aire.
- Cada pieza calcula su malla al abrir el nivel. Es poco: 200 cajas tardan unos 25 ms y 200 quarter pipes, unos 0,3 s.

## Llevarlo a Blender

Todavía no hay una herramienta para ir y volver. Esto es lo que se sabe, probado con `level_1`:

- **Ida:** con el nivel abierto, **Scene → Export As… → glTF 2.0 Scene**. Cada pieza llega como una malla aparte, con su nombre, su lugar y sus medidas en metros. No llegan la grilla, los colores ni las marcas (wallride, transición, bordes, terreno).
- **Vuelta:** Godot importa el `.glb` o el `.blend`, pero como mallas comunes. Falta el paso que les devuelva la colisión y las marcas, por ejemplo a partir del nombre del objeto.
- **El juego ya está listo para eso.** No pregunta por las piezas, sino por lo que se tocó: `Surface` para las caras y `Ground` para los terrenos. Una malla importada sirve si tiene la capa de física que le corresponde, sin ser un bloque.

## Cómo funciona

- `Block` es un `CSGBox3D` (por eso se estira como cualquier caja de Godot). `Ramp`, `QuarterPipe`, `Tube` y `Arch` son un `Block` con partes recortadas, y `LevelFloor`, uno enorme con la grilla del piso.
- **Superficie.** El jugador pregunta con `Surface.layers_of(objeto, normal)` (`core/surface.gd`) qué tocó. Una pieza responde por la cara que mira hacia esa normal; cualquier otro objeto, por su capa de física, como siempre.
- **Terrenos.** `GroundPatch` crea al empezar el nivel un área en la capa `ground` con su tipo. El jugador pregunta con `Ground.at()` (`core/ground.gd`) qué hay bajo sus pies, y `GroundEffects` (`player/`) decide qué le hace. El aspecto está en `ground_look.gd` y los shaders `ground_*`; las matas y los cascotes son solo dibujo: no chocan ni se exportan.
- **Límites.** `PlayerLimits` (`game/`), uno por participante, mira en cada tick si el jugador toca un pozo (un terreno más, `Ground.Type.PIT`) o si está afuera de las `PlayZone`. Cuando lo devuelve emite `sent_back` con el motivo: ahí se engancha lo que le pase de más, como perder una vida.
- **Partida.** `Mission` (`game/mission.gd`) cuenta al empezar lo que hay en el grupo `sd_card_source`: las memorias sueltas y los escombros y cuerpos con `has_card`. A cada una la reconoce por su ruta en el nivel, y así sabe cuáles ya salieron. `ExtractionZone` y `SniperZone` son, como `PlayZone`, un `AreaRect` (`game/area_rect.gd`).
- **Peligros.** Ven con `Sight` (`game/sight.gd`), que solo choca con la capa `terrain`. Los drones y las cámaras enemigos están en la capa `enemy`, que chocan el dron del jugador y las piedras.
- **Piezas de tamaño fijo.** Las que no tienen **Medidas** le dicen al panel cuánto ocupan con `piece_bounds()`. Lo que reacciona a una piedra tiene `hit_by_stone()`, y lo que abre un blanco, `activate()`.
- **Bordes.** Al empezar el nivel, cada borde marcado crea un `GrindRail` invisible. En el editor solo se ve la franja.
- **Escena limpia.** Se guarda lo que se configuró y nada más: el material, la colisión, el recorte y los rieles se arman solos.
- **Panel.** Es un plugin del editor, en `addons/level_pieces/`; el juego no lo usa. `pieces_panel.gd` son los botones, `piece_shape.gd` sabe las medidas de cada pieza y `level_pieces_plugin.gd` hace los cambios en la escena.
- **Luz en el editor.** El nivel base usa exposición automática, que en el juego se acomoda de a poco. En el editor, el plugin hace que se acomode en el mismo cuadro: si no, la vista 3D se quema un instante cada vez que cambia de tamaño o aparece una pieza grande.

Una pieza nueva extiende `Block` y redefine lo que cambia: `_outline()` (el contorno que queda), `_cut_profiles()` (lo que se le saca) y `_cut_axis()` (desde qué lado se recorta), `_edge_line()` (dónde van los bordes), `_front_from()` (qué cuenta como cara de frente) y `_hidden_properties()` (lo que no aplica). `ramp.gd` es el ejemplo más corto.

Las pruebas son `tests/blocks.gd` (las piezas en el juego), `tests/round_pieces.gd` (tubos y puentes), `tests/ground.gd` (los terrenos), `tests/limits.gd` (la zona y los pozos), `tests/mission.gd` (las memorias, la salida y la búsqueda con el dron), `tests/enemies.gd` (los peligros, las piedras, el blanco y la compuerta), `tests/level_menu.gd` (el selector) y `tests/editor/pieces_panel.gd` (el panel).
