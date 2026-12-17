# Reglas de Goblin Shift

Las reglas del juego tal como están en el motor, con sus cifras. Salen del código (`grid_engine`, `goblin_db`, `run_state`, `game_config`, `chapter_data`, `endless_data`) y de los datos (`data/chapters/*.json`, `data/endless.json`), no del resumen de «Cómo jugar». El diseño y el porqué están en la [game bible](game-bible.md): si algo no coincide, manda la bible y hay que revisar este archivo.

## Resumen

Goblin Shift es un 2048 de 4×4: deslizas, fusionas goblins del mismo rango y el goblin que nace recibe daño. Si muere, da puntos y oro; si sobrevive, se queda en el tablero con la vida que le queda. Cada cierto número de movimientos la horda te golpea: cada goblin vivo te quita vida.

- **Historia** son seis capítulos. Cada uno es una partida independiente con un objetivo; cumplirlo hace aparecer al jefe y matarlo gana el capítulo (1 a 3 estrellas).
- **Infinito** no tiene victoria ni jefes: es un modo de récord con su propia curva de horda. Se abre al ganar el capítulo 3.
- Las estrellas ganadas abren objetos de la tienda. No hay XP ni mejoras de estadísticas: crecer es tener más opciones, no más números.
- Un Goblin(256) no se fusiona con nadie y no gana nada por sí solo.

## Tablero y controles

**Gesto.** Se desliza sobre el tablero. Si al soltar el gesto pasa de 24 px es un deslizamiento; si pasa de 48 px durante el arrastre se confirma en ese momento. Por debajo de 24 px es un toque. Manda el eje con más recorrido. En escritorio el ratón emula el dedo; no hay teclas de dirección.

**Qué cuenta como movimiento.** Un deslizamiento que cambie el tablero. Después de él: nace una ficha, avanzan los contadores de cofre y tienda, puede atacar la horda, se mira si se cumplió el objetivo y se guarda la partida. Un deslizamiento que no mueve nada no suma movimiento ni genera ficha. Si el tablero está sin ninguna ficha, el deslizamiento hace nacer una (ese caso no cuenta como movimiento), así que la partida nunca queda ignorando deslizamientos.

**Lo que no es un movimiento** (no genera ficha, no avanza la horda ni ningún contador): usar la Cuerda, usar la Bomba, comprar en la tienda y encender o apagar el Veneno y el Pergamino de fuego.

**Fusión.** Como en 2048: las fichas viajan hasta chocar, dos goblins del mismo rango se funden una sola vez por deslizamiento y el rango nuevo es el doble. Cuatro Goblin(2) en fila dan dos Goblin(4), no un 8. Una ficha recién creada no se vuelve a fusionar en ese mismo deslizamiento. Los Goblin(256) no se fusionan.

Cofres y tiendas se deslizan y no se fusionan entre sí. Una tienda entre dos goblins iguales impide su fusión. Un cofre entre dos iguales se abre con el primero y el segundo no se fusiona en ese paso. El jefe y las casillas bloqueadas son muros (ver «Jefes»).

## Daño de la fusión

El daño base de cada fusión es **2**. La Espada suma +1 (máximo posible: 3). El resultado de la fusión nace con la vida de su rango menos ese daño.

Si el resultado es de rango **32 o superior**, el daño se recorta a `vida − 1`: ese goblin queda siempre con al menos 1 HP en la fusión que lo crea. Por debajo de 32 no hay recorte, así que con la Espada 4+4 puede matar al Goblin(8). Después de la fusión, el Veneno o el Pergamino de fuego (si están encendidos) pueden matar al superviviente, en la misma jugada o en las siguientes.

| Fusión | Vida del resultado | Con daño 2 | Con daño 3 (Espada) |
|---|---|---|---|
| 2+2 → 4 | 2 | Muere | Muere |
| 4+4 → 8 | 4 | Vive con 2 HP | Vive con 1 HP |
| 8+8 → 16 | 8 | Vive con 6 HP | Vive con 5 HP |
| 16+16 → 32 | 15 | Vive con 13 HP | Vive con 12 HP |
| 32+32 → 64 | 25 | Vive con 23 HP | Vive con 22 HP |
| 64+64 → 128 | 40 | Vive con 38 HP | Vive con 37 HP |
| 128+128 → 256 | 60 | Vive con 58 HP | Vive con 57 HP |

La vida de cada rango es siempre la de la tabla de abajo (`GoblinDB.goblin_stats`): ningún modo ni el nivel la modifican. Está siempre visible en la ficha (barra arriba y número con corazón abajo a la izquierda: blanco con la vida llena, rojo si está herido).

## Puntos, oro y racha

**Puntos.** Si la fusión mata: el rango del resultado (2+2 suma 4). Si el resultado sobrevive: la mitad entera del rango (crear un 16 suma 8; el 256 suma 128). Si lo mata el Veneno o el Pergamino: el rango que tenía al morir.

**Oro al matar**, según el rango del muerto:

