#!/usr/bin/env bash
# Atajos de desarrollo de Goblin Shift. Uso: tools/dev.sh <orden> [args]
#   import                          reconstruye la caché de clases de Godot (.godot/)
#   test                            tests headless del motor
#   bot [política] [config] [n]     bot de balance: random|greedy, none|all|stars:<N>|min|max|campaign|cap:<1-6>[:objetos], n partidas
#                                   escribe build/balance/<política>_<config>.jsonl y su resumen
#                                   objetos abiertos: none (Poción y Espada), all, stars:N (los de N estrellas), min (1★ por capítulo ganado), max (3★)
#                                   cap:3 juega el capítulo 3 con lo de serie; cap:3:min, con lo del mínimo de estrellas; cap:1:none:tutorial, con el tablero y los spawns del tutorial
#                                   endless[:cfg] juega Infinito (cfg: none|all, por defecto all); BOT_ENDLESS_JSON=<archivo> sustituye la curva de data/endless.json
#   e2e                             tools/e2e.sh
#   fotos                           tools/screenshot.sh
set -euo pipefail
cd "$(dirname "$0")/.."
GODOT="${GODOT:-godot}"
# Tests, bot and e2e run on a throwaway profile, never on the real save (see SaveManager).
export GOBLIN_SHIFT_ISOLATED=1

ensure_import() {
	[[ -f .godot/global_script_class_cache.cfg ]] || "$GODOT" --headless --path . --import >/dev/null 2>&1 || true
}

case "${1:-}" in
	import)
		"$GODOT" --headless --path . --import
		;;
	test)
		ensure_import
		"$GODOT" --headless --path . -s tests/test_grid_engine.gd
		;;
	bot)
		ensure_import
		policy="${2:-greedy}"; config="${3:-none}"; n="${4:-300}"
		mkdir -p build/balance
		out="build/balance/${policy}_${config//:/_}.jsonl"
		"$GODOT" --headless --path . -s tools/balance/bot.gd -- "$policy" "$config" "$n" 1 "$out" >/dev/null 2>&1
		python3 tools/balance/agg.py "$out"
		;;
	e2e)
		tools/e2e.sh "${@:2}"
		;;
	fotos)
		tools/screenshot.sh "${@:2}"
		;;
	*)
		sed -n '2,13p' "$0"
		exit 1
		;;
esac
