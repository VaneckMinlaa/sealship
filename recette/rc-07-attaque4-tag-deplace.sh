#!/bin/sh
# RC-07 (EF-02, EF-08) : attaque 4, déplacer un tag vers une image modifiée.
#
# Scénario : l'attaquant peut écrire dans le registre d'où le cluster tire l'image
# (jeton volé, miroir compromis). Un déploiement désigne l'image par un tag. L'attaquant
# fait d'abord pointer ce tag sur une image livrée, puis sur une image modifiée.
#
# Registre attaqué : par défaut un dépôt éphémère de ttl.sh, qui reçoit une copie exacte
# de l'image livrée AVEC sa signature et son attestation (oras cp -r, digest inchangé).
# Pour jouer le scénario sur GHCR même :
#   docker login ghcr.io   (jeton avec le droit write:packages)
#   DEPOT_ATTAQUE=ghcr.io/vaneckminlaa/sealship sh recette/rc-07-attaque4-tag-deplace.sh
. "$(dirname "$0")/lib.sh"
exiger docker kubectl oras cosign "$PYTHON"
preuve_debut RC-07 "Attaque 4 : tag déplacé vers une image modifiée" "EF-02, EF-08"

depot="${DEPOT_ATTAQUE:-ttl.sh/sealship-rc07-$(date +%s)}"
tag="$depot:recette-rc07"
livree="$(image_livree)"
digest_livre="${livree#*@}"
note "Image livrée de départ : \`$livree\`. Le déploiement désigne l'image par le tag \`$tag\`."

note "Étape 1 : le tag désigne l'image livrée. Copie exacte, avec signature et attestation."
for tentative in 1 2 3; do
  executer oras cp -r "$livree" "$tag"
  [ "$CODE" -eq 0 ] && break
  sleep 10
done
executer docker buildx imagetools inspect "$tag" --format '{{json .Manifest.Digest}}'
avant="$(printf '%s' "$SORTIE" | tr -d '"' | tail -n 1)"
constat "Le tag désigne le digest livré" "$([ "$avant" = "$digest_livre" ] && echo vrai || echo faux)"
for tentative in 1 2 3 4 5 6; do
  executer cosign verify "$depot@$avant" --certificate-identity "$IDENTITE" --certificate-oidc-issuer "$EMETTEUR"
  [ "$CODE" -eq 0 ] && break
  sleep 5
done
constat "Dans ce registre, l'image porte la signature du pipeline" "$(code_nul)"
pod_attaquant rc07-tag-legitime "$tag"
constat "Par ce tag, l'image livrée est acceptée" "$(code_nul)"
executer kubectl --context k3d-sealship -n attaque get pod rc07-tag-legitime -o jsonpath='{.spec.containers[0].image}'
constat "Kyverno a remplacé le tag par le digest vérifié" "$(sortie_contient "@$avant")"

note "Étape 2 : l'attaquant modifie l'image et déplace le même tag."
printf 'FROM %s\nLABEL sealship.recette="tag deplace vers une image modifiee"\n' "$livree" \
  | docker build -q -t "$tag" - >/dev/null
for tentative in 1 2 3; do
  executer docker push "$tag"
  [ "$CODE" -eq 0 ] && break
  sleep 10
done
executer docker buildx imagetools inspect "$tag" --format '{{json .Manifest.Digest}}'
apres="$(printf '%s' "$SORTIE" | tr -d '"' | tail -n 1)"
constat "Le tag désigne maintenant un autre digest" "$([ -n "$apres" ] && [ "$apres" != "$avant" ] && echo vrai || echo faux)"
pod_attaquant rc07-tag-deplace "$tag"
constat "Le pod est refusé" "$(code_non_nul)"
constat "Le message indique la cause (le nouveau digest n'est pas signé)" "$(sortie_contient "n'est pas signée par le pipeline")"

nettoyer_pods_attaque
case "$depot" in
  ttl.sh/*) note "Le dépôt ttl.sh s'efface de lui-même (24 h au plus)." ;;
  *) note "Le tag recette-rc07 reste dans $depot : le supprimer depuis la page du paquet." ;;
esac
preuve_fin
