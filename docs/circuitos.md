# Sandbox y campaña

En **Jugar → Sandbox**, elegí una pista con los números de la fila superior. **F3** abre o cierra la lista, **R** repite la pista y **0** vuelve a la entrada. **Tab** conserva los puntos de prueba anteriores, incluidos los tubos, las pendientes y los terrenos.

![Entrada y lista de pistas del sandbox](capturas/sandbox.png)

## Ocho recorridos

| Tecla | Ejercicio | Qué probar |
|---|---|---|
| **1** | Alcance a pie | Tomá carrera con W y Shift. Saltá con Espacio. Los siete huecos miden 1,50 · 2,50 · 3,50 · 4,50 · 5,50 · 6,50 · 7,25 m. Compará el hueco con la distancia horizontal entre despegue y apoyo. |
| **2** | Precisión | Encadená seis apoyos de 2,60 m de ancho, a distintas alturas y con desplazamiento lateral. Apuntá al centro antes de saltar. |
| **3** | Slalom | Pasá seis puertas en orden. Probá tomar las curvas soltando el empuje. Frená con S dentro del recuadro. |
| **4** | Ollie y grind | A velocidad de crucero, probá un ollie corto para la valla y otro más cargado para caer en el riel. Pasá con Ctrl bajo la barra y frená dentro del recuadro. |
| **5** | Descenso | Salí desde 7 m de altura. Agachate para ganar velocidad y pasar bajo la barra. Abrí la curva antes de la segunda puerta y dejá espacio para frenar. |
| **6** | Acro | Siete aros con cambios de altura y de línea. El radio interior pasa de 2,20 a 1,24 m. Probá entrar centrado y después rozar el borde. |
| **7** | Arco y picado | Entrá por abajo, volvé por encima del travesaño y picá a través del aro horizontal. El último aro queda del lado de la salida. |
| **8** | Órbita y aterrizaje | En Posición, pasá el primer aro y rodeá la torre hacia la derecha. La vuelta es manual. Posá el dron en la plataforma lateral, con los motores armados. |

Cada pista de vuelo empieza en el visor con el dron desarmado. Con teclado y sin mando conectado, mantené **S**, tocá **Enter** y soltá **S**. **W/S** regulan el acelerador, las **flechas** inclinan y **A/D** giran. En Acro el piloto controla la inclinación incluso durante una vuelta completa. Si el dron queda presionado contra una pared o apoya invertido, se separa y se endereza. El daño sigue contando.

**El tiempo arranca al salir.** Seguí la marca ámbar. Las puertas y los aros se validan en sentido de avance. Para terminar una frenada o aterrizaje, sostené la posición al menos 0,35 s. Si caés entre columnas, volvés a la última plataforma y podés seguir practicando. El mejor tiempo de cada recorrido limpio dura hasta que salís del sandbox o recargás la escena.

## Del ejercicio al barrio

| Capítulo | Situación | Qué observar al probar |
|---|---|---|
| 01 · Las llaves | Pasá bajo la persiana, subí al patio y agarrá la memoria con E. | Al regresar, ¿se reconoce la salida por la que entraste? ¿De dónde vienen los golpes? |
| 02 · Último servicio | Subí a la tabla con X, tomá la rampa y saltá los 6 m entre andenes. Si caés, hay otra subida a la derecha. | ¿Se distingue el borde con suficiente tiempo para soltar Espacio? ¿Se ve la alternativa desde abajo? |
| 03 · La señal | Usá C. Despegá en Posición, soltá W y mantené la flecha derecha mirando a los escombros. Una órbita revela la memoria. Volvé con C y buscala a pie. | ¿El jugador entiende cuándo terminó el escaneo y dónde debe ir? |
| 04 · El barrio | Elegí el orden para sacar tres memorias de la zona vigilada. Podés hacer varias salidas. | ¿Los movimientos aprendidos se usan para elegir una ruta y proteger las memorias? |

Los tres primeros capítulos dan tres minutos para recuperar una SD y volver a la salida verde. La extracción tarda tres segundos. El barrio tiene cinco minutos por salida y mantiene las amenazas de la escena original. Se puede abrir cualquier capítulo directamente.

## Para editar

- `levels/sandbox/practice.tscn` contiene una pieza por pista. Cada `PracticeTrack` construye geometría, colisiones y objetivos en coordenadas locales. Podés mover o girar una pieza entera.
- `core/course_gate.gd` valida un cruce entre dos posiciones, un apoyo dentro del volumen o una permanencia. La cara de entrada mira hacia el eje Z positivo de la puerta. `Practice` administra tiempos, cámara y reintentos.
- `levels/chapters/approach.gd` administra indicaciones y sonido. En las tres escenas, `Origen` ubica la fuente y `Umbral` es la luz que se apaga. `remnants.gd` arma los objetos cotidianos.
- `LevelCatalog.CHAPTERS` define el orden de campaña. El barrio conserva `levels/level_1/level_1.tscn` por compatibilidad. El sandbox y las escenas de prueba se eligen por separado.