| Rango | Vida | Oro | Daño a la horda |
|---|---|---|---|
| 2 | 1 | 2 | 1 |
| 4 | 2 | 4 | 1 |
| 8 | 4 | 8 | 2 |
| 16 | 8 | 15 | 2 |
| 32 | 15 | 25 | 3 |
| 64 | 25 | 40 | 3 |
| 128 | 40 | 60 | 4 |
| 256 | 60 | 100 | 4 |

Un goblin dorado (1% de los que nacen) multiplica por 10 solo ese oro de muerte; si cualquiera de los dos padres era dorado, el superviviente también lo es.

**Oro extra**

- Botín: solo si la fusión mata, 15% de probabilidad, +10. El Veneno y el fuego no tiran botín.
- Cofre: +20, solo al empujarle un goblin.
- Hitos de rango, una vez por partida: el primer Goblin(32) da +50; el primer Goblin(128), +200. Cuentan al crearlos, aunque fueran a morir.
- Racha: con racha 2 o más, `redondeo(oro de las muertes de este movimiento × (racha − 1) × 0,10)`. El oro dorado entra en la cuenta antes del porcentaje.

**Racha.** Cada movimiento con al menos una muerte sube la racha en 1 (aunque mates varios a la vez); un movimiento sin muertes la pone a 0. Desde 2 sale el cartel «¡MASACRE ×N!» unos 1,6 s. La Cuerda no la toca.

**Inicio de partida.** 20 HP, 10 de oro, nivel 1 y el tablero preparado del capítulo (dos fichas en Infinito). El **nivel** sube solo por muertes (+1 cada 10) y es una cifra de progreso: no cambia la vida de los goblins, ni la tienda, ni la horda, ni lo que nace.

## Qué nace

En **Historia** lo decide el capítulo (`spawns` y `chest_chance`, ver «Capítulos»): una tabla de pesos por rango que puede cambiar a mitad de partida (`from_move`, o `from_progress`: el avance del objetivo de 0 a 1), y la probabilidad de que la ficha nueva sea un cofre. En **Infinito** lo decide el número del próximo golpe de horda (ver «Infinito»), con un 5% de cofre. Una partida sin capítulo ni Infinito (solo pruebas) usa una tabla fija: Goblin(2) 85%, Goblin(4) 15%.

La ficha nueva nace en una casilla libre al azar; con 1% es dorada y, si no, con 5% lleva una de las 31 pieles de variante (cosmética).

## Horda

En Historia el capítulo fija el intervalo (`horde_interval`, entre 28 y 50 movimientos) y el tope de daño por golpe (`horde_cap`: 3, 4, 5, 5, 7 y 8 en los capítulos 1 a 6). En Infinito dependen del número de golpe (ver «Infinito»); el intervalo se cuenta desde el golpe anterior. Una partida sin capítulo ataca cada 15 movimientos con tope 8.

**Daño.** La suma del daño de todos los goblins vivos después de que nazca la ficha nueva, con el tope del golpe; después el Escudo resta 1 (solo a este golpe y después del tope); si la suma queda en 0 y había daño, el Escudo lo bloquea entero. Sin goblins no hay golpe. Cada vez que salta el contador cuenta como un golpe (`RunState.horde_hits`), haya daño o no; «sobrevive a N hordas» cuenta esos golpes. En Infinito el golpe que te mata no cuenta como superado (`hordes_survived()`).

**Se ve venir.** El HUD dice «N movimientos · −X HP»: X sale de la misma función que el golpe (`GridEngine.forecast_horde_damage`: suma, tope, ×2 del jefe y Escudo). Se recalcula tras cada jugada; es exacto si el movimiento que dispara la horda no cambia los goblins vivos y una estimación si los cambia. Cofres y tiendas no cuentan. Con 3 movimientos o menos el tablero se pone en aviso. Cuando cae el golpe, una línea de cada goblin llega a la barra de vida con su daño y la barra baja en ese momento (los números de cada goblin pueden sumar más que el total si el tope recorta).

Si el golpe te deja a 0 HP en el mismo movimiento en que cumplirías el objetivo (por ejemplo el golpe que completa «sobrevive a N hordas»), pierdes: la muerte se resuelve antes que la victoria.

## Tablero bloqueado

Está bloqueado cuando no hay casillas vacías ni un par de goblins iguales (de rango menor que 256) en contacto horizontal o vertical. Cofres y tiendas no sirven de fusión. Deslizar en ese estado no mueve fichas y recibes **1** de daño (nada lo evita). A 0 HP, la partida acaba aplastado: un tablero bloqueado termina la partida en, como mucho, tantos deslizamientos como HP queden. Ese intento gasta el Veneno y la caducidad de la tienda, pero no avanza la horda ni crea ficha. Si el Veneno mata y abre hueco, no hay aplastamiento.

Si el tablero está lleno pero queda una fusión posible, deslizar hacia un lado inútil no hace daño: se ignora. Con jefe y casillas bloqueadas puede haber una casilla vacía a la que ninguna ficha llega; eso cuenta como bloqueado (`is_board_locked`).

## Capítulos

