# Reglas de Goblin Shift

Cifras sacadas del motor (`grid_engine`, `goblin_db`, `run_state`, `game_config`), no del resumen de «Cómo jugar».

Goblin Shift es un 2048 de 4×4: deslizas, fusionas goblins del mismo rango y el resultado recibe daño. Si muere, da puntos, oro y experiencia. Cada cierto número de movimientos la horda te golpea. Historia se gana al crear un Goblin(256). Infinito no tiene victoria.

## Tablero y controles

**¿Cómo se mueve?** Arrastra sobre el tablero. Si el gesto pasa de 24 px al soltar, es un deslizamiento; si pasa de 48 px durante el arrastre, se confirma en ese momento. Por debajo de 24 px es un toque. Manda el eje con más recorrido. En escritorio el ratón emula el dedo. No hay teclas de dirección.

**¿Qué cuenta como movimiento?** Un deslizamiento que cambie el tablero. Después aparece una ficha nueva, avanzan los contadores de cofre y tienda, puede atacar la horda y se guarda la partida. Un deslizamiento que no mueve nada no suma movimiento ni genera ficha. La cuerda, tocar un cofre y comprar en la tienda tampoco son movimientos.

**¿Cómo se fusiona?** Igual que en 2048: las fichas viajan hasta chocar, dos goblins del mismo rango se funden una sola vez por deslizamiento, y el rango nuevo es el doble. Cuatro Goblin(2) en fila producen dos resultados, no un Goblin(8). Un Goblin(4) que acaba de nacer no se vuelve a fusionar en ese mismo deslizamiento. Los Goblin(256) no se fusionan con nadie.

Cofres y tiendas se deslizan y no se fusionan entre sí. Una tienda entre dos goblins iguales impide esa fusión. Un cofre entre dos iguales se abre con el primero y el segundo no se fusiona en el mismo paso.

## Daño de la fusión

El daño base de cada fusión es **2**. La espada suma +1. La mejora Hoja afilada suma +1 por nivel (máximo +3). El máximo posible es **6**.

Si el resultado es de rango 8 o superior, el daño de esa fusión se recorta a `vida − 1`. Ese goblin queda siempre con al menos 1 HP en la fusión que lo crea. El veneno y el pergamino de fuego pueden matarlo después, en la misma jugada o en las siguientes.

| Fusión | Vida del resultado | Daño base 2 | Qué ocurre |
|---|---|---|---|
| 2+2 → 4 | 2 | 2 | Muere siempre. No hay recorte por debajo de 8 |
| 4+4 → 8 | 4 | 2, tope 3 | Sobrevive con 2 HP |
| 8+8 → 16 | 8 | 2, tope 7 | Sobrevive con 6 HP |
| 16+16 → 32 | 15 | 2, tope 14 | Sobrevive con 13 HP |
| 32+32 → 64 | 25 | 2 | Sobrevive con 23 HP |
| 64+64 → 128 | 40 | 2 | Sobrevive con 38 HP |
| 128+128 → 256 | 60 | 2, tope 59 | Sobrevive con 58 HP |

Con todo el daño comprado (6), un Goblin(8) sigue saliendo con 1 HP, porque el tope de esa fusión es 3. Un Goblin(16) sale con 2 HP (8 − 6).

En Infinito los goblins nuevos y los recién fusionados ganan vida extra según tu nivel: +1 desde el nivel 6, +2 desde el 11, +3 desde el 16 y +4 desde el 21. Los que ya estaban en el tablero no cambian. Historia no tiene ese bonus.

## Puntos, oro y experiencia

**Puntos**

- Si la fusión lo mata: suma el rango resultante. 2+2 suma 4.
- Si sobrevive: suma la mitad entera de ese rango. Crear un 16 suma 8. Crear el 256 suma 128.
- Si lo mata el veneno o el fuego: suma el rango que tenía al morir.

**Oro al matar**, según el rango del muerto:

| Rango | Vida | Oro | Daño a la horda | XP |
|---|---|---|---|---|
| 2 | 1 | 2 | 1 | 1 |
| 4 | 2 | 4 | 1 | 3 |
| 8 | 4 | 8 | 2 | 8 |
| 16 | 8 | 15 | 2 | 20 |
| 32 | 15 | 25 | 3 | 50 |
| 64 | 25 | 40 | 3 | 125 |
| 128 | 40 | 60 | 4 | 300 |
| 256 | 60 | 100 | 4 | 750 |

Un goblin dorado multiplica por 10 solo ese oro de muerte. Si cualquiera de los dos padres era dorado, el superviviente también lo es.

