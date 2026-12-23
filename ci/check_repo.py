"""Contrôle le dépôt contre les exigences ENF-01 à ENF-05 (test de recette RC-10).

- ENF-01 : aucun secret ni clé privée dans les fichiers ;
- ENF-02 : outils du pipeline en version fixe avec SHA-256, actions épinglées par commit ;
- ENF-03 : chaque dépendance Python verrouillée par hash ;
- ENF-04 : images de base et conteneurs désignés par digest ;
- ENF-05 : conteneur exécuté avec un UID non nul.

Usage : python ci/check_repo.py [racine]   (code de sortie 1 au moindre écart)
"""

from __future__ import annotations

import re
import sys
from pathlib import Path

DIGEST = re.compile(r"@sha256:[0-9a-f]{64}\b")
SHA_COMMIT = re.compile(r"^[0-9a-f]{40}$")
REPERTOIRES_IGNORES = {".git", ".venv", "venv", "__pycache__", ".pytest_cache", "node_modules"}

# Motifs de secrets. Ils ne peuvent pas se reconnaître eux-mêmes dans ce fichier.
MOTIFS_SECRETS = {
    "clé privée PEM": re.compile(r"-----BEGIN (?:[A-Z]+ )*PRIVATE KEY-----"),
    "clé Cosign chiffrée": re.compile(r"-----BEGIN ENCRYPTED (?:SIGSTORE|COSIGN) PRIVATE KEY-----"),
    "jeton GitHub": re.compile(r"\b(?:gh[pousr]_[A-Za-z0-9]{36,}|github_pat_[A-Za-z0-9_]{60,})\b"),
    "jeton GitLab": re.compile(r"\bglpat-[A-Za-z0-9_\-]{20,}\b"),
    "clé AWS": re.compile(r"\bAKIA[0-9A-Z]{16}\b"),
    "clé Slack": re.compile(r"\bxox[abpr]-[A-Za-z0-9-]{10,}\b"),
}
NOMS_INTERDITS = re.compile(r"(?:^|/)(?:cosign\.key|.*\.pem|id_rsa|id_ed25519|\.env)$")


def fichiers(racine: Path):
    for chemin in sorted(racine.rglob("*")):
        relatif = chemin.relative_to(racine)
        if chemin.is_file() and not REPERTOIRES_IGNORES.intersection(relatif.parts):
            yield chemin, relatif.as_posix()


def lire(chemin: Path) -> str | None:
    try:
        return chemin.read_text(encoding="utf-8")
    except (UnicodeDecodeError, OSError):
        return None


def controler_secrets(racine: Path) -> list[str]:
    ecarts = []
    for chemin, relatif in fichiers(racine):
        if NOMS_INTERDITS.search(relatif):
            ecarts.append(f"ENF-01 {relatif} : fichier sensible versionné")
        texte = lire(chemin)
        if texte is None:
            continue
        for nom, motif in MOTIFS_SECRETS.items():
            if motif.search(texte):
                ecarts.append(f"ENF-01 {relatif} : {nom} détecté(e)")
    return ecarts


def controler_dockerfile(racine: Path) -> list[str]:
    chemin = racine / "Dockerfile"
    texte = lire(chemin)
    if texte is None:
        return ["ENF-04 Dockerfile absent"]
    ecarts = []
    etapes = set()
    utilisateur = None
    for ligne in texte.splitlines():
        mots = ligne.split()
        if not mots:
            continue
        instruction = mots[0].upper()
        if instruction == "FROM" and len(mots) > 1:
            image = mots[1]
            if image not in etapes and not DIGEST.search(image):
                ecarts.append(f"ENF-04 Dockerfile : image de base sans digest : {image}")
            if len(mots) >= 4 and mots[2].upper() == "AS":
                etapes.add(mots[3])
            utilisateur = None  # chaque étape repart de l'utilisateur de son image
        elif instruction == "USER" and len(mots) > 1:
            utilisateur = mots[1].split(":")[0]
    if utilisateur is None:
        ecarts.append("ENF-05 Dockerfile : aucune instruction USER dans l'étape finale")
    elif not utilisateur.isdigit() or int(utilisateur) == 0:
        ecarts.append(f"ENF-05 Dockerfile : USER doit être un UID numérique non nul, trouvé « {utilisateur} »")
    return ecarts


