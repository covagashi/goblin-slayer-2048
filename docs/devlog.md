# Devlog de Goblin Shift

Entradas de la más reciente a la más antigua. Cada sesión añade una arriba.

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
