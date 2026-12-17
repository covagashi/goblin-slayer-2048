# Devlog de Goblin Shift

Entradas de la más reciente a la más antigua. Cada sesión añade una arriba.

## 2026-12-17 — Primera prueba del autor en iPhone SE

**Hecho**
- Versión de desarrollo instalada por cable (`--export-debug iOS` + `xcrun devicectl device install app`).
- Splash: `boot_splash/show_image=false`, ya no sale el logo de Godot.
- Log de la partida (`implementador`): mínimo 100 px (4 líneas) y se queda el alto que sobra. El tablero sigue a todo el ancho; solo se encoge si la pantalla es tan baja que no cabe el log.
- Música: no era un fallo. El iPhone estaba en silencio y la categoría Ambient de iOS lo respeta. Se deja así.
- Capturas de tienda: de 7 a 4 escenas, elegidas por `director-arte`. Orden: 01-merge, 02-boss, 03-horde, 05-chapters. Se retiran la 04 (tienda), la 06 (Infinito) y la 07 (dorados).
  - Decoración ajustada al log alto (`sistemas`).
  - El QA es determinista: oro fijo a 57 y tajo del jefe esperado.
  - Copia final en `store/screenshots/` (App Store, Play y hojas de contacto).
  - `store_raw`: 354 comprobaciones, 0 fallos.

**Verificado**
- Tests: 702 sin fallos.
- e2e: 43 escenarios sin fallos (21165 comprobaciones).
- Capturas de juego a 600, 699, 852 y 932 de alto.

**Queda**
- El autor sigue probando los 6 capítulos.
- Nada de la subida: la 1.1 (2) está en TestFlight y enviada a revisión el 2026-12-17. Lleva las 4 capturas nuevas (iPhone 6,9" y iPad 13", 6 idiomas), «Novedades» y la descripción de `store/listings.json`. Estado: WAITING_FOR_REVIEW.
- Subir las capturas a Google Play.

## 2026-12-17 — Sprints 08 (cierre) y 09, capturas de tienda: terminados a falta de subida

**Hecho**
- **Revisión final del `revisor`:** ningún fallo grave. Arreglos (`sistemas`):
  - El IPA ya no lleva `build/`, `tests/`, `tools/` ni `docs/`: el paquete pasa de 25 a 13 MB.
  - Ya no se puede comprar de más pasando a segundo plano con la tienda abierta: no se guarda mientras hay un panel abierto.
  - El perfil v1 con la Antorcha abierta conserva la Bomba, y el test usa ahora las claves reales del v1.
  - Los botones del tutorial miden 44 px.
  - El motor ya no traduce: pasa claves (nombre del jefe e hitos).
  - `GOBLIN_SHIFT_ISOLATED` solo funciona en builds de depuración.
  - Fuera las claves muertas `bossHud`, `bossHudNone` y `fakeChest`.
  - El texto del veneno del jefe dice ahora «durante 3 movimientos», en los 6 idiomas.
  - La bible recoge con fecha cómo dura de verdad el veneno y la estrella «en N movimientos o menos».
- **Fallo intermitente del e2e en los mensajes:** el jefe caía al azar en una casilla que luego se pisaba. Ahora va en una casilla fija.
- **IPA 1.1 (build 2)** en `exports/goblin-shift.ipa`, firmado con Apple Distribution (238TSTD52B), **sin subir**. En App Store Connect, la 1.0 (1) ya está a la venta.
  - Fue necesario cambiar `code_sign_identity_release` a «Apple Development»: la firma automática chocaba con la identidad manual. Al exportar para App Store, Xcode vuelve a firmar con la de distribución.
- **Sprint 09:**
  - Guion y estilo del `director-arte` en `docs/arte/capturas-tienda.md`. Tres rondas de revisión; aprobado.
  - El escenario `store_raw` sustituye a `store_shots`; el compositor es `tools/store_shots.py` y los titulares están en `store/headlines.csv`.
  - `tools/dev.sh tiendas` (unos 140 s) genera 7 tomas × 6 idiomas × 3 tallas, más el gráfico de funciones de Play y las hojas de contacto en `exports/store/contact/`.

