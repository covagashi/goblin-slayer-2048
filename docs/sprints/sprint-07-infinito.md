# Sprint 07 · Infinito con las reglas nuevas

**Estado:** terminado (2026-12-17).

## Objetivo

Que Infinito sea el modo de récord: mismas reglas y objetos que Historia, sin jefes, con una horda que escala y hitos que dan estrellas y pieles.

## Contexto

- `docs/game-bible.md`, «Infinito»
- `src/core/run_state.gd`, `grid_engine.gd` (bonus de vida e intervalo por nivel en Infinito), `src/features/leaderboard/`, pieles en `assets/sprites/`

## Tareas

- [x] **Horda que escala** por número de golpe (tope e intervalo), en lugar del escalado por nivel
- [x] **Tiendas** con la cadencia nueva
- [x] **Hitos:** crear un 128, crear un 256, sobrevivir a 20 hordas, etc. Cada uno da estrellas una vez; algunos dan una piel
- [x] **Récords nuevos** de Infinito (puntuación y hordas superadas)
- [x] Desbloqueo al ganar el capítulo 3
- [x] Textos en los 6 idiomas

## Hecho cuando

- [x] `tools/dev.sh test` en verde
- [x] Bot greedy en Infinito con todos los desbloqueos: la partida termina siempre (no hay cura infinita) y dura más que un capítulo. Cifras en el devlog
