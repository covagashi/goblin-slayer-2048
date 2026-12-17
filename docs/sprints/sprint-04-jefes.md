# Sprint 04 · Los seis jefes

**Estado:** pendiente.

## Objetivo

Que cada capítulo acabe con un jefe que obligue a fusionar en una zona concreta del tablero.

## Contexto

- `docs/game-bible.md`, tabla de capítulos y «Jefe»
- `src/core/board_tile.gd` (`Kind`), `grid_engine.gd` (deslizamiento, fusiones), los datos de capítulo del sprint 03
- `src/features/board/tile_view.gd`, `board.gd`; `tools/generate_goblins.py` y la skill `vex` para el arte

## Tareas

- [ ] **Ficha jefe:** `Kind.BOSS`, no se fusiona ni se mueve; las demás fichas chocan contra ella al deslizarse
- [ ] **Daño al jefe:** cada fusión en una casilla adyacente le quita el daño de fusión. Matarlo gana el capítulo
- [ ] **Aparición:** cuando se cumple el objetivo, en una casilla libre, con aviso
- [ ] **Habilidades** cada N movimientos: ninguna, cofre falso, invocar 2 goblins de rango 4, envenenar una adyacente, horda ×2, bloquear una casilla 3 movimientos
- [ ] **Vista:** sprite de cada jefe, barra de vida, aviso de la próxima habilidad
- [ ] El bot sabe pelear contra el jefe
- [ ] Textos en los 6 idiomas

## Hecho cuando

- [ ] `tools/dev.sh test` en verde, con tests del bloqueo al deslizar y de cada habilidad
- [ ] Bot en los 6 capítulos con jefe: el greedy gana el 1 en más del 90% y el 6 en el 30–50%; ninguna partida atascada. Cifras en el devlog
- [ ] Capturas de los 6 jefes revisadas por el `director-arte`