**Verificado**
- `tools/dev.sh test`: 702 pasan, 0 fallos.
- `tools/e2e.sh`: 43 escenarios, 0 fallos.
- `store_raw`: 0 fallos.
- IPA: versión, bundle y firma comprobados con `plutil` y `codesign`.
- Bot de la revisión (greedy, 200 por capítulo, `none`): 97 / 78,5 / 73 / 53,5 / 50,5 / 43. Coincide con la tabla del sprint 08 dentro del ruido.

**Queda (del autor)**
- Confirmar la regla del interruptor de Veneno y Pergamino.
- Elegir la versión: 1.1 (2) es una propuesta.
- Dar el visto bueno para subir a TestFlight.
- Jugar los 6 capítulos en el iPhone.
- Subir las capturas a App Store Connect y a Google Play.
- Las dudas de terminología del sprint 08.
- Quitar la entrada `goblin` de `~/codigo/store-shots/make_shots.py`, que ahora está duplicada.

## 2026-12-17 — Sprint 08, ajuste final y publicación: casi terminado

**Hecho**
- **Interruptor de Veneno y Pergamino de fuego** (`sistemas`; dos rondas del `director-arte`, aprobado).
  - Ya comprados, se encienden y apagan tocando su icono. Es gratis y no gasta movimiento.
  - Tres estados: sin comprar (25 %), encendido (marco dorado) y apagado (marco gris con diagonal de píxel). El botón mide 44×44 y la fila no se mueve al comprar.
  - Mensaje de primera vez `TOGGLE`, con un marco de 4 esquinas, y línea nueva en Cómo jugar.
  - Partida v9; la v7 y la v8 cargan con lo comprado encendido.
  - **Pendiente de que lo confirme el autor.**
- **Tienda:** 3 huecos más un cuarto con un objeto de efecto (Veneno o Pergamino) si hay alguno abierto y sin comprar. Los precios tienen todos la misma altura.
- **Bot:** compra todo, enciende y apaga con `_toggle_items` y prioriza la Poción si le faltan 3 HP o más. Nuevo `BOT_CHAPTER_JSON` para probar datos sin tocar `data/`.
- **Datos de capítulo:**
  - Cap. 1: `star_moves` 165.
  - Cap. 2: 7 cofres y Tesorero de 15.
  - Cap. 3: Chamán de 33.
  - Cap. 4: tope 5 y nacen más 4 y 8 (48/35/17).
  - Cap. 5: 32 muertes.
  - Cap. 6: Rey de 70.
  - Todo apuntado en la bible.
- **`docs/reglas.md`** reescrito entero.
- **Textos:** revisados en los 6 idiomas (`implementador`). Unificado el registro en francés («vous») y en portugués («você»); términos alemanes («Leben», «Spielfeld»); artículo en el nombre del jefe 5.
- **Ficha de tienda:** `store/listings.json` y los dos README, al día.

**Verificado**
- `tools/dev.sh test`: 696 pasan, 0 fallos.
- `tools/e2e.sh`: 43 escenarios, 21.709 comprobaciones, 0 fallos.
- Capturas en `build/shots/sprint08/` (01–12, en es, de y fr).

**Bot** (greedy, 1000 partidas por celda; random con 300 y `none`):

| Cap | `none` / `min` / `max` | Mediana de movimientos (victorias) | ★ 1/2/3 con `none` | Random |
|---|---|---|---|---|
| 1 | 97,2 / 97,2 / 97,2 | 170 | 6/59/35 | 18,0 |
| 2 | 78,0 / 78,0 / 80,4 | 161 | 45/38/17 | 5,7 |
| 3 | 71,5 / 71,5 / 69,9 | 152 | 64/6/30 | 19,3 |
| 4 | 53,6 / 57,2 / 55,6 | 164 | 59/21/19 | 0,3 |
| 5 | 48,5 / 60,1 / 59,1 | 163 | 49/35/16 | 0,0 |
| 6 | 37,7 / 47,9 / 43,7 | 170 | 33/40/27 | 0,0 |

