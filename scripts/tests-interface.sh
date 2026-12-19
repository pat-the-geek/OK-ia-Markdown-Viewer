#!/bin/zsh
# 1.8 — Le contrôle des barres d'outils et des menus, plateforme par plateforme (Patrick, 19/12/2026).
# Lance le test d'interface `TestsInterface` (Tests/Interface/BarresEtMenusTests.swift) : l'app Debug
# s'ouvre sur l'accueil, le lecteur et l'éditeur, et chaque commande attendue doit être dans la barre,
# visible, touchable, dans la fenêtre, sans en chevaucher une autre ; ses menus « … » doivent s'ouvrir.
# Sur Mac, la barre des menus aussi. Chaque écran laisse une capture, rangée dans
# build/tests-interface/<profil>/ pour un coup d'œil.
#
#   scripts/tests-interface.sh                  — iPhone (grand et étroit), iPad, Duo et Mac
#   scripts/tests-interface.sh duo mac          — seulement ces profils
#   scripts/tests-interface.sh --plan …         — et le résultat dans le plan de test de l'iMac (par son MCP)
#
# Les simulateurs : « Captures md iPhone » (18 Pro Max, 440 points), « Barres iPhone 14 Pro » (393
# points, l'iPhone 14 Pro de Patrick : le plus étroit, créé pour ce test le 19/12/2026),
# « iPad Pro 13-inch (M5) », « iPhone Duo » (celui-ci dans la posture où il est). Le Mac : l'app Debug, jamais si l'app de TestFlight est ouverte (XCTest
# fermerait toute app au même identifiant). Sur Mac, macOS demande une fois par session le mot de
# passe du « mode d'automatisation » (automationmodetool) : le test attend qu'il soit saisi.
# Plusieurs minutes la première fois (la compilation).
# Code de sortie non nul si un contrôle échoue.
set -uo pipefail
cd "$(dirname "$0")/.."
RACINE="$PWD"
plan=0; profils=()
for a in "$@"; do
  if [[ "$a" == --plan ]]; then plan=1; else profils+=("$a"); fi