Historia son seis capítulos. Cada uno es una partida independiente: vida llena (20 HP), 10 de oro, el tablero preparado (dos 2 y dos 4 que se pueden fusionar al primer deslizamiento, el mismo en los seis) y su objetivo. Los datos están en `data/chapters/chapter_<n>.json` (`ChapterData`); ajustar el balance es editar esos archivos. Un capítulo con datos inválidos no carga (`ChapterData.validate()`).

**Campos de un capítulo.** `objectives` (hay que cumplirlas todas), `spawns` (fases de pesos), `chest_chance`, `horde_cap`, `horde_interval`, `shops` (movimientos tras los que sale una tienda; 2 o 3), `boss` (ver «Jefes»), `star_moves` y `start_board`. El capítulo 1 lleva además `tutorial`.

**Objetivos.** Al cumplirlos todos aparece el jefe; matarlo gana el capítulo. Se mira al final de cada movimiento y de cada Bomba, y al cerrar una tienda en la que compraste. Si el mismo movimiento te deja a 0 HP, se pierde.

| Tipo | Cuenta | Se cumple cuando |
|---|---|---|
| `kill` | muertes de la partida (fusión, Veneno, fuego y Bomba) | `kills ≥ N` |
| `open_chests` | cofres abiertos empujándoles un goblin | `chests_opened ≥ N` |
| `buy` | compras en tiendas (cada objeto es una compra) | `purchases ≥ N` |
| `reach_rank` | rango más alto creado por una fusión, aunque muriera | `best_rank ≥ N` |
| `survive_hordes` | golpes de horda que han saltado con el jugador vivo | `horde_hits ≥ N` |

**Estrellas.** ★ por ganar; ★ por ganar con más de la mitad de la vida (estrictamente: con 20 de 20, 11 o más); ★ por ganar en `star_moves` movimientos o menos, contados desde el principio del capítulo. Se guarda la mejor marca de cada capítulo; repetir nunca la baja. El HUD enseña «movimientos jugados / `star_moves`» junto al objetivo.

**Desbloqueo.** El capítulo 1 está siempre abierto; cada uno de los siguientes se abre al ganar el anterior. Infinito se abre al ganar el 3 (o ya estaba abierto en un perfil antiguo con progreso, ver «Perfil y migración»).

**Los seis capítulos** (cifras actuales de los JSON, ajustadas con el bot):

| Cap. | Objetivo | Tope horda | Cada (mov.) | Tiendas tras el mov. | 3.ª ★ (mov.) | Qué nace (peso) | Jefe: vida y poder |
|---|---|---|---|---|---|---|---|
| 1 Cueva del Mocoso | 45 muertes | 3 | 32 | 34, 68 | 165 | 2 (60), 4 (40) | 12, ninguno |
| 2 Tesoro Podrido | 7 cofres + 1 compra | 4 | 40 | 36, 70, 140 | 140 | 2 (55), 4 (35), 8 (10); cofre 4,5% | 15, cofre falso cada 8 |
| 3 Pantano del Chamán | crear un Goblin(32) | 5 | 28 | 30, 58, 86 | 135 | 2 (94), 4 (6); cofre 4% | 33, invoca cada 9 |
| 4 Bodega del Veneno | sobrevivir a 4 hordas | 5 | 34 | 36, 72, 106 | 159 | 2 (48), 4 (35), 8 (17); cofre 4% | 24, veneno cada 8 |
| 5 Campamento de Guerra | 32 muertes | 7 | 50 | 52, 102, 152 | 156 | 2 (51), 4 (30), 8 (15), 16 (4); cofre 4% | 30, horda ×2 cada 14 |
| 6 Trono Goblin | crear un Goblin(128) | 8 | 46 | 48, 94, 140 | 162 | 2 (53), 4 (30), 8 (14), 16 (3); cofre 4% | 70, bloqueo cada 6 |

**Diferencias con la game bible** (la bible da el primer borrador; las cifras de arriba salen del bot y quedan dentro de ±30% en la vida del jefe): capítulo 2 pide 7 cofres (la bible, 5) y su jefe tiene 15 de vida (18); capítulo 3, jefe de 33 (31); capítulo 5 pide 32 muertes (30); capítulo 6, jefe de 70 (58) y menos goblins altos; capítulo 4, tope de horda 5 (la bible, 6) y más goblins de 4 y 8, para que llegue al jefe con unos 15 HP y la estrella de vida cuente. Las vidas del jefe del capítulo 4 (24) y 5 (30) son las de la bible. Los cambios sirven para que el capítulo dure más sin cambiar la dificultad.

La 3.ª estrella de cada capítulo es la de velocidad y está calibrada para que la consiga alrededor de un tercio de las victorias del bot greedy. En el capítulo 4 el objetivo (4 hordas) fija cuándo sale el jefe (movimiento 136), así que esa estrella solo se decide por lo rápido que se mata al jefe.

## Jefes

Cada capítulo acaba con un jefe (`boss` en su JSON). Es una ficha más del tablero (`BoardTile.Kind.BOSS`; su `value` es el número de capítulo y su `hp`/`max_hp`, su vida).