- Ningún atasco en 16.000 partidas.
- `max` − `none`: +2,4 / −1,6 / +2,0 / +10,6 / +6,0 en los capítulos 2 a 6.
- Antes del ajuste del capítulo 4, las 3★ salían en el 1 % de las victorias.

**Queda**
- Revisión final del `revisor`.
- Build del IPA y subida a TestFlight (con el visto bueno del autor y su número de versión).
- El autor juega los 6 capítulos en el iPhone.

**Problemas y dudas**
- La duración mediana es de 152–170 movimientos, en el borde bajo del objetivo de 150–300. Alargar más cuesta victorias: en el capítulo 2, +18 movimientos son unos −8 puntos.
- Con objetos, el capítulo 5 sale más fácil que el 4 (60 frente a 55); con `none` el orden es correcto.
- En Infinito, greedy y random duran casi lo mismo (mediana de 538 movimientos). El bot no mide la habilidad de matar antes del golpe.
- **Dudas de terminología para el autor:**
  - «skin»: piel / apparence / skin según el idioma.
  - «HP» frente a «vida» dentro de un mismo idioma.
  - Los nombres de jefe y capítulo: «Chief Snotnose» / «Jefe Mocoso», «Chef Morveux», «Rotznasen-Höhle».
- Un fallo intermitente ya conocido del e2e («with no blocked cell the frame falls back to the boss»): ahora el check da más detalle.
- Una vez, la escena de capturas se colgó tras la 03. Al repetir, salió bien.

## 2026-12-17 — Sprint 07, Infinito con las reglas nuevas: sprint terminado

**Hecho** (implementó `sistemas`; dos rondas de revisión del `director-arte`)
- `data/endless.json` y `EndlessData`: tope e intervalo de horda por número de golpe (de 3/34 a 12/22), spawns por fase hasta el rango 16, tienda en el 30 y luego cada 36. Fuera el bonus de vida y el intervalo por nivel (`goblin_stats(value)`).
- 8 hitos con 16 estrellas en total, que suman al total de desbloqueos. 5 pieles por shader que tiñen solo la piel verde: Brasa, Escarcha, Violeta, Real y Ceniza. Panel de hitos y pieles desde el botón de la corona del menú.
- Récords de Infinito por puntuación y por hordas (top 10). La tabla Clásica solo sale si tiene entradas.
- Partida guardada v8: los capítulos v7 cargan y las partidas de Infinito v7 se descartan. Perfil con hitos, piel y récords, sin migración.

**Medido** (Infinito, config `all`, 300 partidas)

| | greedy | random |
|---|---|---|
| Movimientos p10/mediana/p90 | 508/538/538 | 380/500/538 |
| Hordas superadas (mediana) | 16 | 15 |
| Llega al 256 | 51% | 44% |
| Hitos por partida | 3,5 | 3,3 |

- Todas las partidas terminan. Con `none`, la mediana es de 418 movimientos.
- Sin regresión en capítulos: greedy `none` da 80% en el 2, 57% en el 4 y 38% en el 6.

**Verificado**
- `tools/dev.sh test`: 665 aprobados. `tools/e2e.sh`: 42 escenarios, 0 fallos. Capturas en `build/shots/sprint07b/`.

**Problemas**
- Greedy y random duran casi lo mismo en Infinito: la economía de pociones marca el final. Revisar en el ajuste del sprint 08.
- Un fallo intermitente en el e2e: «hints: with no blocked cell the frame falls back to the boss». Pasó al repetir.
- Las pieles son tintes, no dibujos propios: `sprite_dir` en `goblin_skins.gd` admite sprites por rango si el arte lo pide.

