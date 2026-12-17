#!/usr/bin/env bash
# Atajos de desarrollo de Goblin Shift. Uso: tools/dev.sh <orden> [args]
#   import                          reconstruye la caché de clases de Godot (.godot/)
#   test                            tests headless del motor
#   bot [política] [config] [n]     bot de balance: random|greedy, none|all|all_noskin|campaign, n partidas
#                                   escribe build/balance/<política>_<config>.jsonl y su resumen
#   e2e                             tools/e2e.sh
#   fotos                           tools/screenshot.sh
set -euo pipefail
cd "$(dirname "$0")/.."
GODOT="${GODOT:-godot}"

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
		out="build/balance/${policy}_${config}.jsonl"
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
		sed -n '2,9p' "$0"
		exit 1
		;;
esac
