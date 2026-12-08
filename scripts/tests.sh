#!/bin/zsh
# Les tests automatiques de md Viewer (1.7) : la frappe Markdown de l'éditeur, sur ce Mac, sans
# simulateur ni app. Quelques secondes. Code de sortie non nul si un test échoue.
#   scripts/tests.sh            — tout
#   scripts/tests.sh -q         — n'affiche que le résumé et les échecs
set -euo pipefail
cd "$(dirname "$0")/.."
[[ -d "md Viewer.xcodeproj" ]] || xcodegen generate >/dev/null
DD="${TESTS_DERIVED_DATA:-build/Tests}"
journal=$(mktemp -t tests-mdviewer)
if xcodebuild test -scheme Tests -destination "platform=macOS" -derivedDataPath "$DD" >"$journal" 2>&1; then
  ok=1
else
  ok=0
fi
if [[ "${1:-}" == "-q" ]]; then
  grep -E "✘|failed|error:|Test run with|recorded an issue" "$journal" | grep -v "exit code 0" || true
else
  grep -E "✔|✘|failed|error:|Test run with|recorded an issue" "$journal" | grep -v "exit code 0" || true
fi
rm -f "$journal"
(( ok )) || { echo "▸ Des tests échouent."; exit 1; }
echo "▸ Tous les tests passent."