**Datos.** `boss: {hp, ability, every}` y, opcionales, `fake_chest_damage` (3), `summon_count` (2), `summon_rank` (4) y `block_turns` (3). `ability`: `none`, `fake_chest`, `summon`, `poison`, `double_horde` o `block`. `every` (≥ 3) son los movimientos entre un uso y el siguiente.

**Aparición.** Al cumplirse el objetivo nace en una casilla libre al azar (aviso en pantalla de ~1,9 s: la entrada se bloquea y un toque lo salta). Si el tablero está lleno queda **pendiente** y entra en cuanto se abre la primera casilla, antes de la ficha normal de ese movimiento. Aparece una sola vez.

**Es un muro.** No se mueve ni se fusiona: las fichas se detienen contra él (cada fila se desliza por tramos entre muros) y dos goblins iguales con el jefe en medio no se fusionan. No cuenta como goblin para la horda, no da oro ni puntos.

**Daño.** Cada fusión en una casilla ortogonalmente contigua le quita el daño de fusión (2 más la Espada). Las fusiones lejos no le tocan. La Bomba lo trata como a un goblin: 3 si lo eliges a él, 1 si está junto al goblin elegido. **El Veneno y el Pergamino de fuego no le afectan.** El daño de un deslizamiento se acumula y se aplica al final, una vez.

**Morir.** A 0 HP desaparece y se gana el capítulo. Si el mismo movimiento te mata, se pierde.

**Poderes.** Cuenta atrás en su ficha: baja un punto por movimiento, después de la horda de ese movimiento, y al llegar a 0 usa el poder y vuelve a `every`. Si el poder no puede aplicarse (sin sitio, sin goblin al lado) se salta y la cuenta se reinicia igual. Ningún poder puede atascar la partida.

| Poder | Efecto |
|---|---|
| `none` | Nada. |
| `fake_chest` | Pone un cofre falso, 3 movimientos de vida. Empujarle un goblin no da oro, no cuenta como cofre abierto y te quita 3 HP. Necesita 2 casillas libres. |
| `summon` | Invoca `min(2, libres − 1)` goblins de rango 4 con su vida; nunca llena la última casilla. |
| `poison` | Envenena al goblin con más vida junto al jefe. Mientras viva envenenado, cada movimiento te quita 1 HP; fusionarlo lo cura. |
| `double_horde` | La **siguiente** horda pega ×2 (después del tope y antes del Escudo). El HUD pone «×2» junto al daño previsto. |
| `block` | Bloquea una casilla libre 3 movimientos (un muro que baja cada movimiento, también al aplastar). Necesita 2 casillas libres. |

La vista (zona de ataque, rastrillo, cofre falso, insignia del veneno) está descrita en `docs/arte/jefes.md`.

## Tutorial y mensajes de primera vez

**Tutorial.** El capítulo 1 es el tutorial; no hay modo aparte. Su estado vive en la partida (`tutorial_step`: −1 sin tutorial, 0 a 6 el paso actual, 7 terminado) y los pasos los decide `TutorialGuide` (lógica pura). Pasos: 1 fusionar, 2 fusión que mata, 3 oro, 4 objetivo, 5 cuenta atrás de la horda con su daño, 6 primer golpe, 7 jefe. Un paso de acción termina al cumplirse o, si no, se da por pasado a los 8 (fusionar) o 10 (matar) movimientos; uno informativo termina con OK o a los 2–4 movimientos. Nunca bloquean el tablero y todos tienen «Saltar». Los pasos 1 y 2 usan un tablero y unos spawns preparados (`tutorial` en `chapter_1.json`) para que la fusión que mata siempre sea posible.

**Mensajes de primera vez** (`Hints`): cofre, tienda, Veneno, **interruptor del Veneno y el Pergamino**, Bomba, Cuerda, aparición del jefe y cada poder del jefe. Salen de uno en uno, nunca durante la entrada del jefe ni con un panel abierto, se guardan en el perfil al cerrarse (OK o a los 3 movimientos) y un paso del tutorial pasa por delante. El del interruptor sale la primera vez que tienes Veneno o Pergamino de fuego y señala sus iconos en la fila de objetos.

**Perfil.** `tutorial_step` y `hints_seen`. Un perfil antiguo con progreso salta el tutorial y da por vistos cofre, tienda, Veneno y Cuerda (no el interruptor, que es nuevo para todos). «Repetir tutorial» en el selector de capítulos lo vuelve a poner en esa partida sin tocar el perfil.

## Cofres, tienda y objetos

**Cofre.** Dura 3 movimientos que cambien el tablero y parpadea el último. **Solo se abre empujándole un goblin**: +20 de oro y desaparece. Tocarlo no hace nada.

**Cuándo sale la tienda.** En Historia, tras los movimientos que fija el capítulo (`shops`, 2 o 3). En Infinito, la primera tras el movimiento 30 y luego una cada 36. Si no queda casilla, no sale. Nace con 3 movimientos de vida (el contador baja al empezar el deslizamiento, así que desaparece al inicio del tercero si no entras). Tócala para entrar. Si compras algo, el tendero se va al salir; si no, sigue hasta que caduque.

