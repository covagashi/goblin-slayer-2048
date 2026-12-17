# Sprint 00 · Base: agentes, documentos y bot de balance

**Estado:** terminado (2026-12-17).

## Objetivo

Dejar el repo listo para trabajar por sprints con agentes, y poder medir cualquier cambio de reglas con un bot.

## Tareas

- [x] Entrevista del rework y decisiones en `docs/game-bible.md`
- [x] `docs/roadmap.md`, `docs/sprints/` y `docs/devlog.md`
- [x] `CLAUDE.md`, `AGENTS.md` y los subagentes de `.claude/agents/` (explorador, implementador, sistemas, director-arte, revisor)
- [x] Bot de balance en `tools/balance/` (`bot.gd`, `agg.py`), que juega con el motor real
- [x] `tools/dev.sh` con `import`, `test`, `bot`, `e2e` y `fotos`; `build/` fuera de git

## Hecho cuando

- [x] `tools/dev.sh test`: 41 aprobados, 0 fallidos
- [x] `tools/dev.sh bot greedy none 10` reproduce el muro: 0% de victorias, muerte por la horda
