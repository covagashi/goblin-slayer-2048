# Arte de los jefes (sprint 04)

Decidido por el `director-arte` el 2026-12-17. Código de los sprites: `tools/generate_bosses.py` y los añadidos a `tools/generate_pixel_art.py`. Maquetas de referencia (1:1 y ×2, banner, reposo, zona de ataque) en `build/arte-jefes/`.

## 1. Qué distingue a un jefe

- Mismo lienzo que un goblin: 32×32, mostrado a 70 px, sin mezclar escalas.
- Busto más grande: hombros de borde a borde, orejas largas hasta el borde, mandíbula pesada con dos colmillos inferiores y ceja en V de INK de 2 px. Los ojos miden lo mismo que los de un goblin.
- Marco propio `tile_boss`: bisel de hueso `#ead6ac` con sombra `#b0a898`, línea INK interior, fondo vino `#3a1c22` y remaches dorados. El hueso solo lo usa el jefe. No lleva bisel rojo, porque el rojo ya avisa de la Bomba que mata y de la horda.
- La barra de vida lleva borde dorado. Abajo a la derecha va el chip de la habilidad en lugar del rango.
- Para no confundirlos con los rangos: el Chamán no lleva sombrero de pico (es del 64), el Señor de la guerra no lleva corona (es del 128) y el Rey lleva una corona más alta de 5 puntas que la del 256, cuello de armiño, cetro con rubí y ojos rojos.

## 2. Los seis jefes

Archivos: `assets/sprites/bosses/boss_N.png`, de 32×32. N es el capítulo y va en `tile.value`.

| N | Jefe | Rasgos |
|---|---|---|
| 1 | Jefe Mocoso | Olla de cobre del revés como casco, burbuja de mocos azul y un colmillo de menos |
| 2 | Tesorero | Chistera con moneda, monóculo dorado, diente de oro y cadena con medallón |
| 3 | Chamán | Astas de hueso, calavera en la frente, pintura blanca, collar y farol del pantano |
| 4 | Envenenador | Capucha, máscara de médico de la peste con lentes violetas y viales |
| 5 | Señor de la guerra | Cresta roja, parche, cicatriz, hombreras con pinchos y estandarte |
| 6 | Rey Goblin | Corona de 5 puntas con rubí y zafiros, cetro, armiño, manto violeta y ojos rojos |

`boss_N_idle.png` mide 192×32 y tiene 6 fotogramas: reposo, reposo, respiración, reposo, ojos entrecerrados y un gesto propio. El Timer va a 0,22 s.

## 3. Ficha jefe (`Kind.BOSS`, casilla de 90 px)

- **Marco:** `PixelUI.frame("tile_boss")`, margen 5.
- **Sprite:** anclas a todo el rectángulo, offsets left 4, right −4, top 10 y bottom −10. Usa `STRETCH_KEEP_ASPECT_CENTERED`, `EXPAND_IGNORE_SIZE` y filtro nearest. La animación sale de `boss_%d_idle.png`: 6 AtlasTexture de 32×32.
- **Barra de vida:** las capas van de fuera hacia dentro.
  1. Fondo `#100e13` arriba a lo ancho: offsets 3 / −3, top 3, bottom 13.
  2. Borde `#976226`, metido 1 px.
  3. Pista `#1b1921`, metida 1 px.
  4. Dentro de la pista:
     - el fantasma `#ead6ac`, que marca el porcentaje anterior;
     - el relleno `#d64d3a`, con el porcentaje actual;
     - una línea superior de 1 px `#eb6650`.

  Al recibir daño, el relleno salta al valor nuevo. El fantasma espera 0,15 s y luego baja en 0,35 s (QUAD, EASE_OUT).
- **Vida:** corazón y número igual que en los goblins. Sin rango ni insignia.

## 4. Chip de habilidad e iconos

- **Posición:** PanelContainer abajo a la derecha, con offset_right −3, offset_bottom −3, offset_top −22 y `GROW_DIRECTION_BEGIN`.
- **Estilo:** StyleBoxFlat con fondo `#100e13`, borde de 1 px `#4a4145`, radio 0 y márgenes 2/1/3/1.
- **Contenido:** un HBox con separación 2 que lleva el icono `ability_<id>` a 16 px (nearest) y una Label con los movimientos que faltan (fuente 18, `#ead6ac`).
- **Con 1 movimiento:** borde `#eb6650`, número `#ff7359`, y un latido en cada refresh (modulate `Color(1.7,0.6,0.4)` 0,15 s y vuelta 0,15 s).
- **Al lanzar la habilidad:** modulate `Color(2.5,2.5,2.5)` y vuelta en 0,18 s.
- **Habilidad `none` (Mocoso):** no lleva chip.
- **Iconos** en `assets/sprites/ui/`: `ability_fake_chest` (el mimic), `ability_summon`, `ability_poison` (la gota violeta `toxic`), `ability_double_horde` (dos calaveras, sin dígitos), `ability_block` (un rastrillo) y `boss` (la calavera con cuernos).

