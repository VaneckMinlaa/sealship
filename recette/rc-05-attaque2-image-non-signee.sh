#!/bin/sh
# RC-05 (EF-08) : attaque 2, déployer une image qui n'est pas signée.
. "$(dirname "$0")/lib.sh"
exiger docker kubectl
preuve_debut RC-05 "Attaque 2 : image non signée" "EF-08"

note "L'attaquant construit l'application lui-même et la publie sur un registre public (ttl.sh)."
image="${IMAGE_NON_SIGNEE:-$(publier_image_attaquant)}"
note "Image de l'attaquant : \`$image\`."
pod_attaquant rc05-non-signee "$image"
constat "Le pod est refusé" "$(code_non_nul)"
constat "Le refus vient de la règle sealship" "$(sortie_contient 'sealship-images-signees|sealship : image refusée')"
constat "Le message indique la cause (pas de signature du pipeline)" "$(sortie_contient "n'est pas signée par le pipeline")"
executer kubectl --context k3d-sealship -n attaque get pod rc05-non-signee
constat "Aucun pod n'existe" "$(code_non_nul)"
nettoyer_pods_attaque
preuve_fin