**Oro extra**

- Botín: solo si la fusión mata. 15% de probabilidad, +10 de oro. Amuleto de la suerte suma +15% por nivel (30% y 45%). El veneno y el fuego no tiran botín.
- Cofre: +20, al tocarlo o al empujarle un goblin.
- Hitos, una vez por partida: el primer Goblin(32) da +50; el primer Goblin(128) da +200. Cuentan al crearlos, aunque fuera a morir.
- Racha: si la racha es 2 o más, `redondeo(oro de las muertes de este movimiento × (racha − 1) × 0,10)`. Con racha 2, un Goblin(4) de 4 de oro redondea a 0. Un Goblin(16) de 15 de oro da 2. El oro dorado entra en la cuenta antes del porcentaje.

**XP.** La de la tabla, solo al matar. Sabiduría la multiplica por 1,25 y redondea: 1→1, 3→4, 8→10, 20→25, 50→63, 125→156, 300→375, 750→938. Se suma al XP total al momento y se puede gastar en el menú. Crear el 256 en Historia no lo mata, así que no paga los 750 de la tabla. La victoria suma 750 de XP aparte, y el registro lo dice en XP. Sabiduría no multiplica ese bonus.

## Racha

Cada movimiento con al menos una muerte sube la racha en 1, aunque mates varios a la vez. Un movimiento sin muertes la pone a 0. A partir de 2 aparece el cartel **¡MASACRE ×N!** unos 1,6 segundos. La cuerda no toca la racha.

## Nivel, spawns y tienda del tablero

Empiezas en nivel 1, con 20 HP, 10 de oro y dos fichas.

Subes de nivel por dos vías, y se suman:

- Al crear un 8, +1 nivel. Un 16, +2. Un 32, +3. Un 64, un 128 o un 256 no dan niveles por la fusión.
- Cada 10 muertes, +1 nivel. El resto se guarda.

Al subir, si cruzas un nivel múltiplo de 5 (5, 10, 15…), aparece una tienda. Si cruzas dos de golpe, solo aparece una. Si no queda casilla, no aparece.

Cada spawn nuevo es un cofre el 5% de las veces. Si no, es un goblin:

| Tu nivel | Goblin(2) | 4 | 8 | 16 | 32 |
|---|---|---|---|---|---|
| 1–5 | 85% | 15% | — | — | — |
| 6–10 | 70% | 25% | 5% | — | — |
| 11–15 | 50% | 30% | 15% | 5% | — |
| 16+ | 30% | 30% | 25% | 10% | 5% |

Hay un 1% de que el goblin nuevo sea dorado. Si no lo es, un 5% de que lleve una de las 31 pieles. La piel es cosmética. El dorado se ve y multiplica el oro al morir.

## Horda

En Historia ataca cada 15 movimientos (el 15, el 30, el 45…). Vigilancia suma +2 movimientos por nivel, hasta +4: el intervalo pasa a 17 o 19.

En Infinito el intervalo baja con el nivel: 15 hasta el 5, 14 desde el 6, 13 desde el 11, 12 desde el 16 y 11 desde el 21. Vigilancia se suma igual. El nivel que acabas de ganar en ese movimiento ya cuenta. Si el nuevo intervalo divide el número de movimiento, la horda pega en esa misma jugada.

El daño es la suma del daño de todos los goblins que hay después del spawn, con tope **8**. El escudo resta 1 por copia, solo a este golpe. Si la suma queda en 0 y había daño, el escudo lo bloquea entero. Si no queda ningún goblin, no hay golpe.

Cuando faltan 3 movimientos o menos, el tablero se pone en aviso.

Si ese golpe te deja a 0 HP en el mismo movimiento en el que creas el Goblin(256), pierdes. La muerte se resuelve antes que la victoria.

## Tablero bloqueado

Está bloqueado cuando no hay casillas vacías y ningún par de goblins iguales, de rango menor que 256, está en contacto horizontal o vertical. Cofres y tiendas no sirven de fusión. Deslizar en ese estado no mueve fichas y recibes **1** de daño. Piel gruesa lo deja en 0. A 0 HP, la partida termina aplastado. Ese intento sí gasta el veneno y la caducidad de la tienda. No avanza el contador de la horda ni crea una ficha. Si el veneno mata y abre hueco, no hay aplastamiento: la muerte se cobra igual.

Si el tablero está lleno pero todavía hay una fusión posible, deslizar hacia un lado inútil no hace daño: ese deslizamiento se ignora.

## Cofres y tienda

