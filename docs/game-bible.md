# Game bible de Goblin Shift

La fuente de verdad del diseño. Lo que está aquí manda sobre el código. Cuando el código ya lo cumple, [reglas.md](reglas.md) lo cuenta con las cifras exactas del motor. Si cambia una decisión, se cambia aquí, con la fecha, antes de tocar el código.

## En una frase

Un 2048 de 4×4 donde fusionar es atacar: cada fusión daña al goblin que nace, matarlo da oro y progreso, y los goblins que siguen vivos en el tablero te pegan cada pocos movimientos.

## Pilares

1. **Matar goblins es la esencia.** Toda regla nueva tiene que dar más formas de matar o más razones para hacerlo. Si no lo hace, no entra.
2. **Se entiende mirando.** El jugador ve cuánta vida tiene cada goblin, cuándo llega la horda y cuánto le va a quitar. Nada importante va escondido en números.
3. **Partidas cortas, reintento barato.** Un capítulo dura 8–12 minutos y se guarda en cualquier momento. Perder cuesta un capítulo, no la campaña.
4. **Se crece en opciones, no en números.** La meta-progresión desbloquea objetos, capítulos y cosas que ver; no mejora estadísticas.

## Bucle

- **Jugada:** deslizar, fusionar, dañar o matar, recoger oro. Después nace una ficha nueva y la cuenta atrás de la horda avanza.
- **Capítulo:** cumplir el objetivo, aparece el jefe, matarlo y sacar 1–3 estrellas.
- **Campaña:** las estrellas desbloquean objetos de la tienda, ganar un capítulo abre el siguiente, ganar el 3 abre Infinito.

## Reglas que cambian con el rework

Todo lo que no aparece aquí sigue como en [reglas.md](reglas.md).

| Regla | Antes | Después |
|---|---|---|
| Cofre | Se abre tocándolo o empujándole un goblin | **Solo empujándole un goblin.** Sigue durando 3 movimientos |
| Vida de los goblins | Solo con la Antorcha (barra, sin número) | **Siempre visible** en la ficha. La Antorcha desaparece |
| Aviso de horda | Cuenta atrás y brillo rojo a 3 movimientos | Cuenta atrás **con el daño previsto** ("3 movimientos · −5 HP", con tope y escudo aplicados). En el golpe, una línea de cada goblin a tu barra de vida con su daño |
| Tope de daño de la horda | 8 fijo | **Por capítulo**: 3, 4, 5, 6, 7 y 8. En Infinito sube con el número de golpe |
| Niveles | +1/+2/+3 por crear un 8/16/32, y +1 cada 10 muertes | **Solo +1 cada 10 muertes.** En capítulos, la tabla de spawns la fija el capítulo |
| Tope `vida − 1` de la fusión | Desde el rango 8 | **Desde el rango 32.** Con daño extra, 4+4 y 8+8 pueden matar |
| Tienda | Aparece al cruzar un nivel múltiplo de 5. Las ofertas cambian cada vez que la abres | **2–3 tiendas por capítulo**, colocadas por diseño. Ofertas **fijas al aparecer**, con **1 Poción como mucho** |
| Bomba (nueva) | — | Ocupa el hueco de la Antorcha. Un uso: eliges casilla, 3 de daño a ese goblin y 1 a los adyacentes |
| Mejoras permanentes de stats | 7 mejoras compradas con XP | **Eliminadas**, Piel gruesa incluida |

## Historia: seis capítulos

Cada capítulo es una partida independiente: vida llena, tablero preparado, un objetivo y después el jefe. Si mueres, repites ese capítulo. Los números son el primer borrador; se ajustan con el bot.

| Cap. | Enseña | Objetivo antes del jefe | Jefe (vida) | Habilidad cada N movimientos | Tope horda |
|---|---|---|---|---|---|
| 1 | Fusionar, matar, horda (tutorial) | Mata 10 goblins | Jefe Mocoso (12) | Ninguna | 3 |
| 2 | Cofres, oro y tienda | Abre 2 cofres y compra 1 vez | Tesorero (18) | Esconde un cofre falso (−HP si lo empujas) | 4 |
| 3 | Goblins grandes | Crea un 32 | Chamán (24) | Invoca 2 goblins de rango 4 | 5 |
| 4 | Veneno o casillas bloqueadas | Sobrevive a 4 hordas | Envenenador (30) | Envenena una ficha adyacente | 6 |
| 5 | Presión de la horda | Mata 30 goblins | Señor de la guerra (36) | La siguiente horda pega ×2 | 7 |
| 6 | Todo junto | Crea un 128 | Rey Goblin (50) | Bloquea una casilla 3 movimientos | 8 |

