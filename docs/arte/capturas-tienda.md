# Capturas de tienda (sprint 09)

Especificación del `director-arte` (2026-12-17). Manda sobre las maquetas, que solo enseñan la composición. Las maquetas y su código de referencia (`proto/mock.py`: `wall`, `phone`, `stepped_mask`, `hline`) se generaron fuera del repo durante la noche del rework.

**Decisiones de fondo**

- Hay 7 capturas y cada una cuenta una sola idea.
- Todo vive en el repo: el QA de Godot saca el material en bruto, `tools/store_shots.py` (PIL + numpy) compone las imágenes, y `tools/dev.sh tiendas` hace las dos cosas.
- El pixel es estricto. Se trabaja con una unidad P = 12 px a 1320 de ancho. No hay desenfoques ni rotaciones y los sprites se escalan por números enteros.
- Los titulares van en VT323, en mayúsculas.

## 1. Guion

**Para todas las escenas:**

- Hints silenciados.
- `SaveManager.chapter_stars = {1:3, 2:3, 3:2, 4:2, 5:1}`, es decir, 11★: todos los objetos y el capítulo 6 abiertos.
- `milestones_done = {rank_128, kill_300, hordes_20, rank_256}`.
- Piel `classic`, menos en la 07.
- `spawn_enabled = false`.
- Las coordenadas son (fila, columna), con 0,0 arriba a la izquierda.
- «hp N» quiere decir que el goblin está herido.

### 01-merge · Fusionar es atacar

- **Acento:** rojo.
- **Escena:** `_start_chapter(1)`.
  - `hp 17`, `gold 48`, `score 212`, `kills 31`, `kill_streak 1`.
  - Tras deslizar, faltan 9 movimientos para la horda.
- **Tablero antes de deslizar:**

  | Fila | Col 0 | Col 1 | Col 2 | Col 3 |
  |---|---|---|---|---|
  | 0 | 2 | 2 | 4 | 8 |
  | 1 | 2 | 2 | 16 | – |
  | 2 | 8 | 4 | 32 | – |
  | 3 | 64 | – | 4 | 2 |

- **Captura:**
  - Primero, una pasada @5x antes de deslizar para el `hero` (ficha 0,0).
  - Después, `_on_swipe(&"left")` y captura a +0,18 s: 2 muertes en la columna 0, tajo, trozos rojos, dos «+4» y el cartel «¡MASACRE ×2!».
- **Checks:** `kills == 33`, `kill_streak == 2` y el cartel visible.
- **Protagonista** (abajo a la izquierda; T es el rect de la ficha):
  - La ficha `hero` con su marco de prop.
  - `vfx/slash.png`, fotograma 2 (x 32–48), a ×24 y centrado en la ficha.
  - 5 `ui/particle_chunk.png` a ×12 teñidos de `#CC1A1A`. Van en (T.w+24, 60), (T.w+72, 168), (T.w−36, −48), (−24, 96) y (T.w+12, 264).
  - `ui/coin.png` a ×12 en (T.w+36, −72), con «+4» en VT323 k=8 `#F5C65A`.

### 02-boss · Derrota al Rey Goblin

- **Acento:** oro.
- **Escena:** `_start_chapter(6)`.
  - `boss_phase = BOSS_ALIVE`, `boss_countdown 3`.
  - `hp 15`, `gold 210`, `score 3480`, `kills 48`.
  - Tras deslizar, la horda queda a 4.
- **Tablero:**

  | Fila | Col 0 | Col 1 | Col 2 | Col 3 |
  |---|---|---|---|---|
  | 0 | 16 | 2 | 64 (hp 18) | 8 |
  | 1 | – | `_boss(6, 37, 1, 1, 3)` | 4 | 4 |
  | 2 | 4 | 2 | BLOCKED (turns_left 3) | 8 |
  | 3 | 32 (hp 9) | 128 (hp 31) | 2 | – |