## 2026-12-17 — Sprint 06, estrellas, desbloqueos y migración: sprint terminado

**Hecho** (implementó `sistemas`; dos rondas de revisión del `director-arte`)
- Fuera las mejoras de stats y la XP, también del HUD y del guardado. La celda de XP del HUD pasa a contar eliminados. El motor recibe solo el conjunto de objetos abiertos.
- Desbloqueos por estrellas totales: Poción y Espada de serie, Escudo 2★, Bomba 3★, Veneno 4★, Cuerda 5★, Pergamino 7★. Pantalla `UnlocksPanel` en lugar de la de mejoras, y tarjeta «¡Nuevo en la tienda!» en el resultado.
- Perfil v2 con migración: se conservan los objetos comprados con XP (`legacy_unlocks`), se descartan XP y mejoras, se borra la partida en curso, los récords pasan a la tabla «Clásica» de solo lectura e Infinito queda abierto a perfiles antiguos con progreso. Partida guardada v7. Fuera los reembolsos de sprints anteriores.
- Tienda: hueco garantizado para la Poción y la Espada. Antes, con todo abierto, salían la mitad de pociones (1,3 por partida frente a 3,0) y desbloquear hacía perder: en el capítulo 4, el greedy pasaba del 57% al 9%.
- HUD: el «+N» de daño y de escudo va junto al icono de su objeto. La Cuerda y su botón se ocultan si están bloqueados.
- Cómo jugar (progresión), `leaderboardDesc` y 42 claves huérfanas al día.

**Medido** (victorias del greedy en 600 partidas por celda; random en 300)

| | Cap 1 | Cap 2 | Cap 3 | Cap 4 | Cap 5 | Cap 6 |
|---|---|---|---|---|---|---|
| greedy `none` (de serie) | 97,7 | 77,8 | 73,8 | 55,3 | 48,3 | 37,5 |
| greedy `min` (n−1 estrellas) | 97,7 | 77,8 | 73,8 | 56,2 | 54,5 | 40,8 |
| greedy `max` | 97,7 | 83,5 | 71,8 | 53,8 | 54,5 | 43,0 |
| random `none` | 21,0 | 5,3 | 20,7 | 0,3 | 0,0 | 0,0 |

- Campaña greedy (30 campañas): todas terminan, con una mediana de 10 partidas y 11 estrellas al final.
- Ningún capítulo queda imposible sin un desbloqueo concreto.

**Verificado**
- `tools/dev.sh test`: 565 aprobados. `tools/e2e.sh`: 40 escenarios, 0 fallos.
- Capturas en `build/shots/sprint06/`.

**Problemas**
- Con el greedy, comprar Veneno (41% frente a 53% en el capítulo 4) o Pergamino de fuego baja las victorias. El bot ya no los compra por defecto (`GOBLIN_BOT_BUY_ALL=1` lo reactiva). Hay una investigación en curso.
- `README.md` y `store/*` aún hablan de mejoras y XP (sprint 08).

## 2026-12-17 — Sprint 05, el capítulo 1 como tutorial: terminado salvo la prueba del autor

**Hecho** (implementó `sistemas`; el `director-arte` lo aprobó en la tercera ronda)
- `TutorialGuide` (`src/core/tutorial_guide.gd`), lógica pura con 7 pasos: fusionar, fusión que mata, oro, objetivo, horda con su daño, primer golpe y jefe. Los pasos de acción avanzan al cumplirse o a los 8–10 movimientos, así que nunca bloquean.
- El bloque `tutorial` de `chapter_1.json` prepara el tablero y los spawns de los pasos 1 y 2. Después rige la tabla normal.
- Mensajes de primera vez (`src/core/hints.gd`) para cofre, tienda, veneno, Bomba, cuerda, jefe y sus 5 poderes. Salen en cola, de uno en uno, nunca durante la entrada del jefe ni con un panel abierto, y se guardan en el perfil.
- `HintLayer`: el globo sustituye al registro y no tapa el tablero; un marco dorado señala la ficha o la zona del HUD de la que habla el texto. Botón Saltar en el tutorial y «Repetir tutorial» en la selección de capítulo.
- Los perfiles con progreso, o que ya ganaron el capítulo 1, saltan el tutorial. Guardado de partida v6.
- Cómo jugar: sección de capítulos nueva y textos de combate y modos al día. El aviso del cofre falso enseña la pista del ojo rojo.

