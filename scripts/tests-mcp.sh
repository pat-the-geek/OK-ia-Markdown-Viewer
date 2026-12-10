#!/bin/zsh
# Tests de bout en bout par MCP (Tests/MCP/essais.py) : compile l'app pour le simulateur, puis
# joue les essais sur un coffre neuf, port 5297. À lancer avant chaque soumission.
#
#   scripts/tests-mcp.sh                 # compile, puis tous les essais
#   scripts/tests-mcp.sh --sans-build    # l'app déjà installée au simulateur
#   scripts/tests-mcp.sh --seulement diagrammes
#   scripts/tests-mcp.sh --plan          # et les résultats dans le plan de test de l'iMac (par son MCP)
set -e
cd "$(dirname "$0")/.."
SIM="${TESTS_MCP_SIMULATEUR:-5B08B2DC-6F35-4D82-AE58-5D1D5051A896}"
APP="build/sim/Build/Products/Debug-iphonesimulator/md Viewer.app"
args=()
construire=1
for a in "$@"; do
  if [[ "$a" == "--sans-build" ]]; then construire=0; else args+=("$a"); fi
done
if (( construire )); then
  echo "▸ Compilation pour le simulateur"
  journal=$(mktemp -t tests-mcp-build)
  if ! xcodebuild -project "OK-ia - md Viewer.xcodeproj" -scheme "md Viewer" -configuration Debug \
       -destination "platform=iOS Simulator,id=$SIM" -derivedDataPath build/sim build >"$journal" 2>&1; then
    grep -E 'error:' "$journal" | sort -u | head -20
    echo "✗ La compilation a échoué (journal : $journal)"; exit 1
  fi
  args=(--app "$APP" "${args[@]}")
fi
exec python3 Tests/MCP/essais.py --simulateur "$SIM" "${args[@]}"