**Ofertas.** Se sortean una sola vez, al aparecer la tienda, y se guardan con la ficha y en la partida guardada: abrir y cerrar no las cambia. Una tienda tiene **hasta 4 ofertas**:

- **3 huecos base.** Primero objetos abiertos que aún puedes comprar, con el hueco garantizado para la **Espada** (mientras no la tengas) y la **Poción**; el resto se sortea entre los demás abiertos (Escudo, Bomba, Cuerda). Si no llegan a 3, se rellenan con objetos cerrados (visibles, no comprables). Como mucho **1 Poción por tienda**.
- **1 hueco de objeto de efecto** (Veneno o Pergamino de fuego): si hay alguno abierto y aún no es tuyo, la tienda añade una cuarta oferta con uno de ellos. Así abrirlos nunca quita sitio a la Bomba, al Escudo ni a lo básico. Con ambos comprados o cerrados, la tienda vuelve a tener 3 ofertas. Un objeto de efecto cerrado nunca ocupa este hueco.

Puedes comprar varias cosas en la misma visita.

**Objetos**

| Objeto | Oro | Único en la partida | Efecto |
|---|---|---|---|
| Poción | 60 | No | +5 HP sin pasar del máximo. Una vez por tienda |
| Espada | 120 | Sí | +1 al daño de fusión |
| Escudo | 150 | Sí | −1 al daño de cada golpe de horda (no al aplastamiento ni al Veneno del jefe) |
| Veneno | 180 | Sí | Encendible. Cada fusión que deje un superviviente lo envenena 3 movimientos, 1 de daño al inicio de cada uno (no pega el movimiento en que se aplica) |
| Bomba | 50 | No | Un uso por copia, se acumula. Eliges un goblin: 3 de daño a él y 1 a cada goblin ortogonalmente adyacente |
| Cuerda | 200 | No | Un traslado por copia, se acumula |
| Pergamino de fuego | 250 | Sí | Encendible. Cada fusión quema el cuadrado de 3×3 alrededor (incluido el goblin recién creado): 1 de daño. Un superviviente con 1 HP muere |

**Veneno y Pergamino se encienden y se apagan.** Al comprarlos quedan **encendidos**. Tocar su icono en la fila de objetos del HUD los apaga y, otra vez, los enciende; es gratis y no es un movimiento (no pasa nada más en el tablero ni en los contadores). El estado se guarda con la partida. Motivo: quitan goblins sin fusionarlos, y eso es una trampa donde hacen falta fusiones (crear un rango, dañar al jefe) y una ayuda donde el peligro es el aplastamiento o el objetivo son muertes (ver `docs/balance-veneno-fuego.md`).

En la fila de objetos (HUD, bajo el panel de estadísticas) cada objeto abierto tiene su icono:

| Estado | Cómo se ve |
|---|---|
| Abierto y sin comprar | Icono atenuado al 25%, sin marco |
| Comprado y **encendido** (Veneno, Pergamino) | Botón con marco dorado, fondo ámbar oscuro e icono a plena opacidad |
| Comprado y **apagado** | Botón con marco gris, icono apagado al 50% y tachado con una diagonal roja |
| Espada y Escudo | Icono con su bonus al lado («+1») cuando lo tienes |

**Bomba.** Se activa con su botón (junto al de la Cuerda). Tocas un goblin para apuntar: el tablero marca el daño de cada casilla (−3 en el elegido, −1 en los vecinos); tocarlo otra vez la hace estallar. Tocar una casilla vacía, un cofre o una tienda quita el apunte pero la Bomba sigue activa; el botón otra vez cancela sin gastarla. Solo cuentan goblins (no cofres, tiendas ni diagonales). Las muertes pagan oro y puntos y cuentan para el nivel y los objetivos, pero no tiran botín ni tocan la racha. Si mata a todos, el siguiente deslizamiento hace nacer una ficha.

**Cuerda.** Eliges un goblin y luego una casilla vacía. Tocar otra ficha ocupada cancela la selección y sigues en modo Cuerda. Mientras está activa no se aceptan deslizamientos. No mueve cofres ni tiendas.

## Estrellas y desbloqueos

Las estrellas se **ganan, no se gastan**. El total es la suma de la mejor marca de cada capítulo (18 como máximo) más las estrellas de los hitos de Infinito, que se ganan una sola vez (16 en total). Cuando el total llega al número de un objeto, ese objeto queda abierto en la tienda de todas las partidas.

| Objeto | Se abre con |
|---|---|
| Poción, Espada | De serie |
| Escudo | 2★ |
| Bomba | 3★ |
| Veneno | 4★ |
| Cuerda | 5★ |
| Pergamino de fuego | 7★ |

Un jugador que gana cada capítulo con una sola estrella llega al capítulo *n* con *n − 1* estrellas: al 3 con el Escudo, al 4 con la Bomba, al 5 con el Veneno y al 6 con la Cuerda; el Pergamino pide 7★ y solo se abre repitiendo capítulos, ganando con más estrellas o con hitos de Infinito. Los capítulos no usan estrellas: se abren ganando el anterior.

