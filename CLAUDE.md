# Goblin Shift

Un 2048 de 4×4 para móvil, en vertical y con el dedo: fusionar goblins es atacarlos, matarlos da oro y progreso, y los que siguen vivos te pegan cada pocos movimientos. Historia en 6 capítulos con jefe e Infinito como modo de récord. Arte pixel propio. Lo desarrolla una sola persona.

Comandos (`tools/dev.sh`):
- `test`: tests headless del motor.
- `bot [random|greedy] [none|all|all_noskin|campaign] [n]`: el bot de balance juega n partidas con el motor real y resume victorias, duración, causas de muerte, XP, oro y tiendas. Escribe en `build/balance/`.
- `import`: reconstruye la caché de clases si un script no encuentra `GridEngine` o `RunState`.
- `e2e`: `tools/e2e.sh`.
- `fotos`: capturas de QA con `tools/screenshot.sh`.

Capturas de tienda: `godot -- qa=store_shots` (ver `store/README.md`). Arte: `tools/generate_*.py` y `tools/verify_pixel_art.py`. Sonido: `tools/generate_sfx.py`. Textos: `assets/i18n/translations.csv` (inglés, español, portugués de Brasil, francés, alemán e italiano). En el código solo van claves, y toda clave nueva lleva los 6 idiomas.

Diseño: `docs/game-bible.md` (manda sobre el código). Reglas con las cifras del motor: `docs/reglas.md`. Plan: `docs/roadmap.md`.

## Cómo trabajamos: por sprints

Cada sprint es un archivo en `docs/sprints/`. Entre sprints se hace `/clear` para empezar con contexto limpio.

**Al empezar una sesión:**
1. Lee este archivo.
2. Lee `docs/sprints/README.md` para saber qué sprint está activo.
3. Lee el archivo del sprint activo y la última entrada de `docs/devlog.md`.
4. Lee solo los archivos que el sprint indica en «Contexto». No explores el repo entero.

**Al terminar una sesión, aunque el sprint no esté completo:**
1. Marca las tareas hechas en el archivo del sprint.
2. Escribe una entrada nueva arriba del todo en `docs/devlog.md`: qué se hizo, qué se verificó (con las cifras del bot si se tocaron reglas), qué queda y problemas encontrados.
3. Si el sprint terminó, cambia su estado en `docs/sprints/README.md` y activa el siguiente.

## Decisiones fijas

| Tema | Decisión |
|---|---|
| Motor | Godot 4.7.1 (`godot` en `/opt/homebrew/bin`), renderer Compatibility (GLES3). GDScript con tipado estricto |
| Plataformas | iOS y Android, vertical, viewport 393×852 |
| Motor del juego | `src/core/` es lógica pura (`grid_engine`, `run_state`, `goblin_db`, `game_config`). La vista reproduce los eventos que devuelve el motor. El rework amplía el motor, no lo reescribe |
| Diseño | Lo decidido en la entrevista del 2026-12-17 está en `docs/game-bible.md`. Si algo cambia, se cambia allí primero, con fecha |
| Balance | Ningún cambio de reglas se da por bueno sin pasar el bot (`tools/dev.sh bot`) y apuntar sus cifras en el devlog |
| Guardado | Si cambia el formato, se sube la versión y se migran las partidas antiguas o se descartan como dice la game bible |
| Textos | Claves en `translations.csv` con los 6 idiomas; comentarios del código en inglés, como el código actual |

## Agentes: quién hace qué

La sesión principal es **Opus en esfuerzo `medium`**: dirige y orquesta. Guarda el contexto del juego, decide el sprint, reparte tareas, revisa resultados y escala cuando hace falta. No pica todo el código.

| Quién | Para qué |
|---|---|
| Opus `medium` (principal) | Dirección del día a día, reparto y revisión |
| Sonnet `medium` | Implementación normal: pantallas, UI, contenido, textos |
| Sonnet `high` | Sistemas complejos (motor, jefes, capítulos, guardado) o tareas que ya fallaron una vez |
| Haiku `low` | Explorar el repo, buscar referencias, inventariar assets o claves, leer logs y salidas del bot |
| Opus `high`/`xhigh` (subagente) | Arquitectura, dirección artística, balance delicado, revisión final |

Los subagentes están definidos en `.claude/agents/` con su modelo y esfuerzo: `explorador` (Haiku `low`, solo lee), `implementador` (Sonnet `medium`), `sistemas` (Sonnet `high`), `director-arte` (Opus `xhigh`, decide y no edita) y `revisor` (Opus `high`, no edita). Se llaman por su nombre; para un caso suelto (p. ej. un bug que falló dos veces y pasa a Opus `high`) se lanza uno general con el modelo y el esfuerzo indicados.

Según el sprint:

- **Diseño o arte:** el principal coordina, pero decide un Opus `xhigh` (o el principal sube su esfuerzo). La visión artística no se reparte entre varios agentes.
- **Reglas, motor o sistemas:** implementa Sonnet `high`; revisa Opus. El balance se juzga con las cifras del bot, no a ojo.
- **Contenido, pantallas y UI:** Sonnet `medium`/`high`, con el estilo pixel actual.
- **Bugs:** primero Sonnet; si falla dos veces, Opus `high`.
- **Refactor o auditoría grande:** varios subagentes en paralelo, cada uno con sus archivos.
- **Pulido y capturas de tienda:** Opus `high`/`xhigh` revisa capturas y *game feel*; Sonnet corrige.

Reglas:

1. Un solo agente escribe en cada archivo o escena.
2. Paralelismo solo para tareas independientes.
3. Antes de programar, el principal fija objetivo, archivos permitidos y criterio de terminado, y se lo da al subagente.
4. Ningún subagente cambia arte, arquitectura, reglas o alcance sin aprobación del principal.
5. Todo cambio importante se verifica ejecutando el juego: tests, bot o capturas.
6. El principal revisa el diff y el resultado real, no solo el resumen del subagente.
7. Si una tarea falla dos veces, se sube de modelo o de esfuerzo; no se repite igual.
8. `ultracode` y los workflows multiagente quedan apagados salvo auditorías o migraciones grandes.
