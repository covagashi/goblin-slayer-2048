# Sprint 04 · Los seis jefes

**Estado:** terminado (2026-12-17).

## Objetivo

Que cada capítulo acabe con un jefe que obligue a fusionar en una zona concreta del tablero.

## Contexto

- `docs/game-bible.md`, tabla de capítulos y «Jefe»
- `src/core/board_tile.gd` (`Kind`), `grid_engine.gd` (deslizamiento, fusiones), los datos de capítulo del sprint 03
- `src/features/board/tile_view.gd`, `board.gd`; `tools/generate_goblins.py` y la skill `vex` para el arte

## Tareas

- [x] **Ficha jefe:** `Kind.BOSS`, no se fusiona ni se mueve; las demás fichas chocan contra ella al deslizarse
- [x] **Daño al jefe:** cada fusión en una casilla adyacente le quita el daño de fusión. Matarlo gana el capítulo
- [x] **Aparición:** cuando se cumple el objetivo, en una casilla libre, con aviso
- [x] **Habilidades** cada N movimientos: ninguna, cofre falso, invocar 2 goblins de rango 4, envenenar una adyacente, horda ×2, bloquear una casilla 3 movimientos
- [x] **Vista:** sprite de cada jefe, barra de vida, aviso de la próxima habilidad
- [x] El bot sabe pelear contra el jefe
- [x] Textos en los 6 idiomas

## Hecho cuando

- [x] `tools/dev.sh test` en verde, con tests del bloqueo al deslizar y de cada habilidad
- [x] Bot en los 6 capítulos con jefe: el greedy gana el 1 en más del 90% y el 6 en el 30–50%; ninguna partida atascada. Cifras en el devlog
- [x] Capturas de los 6 jefes revisadas por el `director-arte`

## Notas de cierre

- La duración total del capítulo queda en 132–166 movimientos de mediana, algo por debajo de los 150–300 de la game bible. El capítulo 5 (50%) y el 6 (38%) apenas se distinguen en dificultad, y la 3.ª estrella del capítulo 4 no separa jugadores. Las tres cosas pasan al ajuste final del sprint 08.