El motor solo recibe el conjunto de objetos abiertos (`{id: true}`, `SaveManager.unlocked_items()`): lo usa para sortear las ofertas y el HUD para mostrar los objetos (los botones «Usar» de la Cuerda y la Bomba solo salen con el objeto abierto). Nada del perfil toca ya la vida inicial (20), el oro inicial (10), el daño base (2), el botín (15%) ni la horda.

**Pantalla «Desbloqueos»** (menú principal): el total de estrellas y una fila por objeto con su estado (abierto o «Faltan N»). Al ganar un capítulo que abre algo, el resultado lo anuncia («¡Nuevo en la tienda!»); si no, dice cuál es el siguiente y cuántas estrellas faltan.

## Infinito

Modo de récord, sin victoria, jefes ni capítulo. Usa las mismas reglas y objetos que Historia. Los números salen de `data/endless.json` (`EndlessData`).

**Horda por número de golpe.** El golpe *n* usa el tope e intervalo de la última fase con `from_hit` ≤ *n*; la última sigue para siempre. El intervalo se cuenta desde el golpe anterior.

| Desde el golpe | Tope de daño | Intervalo (mov.) |
|---|---|---|
| 1 | 3 | 34 |
| 3 | 4 | 34 |
| 5 | 5 | 32 |
| 8 | 6 | 32 |
| 11 | 7 | 30 |
| 15 | 8 | 30 |
| 20 | 9 | 28 |
| 26 | 10 | 26 |
| 33 | 11 | 24 |
| 41 | 12 | 22 |

**Qué nace** (por el número del próximo golpe; más 5% de cofre):

| Desde el golpe | Goblin(2) | 4 | 8 | 16 |
|---|---|---|---|---|
| 1 | 88% | 12% | — | — |
| 8 | 80% | 15% | 5% | — |
| 15 | 70% | 22% | 6% | 2% |
| 25 | 50% | 30% | 15% | 5% |

**Tiendas.** Primera tras el movimiento 30 y luego cada 36. Mismas ofertas que en Historia (con el hueco de objeto de efecto).

**Hitos.** Ocho. Cada uno da sus estrellas **una sola vez** por perfil y suma al total de desbloqueos; se comprueban al terminar cada jugada y, si varios caen a la vez, el aviso los muestra uno tras otro.

| Hito | Estrellas | Piel |
|---|---|---|
| Elimina 100 goblins | 1 | — |
| Sobrevive a 10 hordas | 1 | — |
| Crea un Goblin 128 | 2 | Brasa |
| Elimina 300 goblins | 2 | Escarcha |
| Sobrevive a 20 hordas | 2 | Violeta |
| Llega a 3000 puntos | 2 | — |
| Crea un Goblin 256 | 3 | Real |
| Sobrevive a 30 hordas | 3 | Ceniza |

**Pieles.** Cosmético puro (`GoblinSkins`): Clásica (de serie), Brasa, Escarcha, Violeta, Real y Ceniza. Cada hito de piel la abre para siempre; se elige en la pantalla de Hitos (botón de la corona del menú, con Infinito abierto) y se guarda en el perfil. Un shader tiñe solo la piel verde de los goblins normales (no a los dorados ni a los de variante). `sprite_dir` de cada piel (vacío ahora) permite sustituir el tinte por sprites propios por rango.

**Récords.** Al terminar la partida se guarda una entrada en dos tablas locales de las 10 mejores: por puntuación y por hordas superadas. El desempate es el otro número y después la entrada más antigua. El resultado dice si es récord y qué hitos se ganaron.

## Modos, récords y partida guardada

**Historia.** Se entra por la selección de capítulos: cada tarjeta muestra el número, el nombre, el objetivo y las estrellas ganadas (o un candado). Al ganar, el resultado enseña las tres estrellas, cuáles se ganaron y si es mejor marca, y ofrece el siguiente capítulo, repetir o volver. Al perder: reintentar o volver.

**Infinito.** La partida acaba cuando mueres.

**Récords.** De arriba abajo: Infinito por puntuación, Infinito por hordas superadas y la tabla «Clásica» (los 10 mejores tiempos de la Historia antigua, de solo lectura; solo sale si tiene entradas).

**Continuar.** La partida se guarda tras cada jugada resuelta, al usar la Cuerda o la Bomba, al encender o apagar un objeto, al abrir un cofre, al cerrar la tienda y al pasar la app a segundo plano. Volver al menú no la borra; ganar o morir sí. El tiempo sigue desde donde iba.

**Partida guardada: formato versión 9.** Trae el modo y el capítulo (0 sin capítulo, 1 a 6) con sus contadores (`chests_opened`, `purchases`, `best_rank`, `horde_hits`), `horde_last` (el movimiento del último golpe, que Infinito necesita para reanudar la cuenta atrás), las ofertas de cada tienda (hasta 4), las Bombas y Cuerdas, el jefe (`boss`: fase, cuenta atrás y ×2; fichas de jefe y casillas bloqueadas; marcas de cofre falso y veneno) y el paso del tutorial. **Desde la versión 9, `poison` y `fire` significan «encendido»**: el objeto comprado va en `items` y la bandera dice si está encendido (comprado y apagado se guarda como `items` con el objeto y la bandera a falso). Al cargar, una bandera encendida sin el objeto en `items` se ignora.

