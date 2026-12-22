#!/bin/sh
# RC-08 (ENF-03) : attaque 5, modifier le hash d'une dépendance : pip refuse l'installation.
. "$(dirname "$0")/lib.sh"
exiger "$PYTHON"
preuve_debut RC-08 "Attaque 5 : hash de dépendance modifié" "ENF-03"

dossier="$(mktemp -d)"
trap 'rm -rf "$dossier"' EXIT
# Entrée réelle du verrou pour idna (paquet pur Python, identique sur toutes les plateformes).
"$PYTHON" - "$RACINE/requirements.txt" "$dossier" <<'PY'
import re, sys, pathlib
texte = pathlib.Path(sys.argv[1]).read_text(encoding="utf-8")
entree = re.search(r"^idna==.*?(?=^\S)", texte, re.S | re.M).group(0)
entree = "\n".join(l for l in entree.splitlines() if not l.strip().startswith("#")).rstrip(" \\\n")
pathlib.Path(sys.argv[2], "intact.txt").write_text(entree + "\n", encoding="utf-8")
# L'attaquant remplace le premier caractère de chaque hash.
modifie = re.sub(r"sha256:([0-9a-f])", lambda m: "sha256:" + ("0" if m.group(1) != "0" else "1"), entree)
pathlib.Path(sys.argv[2], "modifie.txt").write_text(modifie + "\n", encoding="utf-8")
PY

note "Témoin : avec le verrou intact, pip télécharge et accepte le paquet."
executer cat "$dossier/intact.txt"
executer "$PYTHON" -m pip download --no-deps --require-hashes -r "$dossier/intact.txt" -d "$dossier/ok" --quiet
constat "Verrou intact : installation acceptée" "$(code_nul)"

note "Attaque : les hashes du verrou ne correspondent plus au paquet publié."
executer cat "$dossier/modifie.txt"
executer "$PYTHON" -m pip download --no-deps --require-hashes -r "$dossier/modifie.txt" -d "$dossier/ko"
constat "Hash modifié : installation refusée" "$(code_non_nul)"
constat "pip signale que les hashes ne correspondent pas" "$(sortie_contient 'DO NOT MATCH THE HASHES')"
preuve_fin
