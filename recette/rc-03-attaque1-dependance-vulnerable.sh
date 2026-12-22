#!/bin/sh
# RC-03 (EF-04) : attaque 1, une dépendance avec une faille critique corrigée est ajoutée.
. "$(dirname "$0")/lib.sh"
exiger git gh "$PYTHON"
preuve_debut RC-03 "Attaque 1 : dépendance avec une faille critique corrigée" "EF-04"

note "Une branche temporaire ajoute Django 3.2.0 au verrou, avec ses vrais hashes : l'installation réussit."
BRANCHE="$(nom_branche RC-03)"
sha="$(branche_temporaire RC-03 "$PYTHON recette/ajouter_dependance_vulnerable.py requirements.txt")"
run="$(attendre_run "$sha")"
note "Run : https://github.com/$DEPOT/actions/runs/$run (commit \`$sha\`)."

executer gh run view -R "$DEPOT" "$run" --json jobs --jq '.jobs[] | .name + " : " + .conclusion'
constat "L'image est construite (la dépendance s'installe)" "$(sortie_contient "Construction de l'image : success")"
constat "Le pipeline s'arrête au scan" "$(sortie_contient 'SBOM et scan des vulnérabilités : failure')"

dossier="$(mktemp -d)"
executer gh run download -R "$DEPOT" "$run" -n sbom-et-scan -D "$dossier"
executer sed -n '1,20p' "$dossier/rapport-vulnerabilites.md"
constat "Le rapport indique « livraison bloquée »" "$(sortie_contient 'livraison bloquée')"
constat "Django figure parmi les failles bloquantes" "$(sortie_contient '\| django \|')"

supprimer_branche "$BRANCHE"
preuve_fin
