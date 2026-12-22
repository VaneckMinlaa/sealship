"""Décide si une image peut être livrée, à partir du rapport JSON de Grype.

Règles (cahier des charges, section 7) :
- faille critique avec correctif : livraison bloquée, sauf exception valide ;
- faille critique sans correctif : livraison permise, faille inscrite au rapport ;
- exception : fichier versionné, justification, approbateur mainteneur,
  30 jours au plus ; une exception expirée ou mal formée bloque le pipeline.

Usage :
    python ci/vuln_gate.py check-exceptions --exceptions security/exceptions.toml
    python ci/vuln_gate.py gate --report grype.json --exceptions security/exceptions.toml \
        [--summary rapport.md] [--today AAAA-MM-JJ]

Bibliothèque standard uniquement : le script tourne dans l'image Python épinglée.
"""

from __future__ import annotations

import argparse
import datetime as dt
import json
import sys
import tomllib
from dataclasses import dataclass, field
from pathlib import Path

DUREE_MAX_JOURS = 30
CHAMPS_OBLIGATOIRES = ("id", "justification", "approbateur", "accordee_le", "expire_le")


@dataclass(frozen=True)
class ExceptionSecu:
    id: str
    justification: str
    approbateur: str
    accordee_le: dt.date
    expire_le: dt.date
    paquet: str | None = None

    def couvre(self, vuln: "Vulnerabilite") -> bool:
        if self.paquet and self.paquet.lower() != vuln.paquet.lower():
            return False
        return self.id.upper() in {i.upper() for i in vuln.identifiants}


@dataclass(frozen=True)
class Vulnerabilite:
    id: str
    gravite: str
    etat_correctif: str
    versions_correctives: tuple[str, ...]
    paquet: str
    version: str
    alias: tuple[str, ...] = ()

    @property
    def identifiants(self) -> tuple[str, ...]:
        return (self.id, *self.alias)

    @property
    def critique(self) -> bool:
        return self.gravite.lower() == "critical"

    @property
    def corrigeable(self) -> bool:
        return self.etat_correctif.lower() == "fixed"


@dataclass
class Decision:
    bloquantes: list[Vulnerabilite] = field(default_factory=list)
    exemptees: list[tuple[Vulnerabilite, ExceptionSecu]] = field(default_factory=list)
    a_revoir: list[Vulnerabilite] = field(default_factory=list)
    autres: dict[str, int] = field(default_factory=dict)
    erreurs_exceptions: list[str] = field(default_factory=list)

    @property
    def livrable(self) -> bool:
        return not self.bloquantes and not self.erreurs_exceptions


def _date(valeur: object, nom: str, ident: str) -> dt.date:
    if isinstance(valeur, dt.datetime):
        return valeur.date()
    if isinstance(valeur, dt.date):
        return valeur
    if isinstance(valeur, str):
        try:
            return dt.date.fromisoformat(valeur)
        except ValueError:
            pass
    raise ValueError(f"exception {ident} : « {nom} » doit être une date AAAA-MM-JJ")


def charger_exceptions(chemin: Path, aujourdhui: dt.date) -> tuple[list[ExceptionSecu], list[str]]:
    """Lit et valide le fichier d'exceptions. Renvoie (exceptions valides, erreurs)."""
    try:
        donnees = tomllib.loads(chemin.read_text(encoding="utf-8"))
    except (OSError, tomllib.TOMLDecodeError) as err:
        return [], [f"fichier d'exceptions illisible ({chemin}) : {err}"]

    mainteneurs = donnees.get("mainteneurs")
    if not isinstance(mainteneurs, list) or not all(isinstance(m, str) and m for m in mainteneurs):
        return [], ["« mainteneurs » doit être une liste non vide d'identifiants"]
    mainteneurs_connus = {m.lower() for m in mainteneurs}

    exceptions: list[ExceptionSecu] = []
    erreurs: list[str] = []
    vus: set[tuple[str, str]] = set()
    for i, brute in enumerate(donnees.get("exception", []), start=1):
        ident = str(brute.get("id") or f"n°{i}")
        manquants = [c for c in CHAMPS_OBLIGATOIRES if not str(brute.get(c, "")).strip()]
        if manquants:
            erreurs.append(f"exception {ident} : champ(s) manquant(s) : {', '.join(manquants)}")
            continue
        try:
            debut = _date(brute["accordee_le"], "accordee_le", ident)
            fin = _date(brute["expire_le"], "expire_le", ident)
        except ValueError as err:
            erreurs.append(str(err))
            continue
        exc = ExceptionSecu(
            id=ident,
            justification=str(brute["justification"]).strip(),
            approbateur=str(brute["approbateur"]).strip(),
            accordee_le=debut,
            expire_le=fin,
            paquet=(str(brute["paquet"]).strip() or None) if "paquet" in brute else None,
        )
        cle = (exc.id.upper(), (exc.paquet or "").lower())
        if cle in vus:
            erreurs.append(f"exception {ident} : déclarée deux fois")
            continue
        vus.add(cle)
        if exc.approbateur.lower() not in mainteneurs_connus:
            erreurs.append(f"exception {ident} : l'approbateur « {exc.approbateur} » n'est pas mainteneur")
        elif fin < debut:
            erreurs.append(f"exception {ident} : expire avant d'avoir été accordée")
        elif (fin - debut).days > DUREE_MAX_JOURS:
            erreurs.append(f"exception {ident} : durée de {(fin - debut).days} jours, {DUREE_MAX_JOURS} au plus")
        elif debut > aujourdhui:
            erreurs.append(f"exception {ident} : accordée dans le futur ({debut})")
        elif fin < aujourdhui:
            erreurs.append(f"exception {ident} : expirée le {fin}, à renouveler ou à retirer")
        else:
            exceptions.append(exc)
    return exceptions, erreurs


