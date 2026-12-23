"""Retrouve les versions livrées qui contiennent un composant donné (EF-09, CU-05).

Une version est « livrée » si son SBOM est attesté par le pipeline sealship :
l'attestation est vérifiée avec Cosign et l'identité exacte du workflow, puis
le SBOM CycloneDX qu'elle contient est parcouru.

Usage :
    python tools/find_component.py fastapi                 # toutes les versions de fastapi
    python tools/find_component.py starlette --version 1.11.2
    python tools/find_component.py --latest                # dernière image livrée sur main
    python tools/find_component.py --export-sbom IMAGE@sha256:...  # SBOM vérifié, sur la sortie standard
    python tools/find_component.py pyyaml --sbom-dir sboms/   # hors ligne, SBOM locaux

Les SBOM vérifiés sont mis en cache par digest (~/.cache/sealship/sboms) : un digest
désigne un contenu immuable, le cache ne peut donc pas devenir faux.
Bibliothèque standard uniquement ; Cosign est requis pour interroger le registre.
"""

from __future__ import annotations

import argparse
import base64
import json
import os
import re
import shutil
import subprocess
import sys
import time
import urllib.error
import urllib.request
from concurrent.futures import ThreadPoolExecutor
from dataclasses import dataclass
from pathlib import Path

DEPOT_GITHUB = "VaneckMinlaa/sealship"
IMAGE = "ghcr.io/vaneckminlaa/sealship"
IDENTITE = f"https://github.com/{DEPOT_GITHUB}/.github/workflows/livraison.yml@refs/heads/main"
EMETTEUR = "https://token.actions.githubusercontent.com"
CACHE = Path(os.environ.get("SEALSHIP_CACHE", Path.home() / ".cache" / "sealship" / "sboms"))
TAG_COMMIT = re.compile(r"^[0-9a-f]{40}$")
ACCEPT_MANIFESTES = ", ".join([
    "application/vnd.oci.image.index.v1+json",
    "application/vnd.oci.image.manifest.v1+json",
    "application/vnd.docker.distribution.manifest.list.v2+json",
    "application/vnd.docker.distribution.manifest.v2+json",
])


@dataclass(frozen=True)
class Composant:
    nom: str
    version: str
    type: str = ""
    purl: str = ""


@dataclass
class Version:
    digest: str
    tags: list[str]
    composants: list[Composant]


# --- SBOM -------------------------------------------------------------------

def normaliser(nom: str) -> str:
    """Normalise un nom de paquet (PEP 503) : casse et séparateurs -_. ignorés (Flask_Cors = flask-cors)."""
    return re.sub(r"[-_.]+", "-", nom).lower()


def composants_cyclonedx(sbom: dict) -> list[Composant]:
    trouves: list[Composant] = []

    def parcourir(liste):
        for c in liste or []:
            trouves.append(Composant(c.get("name", ""), c.get("version", ""), c.get("type", ""), c.get("purl", "")))
            parcourir(c.get("components"))

    parcourir(sbom.get("components"))
    return trouves


def extraire_sbom(sortie_cosign: str) -> dict | None:
    """Extrait le SBOM CycloneDX de la sortie de « cosign verify-attestation ».

    Accepte l'enveloppe DSSE de l'ancien format comme le bundle Sigstore de Cosign 3.
    """
    for ligne in sortie_cosign.splitlines():
        ligne = ligne.strip()
        if not ligne.startswith("{"):
            continue
        try:
            objet = json.loads(ligne)
        except json.JSONDecodeError:
            continue
        enveloppe = objet.get("dsseEnvelope", objet)
        if "payload" in enveloppe:
            try:
                objet = json.loads(base64.b64decode(enveloppe["payload"]))
            except (ValueError, json.JSONDecodeError):
                continue
        if "cyclonedx" in str(objet.get("predicateType", "")).lower():
            predicat = objet.get("predicate", {})
            if isinstance(predicat, dict) and predicat.get("bomFormat") == "CycloneDX":
                return predicat
    return None


