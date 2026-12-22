#!/bin/sh
# RC-09 (EF-09) : rechercher un composant présent, puis absent, dans les versions livrées.
. "$(dirname "$0")/lib.sh"
exiger cosign "$PYTHON"
preuve_debut RC-09 "Recherche d'un composant dans les versions livrées" "EF-09"

present="${COMPOSANT_PRESENT:-fastapi}"
absent="${COMPOSANT_ABSENT:-log4j-core}"

livree="$(image_livree)"
note "Dernière image livrée sur main : \`$livree\`. Elle doit figurer dans les résultats, avec ce digest exact."
note "Premier appel, cache vide : chaque attestation est téléchargée et vérifiée."
export SEALSHIP_CACHE="$(mktemp -d)"
debut=$(date +%s)
executer "$PYTHON" "$RACINE/tools/find_component.py" "$present"
duree_froid=$(( $(date +%s) - debut ))
constat "Le composant présent est trouvé dans au moins une version livrée" "$(sortie_contient 'sha256:[0-9a-f]{64}')"
constat "Le digest de la dernière image livrée figure dans les résultats" "$(sortie_contient "${livree#*@}")"
constat "Recherche à froid en moins d'une minute ($duree_froid s)" "$([ "$duree_froid" -lt 60 ] && echo vrai || echo faux)"

note "Deuxième appel, cache rempli (SBOM vérifiés, indexés par digest)."
debut=$(date +%s)
executer "$PYTHON" "$RACINE/tools/find_component.py" "$present" --json
duree_chaud=$(( $(date +%s) - debut ))
constat "Recherche avec cache en moins d'une minute ($duree_chaud s)" "$([ "$duree_chaud" -lt 60 ] && echo vrai || echo faux)"

executer "$PYTHON" "$RACINE/tools/find_component.py" "$absent" --json
constat "Le composant absent donne une liste vide" "$(printf '%s' "$SORTIE" | head -n 1 | grep -q '^\[\]$' && echo vrai || echo faux)"
note "Indicateur « recherche d'un composant » : $duree_froid s à froid, $duree_chaud s avec cache (cible : moins de 60 s)."
rm -rf "$SEALSHIP_CACHE"
preuve_fin