## 5. Casilla bloqueada (`Kind.BLOCKED`)

- **Marco:** `frame("tile_blocked")`.
- **Sprite:** `assets/sprites/bosses/blocked.png` con offsets 5 / 5 / −5 / −5, nearest y `clip_contents`.
- **Contador:** Label abajo a lo ancho (offset_top −30, offset_bottom −2), centrada, fuente 26, `#ead6ac`, contorno 8 en negro 0,95. Muestra `turns_left`.
- **Con `turns_left == 1`:** el rastrillo sube 10 px (top −5, bottom −15) en 0,15 s.
- **Al aparecer:** cae desde top −85 / bottom −95 hasta 5 / −5 en 0,16 s (QUAD, EASE_IN). Después, `Fx.shake(board, 4, 0.15)` y un `burst` `particle_chunk` `#75838b` con 10 partículas y fuerza 50.
- **Al caducar:** sube hasta top −85 en 0,2 s (EASE_IN) y se libera.

## 6. Cofre falso (`Kind.CHEST` con `fake`)

- **Igual que un cofre:** mismo marco, mismo texto y mismo TTL. Solo cambia el icono, `chest_fake`, que lleva el ojo rojo en el candado y dos colmillos.
- **Parpadeo:** un Timer de 2,6 s cambia el icono a `chest_fake_blink` durante 0,12 s.
- **Al morder:**
  1. el icono pasa a `chest_mimic`;
  2. `Fx.squash`, `Fx.shake(board, 6, 0.2)` y el sonido `hurt`;
  3. una línea de HordeStrike del cofre a la barra con el daño;
  4. `die_then_free` a los 0,35 s.

## 7. Veneno del jefe (`toxic`)

- **Insignia** arriba a la derecha: `toxic.png`, violeta. Prioridad: toxic, después poison y después golden.
- **En cada picadura:** una línea de HordeStrike del goblin a la barra con «−1». Si cae con la horda, va en la misma llamada.

## 8. Zona de ataque (`board.gd`)

- **Casillas ortogonales al jefe:** fondo `#261619`, borde de 2 px `#5b3740` y radio 2.
- **Al morir el jefe:** se restauran.

## 9. Aviso de aparición

La entrada se bloquea mientras dura y un toque la salta.

| t (s) | Qué pasa |
|---|---|
| 0,00 | Velo `Color(0.06,0.05,0.07,0.6)` en 0,15 s y sonido `horde_attack` |
| 0,00–0,22 | El banner entra desde la izquierda (BACK, EASE_OUT) |
| 0,22 | `Fx.shake(banner, 4, 0.15)` |
| hasta 1,30 | Se mantiene |
| 1,30–1,48 | Sale por la derecha (EASE_IN) y se quita el velo |
| 1,48–1,78 | La casilla destino parpadea 3 veces con un marco de guiones de 4 px `#eb6650` |
| 1,78–1,94 | El jefe cae: escala de 1,6 a 1,0 y alfa de 0 a 1 |
| 1,94 | `Fx.shake(board, 8, 0.3)`, `burst` chunk `#4a4145` (18 partículas, fuerza 90), `play_sprite("impact")` y sonido `bomb` |

**Banner:**
- Marco `tile_boss`, de 373 × 100 px, centrado en vertical sobre el tablero.
- Retrato de 64×64 en (14,18).
- `boss.png` en (92,14) y, a su lado, `bossAppears` en fuente 16, `#eb6650`, contorno 4.
- Nombre en (92, línea base 60), fuente 30, `#f5c65a`, contorno 6. Baja a 24 si ocupa más de ancho − 104.
- Corazón 16 y vida (fuente 18, blanca) en (92,70).
- Icono de la habilidad y su texto corto (fuente 16, `#ead6ac`) en (144,70). El Mocoso no lleva ninguno de los dos.

## 10. Respuesta visual y HUD