- **Captura:**
  - `_on_swipe(&"left")`: el 4+4 se funde junto al jefe, que queda en 35/70.
  - Captura a +0,2 s, con tajo, «-2» y el fantasma de la barra.
  - Pasada @5x tras 1,0 s para el `hero`: la ficha del jefe con el chip de bloqueo «2».
- **Checks:** `boss.hp == 35` y previsión «-8».
- **Protagonista** (abajo a la derecha): la ficha `hero` y «-2» en VT323 k=8 `#EB6650`, en la esquina superior izquierda de la ficha + (24, 12).

### 03-horde · La horda avisa

- **Acento:** rojo.
- **Escena:** `_start_chapter(4)`.
  - `hp 14`, `gold 160`, `score 1290`, `kills 22`.
  - `moves_until_horde() == 2`: aviso con «♥ -N» y el marco rojo del tablero.
- **Tablero:**

  | Fila | Col 0 | Col 1 | Col 2 | Col 3 |
  |---|---|---|---|---|
  | 0 | 2 | 4 | 8 | 16 |
  | 1 | 32 (hp 9) | 64 | 128 (hp 22) | 64 (hp 19) |
  | 2 | 8 | 16 | – | 4 |
  | 3 | – | 2 | – | 8 |

- **Captura:** escena estática, a +0,6 s.
  - Prop `callout`: la fila de horda del HUD (calavera, texto, corazón y cifra) unida a su barra de cuenta atrás, recortada del @5x.
  - Su rect se guarda en `rects.json`.
- **Protagonista:**
  - Ancho `min(W − 24, ancho del móvil + 144)`.
  - Centrado en vertical sobre la propia fila, a la que tapa.

### 04-shop · Cambia oro por bombas

- **Acento:** oro.
- **Escena:** `_start_chapter(2)`, `gold 320`, `hp 18`.
- **Tablero:**

  | Fila | Col 0 | Col 1 | Col 2 | Col 3 |
  |---|---|---|---|---|
  | 0 | 4 | 8 | – | 2 |
  | 1 | CHEST | 16 | 2 | – |
  | 2 | – | 4 | – | 8 |
  | 3 | 2 | – | 32 | 4 |

- **Captura:** `ShopPanel.new().open(g._rs, g._unlocked, g, [&"healthPotion", &"shield", &"bomb", &"poison"])` y captura a +0,5 s. Sin props.
- **Protagonista:**
  - `items/item-bomb.png` a ×12 en x = 24, con el borde inferior en H − 60.
  - Dos `ui/coin.png` a ×12, en (bomba.w − 30, 150) y (bomba.w + 100, 230), relativas a la bomba.

### 05-chapters · 6 capítulos, 6 jefes

- **Acento:** rojo.
- **Escena:** `_main._show_chapters()`, captura a +0,7 s.
- **Checks:** los 6 capítulos abiertos y «Estrellas: 11/18».
- **Protagonista:** un friso de 6 retratos centrado.
  - Cada retrato: `ui/tile_boss.png` en 9-slice (bordes de 5) a ×2, con `bosses/boss_N.png` a ×6 dentro. Mide 212×212.
  - Los jefes van del 1 al 6, pegados: 1272 px en total.
  - Borde inferior en H − 72 los impares y H − 96 los pares.

### 06-endless · Infinito: bate tu récord

- **Acento:** oro.
- **Escena:** `_start(&"endless")`, con `apply_item` de sword, shield y bomb.
  - `horde_hits 23`, horda a 5.
  - `score 18450`, `kills 214`, `gold 640`, `hp 12`.
- **Tablero:**

  | Fila | Col 0 | Col 1 | Col 2 | Col 3 |
  |---|---|---|---|---|
  | 0 | 256 | 128 (hp 33) | 64 | 32 |
  | 1 | 8 | 16 | 64 (hp 12) | 4 |
  | 2 | 2 | – | 8 | 2 |
  | 3 | 4 | 2 | – | 16 |