**Cofre.** Dura 3 movimientos que sí cambien el tablero. El contador baja al final del movimiento. Tócalo, o empújala un goblin: +20 de oro y desaparece. Tocarlo no gasta movimiento. Al último movimiento restante el cofre parpadea.

**Tienda.** También nace con 3 movimientos. El contador baja al empezar el deslizamiento, así que desaparece al inicio del tercero si no has comprado. Tócala para entrar. Hay hasta 3 ofertas: primero objetos desbloqueados que aún puedes comprar; si no llegan a tres, se rellenan con objetos bloqueados, visibles y no comprables.

Puedes comprar varias cosas en la misma visita. Al salir, si compraste algo, el tendero se va y la ficha desaparece. Si no compraste, la tienda sigue hasta que expire.

Todos los objetos empiezan bloqueados. Hay que pagarlos con XP en el menú; dentro de la partida se pagan con oro.

| Objeto | Oro | Único en la partida | Efecto |
|---|---|---|---|
| Poción | 60 | No | +5 HP, sin pasar del máximo. Se puede comprar varias veces |
| Antorcha | 50 | Sí | El resto de la partida, cada goblin muestra una barra de vida. No un número |
| Espada | 120 | Sí | +1 al daño de fusión |
| Escudo | 150 | Sí | −1 al daño de la horda. No afecta al aplastamiento, al veneno ni al fuego |
| Veneno | 180 | Sí | Cada fusión que deje un superviviente lo envenena 3 movimientos, 1 de daño al inicio de cada uno. No pega en el movimiento en que se aplica |
| Cuerda | 200 | No | Un traslado, y se acumula |
| Pergamino de fuego | 250 | Sí | Cada fusión quema el cuadrado de 3×3 alrededor, incluido el goblin recién creado. 1 de daño. Un superviviente con 1 HP muere ahí |

La cuerda se activa con su botón. Eliges un goblin y luego una casilla vacía. Tocar otra ficha ocupada cancela la selección y sigues en modo cuerda. Mientras está activo, los deslizamientos no se aceptan. No mueve cofres ni tiendas, no aparece una ficha nueva y no avanza la horda ni los contadores.

## Mejoras permanentes

Se compran con el XP total, en el menú. El precio no sube por nivel. Al empezar una partida se copian y se guardan con ella. Continuar usa esa copia: una mejora comprada en el menú mientras la partida sigue en curso entra en la siguiente, no en esta.

| Mejora | XP por nivel | Niveles | Efecto por nivel |
|---|---|---|---|
| Fortaleza | 200 | 4 | +5 HP máximos. De 20 hasta 40 |
| Hoja afilada | 500 | 3 | +1 al daño de fusión |
| Amuleto de la suerte | 400 | 2 | +15% al botín de oro |
| Vigilancia | 800 | 2 | +2 movimientos entre ataques |
| Sabiduría | 1000 | 1 | ×1,25 a la XP de las muertes |
| Bolsillos profundos | 600 | 3 | +100 de oro al empezar. De 10 hasta 310 |
| Piel gruesa | 700 | 1 | El aplastamiento pasa de 1 a 0 |
| Desbloquear espada, antorcha o escudo | 300 | 1 | Cada uno |
| Desbloquear poción, veneno o cuerda | 600 | 1 | Cada uno |
| Desbloquear pergamino | 1200 | 1 | — |

Comprarlo todo cuesta **12.100 XP**.

## Modos, récords y partida guardada

**Historia.** Termina al crear un Goblin(256), si sigues vivo. Infinito sigue con ese 256 en el tablero; no se puede fusionar.

**Récords.** Solo las victorias de Historia. Se ordenan por tiempo, de menor a mayor, y se guardan las 10 primeras. Cada entrada guarda puntuación, muertes, XP de esa partida, tiempo y fecha. Infinito no entra.

**Continuar.** La partida se guarda tras cada jugada resuelta, al usar la cuerda, al abrir un cofre, al cerrar la tienda y al pasar la app a segundo plano. Volver al menú no la borra. Al ganar o morir se borra. El tiempo sigue desde donde iba.

Si el guardado está roto —casilla repetida, rango imposible, goblin muerto, ruta de sprite inválida, versión desconocida— se descarta. Pulsar Continuar en ese caso empieza una Historia nueva.

## Idioma y audio

El primer arranque usa el idioma del dispositivo. El portugués entra como portugués de Brasil. Si el idioma no está entre inglés, español, portugués de Brasil, francés, alemán e italiano, queda el inglés. El selector muestra el nombre nativo de cada idioma y la elección se guarda. Música y efectos tienen interruptor y volumen propios, también guardados.