def controler_workflows(racine: Path) -> list[str]:
    ecarts = []
    dossier = racine / ".github" / "workflows"
    workflows = sorted(dossier.glob("*.y*ml")) if dossier.is_dir() else []
    if not workflows:
        return ["ENF-02 aucun workflow trouvé dans .github/workflows"]
    for chemin in workflows:
        relatif = chemin.relative_to(racine).as_posix()
        for n, ligne in enumerate(lire(chemin).splitlines(), start=1):
            code = ligne.split(" #")[0].strip().lstrip("- ").strip()
            if code.startswith("uses:"):
                cible = code.removeprefix("uses:").strip().strip("\"'")
                if cible.startswith(("./", "docker://")):
                    if cible.startswith("docker://") and not DIGEST.search(cible):
                        ecarts.append(f"ENF-04 {relatif}:{n} : image sans digest : {cible}")
                    continue
                _, _, ref = cible.partition("@")
                if not SHA_COMMIT.match(ref):
                    ecarts.append(f"ENF-02 {relatif}:{n} : action non épinglée par SHA de commit : {cible}")
            elif re.match(r"^(image|[A-Z_]*IMAGE):\s*\S", code):
                valeur = code.split(":", 1)[1].strip().strip("\"'")
                if valeur and not valeur.startswith("$") and not DIGEST.search(valeur):
                    ecarts.append(f"ENF-04 {relatif}:{n} : image sans digest : {valeur}")
    return ecarts


def controler_outils(racine: Path) -> list[str]:
    texte = lire(racine / "ci" / "install-tools.sh")
    if texte is None:
        return ["ENF-02 ci/install-tools.sh absent"]
    versions = dict(re.findall(r"^([A-Z0-9]+)_VERSION=(\S*)$", texte, re.M))
    sommes = dict(re.findall(r"^([A-Z0-9]+)_SHA256=(\S*)$", texte, re.M))
    ecarts = []
    if not versions:
        ecarts.append("ENF-02 ci/install-tools.sh : aucune version d'outil déclarée")
    for outil, version in versions.items():
        if not re.fullmatch(r"\d+\.\d+\.\d+", version):
            ecarts.append(f"ENF-02 {outil} : version non figée « {version} »")
        if not re.fullmatch(r"[0-9a-f]{64}", sommes.get(outil, "")):
            ecarts.append(f"ENF-02 {outil} : SHA-256 absent ou invalide")
    return ecarts


def controler_dependances(racine: Path) -> list[str]:
    ecarts = []
    verrous = sorted(racine.glob("requirements*.txt"))
    if not verrous:
        return ["ENF-03 aucun fichier requirements*.txt"]
    for chemin in verrous:
        relatif = chemin.name
        # Une entrée = une ligne « nom==version » suivie de ses lignes de continuation.
        entrees = re.split(r"\n(?=[A-Za-z0-9])", lire(chemin))
        for entree in entrees:
            premiere = entree.strip().splitlines()[0] if entree.strip() else ""
            if not premiere or premiere.startswith(("#", "-")):
                continue
            nom = premiere.split()[0]
            if "==" not in nom:
                ecarts.append(f"ENF-03 {relatif} : version non figée : {nom}")
            if "--hash=sha256:" not in entree:
                ecarts.append(f"ENF-03 {relatif} : dépendance sans hash : {nom}")
    return ecarts


def controler_cluster(racine: Path) -> list[str]:
    texte = lire(racine / "cluster" / "k3d.yaml")
    if texte is None:
        return []
    ecarts = []
    for n, ligne in enumerate(texte.splitlines(), start=1):
        m = re.match(r"^\s*image:\s*(\S+)", ligne)
        if m and not DIGEST.search(m.group(1)):
            ecarts.append(f"ENF-04 cluster/k3d.yaml:{n} : image sans digest : {m.group(1)}")
    return ecarts


def controler_coherence_python(racine: Path) -> list[str]:
    """L'image Python du Dockerfile et celles du workflow doivent être la même (même digest)."""
    motif = re.compile(r"python:[\w.\-]+@sha256:[0-9a-f]{64}")
    dockerfile = set(motif.findall(lire(racine / "Dockerfile") or ""))
    workflows = set()
    dossier = racine / ".github" / "workflows"
    for chemin in sorted(dossier.glob("*.y*ml")) if dossier.is_dir() else []:
        workflows |= set(motif.findall(lire(chemin) or ""))
    references = dockerfile | workflows
    if len(references) > 1:
        return [f"ENF-04 images Python différentes entre Dockerfile et workflows : {', '.join(sorted(references))}"]
    return []


CONTROLES = (
    ("Secrets (ENF-01)", controler_secrets),
    ("Workflows (ENF-02, ENF-04)", controler_workflows),
    ("Outils (ENF-02)", controler_outils),
    ("Dépendances (ENF-03)", controler_dependances),
    ("Dockerfile (ENF-04, ENF-05)", controler_dockerfile),
    ("Cluster (ENF-04)", controler_cluster),
    ("Image Python cohérente (ENF-04)", controler_coherence_python),
)


def controler(racine: Path) -> list[str]:
    return [e for _, fonction in CONTROLES for e in fonction(racine)]


def main(argv: list[str] | None = None) -> int:
    argv = sys.argv[1:] if argv is None else argv
    racine = Path(argv[0] if argv else ".").resolve()
    total = 0
    for titre, fonction in CONTROLES:
        ecarts = fonction(racine)
        total += len(ecarts)
        print(f"[{'OK ' if not ecarts else 'KO '}] {titre}")
        for e in ecarts:
            print(f"      {e}")
    print(f"\n{total} écart(s).")
    return 1 if total else 0


if __name__ == "__main__":
    sys.exit(main())