**Jefe.** Es una ficha que no se fusiona ni se mueve; el resto de fichas choca contra ella. Cada fusión que ocurre en una casilla adyacente le quita el daño de fusión. Cada N movimientos usa su habilidad. Matarlo gana el capítulo.

**Estrellas.** ★ por ganar, ★ por ganar con más de la mitad de la vida, ★ por ganar en menos de N movimientos (N por capítulo).

**Tutorial.** El capítulo 1 es el tutorial: una regla por paso, con un texto corto y un tablero preparado. Lo que aparece después (veneno, jefe, Bomba…) se explica con un mensaje la primera vez que sale.

## Infinito

Se desbloquea al ganar el capítulo 3. Usa las mismas reglas y objetos que Historia, sin jefes y sin final. La horda escala con el número de golpe. Da estrellas por hitos de récord (crear un 128, crear un 256, sobrevivir a 20 hordas…) y pieles cosméticas como recompensa.

## Meta-progresión

- Moneda: **estrellas**. 18 en Historia y las que se ganan en Infinito.
- De serie: **Poción y Espada**.
- Con estrellas: Escudo 2★, Bomba 3★, Veneno 4★, Cuerda 5★, Pergamino de fuego 7★.
- Los capítulos se abren ganando el anterior, no con estrellas.
- Pieles: hitos de Infinito.

**Migración de jugadores actuales**
- Los objetos ya desbloqueados con XP se mantienen.
- La XP se descarta.
- La partida en curso se borra.
- Los récords pasan a una tabla «clásica» de solo lectura.

## Cómo sabemos que funciona

Se mide con `tools/dev.sh bot`. Punto de partida (2026-12-17, 300 partidas por fila, Historia de una sola partida, antes del rework):

| | Sin mejoras | Con todas las mejoras |
|---|---|---|
| Victorias (bot greedy) | 0% | 88% |
| Movimientos, mediana | 60 | 199 |
| Causa de fin | 100% horda | 12% partida atascada por Piel gruesa |
| XP por partida | 60 | 1.507 |

Objetivos del rework (se ajustan cuando haya capítulos):
- El bot greedy gana el capítulo 1 en más del 90% de las partidas y el 6 en el 30–50%.
- Jugar bien importa: el bot greedy gana bastante más que el aleatorio en todos los capítulos.
- Un capítulo dura 150–300 movimientos (unos 8–12 minutos).
- Ninguna partida termina atascada.

## Fuera de alcance

- Reescribir el motor (`grid_engine`): se amplía, no se rehace.
- Arte nuevo más allá de jefes, Bomba, iconos de estrellas y pantallas nuevas.
- Monetización.

## Registro de decisiones

| Fecha | Decisión |
|---|---|
| 2026-12-17 | El rework ataca la curva y la meta-progresión. Lo que más falla es la legibilidad: no se entiende cuándo te hacen daño ni cuándo llega la horda, y no hay tutorial |
| 2026-12-17 | «Básico» significa no rehacer el motor. Se permiten sistemas nuevos encima |
| 2026-12-17 | Se mantienen 4×4, fusionar daña y matar recompensa, y la horda periódica. Lo demás se puede cambiar |
| 2026-12-17 | Historia por capítulos con jefe; Infinito, modo de récord desbloqueado tras el capítulo 3 |
| 2026-12-17 | Meta-progresión de contenido con estrellas. Las mejoras de stats se eliminan |
| 2026-12-17 | El cofre solo se abre empujándolo. Abrirlo tocándolo era intencionado (`game.gd:371`), no un bug |
| 2026-12-17 | Se pueden romper los guardados, con la migración descrita arriba |
| 2026-12-17 | Todas las reglas de la tabla «Reglas que cambian» (preguntas 10–30 de la entrevista) |
