# Sprint 02 · Que se vea de dónde viene el daño

**Estado:** terminado (2026-12-17).

## Objetivo

Que un jugador nuevo entienda, sin leer las reglas, que los goblins vivos le pegan, cuándo y cuánto.

## Contexto

- `docs/game-bible.md`, pilar 2 y «Reglas que cambian»
- `src/features/hud/hud.gd` (cuenta atrás de la horda, hacia las líneas 98–112 y 218–226), `src/features/game/game.gd`, `src/features/board/board.gd` (eventos), `tile_view.gd`
- `src/features/shop/`, `src/core/goblin_db.gd` (objetos), la cuerda como modelo para elegir casilla
- `assets/i18n/translations.csv`

## Tareas

- [x] **Daño previsto:** junto a la cuenta atrás, «⚔ N movimientos · −X HP», calculado como el motor (suma, tope y escudo)
- [x] **El golpe se ve:** al atacar la horda, una línea de cada goblin a la barra de vida con su daño flotando
- [x] **Vida siempre visible:** número o corazones pequeños en cada goblin; fuera la Antorcha (tienda, desbloqueo y partidas guardadas que la tengan)
- [x] **Bomba:** objeto nuevo en la tienda. Un uso, elegir casilla, 3 de daño al goblin y 1 a los adyacentes. Icono, texto y sonido
- [x] Textos nuevos en los 6 idiomas

## Fuera

El tutorial y los mensajes de primera vez (sprint 05).

## Hecho cuando

- [x] `tools/dev.sh test` en verde, con test de la Bomba y de que el daño previsto coincide con el real
- [x] Capturas (`tools/dev.sh fotos`) del aviso con daño, del golpe con líneas y de la vida en fichas de rango 2 a 128, revisadas por el `director-arte`
