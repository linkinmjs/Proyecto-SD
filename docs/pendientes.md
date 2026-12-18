# Pendientes: a pie y en skate

Cómo responde el jugador a la inclinación del piso en terreno **sin marcar** (rampas rectas, calles, lomas). Las transiciones curvas (half-pipe, quarters) van por la capa de física `vert` y los muros de wallride por la capa `wallride`: ahí manda la gravedad real y este modelo no interviene.

## Tabla de diseño

| | Suave (~10°) | Media (~25–30°) | Empinada (~40–57°) | Pared (65°+) |
|---|---|---|---|---|
| **A pie** | sin dificultad | sin dificultad | cuesta subir | no se sube |
| **Skate parado, subiendo** | cuesta poco | cuesta poco | cuesta bastante | no se sube |
| **Skate parado, bajando** | acelera poco | acelera poco | acelera bastante | mucha velocidad |
| **Skate agachado** | acelera poco, baja sí o sí | acelera bastante, baja sí o sí | acelera mucho, baja sí o sí | mucha velocidad |

## Qué mide hoy `tests/slopes.gd`

Sobre las cuatro rampas del sandbox (9°, 24°, 39°, 65°) y dos que arma el probe (55°, 80°):

| | 9° | 24° | 39° | 55° | 65° | 80° |
|---|---|---|---|---|---|---|
| Caminar cuesta arriba (3 m/s en plano) | 2,96 | 2,75 | 1,94 | 0,86 | no sube | no sube |
| Skate crucero cuesta arriba (10 m/s en plano) | 9,8 | 9,0 | 7,3 | 5,0 | no se sostiene | choca |
| Skate sprint cuesta arriba (16 m/s en plano) | 15,8 | 14,4 | 11,8 | 7,9 | no se sostiene | choca |
| Skate parado bajando con W, máxima | 10,9 | 12,4 | 13,6 | 14,6 | 17,5 | caída libre |
| Skate parado sin tocar nada | se queda | se queda | se queda | casi se queda | se va | cae |
| Agachado desde quieto, velocidad al segundo | 1,2 | 3,9 | 6,3 | 8,5 | 9,8 | 10,8 |

Velocidades en m/s. "No se sostiene": con carrera se trepa un tramo por inercia y se vuelve a bajar.

Al bajar en tabla, `SkateGroundPhysics` reduce el margen de colisión de forma progresiva hasta 3,5 mm durante el desplazamiento tangencial. Así el ajuste al suelo evita pequeños saltos de altura en las pendientes fuertes. Al terminar el movimiento se recupera el margen original.

## Cómo funciona

### A pie

- El piso se camina hasta `FOOT_FLOOR_MAX_ANGLE_DEG` (60°). Más empinado es una pared.
- Hasta `FOOT_SLOPE_EASY_DEG` (30°) subir no cambia la velocidad pedida. De ahí al límite, la velocidad cuesta arriba baja en línea recta hasta `FOOT_STEEP_SPEED_FACTOR` (40 %). Bajar o cruzar la pendiente de costado no se penaliza. Lo calcula `Player.foot_slope_factor()` y lo usan Walk, Sprint y Crouch.
- Cuesta abajo la velocidad sigue la pendiente (`Player.move_on_foot()`). Con velocidad horizontal el cuerpo quedaba en el aire y Godot lo bajaba recién al separarse 2 cm (`safe_margin`): la vista temblaba.

### En skate (`SkateGroundPhysics.step`)

La pendiente empuja cuesta abajo con `GRAVITY × sin(ángulo) × fracción`, y la fracción depende de la postura:

- **Parado** (`SKATE_STAND_SLOPE_GRAVITY` = 0,5): se siente la mitad. Sin tocar nada, la fricción de rodadura (4 m/s²) le gana y la tabla se queda quieta; soltar las teclas sigue siendo "freno", igual que en plano.
- **Agachado** (`SKATE_CROUCH_SLOPE_GRAVITY` = 1,0): se siente entera, y la fricción en pendiente baja a `SKATE_CROUCH_SLOPE_FRICTION` (0,5 m/s²). Por eso agachado siempre se baja. En plano la fricción agachado es la de siempre.

