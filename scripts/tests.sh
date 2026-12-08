#!/bin/zsh
# Les tests automatiques de md Viewer (1.7), sur ce Mac, sans simulateur ni app :
#   1. la frappe Markdown de l'éditeur (Swift, cible TestsEditeur) ;
#   2. le rendu des documents, du texte au HTML (render.js dans Node, Tests/Rendu).
# Quelques secondes. Code de sortie non nul si un test échoue.
#   scripts/tests.sh            — tout, cas par cas
#   scripts/tests.sh -q         — n'affiche que le résumé et les échecs
set -euo pipefail
cd "$(dirname "$0")/.."
calme=0; [[ "${1:-}" == "-q" ]] && calme=1
echec=0

# --- 1. L'éditeur -------------------------------------------------------------------
[[ -d "md Viewer.xcodeproj" ]] || xcodegen generate >/dev/null
DD="${TESTS_DERIVED_DATA:-build/Tests}"
journal=$(mktemp -t tests-mdviewer)
xcodebuild test -scheme Tests -destination "platform=macOS" -derivedDataPath "$DD" >"$journal" 2>&1 || echec=1
if (( calme )); then motif="✘|failed|error:|Test run with|recorded an issue"
else motif="✔|✘|failed|error:|Test run with|recorded an issue"; fi
echo "▸ Éditeur (frappe Markdown)"
grep -E "$motif" "$journal" | grep -v "exit code 0" || true
rm -f "$journal"

# --- 2. Le rendu ----------------------------------------------------------------------
echo "▸ Rendu (render.js)"
if command -v node >/dev/null; then
  journal=$(mktemp -t tests-rendu)
  node --test Tests/Rendu/rendu.test.mjs >"$journal" 2>&1 || echec=1
  if (( calme )); then
    grep -E "^ℹ (tests|pass|fail)|✖|actual:|expected:" "$journal" | grep -v "failing tests:" || true
  else
    grep -E "^✔|^ +✔|✖|^ℹ (tests|pass|fail)|actual:|expected:" "$journal" || true
  fi
  rm -f "$journal"
else
  echo "  ⚠️ Node absent (brew install node) : les tests du rendu n'ont pas tourné."
  echec=1
fi

(( echec )) && { echo "▸ Des tests échouent."; exit 1; }
echo "▸ Tous les tests passent."