**Medido** (capítulo 1, 300 partidas): greedy con tutorial 98,3% (mediana de 167,5 movimientos), sin tutorial 98,3%; random 21,3% y 21,0%. Ninguna partida atascada.

**Verificado**
- `tools/dev.sh test`: 520 aprobados. `tools/e2e.sh`: 39 escenarios, 0 fallos.
- Capturas en `build/shots/sprint05b/` y `sprint05c/16` (el veneno del jefe: el marco y la insignia siguen ahora la misma regla, `toxic and poisoned > 0`).

**Queda**
- El autor juega el capítulo 1 en el móvil desde cero.
- Las líneas `progression*` de Cómo jugar y `leaderboardDesc` aún hablan de XP y del Goblin Lord (sprint 06).

## 2026-12-17 — Sprint 04, los seis jefes: sprint terminado

**Hecho**
- Arte: el `director-arte` decidió los 6 jefes, la casilla bloqueada, el cofre falso, los iconos de habilidad y la entrada del jefe (`docs/arte/jefes.md`, código en `tools/generate_bosses.py` y `generate_pixel_art.py`). Los generó `implementador` y la vista la implementó `sistemas`.
- Motor (`sistemas`):
  - `Kind.BOSS` y `Kind.BLOCKED` son muros: el deslizamiento corta la fila en ellos. El jefe recibe el daño de cada fusión ortogonal contigua y el de la Bomba; matarlo gana el capítulo.
  - Aparece al cumplir el objetivo. Si no hay sitio, queda pendiente y entra con la primera casilla libre.
  - Seis habilidades, que se saltan si no tienen sitio. Fuego y veneno del jugador no le afectan.
  - Bloque `boss` en los JSON de capítulo y guardado de partida v5.
- Arreglado de paso un atasco: una casilla libre aislada entre el jefe y un bloqueo hacía ignorar todos los deslizamientos. `is_board_locked` exige ahora que alguna ficha móvil alcance una casilla libre.
- Bot: pelea contra el jefe y evita cofres falsos. `campaign` juega los capítulos 1→6 en secuencia con meta.

**Medido** (bot, config `none`, 300 partidas por capítulo)

| Cap. | Jefe (vida, habilidad) | Greedy victorias | Random victorias | Movimientos greedy (mediana) |
|---|---|---|---|---|
| 1 | 12, ninguna | 98,3% | 21,0% | 166 |
| 2 | 18, cofre falso cada 8 | 80,0% | 5,3% | 136 |
| 3 | 31, invoca cada 9 | 73,7% | 20,7% | 161 |
| 4 | 24, veneno cada 8 | 57,0% | 0,3% | 165 |
| 5 | 30, horda ×2 cada 14 | 50,3% | 0,0% | 149 |
| 6 | 58, bloqueo cada 6 | 38,0% | 0,0% | ~132 |

Ninguna partida atascada. Campaña greedy (n=10): completa la Historia en ~8 partidas; random, en ~51.

**Verificado**
- `tools/dev.sh test`: 428 aprobados. `tools/e2e.sh`: 37 escenarios, 0 fallos. `verify_pixel_art.py`: PASS con 183 PNG.
- Capturas en `build/shots/sprint04c/`, aprobadas por el `director-arte` tras dos rondas (la última corrigió el origen de la línea de picadura).