done
(( ${#profils} )) || profils=(iphone iphone-etroit ipad duo mac)

typeset -A SIMS
SIMS=(iphone 154AF276-5AFD-416E-B6AF-29163F597D9C
      iphone-etroit 9CA7D8C6-5172-4D9F-BE4E-4722DA4D7005
      ipad   B9D26BD0-3231-478D-8086-15F8BCCBCC42
      duo    5B08B2DC-6F35-4D82-AE58-5D1D5051A896)
BUNDLE=ch.ok-ia.markdownviewer
SORTIE="$RACINE/build/tests-interface"
DD="$SORTIE/dd"
mkdir -p "$SORTIE"
[[ -d "OK-ia - md Viewer.xcodeproj" ]] || xcodegen generate -q

# Le terrain : le coffre de démonstration en français et un document à trois sections.
ESSAI="$SORTIE/essai"
if [[ -d "$ESSAI" ]]; then mv "$ESSAI" ~/.Trash/"essai-barres-$(date +%s)"; fi
mkdir -p "$ESSAI"
cp -R "store/demo/fr" "$ESSAI/demo"
cat > "$ESSAI/document.md" <<'EOF'
# Essai des barres

Un document pour le contrôle des barres d'outils : trois sections, un peu de texte, une liste.

## Première partie

Le lac Léman borde Genève et Lausanne. La ville de Berne est la capitale fédérale de la Suisse.

- un premier point ;
- un second point.

## Deuxième partie

Le Cervin domine Zermatt, dans le canton du Valais.

## Troisième partie

Une dernière section, pour le sommaire.
EOF

echec=0
for p in $profils; do
  echo "▸ $p"
  rm -f "$SORTIE/$p.resultat"
  if [[ "$p" == mac ]]; then
    if pgrep -f "/Applications/md Viewer.app/" >/dev/null; then
      echo "  ⚠️ md Viewer (TestFlight) est ouvert sur ce Mac : le test le fermerait. Quittez-le, puis relancez « $0 mac »."
      echo "pas-lance\nmd Viewer de TestFlight ouvert sur le Mac" > "$SORTIE/$p.resultat"
      echec=1; continue
    fi
    if automationmodetool 2>/dev/null | grep -q "is disabled"; then
      echo "  🔑 macOS va demander le mot de passe du mode d'automatisation : le test attend qu'il soit saisi."
    fi
    destination="platform=macOS,variant=Mac Catalyst"
  elif [[ -n "${SIMS[$p]:-}" ]]; then
    destination="platform=iOS Simulator,id=${SIMS[$p]}"
    xcrun simctl terminate "${SIMS[$p]}" "$BUNDLE" >/dev/null 2>&1
  else
    echo "  profil inconnu (iphone, iphone-etroit, ipad, duo, mac)"; echec=1; continue
  fi
  resultat="$SORTIE/$p.xcresult"
  [[ -d "$resultat" ]] && mv "$resultat" ~/.Trash/"$p-$(date +%s).xcresult"
  journal="$SORTIE/$p.log"
  TEST_RUNNER_OKIA_PROFIL="$p" TEST_RUNNER_OKIA_ESSAI="$ESSAI" \
    xcodebuild test -project "OK-ia - md Viewer.xcodeproj" -scheme TestsInterface \
      -destination "$destination" -derivedDataPath "$DD" -resultBundlePath "$resultat" \
      >"$journal" 2>&1
  code=$?
  # Les échecs, sans le chemin du fichier.
  echecs=$(grep -E "error: -\[|: error: " "$journal" | grep -v "^ld\|xcodebuild: error" \
    | sed -E 's/.*error: -\[[^]]*\] : //; s/^failed - //; s/^.*: error: /  ✘ /; s/^([^ ])/  ✘ \1/' | sort -u)
  [[ -n "$echecs" ]] && print -r -- "$echecs"
  grep -E "Executed [0-9]+ tests?" "$journal" | tail -1 | sed 's/^/  /'
  if (( code )); then
    echec=1
    if grep -qE "Executed [0-9]+ test" "$journal"; then
      { echo echec; print -r -- "$echecs"; } > "$SORTIE/$p.resultat"
    else
      echo "  ✘ le test n'a pas tourné :"
      grep -E "error|failed" "$journal" | grep -v "warning:" | head -8 | sed 's/^/    /'
      { echo pas-lance; grep -E "error|failed" "$journal" | grep -v "warning:" | head -3 | cut -c1-200; } > "$SORTIE/$p.resultat"
    fi
  else
    echo ok > "$SORTIE/$p.resultat"
  fi
  # Les captures, nommées par écran.
  captures="$SORTIE/$p"
  [[ -d "$captures" ]] && mv "$captures" ~/.Trash/"captures-$p-$(date +%s)"
  mkdir -p "$captures"
  if [[ -d "$resultat" ]] && xcrun xcresulttool export attachments --path "$resultat" --output-path "$captures" >/dev/null 2>&1; then
    python3 -I - "$captures" <<'PY'
import json, sys, pathlib
d = pathlib.Path(sys.argv[1])
m = json.loads((d / "manifest.json").read_text())
for test in m:
    for a in test.get("attachments", []):
        src = d / a["exportedFileName"]
        nom = a.get("suggestedHumanReadableName", src.name)
        nom = nom.split("_0_")[0] if "_0_" in nom else pathlib.Path(nom).stem
        if src.exists():
            src.rename(d / (nom + src.suffix))
(d / "manifest.json").unlink()
PY
    echo "  captures : $captures ($(ls "$captures" | wc -l | tr -d ' '))"
  fi
  [[ "$p" == mac ]] || xcrun simctl terminate "${SIMS[$p]}" "$BUNDLE" >/dev/null 2>&1
done
if [[ " ${profils[*]} " == *" mac "* ]]; then
  # L'app Debug du Mac, oubliée de LaunchServices : les documents s'ouvrent dans l'app de TestFlight.
  for a in "$DD"/Build/Products/Debug-maccatalyst/*.app(N); do
    /System/Library/Frameworks/CoreServices.framework/Frameworks/LaunchServices.framework/Support/lsregister -u "$a" >/dev/null 2>&1
  done
fi
if (( plan )); then
  python3 -I Tests/Interface/plan_barres.py "$SORTIE" $profils || echo "  ⚠️ le plan de test n'a pas pu être mis à jour"
fi
(( echec )) && { echo "▸ Des contrôles échouent."; exit 1; }
echo "▸ Barres et menus : tout est en place."
