# Movimiento y vuelo · 0.2

Los tres primeros capítulos presentan el movimiento a pie, la patineta y el dron. El barrio combina esas mecánicas con las amenazas. En el [sandbox](circuitos.md) podés repetir cada maniobra con el mismo punto de salida y comparar los tiempos.

## Una vuelta de prueba

| Tramo | Qué hacer | Qué mirar |
|---|---|---|
| A pie | Corré con **W + Shift**. Soltá al llegar a una esquina, invertí la marcha y pasá agachado con **Ctrl**. | Distancia para detenerte, respuesta al cambiar de dirección y altura de los ojos bajo techo. |
| Transición | Tocá **X** en carrera, seguí con **W** y soltá **W** antes de doblar con **A** o **D**. | Conservás el impulso al subir. En curva, la tabla se inclina y gira más despacio cuanto más rápido vas. |
| Frenada | En una recta, combiná **S** con **A** o **D** por encima de 5,5 m/s. | La tabla se cruza, cambia el sonido y aparece **DERRAPE**. Sostené **S** para parar. Para ir hacia atrás, soltá y volvé a pulsar. |
| Salto | Tocá **Espacio** para un ollie corto o mantenelo y soltá para ganar altura. En movimiento, apretá **Ctrl** justo antes de apoyar. | Un **APOYO LIMPIO** se siente más amortiguado. Compará la cámara y el golpe con un salto común y con una caída desde altura. |
| Mirador | Subí la rampa lateral y cruzá al andén. En el sandbox probá después el labio del medio tubo y un salto desde un riel. | La unión del andén se cruza rodando. El labio permite despegar. En el cruce de dos rieles, importa la dirección de llegada. |
| Dron | Usá **C** para el visor. Desde Posición, tocá **M** una vez para entrar en **Cine**. Sin radio ni mando, mantené **S**, tocá **Enter**, soltá **S** y subí con **W**. Avanzá con la flecha arriba y soltala. | Observá el horizonte, cuánto tarda en frenar y las distancias en las cintas laterales. Al volver con **C**, las direcciones que seguías apretando se habilitan al soltarlas. |

En **Acro**, probá rozar un aro, inclinarte contra la pared de la torre y hacer un flip en altura. Sólo el contacto que deja al dron empujando contra la superficie activa la recuperación. El dron conserva el daño y el movimiento paralelo a la pared. Al quedar derecho, vuelve a Acro.

## Ajustes

**Opciones → Juego y HUD → Juego → Movimiento de cámara** guarda la intensidad entre 0 y 100 %. A cero se anulan el balanceo de pasos, la inclinación de giro, el cambio de campo de visión por velocidad, la sacudida y el pulso del visor. Se conservan la altura de agachado y el seguimiento de rampas y paredes.

En desarrollo, **Tab** permite ajustar en vivo estos valores. Probá un cambio a la vez y repetí la misma línea.

| Sección | Parámetros |
|---|---|
| A pie | `FOOT_ACCEL`, `FOOT_BRAKE` y `FOOT_TURN_ACCEL` separan arranque, frenada y giro. `FOOT_JUMP_BUFFER` guarda el salto hasta 110 ms antes de apoyar. |
| Skate | `SKATE_PUSH_PULSE` regula cuánto varía la fuerza durante cada empuje. `SKATE_TURN_DEG` y `SKATE_FAST_TURN_DEG` controlan el giro a baja y alta velocidad. `SKATE_SLIDE_SPEED` y `SKATE_SLIDE_BRAKE` regulan la entrada al derrape y su frenada. |
| Aterrizaje | En tabla, con al menos 3 m/s de avance, pulsá Ctrl en los últimos 160 ms (`LANDING_WINDOW`). El golpe se mide perpendicular al piso. Por debajo de 2 m/s se omite el efecto y desde 8 m/s (`LANDING_HEAVY`) el golpe siempre es fuerte. |
| Cámara | `CAMERA_STEP_HEIGHT`, `CAMERA_CARVE_DEG` y `CAMERA_SPEED_FOV` regulan los pasos, el giro y el campo de visión. |

**Cine** usa una velocidad objetivo de 2,2 m/s en horizontal y 1,2 m/s en vertical. Conserva la órbita asistida y la recuperación de Posición. Ambos modos miden terreno hasta 5 m al frente y 8 m debajo. La lectura se destaca a menos de 1 m. El piloto sigue a cargo de evitar choques. Cine sólo cambia la forma de volar y encuadrar.

Las pruebas automáticas se describen en [tests/README.md](../tests/README.md). Para evaluar la comodidad y el sonido, repetí el recorrido con auriculares y compará la cámara al 100 %, al 50 % y al 0 %.