**Queda / problemas** (pasan al sprint 08)
- Duración total de 132–166 movimientos, por debajo de los 150–300.
- Capítulos 5 y 6 casi igual de difíciles.
- La 3.ª estrella del capítulo 4 no separa jugadores.
- La entrada del jefe bloquea la entrada ~1,9 s; un toque la salta.

## 2026-12-17 — Sprint 03, capítulos con objetivo y estrellas: sprint terminado

**Hecho** (implementó `sistemas`, revisó el principal)
- `data/chapters/chapter_1..6.json` con objetivos, fases de spawns, probabilidad de cofre, tope e intervalo de horda, tiendas (2–3 por movimiento), límite de la 3.ª estrella y tablero inicial. Se cargan con `ChapterData` (`src/core/chapter_data.gd`).
- Objetivos: matar N, cofres + compras (capítulo 2), crear un rango, sobrevivir a N hordas. Progreso en el HUD.
- Selección de capítulo (`src/features/chapters/`) con candados y estrellas. Infinito bloqueado hasta ganar el 3. Resultado con 1–3 estrellas, siguiente, repetir y volver.
- Fuera la Historia de una sola partida (256, bonus de 750 XP, tope por golpe y tiendas interinas).
- Partida guardada v4: las Historias v1–v3 se descartan e Infinito sigue cargando. El perfil guarda estrellas por capítulo, capítulos abiertos e Infinito abierto.
- Bot `cap:<n>[:<mejoras>]` con resumen por capítulo. 31 claves nuevas en los 6 idiomas. Iconos `star_empty` y `lock`.
- Game bible: objetivos de los capítulos 1, 2 y 4 subidos (ver el registro de decisiones).

**Medido** (bot, config `none`, 300 partidas por celda)

| Cap. | Objetivo | Greedy victorias | Greedy mov p10/med/p90 | Random victorias |
|---|---|---|---|---|
| 1 | 45 muertes | 100% | 137/149/164 | 69% |
| 2 | 5 cofres + 1 compra | 90% | 63/115/199 | 51% |
| 3 | crear un 32 | 85% | 42/71/98 | 65% |
| 4 | 5 hordas | 69% | 84/110/110 | 3% |
| 5 | 30 muertes | 62% | 104/123/130 | 14% |
| 6 | crear un 128 | 59% | 53/71/76 | 45% |

Ninguna partida atascada: todas acaban en victoria, horda o aplastamiento.

**Verificado**
- `tools/dev.sh test`: 302 aprobados. `tools/e2e.sh`: 36 escenarios, 0 fallos. Capturas en `build/shots/sprint03/`.

**Queda / problemas**
- Los capítulos de rango (3 y 6) duran unos 70 movimientos y premian poco la habilidad (el rango sale por masa). Hay que revisarlo con el jefe (04) y en el ajuste final (08).
- Capítulo 4: dura siempre 110 movimientos y la 3.ª estrella no distingue jugadores.
- Gancho del jefe: `GridEngine._objective_reached()` hoy da la victoria; en el 04 hará aparecer el jefe.
- Quien jugaba Infinito lo ve bloqueado hasta ganar el capítulo 3 (migración en el 06). La clasificación de Historia ya no recibe entradas.

## 2026-12-17 — Sprint 02, que se vea de dónde viene el daño: sprint terminado

**Hecho** (implementó `sistemas`; dos rondas de revisión del `director-arte`, aprobado en la segunda)
- `GridEngine.forecast_horde_damage()` es la única cuenta del daño de horda: el golpe y el HUD la usan. El evento `horde_attack` lleva el desglose por goblin, `sum`, `cap` y `reduction`.
- HUD: fila del aviso con calavera, cuenta atrás y «♥ −X» en rojo. Con el escudo parándolo todo, «0» azul.
- Golpe: líneas pixel en abanico de cada goblin a la barra de vida, con la cifra sobre cada goblin. Con tope, la suma sale tachada junto al total. La barra baja cuando llegan las líneas.
- Vida siempre visible en las fichas (barra y corazón con número). Antorcha retirada: 300 XP devueltos una vez, ignorada en partidas guardadas, y las tiendas guardadas que la ofrecían pasan a la Bomba.
- Bomba: 50 de oro, desbloqueo de 300 XP de momento (3★ en el sprint 06), apuntar y confirmar, 3 de daño al elegido y 1 a los adyacentes. Calavera sobre los que morirían. Icono de 32 y de 16 px, y sonido. El bot la compra y la usa. Guardado de partida v3.
- `fx.floating_text` centrado (arregla también el «+oro»). README sin antorcha.

