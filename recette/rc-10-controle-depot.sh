#!/bin/sh
# RC-10 (ENF-01, ENF-02, ENF-04, ENF-05) : aucun secret, versions figées, digests, conteneur non root.
. "$(dirname "$0")/lib.sh"
exiger docker "$PYTHON"
preuve_debut RC-10 "Contrôle du dépôt et de l'image" "ENF-01, ENF-02, ENF-04, ENF-05"

executer "$PYTHON" "$RACINE/ci/check_repo.py" "$RACINE"
constat "Aucun écart dans le dépôt (secrets, versions, SHA-256, hashes, digests, USER)" "$(code_nul)"

image="${IMAGE:-$(image_livree)}"
note "Image contrôlée, construite par le pipeline : \`$image\`."
executer docker pull -q "$image"
executer docker inspect --format '{{.Config.User}}' "$image"
constat "L'image déclare l'utilisateur 10001" "$(sortie_contient '^10001$')"
executer docker run --rm --entrypoint id "$image"
constat "Le processus du conteneur ne tourne pas en root" "$(sortie_contient '^uid=10001')"
preuve_fin
