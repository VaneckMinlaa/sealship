#!/bin/sh
# RC-02 (EF-02, EF-03, EF-06, EF-07, ENF-06) : une image livrée depuis main est signée et
# attestée ; la même chaîne lancée depuis une autre branche ne produit rien de déployable.
. "$(dirname "$0")/lib.sh"
exiger git gh cosign
preuve_debut RC-02 "Signature et attestation sur main uniquement" "EF-02, EF-03, EF-06, EF-07, ENF-06"

# 1. Dernier run réussi sur main.
run_main="$(gh run list -R "$DEPOT" --workflow livraison.yml --branch main --event push --status success \
  --limit 1 --json databaseId --jq '.[0].databaseId')"
sha_main="$(gh run view -R "$DEPOT" "$run_main" --json headSha --jq .headSha)"
note "Run sur main : https://github.com/$DEPOT/actions/runs/$run_main (commit \`$sha_main\`)."
executer gh run view -R "$DEPOT" "$run_main" --json jobs --jq '.jobs[] | .name + " : " + .conclusion'
constat "Sur main, le job de signature réussit" "$(sortie_contient 'Signature et attestation : success')"

executer gh run download -R "$DEPOT" "$run_main" -n sbom-et-scan -D "$(mktemp -d)"
constat "Le SBOM CycloneDX est téléchargeable depuis le pipeline (EF-03)" "$(code_nul)"

executer docker buildx imagetools inspect "$IMAGE_NAME:$sha_main" --format '{{json .Manifest.Digest}}'
digest_main="$(printf '%s' "$SORTIE" | tr -d '"' | tail -n 1)"
ref_main="$IMAGE_NAME@$digest_main"
note "Image livrée : \`$ref_main\`."

executer cosign verify "$ref_main" --certificate-identity "$IDENTITE" --certificate-oidc-issuer "$EMETTEUR"
constat "La signature se vérifie avec l'identité exacte du pipeline (EF-06)" "$(code_nul)"
# Le contenu de l'attestation (le SBOM, plus d'un Mo) n'est pas recopié dans la preuve.
executer sh -c "cosign verify-attestation '$ref_main' --type cyclonedx --certificate-identity '$IDENTITE' \
  --certificate-oidc-issuer '$EMETTEUR' > /dev/null"
constat "L'attestation SBOM se vérifie à partir du digest (EF-07)" "$(code_nul)"

# 2. Même chaîne depuis une autre branche.
note "Une branche temporaire, sans modification de code, relance la chaîne complète."
BRANCHE="$(nom_branche RC-02)"
sha_branche="$(branche_temporaire RC-02 'date > recette/.rc-02')"
run_branche="$(attendre_run "$sha_branche")"
note "Run sur la branche \`$BRANCHE\` : https://github.com/$DEPOT/actions/runs/$run_branche"
executer gh run view -R "$DEPOT" "$run_branche" --json jobs --jq '.jobs[] | .name + " : " + .conclusion'
constat "Sur une branche, l'image est construite et scannée" "$(sortie_contient 'SBOM et scan des vulnérabilités : success')"
constat "Sur une branche, le job de signature n'est pas exécuté (ENF-06)" "$(sortie_contient 'Signature et attestation : skipped')"

executer docker buildx imagetools inspect "$IMAGE_NAME:$sha_branche" --format '{{json .Manifest.Digest}}'
ref_branche="$IMAGE_NAME@$(printf '%s' "$SORTIE" | tr -d '"' | tail -n 1)"
executer cosign verify "$ref_branche" --certificate-identity "$IDENTITE" --certificate-oidc-issuer "$EMETTEUR"
constat "L'image de la branche n'a aucune signature valide" "$(code_non_nul)"

supprimer_branche "$BRANCHE"
preuve_fin