- **Captura:** a +0,6 s. `hero` = la ficha (0,0).
- **Protagonista** (abajo a la derecha): la ficha `hero` y `ui/trophy.png` a ×12 en x = T.x − 192 + 24, con el borde inferior en H − 72.

### 07-golden · Goblins dorados, pieles nuevas

- **Acento:** oro.
- **Escena:** `_start(&"endless")` y `select_skin(&"ember")`.
  - `horde_hits 14`, `score 9120`, `gold 1180`, `hp 16`.
- **Tablero:**

  | Fila | Col 0 | Col 1 | Col 2 | Col 3 |
  |---|---|---|---|---|
  | 0 | 64 | 32 | 16 | 8 |
  | 1 | 8 | 4 | 2 | – |
  | 2 | – | 16 | – | 4 |
  | 3 | 8 dorado | – | 2 | – |

- **Captura:** a +0,6 s. `hero` = la ficha dorada (3,0).
- **Props de piel:**
  - `goblin-2.png` a 32×32 con `Fx.skin_material(id)`, renderizado en un SubViewport con `transparent_bg`.
  - Para `frost`, `violet` y `royal`, con nombre `skin_<id>.png`.
  - Al terminar se restaura la piel.
- **Protagonistas:**
  - **Abajo a la izquierda:** la ficha `hero` y tres `ui/sparkle.png` a ×6, en (T.w − 48, −48), (−12, 96) y (T.w + 12, 24). Ninguno tapa la cara.
  - **Abajo a la derecha:** 3 retratos (`ui/tile.png` 9-slice ×2 con la piel a ×6, de 212 px), con el borde derecho en W − 36. Borde inferior en H − 72; el del medio, en H − 96.

## 2. Estilo común

Todas las medidas son a 1320 de ancho. En las demás tallas se escalan por s = P/12.

### Fondo

- **Muro:** `ui/stone_floor.png` recoloreado y ampliado con vecino más próximo a ×(P/2):

  | Color original | Color nuevo |
  |---|---|
  | `#211D24` | `#16131A` |
  | `#16141B` | `#0D0B10` |
  | `#302A32` | `#221E26` |

- **Fase continua:** la x de cada captura se desplaza índice × W, así que el muro forma un panorama.
- **Brillo:** `#B93B37` mezclado sobre el muro.
  - Centro en (W/2, 0,314·H) y R = 0,523·H.
  - d = hypot(dx, dy·1,15)/R.
  - α = 0,30·max(0, 1−d), cuantizada a {0; 0,06; 0,13; 0,21; 0,30} con Bayer 4×4 en celdas de P×P.

### Marco del móvil

- **Bisel**, de fuera a dentro: 1P `#100E13`, 1P `#4A4145`, 2P `#28232A` y 1P `#100E13`. Son 5P en total.
- **Esquinas:** escalonadas en pasos de P. El radio de la pantalla es 6P y cada capa suma su grosor.
- **Brillo de esquina:** P×P `#EAD6AC` en (5P, 1P), medido desde la esquina exterior superior izquierda.
- **Sombra:** la silueta en `#060508` con α 170, desplazada (+2P, +3P).
- **Sin isla ni botones.**
- **Pantalla:** se pega sin reescalar.

### Titular

- **Rasterizado:** VT323 a 24 px con `fontmode="1"`.
- **Negrita falsa:** el texto se dibuja en x y en x+1.
- **Ampliación:** ×k con vecino más próximo.
- **Mayúsculas:** con `str.upper()`.
- **Sombra:** `#100E13`, la silueta desplazada 2k hacia abajo, unida a la misma desplazada además k a la derecha.
- **Colores:** la línea 1 en `#F4E8D0`. La línea 2 en `#EB6650` (rojo) o `#F5C65A` (oro).
- **Posición:** centrado y colocado por la línea base. baseline1 = top + 16k y baseline2 = baseline1 + 22k.

### Elementos que salen del marco