Además, parado:

- **Subir** baja el empuje y la velocidad máxima con el factor `1 − SKATE_UPHILL_DIFFICULTY × (1 − cos ángulo)`. La forma `1 − cos` hace que las pendientes suaves casi no se noten y las empinadas mucho: 98 % a 9°, 90 % a 24°, 73 % a 39°, 49 % a 55°.
- **Bajar** sube la velocidad máxima en `SKATE_DOWNHILL_SPEED_GAIN × sin(ángulo)` (+9 % a 9°, +24 % a 24°, +38 % a 39°). La pierna empuja hasta el máximo en plano; el resto lo suma la pendiente de a poco.
- Por encima del máximo se frena siempre a 4 m/s², en plano y cuesta abajo.

Agachado no hay empuje ni freno, así que subir no se penaliza: se llega hasta donde alcance el impulso.

### Rampas que ya son casi una pared

Entre 54° y 70° (`VERT_ANGLE_DEG` ± `VERT_BLEND_DEG`) el modelo pasa de a poco a gravedad real sin empuje ni freno. A 70° (`SKATE_FLOOR_MAX_ANGLE_DEG`) la superficie deja de ser piso para el skate: es una pared, y chocarla de frente a más de `COLLISION_FALL_SPEED` tumba.

### El pie de la rampa

Al pasar de una rampa al plano (o a otra rampa menos empinada) la velocidad se conserva (`SKATE_KINK_KEEP` = 1), igual que al entrar a la rampa desde el plano. Antes se perdía `1 − cos(ángulo)` y en la rampa de 65° llegar abajo contaba como choque.

### Las lomas

Un puente o una colina están hechos de caras chicas, y Godot no pega al piso a quien va hacia arriba: la tabla daba un saltito en cada una. Ahora queda apoyada mientras la curva no sea demasiado cerrada para la velocidad (`v²/r` contra `CREST_HOLD` = 1,5 veces la gravedad); más rápido, despega de verdad. Para un cambio brusco de pendiente, `SkateGroundPhysics._hold_crest()` comprueba si hay un plano a la misma altura bajo el eje delantero de la tabla. Si la subida continúa en un andén se mantiene el apoyo. Cuando la rampa termina en el vacío, se conserva el despegue.

### Salida del half-pipe

En las curvas marcadas como `Vert`, al salir del labio se modera sólo la velocidad vertical ascendente. La altura de referencia se ajusta en **Tab → Vert → VERT_AIR_HEIGHT** y viene en 1,35 m sobre el punto de salida. Cargar un ollie puede sumar hasta 0,75 m a ese límite. La bajada y el fondo del tubo conservan el modelo de transición. El límite no se aplica a un wallride ni a una rampa común.

## Cómo ajustarlo

Todos los valores están en el panel de debug (`Tab`), secciones **A pie** y **Pendientes (skate)**, y se pueden tocar jugando. "Copiar valores" deja la lista en el portapapeles para pasarla a `player/player.gd`. Después de cambiar los valores por defecto, correr `tests/run_headless.sh tests/slopes.gd`.

| Quiero que… | Tocar |
|---|---|
| a pie se suba más (o menos) empinado | `FOOT_FLOOR_MAX_ANGLE_DEG` |
| a pie cueste más subir lo empinado | bajar `FOOT_STEEP_SPEED_FACTOR` o `FOOT_SLOPE_EASY_DEG` |
| en skate cueste más subir | subir `SKATE_UPHILL_DIFFICULTY` |
| parado se acelere más bajando | subir `SKATE_DOWNHILL_SPEED_GAIN` (techo) y `SKATE_STAND_SLOPE_GRAVITY` (qué tan rápido se llega) |
| parado la tabla ruede sola en pendientes medias | subir `SKATE_STAND_SLOPE_GRAVITY` por encima de `SKATE_ROLL_FRICTION / GRAVITY` (0,4) dividido por el seno del ángulo |
| agachado se acelere más | subir `SKATE_CROUCH_SLOPE_GRAVITY` |
| llegar al pie de una rampa frene | bajar `SKATE_KINK_KEEP` |