def rechercher(versions: list[Version], nom: str, version: str | None = None) -> list[tuple[Version, Composant]]:
    cible = normaliser(nom)
    resultats = []
    for v in versions:
        for c in v.composants:
            if normaliser(c.nom) == cible and (version is None or c.version == version):
                resultats.append((v, c))
    return resultats


# --- Registre ---------------------------------------------------------------

def _requete(url: str, jeton: str | None = None, methode: str = "GET", accept: str | None = None):
    entetes = {"User-Agent": "sealship-find-component"}
    if jeton:
        entetes["Authorization"] = f"Bearer {jeton}"
    if accept:
        entetes["Accept"] = accept
    return urllib.request.urlopen(urllib.request.Request(url, headers=entetes, method=methode), timeout=20)


def _depot(image: str) -> tuple[str, str]:
    registre, _, depot = image.partition("/")
    return registre, depot


def jeton_registre(image: str) -> str:
    registre, depot = _depot(image)
    with _requete(f"https://{registre}/token?scope=repository:{depot}:pull") as r:
        return json.load(r)["token"]


def lister_tags(image: str, jeton: str) -> list[str]:
    registre, depot = _depot(image)
    url = f"https://{registre}/v2/{depot}/tags/list?n=1000"
    tags: list[str] = []
    while url:
        with _requete(url, jeton) as r:
            tags += json.load(r).get("tags") or []
            lien = r.headers.get("Link", "")
        m = re.search(r"<([^>]+)>", lien)
        url = (f"https://{registre}{m.group(1)}" if m and m.group(1).startswith("/") else (m.group(1) if m else None))
    return tags


def digest_du_tag(image: str, tag: str, jeton: str) -> str | None:
    registre, depot = _depot(image)
    try:
        with _requete(f"https://{registre}/v2/{depot}/manifests/{tag}", jeton, "HEAD", ACCEPT_MANIFESTES) as r:
            return r.headers.get("Docker-Content-Digest")
    except urllib.error.HTTPError:
        return None


# Une image de branche n'est jamais signée par le pipeline : son absence de signature est
# retenue 24 h pour ne pas la revérifier à chaque recherche. Seule une absence constatée
# par Cosign est retenue, jamais une erreur réseau.
DUREE_CACHE_NEGATIF = 24 * 3600
MOTIFS_NON_LIVREE = ("no signatures found", "no matching attestations", "no matching signatures")


def sbom_verifie(image: str, digest: str) -> dict | None:
    """Renvoie le SBOM attesté par le pipeline, ou None si l'image n'est pas livrée."""
    base = digest.replace(":", "-")
    cache = CACHE / f"{base}.json"
    non_livree = CACHE / f"{base}.non-livree"
    if cache.is_file():
        return json.loads(cache.read_text(encoding="utf-8"))
    if non_livree.is_file() and time.time() - non_livree.stat().st_mtime < DUREE_CACHE_NEGATIF:
        return None
    commande = [
        "cosign", "verify-attestation", f"{image}@{digest}", "--type", "cyclonedx",
        "--certificate-identity", IDENTITE, "--certificate-oidc-issuer", EMETTEUR,
    ]
    resultat = subprocess.run(commande, capture_output=True, text=True, timeout=120)
    if resultat.returncode != 0:
        if any(m in resultat.stderr for m in MOTIFS_NON_LIVREE):
            CACHE.mkdir(parents=True, exist_ok=True)
            non_livree.touch()
        return None
    sbom = extraire_sbom(resultat.stdout)
    if sbom is not None:
        CACHE.mkdir(parents=True, exist_ok=True)
        cache.write_text(json.dumps(sbom), encoding="utf-8")
    return sbom


def versions_livrees(image: str, paralleles: int = 8) -> list[Version]:
    if not shutil.which("cosign"):
        raise SystemExit("Cosign est requis (voir docs/installation.md).")
    jeton = jeton_registre(image)
    tags = [t for t in lister_tags(image, jeton) if TAG_COMMIT.match(t)]
    with ThreadPoolExecutor(paralleles) as pool:
        digests = list(pool.map(lambda t: digest_du_tag(image, t, jeton), tags))
    par_digest: dict[str, list[str]] = {}
    for tag, digest in zip(tags, digests):
        if digest:
            par_digest.setdefault(digest, []).append(tag)
    with ThreadPoolExecutor(paralleles) as pool:
        sboms = list(pool.map(lambda d: sbom_verifie(image, d), par_digest))
    return [
        Version(d, sorted(par_digest[d]), composants_cyclonedx(s))
        for d, s in zip(par_digest, sboms) if s is not None
    ]