- **Dónde:** un solo protagonista por captura, sobre zonas de la pantalla que no importan.
- **Marco de prop:** 1P `#100E13`, 1P `#4A4145` y un brillo P×P `#EAD6AC` arriba a la izquierda. Sombra `#060508` con α 200, desplazada (+1P, +2P).
- **Sprites sueltos:** a ×P, con sombra (+1P, +1P).
- **Bustos:** siempre dentro de una ficha o un marco.
- **Margen:** como mínimo 24 px a los bordes.

### Unión entre capturas

- El muro continúa de una captura a la siguiente.
- El titular y el móvil están en el mismo sitio en las 7.
- El brillo va centrado en cada una, así que las juntas quedan oscuras.
- Los protagonistas alternan de lado.
- Nada cruza una junta.

## 3. Tallas

### App Store, iPhone 6,9", 1320×2868

- P = 12. Titular a k = 7, con k = 6 y k = 5 como reserva. Top 96: las líneas base quedan en 208 y 362. Ancho máximo 1176.
- **Móvil:** exterior en x 84–1236 y y 420–2777. La pantalla mide 1032×2237 y va en (144, 480).
- **Protagonistas:** a la izquierda en x = 36, o a la derecha con el borde en W − 36. Borde inferior en H − 48.
- **Fichas:** el recorte @5x más el marco, unos 498 px.

### App Store, iPad 13", 2064×2752

- **Marco:** de tableta. Un iPhone en una captura de iPad provoca un rechazo (2.3.3).
- P = 12. Titular a k = 8, con k = 7 y k = 6 como reserva. Top 96: las líneas base quedan en 224 y 400. Ancho máximo 1872.
- **Pantalla:** 1560×2080, con un layout de 639×852. El exterior mide 1680×2200 y va en (192, 480).
- **Protagonistas:** del mismo tamaño que en el iPhone. A la izquierda en x = 144, o a la derecha con el borde en 1920. Borde inferior en H − 48.

### Google Play, teléfono 1080×1920

- P = 10. Titular a k = 6, con k = 5 y k = 4 como reserva. Top 48: las líneas base quedan en 144 y 276. Ancho máximo 984.
- **Pantalla:** 660×1431, reducida con LANCZOS desde `phone.png`. El exterior mide 760×1531 y va en (160, 336).
- **Fichas:** el @5x a 0,7 más un marco de 2P (355 px). Los sprites, a ×10.
- **Protagonistas:** a la izquierda en x = 120, o a la derecha con el borde en 960. Borde inferior en H − 40.
- **Friso:** bustos a ×4 con el 9-slice a ×2, 148 px por retrato.
- **Brillo:** centro en (540, 603) y R = 1004.

### Google Play, gráfico de funciones 1024×500

- Una sola imagen, sin localizar.
- **Fondo:** muro a ×4 (P = 8), con el brillo centrado en (760, 300) y R = 600.
- **Texto:** «GOBLIN» en `#F4E8D0` y «SHIFT» en `#EB6650`, apilados. k = 6, x = 80, líneas base en 192 y 324.
- **Jefe:** `bosses/boss_6.png` a ×12 en x = 600, con el borde inferior en 512 (el corte queda fuera). Sombra (+1P, 0).
- **Destello:** `sparkle.png` a ×6 en (548, 132).
- **Sin subtítulo.**

Todas las salidas son PNG RGB sin alfa.

## 4. Titulares

- **Archivo:** `store/headlines.csv`. Una `|` marca el salto de línea.
- **Caja:** se escriben en caja de frase y el compositor los pasa a mayúsculas.
- **Francés:** antes de «:» va U+00A0.
- **Longitud:** 16 caracteres por línea como máximo. Con más de 19 el compositor falla.