**Medido** (300 partidas por fila)

| | greedy none | random none | greedy all_noskin |
|---|---|---|---|
| Victorias | 0% | 0% | 0% |
| Movimientos p10/mediana/p90 | 105/120/150 | 105/120/135 | 266/285/323 |
| Atascadas | 0 | 0 | 0 |
| Bombas usadas por partida | 0 | 0 | 5,7 (12 muertes) |

Con todo desbloqueado, la Bomba barata acorta las partidas (de 304 a 285 movimientos de mediana): más muertes, más nivel, spawns más grandes. Hay que volver a medirlo en el sprint 06.

**Verificado**
- `tools/dev.sh test`: 206 aprobados. `tools/e2e.sh`: 34 escenarios, 0 fallos. `verify_pixel_art.py`: pasa.
- Capturas en `build/shots/sprint02b/` (`GOBLIN_SHIFT_ISOLATED=1 godot -- qa=sprint02_shots`).

**Queda**
- `store/listings.json` todavía menciona la antorcha (sprint 08).
- El daño previsto es exacto salvo cuando el movimiento que dispara la horda fusiona o mata antes del golpe (está en `reglas.md`).

## 2026-12-17 — Sprint 01, reglas nuevas y partidas sin atascos: sprint terminado

**Hecho** (implementó `sistemas`, revisó el principal)
- Cofre solo por empuje (clave `pushChest` en 6 idiomas; el bot ya no toca cofres). Niveles solo por muertes (fuera `MERGE_LEVELS`). Tope `vida − 1` de la fusión desde el rango 32.
- Tope de horda por golpe en Historia (`HORDE_CAP_BY_HIT` 3, 4, 5, 6, 7, 8); Infinito sigue en 8. `RunState.horde_hits`, `horde_cap()`.
- Tienda: ofertas sorteadas una vez al aparecer, guardadas en la ficha (`BoardTile.offers`) y en la partida; como mucho 1 Poción. Guardado de partida v2, carga v1.
- Piel gruesa retirada, 700 XP devueltos una vez al cargar el perfil. Aplastar hace siempre 1 de daño: un tablero bloqueado siempre acaba.
- Tablero vacío: el deslizamiento hace nacer una ficha; ningún movimiento deja el tablero sin fichas.
- Adelantado de la game bible para quitar el muro: Poción y Espada de serie (`DEFAULT_UNLOCKED_ITEMS`) y tiendas de Historia en los movimientos 15, 30, …, 150 (`STORY_SHOP_MOVES`, interino hasta los capítulos).
- Tests, bot, e2e y capturas usan un guardado aislado (`GOBLIN_SHIFT_ISOLATED`), y `e2e.sh` usa `grep` en vez de `rg`.

**Medido** (300 partidas por fila)

| | greedy none | random none | greedy all_noskin |
|---|---|---|---|
| Victorias | 0% | 0% | 0% |
| Movimientos p10/mediana/p90 | 105/120/150 | 105/120/135 | 285/304/323 |
| Llegan al movimiento 150 | 17% | 2% | 100% |
| Llegan a rango 64 | 49% | 26% | — |
| Atascadas | 0 | 0 | 0 (1 muerte por aplastamiento) |

Primera pasada, sin tiendas por movimiento: todos (greedy y random) morían exactamente en el 75, porque 3+4+5+6 = 18 de 20 HP y el quinto golpe mata.

