#!/bin/sh
# Indicateur « images légitimes refusées par erreur » (section 10) : dix déploiements
# d'images conformes, cible 0 refus. Les images sont les dernières versions livrées.
. "$(dirname "$0")/lib.sh"
exiger kubectl cosign "$PYTHON"
preuve_debut IND-faux-refus "Dix déploiements d'images conformes" "Indicateur section 10"
k="kubectl --context k3d-sealship"

images="$("$PYTHON" "$RACINE/tools/find_component.py" fastapi --json | "$PYTHON" -c \
  "import json,sys; print('\n'.join(sorted({'$IMAGE_NAME@'+r['digest'] for r in json.load(sys.stdin)})))")"
nombre=$(printf '%s\n' "$images" | grep -c sha256 || true)
note "$nombre version(s) livrée(s) distincte(s) ; elles sont réutilisées à tour de rôle pour dix déploiements."
[ "$nombre" -gt 0 ] || { constat "Au moins une version livrée" faux; preuve_fin; }

refus=0
for i in $(seq 1 10); do
  image="$(printf '%s\n' "$images" | sed -n "$(( (i - 1) % nombre + 1 ))p")"
  executer $k -n attaque run "ind-legitime-$i" --image="$image" --restart=Never
  [ "$CODE" -eq 0 ] || refus=$((refus + 1))
done
$k -n attaque delete pods -l run --wait=false >/dev/null 2>&1 || true
note "Refus à tort : $refus sur 10."
constat "Aucune image légitime refusée" "$([ "$refus" -eq 0 ] && echo vrai || echo faux)"
preuve_fin