```
keys,en,es,pt_BR,fr,de,it
01-merge,Merge to|attack,Fusionar es|atacar,Combinar é|atacar,"Fusionner,|c'est attaquer",Verschmelzen|ist Angriff,Unire è|attaccare
02-boss,Slay the|Goblin King,Derrota al|Rey Goblin,Derrote o|Rei Goblin,Terrassez le|Roi Gobelin,Besiege den|Goblinkönig,Sconfiggi il|Re Goblin
03-horde,The horde|warns you,La horda|avisa,A horda|avisa,La horde|prévient,Die Horde|warnt dich,L'orda|avvisa
04-shop,Turn gold|into bombs,Cambia oro|por bombas,Troque ouro|por bombas,Changez l'or|en bombes,Mach Gold|zu Bomben,Cambia l'oro|in bombe
05-chapters,"6 chapters,|6 bosses","6 capítulos,|6 jefes","6 capítulos,|6 chefes","6 chapitres,|6 boss","6 Kapitel,|6 Bosse","6 capitoli,|6 boss"
06-endless,Endless:|beat your best,Infinito:|bate tu récord,Infinito:|bata seu recorde,L'Infini :|visez le record,Endlosmodus:|jage Rekorde,Infinita:|batti il record
07-golden,"Golden goblins,|new skins","Goblins dorados,|pieles nuevas","Goblin dourado,|novas skins",Gobelins dorés|et apparences,"Goldene Goblins,|neue Skins","Goblin dorati,|nuove skin"
```

## 5. Arquitectura

### Archivos

- `store/headlines.csv`: va fuera de `translations.csv` porque esos textos no salen en el juego. Si falta una celda, el compositor falla.
- `src/qa/qa_runner.gd`: el escenario `store_raw` sustituye a `store_shots`.
  - Se borran `_STORE_SHOTS`, `_STORE_NAMES` y `_store_hold`.
  - Se reutiliza `_mount_store_viewport`.
  - `locale_visuals` no se toca.
- `tools/store_shots.py`: la tabla de las 7 tomas va dentro del propio script.
- `tools/dev.sh tiendas`:
  - Primero ejecuta `GOBLIN_SHIFT_ISOLATED=1 godot --path . -- qa=store_raw` (con ventana) y después `python3 tools/store_shots.py`.
  - Falla si aparece un `[E2E] FAIL` o si falla alguna validación.
  - `tiendas componer` se salta Godot.

### Qué genera el QA

Por idioma (con el código del juego) y escena, en `exports/store/raw/<locale>/<NN-id>/`. Cada escena se monta tres veces, una por pasada:

| Archivo | Tamaño | Layout |
|---|---|---|
| `phone.png` | 1032×2237 | 393×852 |
| `tablet.png` | 1560×2080 | 639×852 |
| Recortes @5x: `hero.png`, `callout.png`, `skin_<id>.png` | 1965×4260 (`skin_<id>.png`: 32×32) | 393×852 |

Además:

- `rects.json`, con los rects de layout de cada prop.
- Los `_check` de cada escena.

### Qué genera el compositor

- **Salidas:**
  - `exports/store/appstore/iphone-6.9/<en-US|es-ES|pt-BR|fr-FR|de-DE|it-IT>/NN-id.png`
  - `exports/store/appstore/ipad-13/<locale>/`
  - `exports/store/play/phone/<locale>/`
  - `exports/store/play/feature-graphic.png`
  - `exports/store/contact/{iphone-6.9,ipad-13,play-phone}.png`, hojas de contacto con una fila por idioma y una columna por toma, a 1/5.
- Borra la salida anterior, incluida la `iphone-6.5`.
- **Validaciones:**
  - que cada titular quepa a la k mínima;
  - que no haya celdas vacías;
  - que exista el material en bruto y tenga las tallas esperadas;
  - que las tallas de salida sean exactas;
  - que las salidas sean RGB sin alfa.

## 6. Revisión

Sobre las hojas de contacto:

- A 1/4 se lee el titular y se reconoce el protagonista.
- Las cifras de vida miden unos 40 px o más.
- El «♥ -N» del aviso se lee sin ampliar.
- Los ladrillos continúan de una captura a otra y nada cruza una junta.
- Las líneas base y el rect del móvil son idénticos en las 7 tomas y los 6 idiomas.
- Ningún protagonista tapa el tablero.
- Solo la 03 lleva el marco rojo.
