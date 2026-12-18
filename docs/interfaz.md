# Interfaz: estilo y bases

El estilo de los menús, por qué es así y cómo agregar una pantalla sin romperlo. El HUD de vuelo y los carteles dentro del juego tienen su propio tema y todavía no siguen este estilo (ver [El HUD va aparte](#el-hud-va-aparte)).

## La idea

Todo sale de la tarjeta de memoria: es lo que el grupo sale a llenar y lo que tiene que volver (ver [identidad.md](identidad.md)).

- **La esquina cortada.** Botones y paneles tienen el corte de la tarjeta arriba a la derecha.
- **Los contactos dorados.** Una hilera que entra desde el borde izquierdo señala la fila en uso. En la carga ocupan todo el ancho y se leen uno por uno.
- **La cinta con letra a mano.** La tarjeta está identificada con marcador sobre cinta de papel.
- **Una ventana encendida.** El ámbar es la única luz del barrio. En la tarjeta del menú principal está en un edificio que ya no existe, marcado solo con tiza.
- **Asfalto y letra de cartel.** Fondo gris asfalto. Barlow está inspirada en las patentes y los carteles de ruta; la versión condensada va en títulos y menús.

## Reglas para que no canse

1. **Ni negro ni blanco puros.** El texto contra el fondo ronda 12:1: se lee cómodo y no encandila al salir del arranque, que es negro.
2. **El ámbar es para lo que está vivo.** Dónde estás, qué está encendido, qué se está leyendo. Las cantidades (sliders, ejes del mando) van en latón, que es más apagado.
3. **Los contactos siempre informan.** Señalan la fila en uso o muestran el avance de la carga. No se usan de adorno.
4. **La letra a mano solo va sobre cinta.** Nunca en una opción, un valor o una instrucción.
5. **Todo arranca en la misma esquina.** El título, el comienzo del contenido, «Volver» y las ayudas están siempre en el mismo lugar.
6. **Sin cajas de más.** El contenido va directo sobre el fondo. Solo es tarjeta lo que flota: los diálogos y la calibración.
7. **Nada se mueve solo.** Los contactos se deslizan cuando cambia la selección, y la ventana del menú se enciende una vez por partida. La excepción es la carga, que necesita mostrar que no se colgó.
8. **Lo retro está en la forma, no en el ruido.** Sin líneas de barrido, temblores, aberración ni neón en los menús. El video análogo es del dron en vuelo.

## Textos

En pantalla el relato es mínimo. La portada superpone la tarjeta a una calle del barrio. Al elegir un recorrido se ven el lugar, la mecánica y la tarea. Los textos dicen qué hace cada cosa, cortos y de voseo.

La cinta identifica la tarjeta con un número que recuerda a una fecha (`MemoryCard.CARD_ID`). La carga muestra solo su título y el avance.

El [selector](capturas/selector.png) muestra una captura de cada nivel, tomada en Godot sin interfaz. `ChapterPreview` sigue el foco y el mouse. Para agregar una foto, sumala a `PLATES`, definí el tiempo y las memorias y traducí `ROUTE_<ID>` y `BRIEF_<ID>`. Los niveles sin foto siguen siendo jugables.

## Dónde está cada cosa

| Archivo | Qué es |
|---|---|
| `gui/theme/ui_palette.gd` | Colores, fuentes, radios y márgenes. El único lugar donde se escriben. |
| `gui/theme/theme_builder.gd` | Arma el tema a partir de la paleta. |
| `gui/theme/build_theme.gd` | Regenera `main_theme.tres`. |
| `gui/menu_screen.gd` | Base de toda pantalla: fondo, foco, volver, cursor y pie con ayudas. |
| `gui/components/screen_header.gd` | Título y bajada, con alto fijo. |
| `gui/components/contacts.gd` | Dibuja un contacto. Lo usan el cursor y la carga. |
| `gui/components/contact_cursor.gd` | Los contactos que señalan la fila en uso. |
| `gui/components/contact_progress.gd` | Los contactos que se leen en la carga. |
| `gui/components/memory_card.gd` | La tarjeta del menú principal y su número. |
| `gui/components/tape_label.gd` | Cinta de papel con letra a mano. |

Después de tocar la paleta o el generador hay que regenerar el tema:

```
godot --headless --path . --script res://gui/theme/build_theme.gd
```

## Variaciones del tema

Se eligen en `theme_type_variation`.

| Variación | Para qué |
|---|---|
| `DisplayLabel` | El nombre del juego y «En pausa». |
| `TitleLabel` | Título de pantalla (lo pone `ScreenHeader`). |
| `HeadingLabel` | Título de un diálogo. |
| `SectionLabel` | Separa grupos de filas. |
| `CaptionLabel`, `HintLabel`, `ValueLabel` | Aclaraciones, ayudas y valores. |
| `MenuItemButton` | Opción de un menú: solo texto. |
| `PrimaryButton` | La acción principal, color cinta. Una por pantalla como mucho. |
| `DangerButton` | Lo que borra o sale. |
| `GhostButton` | Volver y cancelar. |
| `ClearPanel` | Contenedor de una pantalla, sin fondo. |
| `InsetPanel` | Agrupa algo dentro de una pantalla. |
| `Card` | Lo que flota encima. |

## Agregar una pantalla

1. Escena con raíz `MarginContainer` y un script que extienda `MenuScreen`. Los márgenes, el fondo, el cursor y el pie salen solos.
2. Adentro, un `PanelContainer` con `ClearPanel`, alineado a la izquierda y de 1000 px de ancho, y en él un `VBoxContainer`.
3. Primero, un `VBoxContainer` con `screen_header.gd` y la clave de traducción del título.
4. Después el contenido, y al final un `HBoxContainer` con el botón «Volver» (`GhostButton`) primero.
5. En el script: `initial_focus`, `super()` y `bind_back_button()`.

El cursor sigue al control con foco, o al que está bajo el mouse. Si la pantalla no lo necesita, `show_cursor = false`. Para darle el corte de la tarjeta a una caja nueva del tema: `ThemeBuilder.notched()`.

## El HUD va aparte

`gui/theme/hud_theme.tres` define por su cuenta todo lo que usan el HUD del jugador, el del dron, los trucos, la partida (`MissionHud`), los avisos (`AlertHud`) y el corte de señal al morir (`SignalCut`), y sus fuentes son las constantes `HUD_*` de la paleta. El inventario (`InventoryHud`) dibuja sus casilleros a mano, con la misma fuente y los colores en sus propias constantes. Así, cambiar los menús no cambia lo que se ve jugando. Cuando le toque al HUD, se parte de ahí.
