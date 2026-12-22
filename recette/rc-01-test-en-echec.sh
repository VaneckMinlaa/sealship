#!/bin/sh
# RC-01 (EF-01) : un test volontairement faux arrête le pipeline avant le build.
. "$(dirname "$0")/lib.sh"
exiger git gh
preuve_debut RC-01 "Un test en échec arrête le pipeline" "EF-01"

note "Une branche temporaire ajoute un test qui échoue toujours, puis est poussée sur GitHub."
modif='printf "def test_volontairement_faux():\n    assert 1 + 1 == 3\n" > tests/test_recette_rc01.py'
BRANCHE="$(nom_branche RC-01)"
sha="$(branche_temporaire RC-01 "$modif")"
note "Commit poussé : \`$sha\` sur la branche \`$BRANCHE\`."
run="$(attendre_run "$sha")"
note "Run GitHub Actions : https://github.com/$DEPOT/actions/runs/$run"

executer gh run view -R "$DEPOT" "$run" --json jobs --jq '.jobs[] | .name + " : " + .conclusion'
constat "Le job de tests échoue" "$(sortie_contient 'Tests et conformité : failure')"
constat "La construction de l'image n'est pas lancée" "$(sortie_contient "Construction de l'image : skipped")"
constat "Aucune signature" "$(sortie_contient 'Signature et attestation : skipped')"

supprimer_branche "$BRANCHE"
note "Branche temporaire supprimée."
preuve_fin