def versions_locales(dossier: Path) -> list[Version]:
    versions = []
    for chemin in sorted(dossier.glob("*.json")):
        donnees = json.loads(chemin.read_text(encoding="utf-8"))
        sbom = donnees.get("predicate", donnees)
        if not isinstance(sbom, dict) or sbom.get("bomFormat") != "CycloneDX":
            continue
        versions.append(Version(chemin.stem, [], composants_cyclonedx(sbom)))
    return versions


def derniere_livree(image: str, branche: str = "main") -> str:
    """Parcourt les commits de main du plus récent au plus ancien et renvoie la première image livrée."""
    jeton = jeton_registre(image)
    with _requete(f"https://api.github.com/repos/{DEPOT_GITHUB}/commits?sha={branche}&per_page=50") as r:
        commits = [c["sha"] for c in json.load(r)]
    for sha in commits:
        digest = digest_du_tag(image, sha, jeton)
        if digest and sbom_verifie(image, digest) is not None:
            return f"{image}@{digest}"
    raise SystemExit(f"Aucune image livrée parmi les {len(commits)} derniers commits de {branche}.")


def exporter_sbom(reference: str) -> int:
    image, sep, digest = reference.partition("@")
    if not sep or not digest.startswith("sha256:"):
        print(f"Référence par digest attendue (image@sha256:...), reçu : {reference}", file=sys.stderr)
        return 2
    sbom = sbom_verifie(image, digest)
    if sbom is None:
        print(f"Aucun SBOM attesté par le pipeline pour {reference} : image non livrée.", file=sys.stderr)
        return 1
    print(json.dumps(sbom))
    return 0


# --- Interface --------------------------------------------------------------

def main(argv: list[str] | None = None) -> int:
    parser = argparse.ArgumentParser(description="Retrouve les versions livrées qui contiennent un composant.")
    parser.add_argument("composant", nargs="?", help="nom du composant (ex. fastapi, openssl)")
    parser.add_argument("--version", help="limiter à une version exacte du composant")
    parser.add_argument("--image", default=IMAGE, help=f"dépôt d'images (défaut : {IMAGE})")
    parser.add_argument("--sbom-dir", type=Path, help="chercher dans des SBOM locaux, sans registre")
    parser.add_argument("--json", action="store_true", help="sortie JSON")
    parser.add_argument("--latest", action="store_true", help="afficher la dernière image livrée sur main")
    parser.add_argument("--export-sbom", metavar="IMAGE@DIGEST",
                        help="écrire le SBOM attesté par le pipeline (vérifié) sur la sortie standard")
    args = parser.parse_args(argv)

    if args.latest:
        print(derniere_livree(args.image))
        return 0
    if args.export_sbom:
        return exporter_sbom(args.export_sbom)
    if not args.composant:
        parser.error("indiquer un composant, ou --latest")

    debut = time.monotonic()
    versions = versions_locales(args.sbom_dir) if args.sbom_dir else versions_livrees(args.image)
    resultats = rechercher(versions, args.composant, args.version)
    duree = time.monotonic() - debut

    if args.json:
        print(json.dumps([
            {"digest": v.digest, "tags": v.tags, "composant": c.nom, "version": c.version, "purl": c.purl}
            for v, c in resultats
        ], indent=2))
    else:
        for v, c in resultats:
            tags = f"  (commit {', '.join(t[:12] for t in v.tags)})" if v.tags else ""
            print(f"{v.digest}  {c.nom} {c.version}{tags}")
        print(f"\n{len(resultats)} résultat(s) dans {len(versions)} version(s) livrée(s), en {duree:.1f} s.",
              file=sys.stderr)
    return 0


if __name__ == "__main__":
    sys.exit(main())
