# Por qué el Veneno y el Pergamino de fuego bajan las victorias

Investigación del 2026-12-17, hecha por un Opus con experimentos controlados: mismas semillas, bot greedy y copias instrumentadas del repo.

## Causa: la regla del objeto

- **Descartado:**
  - El sesgo de selección. Las semillas que compran ganarían más sin comprar: 55,7% frente al 41,0% con Veneno en el capítulo 4.
  - El coste. Regalado, el resultado es el mismo.
  - La planificación del bot. Un bot que simula el veneno y el fuego pierde lo mismo.
- **Mecanismo:** una fusión crea un goblin nuevo con su vida de tabla, así que lo único que hacen estos dos objetos es quitar fichas sin fusionar.
  - **Donde hacen falta fusiones** (crear un rango, dañar al jefe), son una trampa:
    - Capítulo 3: 70% → 0% con cualquiera de los dos activos desde el inicio.
    - Capítulo 4: −9 puntos con el Veneno y −22 con el fuego si se activan al aparecer el jefe.
  - **Donde el peligro es el aplastamiento o el objetivo son muertes**, ayudan mucho:
    - Capítulo 5: 54% → 89%.
    - Capítulo 6: 43% → 59–78%.
- **Canal menor:** con solo desbloquearlos, el Veneno y el Pergamino compiten por el tercer hueco de la tienda con la Bomba y el Escudo. Del umbral de 3★ al de 7★, sin comprarlos nunca, se pierden unos 2 puntos en el capítulo 4.

## Cambio decidido (sprint 08)

1. **Encender y apagar el Veneno y el Pergamino** tocando su icono en la fila de objetos: gratis y sin gastar movimiento.
   - Medido con una política simple (activo si hay ≤3 casillas libres o queda un objetivo de muertes): ningún capítulo queda por debajo de la base.
   - Capítulo 3: 69,6% y 70,0% frente al 70,2% de la base.
   - Capítulo 4: 51,0% y 46,5% frente al 53,5% y 52,6%.
   - Capítulo 5: 88% y 96% frente al 54%.
   - La política del bot está en `build/inv/bot_toggle.gd` (`_toggle_items`).
2. **Hueco aparte en la tienda** para los objetos de efecto, para que no quiten sitio a la Bomba y al Escudo.
