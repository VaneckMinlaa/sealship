"""Attaque 1 (RC-03) : ajoute au verrou une dépendance qui a des failles critiques corrigées.

Django 3.2.0 (avril 2021) a plusieurs failles critiques corrigées depuis, par exemple
CVE-2022-34265 (injection SQL, corrigée en 3.2.14). Les entrées sont ajoutées avec leurs
vrais hashes PyPI : l'installation réussit, c'est le scan qui doit arrêter la livraison.
"""

import json
import sys
import urllib.request

PAQUETS = {"django": "3.2", "asgiref": "3.3.4", "pytz": "2021.1", "sqlparse": "0.4.1"}


def hashes(nom: str, version: str) -> list[str]:
    with urllib.request.urlopen(f"https://pypi.org/pypi/{nom}/{version}/json", timeout=20) as r:
        fichiers = json.load(r)["urls"]
    return sorted(f["digests"]["sha256"] for f in fichiers)


def main(chemin: str = "requirements.txt") -> None:
    lignes = ["# Recette RC-03 : dépendance vulnérable ajoutée volontairement"]
    for nom, version in PAQUETS.items():
        lignes.append(f"{nom}=={version} \\")
        lignes.extend(f"    --hash=sha256:{h} \\" for h in hashes(nom, version))
        lignes[-1] = lignes[-1].removesuffix(" \\")
    with open(chemin, "a", encoding="utf-8") as f:
        f.write("\n".join(lignes) + "\n")


if __name__ == "__main__":
    main(*sys.argv[1:])