- **Golpe al jefe:**
  - `play_sprite("slash")`;
  - `floating_text("-N", #eb6650, 22)`;
  - `flash_damage()`;
  - retroceso de 3 px contra la fusión (0,05 s) y vuelta (0,10 s);
  - la barra fantasma.
- **Habilidad:** `Fx.squash(jefe)`, destello del chip y texto flotante corto 30 px por encima, con el color de la habilidad.

  | Habilidad | Color | Efecto |
  |---|---|---|
  | Cofre falso | `#f5c65a` | Chispas doradas |
  | Invocar | `#6cc3ce` | Chispas en cada casilla y pop |
  | Veneno | `#b997de` | `play_sprite("poison")` y partículas `#9e6bc4` |
  | Horda ×2 | `#eb6650` | `shake` de la fila de horda del HUD |
  | Bloquear | `#b0c0ba` | Cae el rastrillo |

- **Muerte del jefe:**
  1. 3 destellos (modulate de 2,5 a 1, 0,08 s cada uno);
  2. `shake(board, 10, 0.4)`;
  3. `burst` chunk `#ead6ac` (24 partículas, fuerza 120) y chispas `#f5c65a` (20, fuerza 100);
  4. `impact`;
  5. `die_then_free`, y 0,4 s de pausa antes del resultado.
- **HUD en la fase del jefe:**
  - La fila del objetivo pasa a usar el icono `boss` con «Nombre: vida/máx».
  - Con la horda ×2 armada:
    - la calavera de la horda pasa a `ability_double_horde`;
    - el daño previsto ya sale doblado, en `#ff7359`;
    - aparece una Label «×2» (fuente 16, `#eb6650`, contorno 4) a la izquierda del corazón.

## 11. Textos

| Clave | es | en | pt_BR | fr | de | it |
|---|---|---|---|---|---|---|
| `bossAppears` | ¡APARECE EL JEFE! | A BOSS APPEARS! | UM CHEFE APARECEU! | UN BOSS APPARAÎT ! | EIN BOSS ERSCHEINT! | ARRIVA UN BOSS! |
| `boss1Name` | Jefe Mocoso | Chief Snotnose | Chefe Meleca | Chef Morveux | Häuptling Rotznase | Capo Moccioso |
| `boss2Name` | El Tesorero | The Treasurer | O Tesoureiro | Le Trésorier | Der Schatzmeister | Il Tesoriere |
| `boss3Name` | El Chamán | The Shaman | O Xamã | Le Chaman | Der Schamane | Lo Sciamano |
| `boss4Name` | El Envenenador | The Poisoner | O Envenenador | L'Empoisonneur | Der Giftmischer | L'Avvelenatore |
| `boss5Name` | Señor de la Guerra | The Warlord | Senhor da Guerra | Le Seigneur de Guerre | Der Kriegsherr | Signore della Guerra |
| `boss6Name` | Rey Goblin | Goblin King | Rei Goblin | Roi Gobelin | Goblinkönig | Re Goblin |

Textos cortos de las habilidades (es / en; los otros 4 idiomas los traduce quien implemente):

| Habilidad | es | en |
|---|---|---|
| Cofre falso | Esconde cofres falsos | Hides fake chests |
| Invocar | Invoca goblins | Summons goblins |
| Veneno | Su veneno te hiere | Its venom hurts you |
| Horda ×2 | Horda ×2 | Horde ×2 |
| Bloquear | Bloquea una casilla | Blocks a cell |

## 12. Criterios y capturas para la revisión

**Criterios:**
- A 1:1, el jefe se encuentra en menos de 1 s.
- Ningún jefe se lee como un rango.
- La vida y el chip se leen a 1:1.
- El cofre falso engaña a primera vista y el ojo se ve a ×2.
- La insignia `toxic` es violeta.
- `verify_pixel_art.py` pasa.

**Capturas** (`qa=sprint04_shots`):
1. El banner del Rey, en pausa.
2. El jefe recién aterrizado.
3. a 8. Cada jefe en un tablero poblado, con el chip en N≥2.
9. El chip con N=1.
10. Un golpe al jefe, con el fantasma de la barra y el slash.
11. Un cofre real y uno falso, lado a lado.
12. El mordisco del cofre falso.
13. Casillas bloqueadas con 3 y con 1.
14. Un goblin con `toxic` y su picadura.
15. El HUD con la horda ×2.
16. El banner en francés.
17. La muerte del jefe.
