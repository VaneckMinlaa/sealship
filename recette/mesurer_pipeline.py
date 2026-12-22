"""RC-12 (ENF-08) : médiane de la durée des cinq derniers pipelines complets sur main.

Un pipeline complet est un run réussi du workflow livraison.yml déclenché par un push
sur main : tests, build, scan, signature et attestation. La durée va du démarrage du
run à sa fin. Écrit la preuve dans docs/preuves/RC-12.md.

Usage : python recette/mesurer_pipeline.py [--nombre 5] [--branche main]
"""

import argparse
import datetime as dt
import json
import statistics
import subprocess
import sys
import urllib.request
from pathlib import Path

DEPOT = "VaneckMinlaa/sealship"
CIBLE_SECONDES = 600
PREUVE = Path(__file__).resolve().parent.parent / "docs" / "preuves" / "RC-12.md"


def runs(branche: str, nombre: int) -> list[dict]:
    url = (f"https://api.github.com/repos/{DEPOT}/actions/workflows/livraison.yml/runs"
           f"?branch={branche}&event=push&status=success&per_page={nombre}")
    requete = urllib.request.Request(url, headers={"Accept": "application/vnd.github+json",
                                                   "User-Agent": "sealship-recette"})
    with urllib.request.urlopen(requete, timeout=20) as r:
        return json.load(r)["workflow_runs"][:nombre]


def secondes(run: dict) -> float:
    debut = dt.datetime.fromisoformat(run["run_started_at"].replace("Z", "+00:00"))
    fin = dt.datetime.fromisoformat(run["updated_at"].replace("Z", "+00:00"))
    return (fin - debut).total_seconds()


def main() -> int:
    parser = argparse.ArgumentParser()
    parser.add_argument("--nombre", type=int, default=5)
    parser.add_argument("--branche", default="main")
    args = parser.parse_args()

    mesures = [(r, secondes(r)) for r in runs(args.branche, args.nombre)]
    commit = subprocess.run(["git", "rev-parse", "--short", "HEAD"], capture_output=True, text=True).stdout.strip()
    lignes = [
        "# RC-12 : Durée du pipeline complet", "",
        "| Rubrique | Valeur |", "| --- | --- |",
        "| Exigences | ENF-08 |",
        f"| Date | {dt.datetime.now(dt.UTC):%Y-%m-%d %H:%M UTC} |",
        f"| Commit du dépôt | `{commit or 'inconnu'}` |",
        "| Script | `recette/mesurer_pipeline.py` |", "",
        f"Runs réussis du workflow `livraison.yml`, push sur `{args.branche}` (pipeline complet, signature comprise).", "",
        "| Run | Commit | Début | Durée |", "| --- | --- | --- | --- |",
    ]
    for r, s in mesures:
        lignes.append(f"| [{r['id']}]({r['html_url']}) | `{r['head_sha'][:7]}` | {r['run_started_at']} | {s / 60:.1f} min |")
    lignes.append("")
    if len(mesures) < args.nombre:
        lignes += [f"- [ ] **ÉCART** : {len(mesures)} run(s) disponible(s) sur {args.nombre} demandés.", ""]
        resultat = "ÉCHOUÉ"
    else:
        mediane = statistics.median(s for _, s in mesures)
        ok = mediane < CIBLE_SECONDES
        lignes += [f"- [{'x' if ok else ' '}] Médiane : **{mediane / 60:.1f} min** (cible : moins de 10 min)", ""]
        resultat = "RÉUSSI" if ok else "ÉCHOUÉ"
    lignes.append(f"**Résultat : {resultat}**")
    PREUVE.parent.mkdir(parents=True, exist_ok=True)
    PREUVE.write_text("\n".join(lignes) + "\n", encoding="utf-8")
    print("\n".join(lignes))
    return 0 if resultat == "RÉUSSI" else 1


if __name__ == "__main__":
    sys.exit(main())
