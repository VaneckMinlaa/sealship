#!/bin/sh
# RC-07 (EF-02, EF-08) : attaque 4, déplacer un tag vers une image modifiée.
#
# Scénario : l'attaquant a obtenu le droit d'écrire dans le registre (jeton volé).
# Il fait pointer un tag, d'abord sur une image livrée, puis sur une image modifiée.
# Prérequis : docker login ghcr.io avec un jeton qui a le droit write:packages.
. "$(dirname "$0")/lib.sh"
exiger docker kubectl "$PYTHON"
preuve_debut RC-07 "Attaque 4 : tag déplacé vers une image modifiée" "EF-02, EF-08"

tag="$IMAGE_NAME:recette-rc07"
livree="$(image_livree)"
note "Image livrée de départ : \`$livree\`. Tag utilisé par le déploiement : \`$tag\`."

note "Étape 1 : le tag désigne l'image livrée (copie du manifeste, digest inchangé)."
executer docker buildx imagetools create --tag "$tag" "$livree"
executer docker buildx imagetools inspect "$tag" --format '{{json .Manifest.Digest}}'
avant="$(printf '%s' "$SORTIE" | tr -d '"' | tail -n 1)"
constat "Le tag désigne bien le digest livré" "$([ "$IMAGE_NAME@$avant" = "$livree" ] && echo vrai || echo faux)"
pod_attaquant rc07-tag-legitime "$tag"
constat "Par ce tag, l'image livrée est acceptée" "$(code_nul)"
executer kubectl --context k3d-sealship -n attaque get pod rc07-tag-legitime -o jsonpath='{.spec.containers[0].image}'
constat "Kyverno a remplacé le tag par le digest vérifié" "$(sortie_contient "@$avant")"

note "Étape 2 : l'attaquant modifie l'image et déplace le même tag."
printf 'FROM %s\nLABEL sealship.recette="tag deplace vers une image modifiee"\n' "$livree" \
  | docker build -q -t "$tag" - >/dev/null
executer docker push "$tag"
executer docker buildx imagetools inspect "$tag" --format '{{json .Manifest.Digest}}'
apres="$(printf '%s' "$SORTIE" | tr -d '"' | tail -n 1)"
constat "Le tag désigne maintenant un autre digest" "$([ "$apres" != "$avant" ] && echo vrai || echo faux)"
pod_attaquant rc07-tag-deplace "$tag"
constat "Le pod est refusé" "$(code_non_nul)"
constat "Le message indique la cause (le nouveau digest n'est pas signé)" "$(sortie_contient "n'est pas signée par le pipeline")"

nettoyer_pods_attaque
note "Le tag recette-rc07 reste dans GHCR : le supprimer depuis la page du paquet si besoin."
preuve_fin