- Las partidas de **versión 7 y 8** se cargan tal cual: lo que tuvieran comprado vuelve encendido, como siempre fue. Una de Infinito de versión 7 se descarta (su horda iba por nivel). Las versiones 1 a 6 y las futuras (10+) se descartan.
- Se valida que haya como mucho un jefe, que su número sea el del capítulo, su vida entre 1 y la máxima, que la fase `ALIVE` coincida con tener ficha de jefe, que la cuenta atrás no pase de `every` y que ninguna tienda lleve más de 4 ofertas.
- Una partida guardada rota (casilla repetida, rango imposible, goblin muerto, oferta desconocida, contador negativo, capítulo inexistente, versión desconocida) se descarta y Continuar empieza el capítulo 1.
- Los objetos abiertos no se guardan con la partida: al continuar se leen del perfil (las estrellas nunca bajan).

## Perfil y migración

El perfil guarda `profile_version` (2), las mejores estrellas de cada capítulo (`chapter_stars`; un capítulo está ganado si tiene entrada), `classic_records`, `legacy_unlocks`, `endless_granted`, `tutorial_step`, `hints_seen`, `milestones_done`, `selected_skin` y las tablas `endless_scores` y `endless_hordes`. Las últimas son opcionales: un perfil sin ellas carga vacío. Al cargar se descartan entradas inválidas, hitos y pieles desconocidos o cerrados.

Un perfil sin `profile_version` es de la versión 1 (XP y mejoras) y se migra una sola vez (`SaveManager._migrate_profile()`):

- **Se mantienen** los objetos abiertos con XP (Escudo, Bomba, Veneno, Cuerda y Pergamino), aunque no lleguen al número de estrellas (`legacy_unlocks`). El desbloqueo de la Antorcha no se devuelve.
- **Se descartan** la XP y las mejoras de estadísticas (sin reembolso).
- **Se borra** la partida en curso.
- **Los récords** del `leaderboard` antiguo pasan a `classic_records`, de solo lectura.
- **Infinito** queda abierto para todo perfil con algún progreso antiguo; un jugador nuevo lo abre ganando el capítulo 3.
- Un perfil con progreso antiguo salta el tutorial y da por vistos cofre, tienda, Veneno y Cuerda.

Un jugador sin archivo no escribe nada hasta su primer guardado.

## Idioma y audio

El primer arranque usa el idioma del dispositivo: inglés, español, portugués de Brasil, francés, alemán o italiano; cualquier otro queda en inglés. El selector muestra el nombre nativo de cada idioma y la elección se guarda. Música y efectos tienen interruptor y volumen propios, también guardados.

## Cómo se mide (bot de balance)

`tools/dev.sh bot [random|greedy] [none|all|min|max|stars:N|campaign|cap:<n>[:cfg]|endless[:cfg]] [n]` juega n partidas con el motor real. Configuraciones de objetos abiertos: `none` (Poción y Espada), `min` (1★ por capítulo ganado: *n − 1* estrellas al capítulo *n*), `max` (3★ por capítulo: el máximo que puede tener quien llega al capítulo *n*, 18 como tope) y `all`.

**Política del bot.** Greedy: elige el deslizamiento que mejor puntúa su evaluación del tablero (mata, abre cofres, pega al jefe, evita el cofre falso). Compra todo lo que ve y puede pagar: Poción antes que nada si faltan 3 HP o más, luego Espada, Escudo, Bomba, Veneno y Pergamino de fuego. **Interruptor:** Veneno y Pergamino encendidos solo mientras el tablero está apretado (3 casillas libres o menos) o queda por cumplir un objetivo de muertes; apagados el resto del tiempo (construir un rango o pegar al jefe con sitio para fusionar). Random elige un deslizamiento cualquiera que mueva algo y compra igual.

**Objetivos del rework (game bible, «Cómo sabemos que funciona»)** y dónde están:

- Greedy gana el capítulo 1 en más del 90% y el 6 en el 30–50%.
- La dificultad crece del 1 al 6 y el 5 queda claramente por encima del 6.
- Greedy gana mucho más que random en todos.
- Un capítulo dura unos 150–300 movimientos.
- Ninguna partida termina atascada.
- Abrir objetos nunca empeora: `max` ≥ `none` − 3 puntos en cada capítulo.
- La 3.ª estrella distingue jugadores en todos los capítulos.

**Cifras** (greedy, 1000 partidas por celda; random, 300; seeds 1 a n):

**Historia** (victorias de greedy en 1000 partidas por celda; random en 300 con `none`; la duración es la mediana de los movimientos de las victorias y, tras la barra, la de todas las partidas; las estrellas son el % de las victorias con 1, 2 y 3; «rapidez» es el % de victorias que consigue la ★ de movimientos):

