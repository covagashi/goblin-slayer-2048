# Roadmap del rework de Goblin Shift

El qué y el porqué están en la [game bible](game-bible.md). Aquí va el orden. El estado de cada sprint está en [sprints/README.md](sprints/README.md).

**La idea central:** que se entienda de dónde viene el daño y que cada capítulo sea una partida corta que apetezca repetir.

## Fases

| Fase | Qué trae | Sprints | Hito al terminar |
|---|---|---|---|
| A · Base | Agentes, documentos, bot de balance en el repo, `tools/dev.sh` | 00 | Se puede medir cualquier cambio con el bot |
| B · Reglas y bugs | Cofre por empuje, niveles solo por muertes, tope de horda configurable, tope de fusión desde 32, tienda sin re-roll y con 1 poción, sin partidas atascadas | 01 | Sin mejoras, la Historia actual deja de ser un muro en el movimiento 45–60 |
| C · Legibilidad | Aviso de horda con daño previsto, líneas del golpe, vida siempre visible, Bomba en lugar de la Antorcha | 02 | Un jugador nuevo sabe de dónde le viene el daño sin leer las reglas |
| D · Capítulos | Datos de capítulo, objetivos, selección de capítulo, estrellas; después los jefes y el tutorial | 03, 04, 05 | Los 6 capítulos se pueden jugar de principio a fin, con el 1 como tutorial |
| E · Meta | Estrellas como moneda, desbloqueos, fuera las mejoras de stats, migración de guardados | 06 | Un jugador antiguo actualiza sin perder lo que pagó |
| F · Infinito | Reglas nuevas, horda que escala, hitos con estrellas y pieles, desbloqueo tras el capítulo 3 | 07 | Infinito es el modo de récord con todo lo desbloqueado |
| G · Publicar | Traducciones en 6 idiomas, reglas.md y Cómo jugar reescritos, ajuste final con el bot, TestFlight; después, capturas con estilo propio para App Store y Google Play | 08, 09 | Versión y fichas de tienda listas en iOS y Android |

## Orden y dependencias

`00` → `01` → `02` → `03` → `04` → `05` → `06` → `07` → `08` → `09`

- El 01 va primero porque arregla el muro que hace imposible ganar, y porque todo lo demás se ajusta encima de esas reglas.
- El 02 va antes que los capítulos: el tutorial del 05 enseña lo que el 02 hace visible.
- El 03 deja los capítulos jugables con objetivo y sin jefe. El 04 añade el jefe a los 6 a la vez.
- El 06 necesita las estrellas del 03 y los capítulos cerrados para fijar los costes.
- El 07 puede ir en paralelo al 06 si cada uno toca sus archivos.
- El 09 va el último: las capturas enseñan el juego terminado (jefes, capítulos, aviso de horda).

## Cómo se mide cada fase

Cada sprint termina con `tools/dev.sh test` en verde y una pasada del bot (`tools/dev.sh bot greedy …` y `random …`) cuyas cifras se apuntan en el devlog. Los objetivos numéricos están en la game bible, en «Cómo sabemos que funciona».
