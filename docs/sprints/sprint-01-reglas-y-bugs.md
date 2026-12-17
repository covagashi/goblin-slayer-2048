# Sprint 01 · Reglas nuevas y partidas sin atascos

**Estado:** terminado (2026-12-17).

## Objetivo

Aplicar las reglas del rework que no necesitan capítulos y quitar las dos formas de atascar una partida. Con esto, la Historia actual deja de ser imposible sin mejoras.

## Contexto

- `docs/game-bible.md`, apartado «Reglas que cambian con el rework»
- `docs/devlog.md`, entrada del 2026-12-17 (cifras del bot y bugs)
- `src/core/grid_engine.gd` (fusión, `move()` y su rama de tablero bloqueado, niveles hacia la línea 461), `game_config.gd`, `goblin_db.gd` (`MERGE_LEVELS`, mejoras), `run_state.gd`
- `src/features/game/game.gd` (toque de cofre, hacia la línea 370), `src/features/board/tile_view.gd` (texto `tapChest`), `src/features/shop/shop_panel.gd` (`_roll_offers`)
- `tests/test_grid_engine.gd`, `tools/balance/bot.gd`

## Tareas

- [x] **Cofre por empuje:** tocar un cofre ya no lo abre; el texto de la ficha dice que hay que empujarle un goblin (clave nueva en los 6 idiomas). El bot deja de tocar cofres
- [x] **Niveles solo por muertes:** fuera los niveles por crear un 8, 16 o 32 (`MERGE_LEVELS`); sigue +1 cada 10 muertes
- [x] **Tope de horda configurable:** el tope de 8 pasa a ser un parámetro de la partida. Mientras no haya capítulos, la Historia sube el tope con el número de golpe (3, 4, 5, 6, 7 y 8 a partir del sexto)
- [x] **Tope de fusión desde el rango 32:** el recorte a `vida − 1` solo se aplica si el resultado es 32 o más
- [x] **Tienda:** ofertas fijas al aparecer (guardadas con la ficha y en la partida) y como mucho 1 Poción por tienda
- [x] **Piel gruesa fuera:** se retira la mejora y se devuelven sus 700 XP a quien la tenga (el resto de mejoras de stats se quitan en el sprint 06)
- [x] **Tablero vacío:** si un movimiento deja el tablero sin fichas, nace una; ningún deslizamiento puede quedar ignorado para siempre
- [x] Tests para cada regla y para los dos atascos
- [x] `docs/reglas.md` al día con lo que cambia

## Fuera

La vida visible, el aviso con daño y la Bomba (sprint 02). Los capítulos y su tabla de spawns (sprint 03).

## Hecho cuando

- [x] `tools/dev.sh test` en verde, con los tests nuevos
- [x] `tools/dev.sh bot greedy none` y `random none` (300 partidas): ninguna partida atascada; el greedy vive bastante más de 60 movimientos (mediana) y gana más que el aleatorio. Cifras apuntadas en el devlog
- [x] `tools/dev.sh bot greedy all_noskin`: sin partidas atascadas

## Notas de cierre

- «Gana más que el aleatorio» se mide en duración: nadie gana todavía porque crear un 256 sin niveles por fusión es inalcanzable en la Historia de una sola partida. Los capítulos (sprint 03) sustituyen esa condición de victoria.
- Adelantado de la game bible: Poción y Espada de serie, y tiendas de Historia por número de movimiento (cada 15, interino hasta que los capítulos coloquen las suyas).