| Cap. | Config | Greedy victorias | Duración mediana | ★ 1 / 2 / 3 | Rapidez | Random victorias |
|---|---|---|---|---|---|---|
| 1 | las tres | 97,2% | 170 / 170 | 6 / 59 / 35 | 35% | 18,0% |
| 2 | `none` | 78,0% | 161 / 168 | 45 / 38 / 17 | 32% | 5,7% |
| 2 | `min` | 78,0% | 161 / 168 | 45 / 38 / 17 | 32% | |
| 2 | `max` | 80,4% | 162 / 169 | 32 / 46 / 22 | 36% | |
| 3 | `none` | 71,5% | 152 / 169 | 64 / 6 / 30 | 30% | 19,3% |
| 3 | `min` | 71,5% | 152 / 169 | 63 / 6 / 30 | 30% | |
| 3 | `max` | 69,9% | 151 / 169 | 62 / 4 / 34 | 34% | |
| 4 | `none` | 53,6% | 164 / — | 59 / 21 / 19 | 29% | 0,3% |
| 4 | `min` | 57,2% | 163 / — | 55 / 26 / 19 | 32% | |
| 4 | `max` | 55,6% | 164 / — | 55 / 25 / 19 | 30% | |
| 5 | `none` | 48,5% | 163 / 157 | 49 / 35 / 16 | 31% | 0,0% |
| 5 | `min` | 60,1% | 154 / 152 | 34 / 38 / 28 | 56% | |
| 5 | `max` | 59,1% | 156 / 153 | 39 / 39 / 21 | 50% | |
| 6 | `none` | 37,7% | 170 / 158 | 33 / 40 / 27 | 32% | 0,0% |
| 6 | `min` | 47,9% | 170 / 160 | 34 / 35 / 31 | 34% | |
| 6 | `max` | 43,7% | 172 / 159 | 35 / 36 / 28 | 32% | |

Lectura contra los objetivos:

- **Capítulo 1** > 90% (97,2%) y **capítulo 6** en el 30–50% (37,7%). Con `none` la dificultad crece del 1 al 6 (97 → 78 → 72 → 54 → 49 → 38) y el 5 queda 11 puntos por encima del 6.
- **Greedy ≫ random** en todos (random: 18, 6, 19, 0,3, 0 y 0%).
- **Duración:** 152–172 movimientos de mediana en las victorias (antes 132–166). Es el techo que se ha podido subir sin romper la dificultad: cada +10 movimientos costaba entre 3 y 8 puntos de victorias.
- **Ninguna partida atascada** (0 de 16.000 partidas de greedy).
- **Abrir objetos no empeora:** `max` − `none` = +2,4 / −1,6 / +2,0 / +10,6 / +6,0 puntos en los capítulos 2 a 6. En `min` y `max` el capítulo 5 sale más fácil que el 4 (con el Veneno y el Pergamino, que ayudan mucho donde manda el aplastamiento) y el 6 sigue por debajo.
- **3.ª estrella:** la de rapidez la consigue alrededor de un tercio de las victorias de greedy en los seis capítulos (29–36% con `none`). La de vida es 94% en el capítulo 1 (el bot compra una Poción en cuanto le faltan 3 HP), ~40% en el 2, 36% en el 3, 35% en el 5 y 61% en el 6, y 31% en el 4. En el capítulo 4 el tope de horda bajó a 5: antes el jugador llegaba siempre al jefe con 11 HP y la estrella de vida salía en el 1% de las victorias; ahora llega con unos 15 y las 3★ salen en el 19%. La de rapidez solo se decide por lo rápido que se mata al jefe, porque llegar hasta él lleva 136 movimientos fijos.

**Infinito** (300 partidas, `endless:all` con todo abierto y `endless:none`):

| | greedy `all` | random `all` | greedy `none` | random `none` |
|---|---|---|---|---|
| Movimientos p10 / mediana / p90 | 538 / 538 / 538 | 478 / 538 / 538 | 418 / 418 / 418 | 368 / 418 / 418 |
| Hordas superadas (mediana) | 16 | 16 | 12 | 12 |
| Rango máximo | 128: 66%, 256: 34% | 128: 47%, 256: 49% | 128: 94% | 128: 81%, 256: 11% |
| Muerte | 100% golpe de horda | 83% horda, 17% aplastado | 100% horda | 80% horda, 20% aplastado |
| Hitos por partida | 3,3 | 3,4 | 3,0 | 3,0 |

Todas las partidas terminan. Greedy y random duran casi lo mismo porque el golpe de horda llega siempre al tope (siempre hay en el tablero más daño que el tope): la supervivencia la marca la economía de Pociones y Escudo, que ambos bots compran igual, no el juego del tablero. Un jugador que mata goblins antes del golpe (el aviso le dice cuánto le va a quitar) recibe menos del tope y llega más lejos; el bot no lo hace, así que esta tabla no mide esa habilidad. Los hitos de 20 y 30 hordas, 300 muertes y 3000 puntos quedan por encima del bot a propósito.
