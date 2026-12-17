# Sprint 09 · Capturas con estilo para App Store y Google Play

**Estado:** pendiente.

## Objetivo

Rehacer las capturas de las dos tiendas para que no sean pantallas sin más. Cada imagen vende una idea del juego, con composición, titular y el estilo pixel de Goblin Shift. Se hace al final, con el juego del rework terminado.

## Contexto

- `store/README.md` (capturas actuales: `godot -- qa=store_shots` y `qa=locale_visuals`, salida en `exports/store/`) y `store/listings.json`
- `~/codigo/store-shots/make_shots.py`: ya compone capturas con estilo propio por juego, Goblin Shift incluido (`goblin/`). Partir de ahí, no desde cero
- `docs/game-bible.md` (pilares y lo que vende el juego), `assets/sprites/` (goblins, jefes, objetos, GUI pixel), la fuente pixel del juego

## Tareas

- [ ] **Guion de 6–8 capturas**, una idea por imagen: fusionar es atacar, el jefe, la horda que avisa, la tienda y los objetos, los 6 capítulos, Infinito y récords, el goblin dorado y las pieles. Lo decide el `director-arte`
- [ ] **Estilo:** fondo y marco propios (no la captura a pantalla completa), titular corto con la fuente pixel del juego, goblins y jefes saliéndose del marco del móvil, colores del juego. Se ve como un conjunto, de izquierda a derecha
- [ ] **Escenas montadas** con el modo QA: tableros preparados que enseñen cada idea (una fusión que mata, un jefe a media vida, el aviso con daño)
- [ ] **Titulares en los 6 idiomas**, cortos, desde `translations.csv` o un CSV propio de tienda
- [ ] **App Store:** iPhone 6,9" (1320×2868) y iPad 13" (2064×2752)
- [ ] **Google Play:** capturas de teléfono (9:16, p. ej. 1080×1920 o más) y el gráfico de funciones de 1024×500
- [ ] Un solo comando que genere todo (`tools/dev.sh tiendas`, o `make_shots.py goblin` con las capturas del modo QA como entrada)
- [ ] `store/README.md` al día

## Fuera

Vídeo de previsualización. Cambiar el icono de la app.

## Hecho cuando

- [ ] Todas las tallas y los 6 idiomas generados con un comando, sin retoques a mano
- [ ] El `director-arte` revisa el conjunto entero (hoja de contacto con todas las capturas) y no pide cambios
- [ ] El autor las sube a App Store Connect y a Google Play Console
