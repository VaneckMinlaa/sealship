#!/bin/sh
# RC-04 (EF-05) : une exception valide laisse passer la faille ; expirée, elle bloque.
# Rejoué localement, sur le rapport Grype de référence tests/fixtures/grype-rapport.json
# (faille critique corrigeable GHSA-8q59-q68h-6hv4 / CVE-2020-14343 dans PyYAML 5.3.1).
. "$(dirname "$0")/lib.sh"
exiger "$PYTHON"
preuve_debut RC-04 "Exception valide, puis expirée" "EF-05"

dossier="$(mktemp -d)"
trap 'rm -rf "$dossier"' EXIT
rapport="$RACINE/tests/fixtures/grype-rapport.json"
jour() { "$PYTHON" -c "import datetime as d; print(d.date.today() + d.timedelta(days=$1))"; }

ecrire() { # ecrire <fichier> <accordée> <expire>
  cat > "$1" <<TOML
mainteneurs = ["VaneckMinlaa"]

[[exception]]
id = "CVE-2020-14343"
paquet = "PyYAML"
justification = "Recette RC-04 : PyYAML ne lit aucune donnée externe dans cette image"
approbateur = "VaneckMinlaa"
accordee_le = $2
expire_le = $3
TOML
}

note "Sans exception, la faille critique corrigeable bloque la livraison."
printf 'mainteneurs = ["VaneckMinlaa"]\n' > "$dossier/aucune.toml"
executer "$PYTHON" "$RACINE/ci/vuln_gate.py" gate --report "$rapport" --exceptions "$dossier/aucune.toml"
constat "Sans exception : livraison bloquée" "$(code_non_nul)"

ecrire "$dossier/valide.toml" "$(jour -2)" "$(jour 20)"
note "Exception valide : accordée il y a 2 jours, pour 22 jours, par un mainteneur."
executer cat "$dossier/valide.toml"
executer "$PYTHON" "$RACINE/ci/vuln_gate.py" gate --report "$rapport" --exceptions "$dossier/valide.toml"
constat "Exception valide : livraison autorisée" "$(code_nul)"
constat "L'exception apparaît au rapport avec son approbateur" "$(sortie_contient 'VaneckMinlaa, jusqu')"

ecrire "$dossier/expiree.toml" "$(jour -40)" "$(jour -10)"
note "La même exception, expirée depuis 10 jours."
executer "$PYTHON" "$RACINE/ci/vuln_gate.py" gate --report "$rapport" --exceptions "$dossier/expiree.toml"
constat "Exception expirée : livraison bloquée" "$(code_non_nul)"
constat "Le motif « expirée » est donné" "$(sortie_contient 'expirée le')"

ecrire "$dossier/trop-longue.toml" "$(jour -1)" "$(jour 45)"
note "Une exception de 46 jours dépasse la durée maximale de 30 jours."
executer "$PYTHON" "$RACINE/ci/vuln_gate.py" check-exceptions --exceptions "$dossier/trop-longue.toml"
constat "Exception de plus de 30 jours refusée" "$(code_non_nul)"
preuve_fin
