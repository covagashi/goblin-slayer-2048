# Sprint 03 · Capítulos con objetivo y estrellas

**Estado:** terminado (2026-12-17).

## Objetivo

Que la Historia sean 6 capítulos jugables, cada uno con su objetivo y sus estrellas. El jefe llega en el sprint 04: de momento, cumplir el objetivo gana el capítulo.

## Contexto

- `docs/game-bible.md`, «Historia: seis capítulos»
- `src/core/run_state.gd`, `grid_engine.gd` (spawn por nivel), `game_config.gd`, `src/autoload/` (guardado), `src/features/menu/`, `src/features/hud/`, `src/features/gameover/`

## Tareas

- [x] **Datos de capítulo** (un recurso o JSON por capítulo): objetivo, tabla de spawns, tope de horda, intervalo de horda, tiendas (en qué movimientos o condiciones), límite de movimientos para la tercera estrella
- [x] **Objetivos:** matar N, abrir N cofres, comprar N veces, crear un rango, sobrevivir a N hordas. Progreso visible en el HUD
- [x] **La partida de capítulo:** empieza con vida llena y un tablero preparado. Al ganar, pantalla de resultado con estrellas; al perder, reintentar o volver
- [x] **Selección de capítulo:** los 6, bloqueados hasta ganar el anterior, con sus estrellas. Infinito, bloqueado hasta ganar el 3
- [x] **Guardado:** capítulo en curso, capítulos ganados y mejores estrellas. Versión nueva de la partida
- [x] El bot juega capítulos (`tools/dev.sh bot greedy cap:<n>`)
- [x] Textos en los 6 idiomas

## Fuera

Jefes (04), tutorial (05), gastar estrellas (06).

## Hecho cuando

- [x] `tools/dev.sh test` en verde
- [x] Bot greedy y aleatorio en los 6 capítulos: cifras de victoria y duración en el devlog, con el capítulo 1 por encima del 90% para el greedy
