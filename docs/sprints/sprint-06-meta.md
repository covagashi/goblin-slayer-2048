# Sprint 06 · Estrellas, desbloqueos y migración

**Estado:** terminado (2026-12-17).

## Objetivo

Cambiar la meta-progresión de mejoras de stats con XP a desbloqueos con estrellas, sin que ningún jugador actual pierda lo que pagó.

## Contexto

- `docs/game-bible.md`, «Meta-progresión»
- `src/core/goblin_db.gd` (`PERMANENT_UPGRADES`), `src/features/upgrades/`, `src/autoload/` (guardado), `src/features/leaderboard/`

## Tareas

- [x] **Fuera las mejoras de stats:** Fortaleza, Hoja afilada, Amuleto, Vigilancia, Sabiduría y Bolsillos (Piel gruesa ya salió en el 01). Fuera la XP como moneda
- [x] **Desbloqueos con estrellas:** Poción y Espada de serie; Escudo 2★, Bomba 3★, Veneno 4★, Cuerda 5★, Pergamino de fuego 7★. Pantalla nueva en lugar de la de mejoras
- [x] **Migración:** se mantienen los objetos desbloqueados, se descarta la XP, se borra la partida en curso y los récords pasan a una tabla «clásica» de solo lectura. Versión nueva del guardado
- [x] Textos en los 6 idiomas

## Hecho cuando

- [x] `tools/dev.sh test` en verde, con un test que carga un guardado antiguo (con XP, mejoras, objetos y récords) y comprueba la migración
- [x] Bot por los 6 capítulos con los desbloqueos que tendría según sus estrellas: ningún capítulo queda imposible sin un desbloqueo concreto

## Notas de cierre

- Con el bot greedy, comprar Veneno o Pergamino de fuego baja la tasa de victoria. Se está investigando la causa; de momento el bot no los compra salvo con `GOBLIN_BOT_BUY_ALL=1`.
