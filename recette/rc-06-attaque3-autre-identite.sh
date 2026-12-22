#!/bin/sh
# RC-06 (EF-08) : attaque 3, déployer une image correctement signée, mais par une autre identité.
. "$(dirname "$0")/lib.sh"
exiger docker kubectl cosign
preuve_debut RC-06 "Attaque 3 : image signée par une autre identité" "EF-08"

cles="$(mktemp -d)"
trap 'rm -rf "$cles"' EXIT
image="$(publier_image_attaquant)"
note "L'attaquant publie l'image \`$image\` et la signe avec sa propre clé, générée pour l'occasion puis détruite."
(cd "$cles" && COSIGN_PASSWORD="" cosign generate-key-pair >/dev/null 2>&1)
executer env COSIGN_PASSWORD="" cosign sign --yes --key "$cles/cosign.key" "$image"
constat "L'image est signée par l'attaquant" "$(code_nul)"
# ttl.sh met quelques secondes à exposer une signature tout juste poussée.
for tentative in 1 2 3 4 5 6; do
  executer cosign verify --key "$cles/cosign.pub" "$image"
  [ "$CODE" -eq 0 ] && break
  sleep 5
done
constat "Sa signature est valide pour sa propre clé" "$(code_nul)"

pod_attaquant rc06-autre-identite "$image"
constat "Le pod est refusé" "$(code_non_nul)"
constat "Le message indique la cause (pas de signature du pipeline)" "$(sortie_contient "n'est pas signée par le pipeline")"
nettoyer_pods_attaque
preuve_fin