**Verificado**
- `tools/dev.sh test`: 122 aprobados, 0 fallidos. `tools/e2e.sh`: 32 escenarios, 0 fallos.

**Problemas**
- Nadie gana: sin niveles por fusión los spawns se quedan en 2 y 4 y un 256 es inalcanzable en una sola partida. Lo resuelven los objetivos de capítulo (sprint 03).
- Una captura de la primera pasada se lanzó sin modo QA y reescribió el guardado real del autor (posible partida en curso perdida). Ya no puede pasar con el aislamiento.
- `powerupsL1` (Cómo jugar) aún dice que hay que desbloquear todos los objetos; se rehace en el sprint 05.

## 2026-12-17 — Sprint 00, base del rework: sprint terminado

**Hecho**
- Entrevista del rework con la skill `grilling` (30 preguntas). Decisiones en `docs/game-bible.md`. Plan en `docs/roadmap.md` y sprints 01–08 en `docs/sprints/`.
- Abrir el cofre tocándolo era intencionado (`src/features/game/game.gd:371`, «Free bonus — reaching it was the puzzle»), no un bug. Con el rework pasa a abrirse solo empujándolo (sprint 01).
- Bot de balance en `tools/balance/` (`bot.gd` juega con `GridEngine` y `RunState` reales, políticas `random` y `greedy`, configuraciones `none`, `all`, `all_noskin`, `campaign` y `c:clave=nivel,...`; `agg.py` resume el JSONL).
- `tools/dev.sh` (`import`, `test`, `bot`, `e2e`, `fotos`). `build/` añadido a `.gitignore`.
- `CLAUDE.md`, `AGENTS.md` y cinco subagentes en `.claude/agents/`, con el mismo reparto que Pispo.

**Medido** (300 partidas por fila, Historia, antes del rework)

| | greedy sin mejoras | random sin mejoras | greedy con todo | random con todo |
|---|---|---|---|---|
| Victorias | 0% | 0% | 88% | 58% |
| Movimientos p10/mediana/p90 | 45/60/60 | 45/60/60 | 141/199/284 | 116/163/233 |
| Fin | 100% horda | 100% horda | 12% atascada | 42% atascada |
| XP por partida | 60 | 59 | 1.507 | 1.019 |

- Sin mejoras la partida es una cuenta atrás: 20 HP contra golpes de 4–8 cada 15 movimientos, y se muere en el movimiento 45 o 60 juegues como juegues.
- La meta es un interruptor: desbloquear la Poción (600 XP, hacia la partida 15) lleva las victorias del 0% al 30–56%. Después salen ~13 pociones por partida y la horda deja de importar.
- Los niveles por fusión ponen al jugador en nivel 16+ hacia el movimiento 60–75; desde ahí nacen 8, 16 y 32 y la horda pega casi siempre el tope.
- Solo la fusión 2+2 mata, así que Espada y Hoja afilada casi no sirven.
- Hacen falta ~31 partidas (greedy) para comprarlo todo; las primeras ~15 no se pueden ganar.

**Bugs encontrados** (confirmados leyendo `src/core/grid_engine.gd:498-529`)
- **Piel gruesa atasca la partida:** con el tablero bloqueado, el aplastamiento hace 0 y no hay muerte, ficha nueva ni horda. Pasó en el 12–42% de las partidas con todas las mejoras.
- **Tablero vacío:** si la última ficha es un cofre y se toca, ningún deslizamiento hace nada.
- La tienda genera ofertas nuevas cada vez que se abre (`shop_panel.gd:34`).

**Verificado**
- `tools/dev.sh test`: 41 aprobados, 0 fallidos.
- `tools/dev.sh bot greedy none 10` funciona dentro del repo.

**Queda**
- Sprint 01 activo: reglas nuevas y los dos atascos.
- Añadido a petición del autor el sprint 09, el último: capturas con estilo propio para App Store y Google Play, partiendo del estilo `goblin` de `~/codigo/store-shots/make_shots.py`.