def lire_rapport_grype(chemin: Path) -> list[Vulnerabilite]:
    donnees = json.loads(chemin.read_text(encoding="utf-8"))
    vulns = []
    for match in donnees.get("matches", []):
        v = match.get("vulnerability", {})
        a = match.get("artifact", {})
        correctif = v.get("fix") or {}
        alias = tuple(r.get("id", "") for r in match.get("relatedVulnerabilities", []) if r.get("id"))
        vulns.append(
            Vulnerabilite(
                id=v.get("id", "?"),
                gravite=v.get("severity", "Unknown"),
                etat_correctif=correctif.get("state", "unknown"),
                versions_correctives=tuple(correctif.get("versions") or ()),
                paquet=a.get("name", "?"),
                version=a.get("version", "?"),
                alias=alias,
            )
        )
    return vulns


def decider(vulns: list[Vulnerabilite], exceptions: list[ExceptionSecu], erreurs: list[str]) -> Decision:
    decision = Decision(erreurs_exceptions=list(erreurs))
    for vuln in vulns:
        if not vuln.critique:
            decision.autres[vuln.gravite] = decision.autres.get(vuln.gravite, 0) + 1
            continue
        if not vuln.corrigeable:
            decision.a_revoir.append(vuln)
            continue
        exc = next((e for e in exceptions if e.couvre(vuln)), None)
        if exc:
            decision.exemptees.append((vuln, exc))
        else:
            decision.bloquantes.append(vuln)
    return decision


def rapport_markdown(decision: Decision) -> str:
    lignes = ["## Rapport de vulnérabilités", ""]
    lignes.append("**Décision : livraison autorisée.**" if decision.livrable else "**Décision : livraison bloquée.**")
    lignes.append("")

    def tableau(titre: str, vulns: list[Vulnerabilite], extra: list[str] | None = None) -> None:
        lignes.extend([f"### {titre}", ""])
        if not vulns:
            lignes.extend(["Aucune.", ""])
            return
        entete = "| Vulnérabilité | Paquet | Version | Correctif |" + (" Exception |" if extra else "")
        lignes.append(entete)
        lignes.append("|" + " --- |" * (5 if extra else 4))
        for i, v in enumerate(vulns):
            correctif = ", ".join(v.versions_correctives) or v.etat_correctif
            ligne = f"| {v.id} | {v.paquet} | {v.version} | {correctif} |"
            if extra:
                ligne += f" {extra[i]} |"
            lignes.append(ligne)
        lignes.append("")

    if decision.erreurs_exceptions:
        lignes.extend(["### Exceptions refusées", ""])
        lignes.extend(f"- {e}" for e in decision.erreurs_exceptions)
        lignes.append("")
    tableau("Critiques corrigeables (bloquantes)", decision.bloquantes)
    tableau(
        "Critiques couvertes par une exception",
        [v for v, _ in decision.exemptees],
        [f"{e.approbateur}, jusqu'au {e.expire_le} : {e.justification}" for _, e in decision.exemptees],
    )
    tableau("Critiques sans correctif (à revoir chaque semaine)", decision.a_revoir)
    if decision.autres:
        resume = ", ".join(f"{g} : {n}" for g, n in sorted(decision.autres.items()))
        lignes.extend(["### Autres gravités", "", resume, ""])
    return "\n".join(lignes)


def main(argv: list[str] | None = None) -> int:
    parser = argparse.ArgumentParser(description=__doc__.splitlines()[0])
    sous = parser.add_subparsers(dest="commande", required=True)
    for nom in ("check-exceptions", "gate"):
        p = sous.add_parser(nom)
        p.add_argument("--exceptions", type=Path, required=True)
        p.add_argument("--today", type=dt.date.fromisoformat, default=dt.date.today())
        if nom == "gate":
            p.add_argument("--report", type=Path, required=True)
            p.add_argument("--summary", type=Path)
    args = parser.parse_args(argv)

    exceptions, erreurs = charger_exceptions(args.exceptions, args.today)
    if args.commande == "check-exceptions":
        for e in erreurs:
            print(f"ERREUR : {e}", file=sys.stderr)
        print(f"{len(exceptions)} exception(s) valide(s), {len(erreurs)} erreur(s).")
        return 1 if erreurs else 0

    decision = decider(lire_rapport_grype(args.report), exceptions, erreurs)
    texte = rapport_markdown(decision)
    if args.summary:
        args.summary.write_text(texte + "\n", encoding="utf-8")
    print(texte)
    return 0 if decision.livrable else 1


if __name__ == "__main__":
    sys.exit(main())
