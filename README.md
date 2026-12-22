# sealship

**Seules les images testées, scannées et signées ont le droit d'être déployées.**

En mars 2026, des attaquants ont piégé [75 des 76 tags de l'action GitHub officielle de Trivy](https://snyk.io/articles/trivy-github-actions-supply-chain-compromise) pour voler des secrets. Un outil de confiance peut donc devenir une porte d'entrée. sealship construit une chaîne de livraison où chaque image porte la preuve de son origine et la liste de ses composants (SBOM), et où le cluster Kubernetes refusera tout le reste.

> **État : en construction.** Le pipeline tourne sur GitHub Actions. Le blocage par Kyverno est l'étape suivante.

Le besoin, les exigences et les critères de réussite sont dans le [cahier des charges](docs/cahier-des-charges.md).

## Architecture

```mermaid
flowchart LR
    dev[git push] --> test[Tests]
    test --> build[Build de l'image]
    build --> scan[SBOM Syft<br/>+ scan Grype]
    scan -->|faille critique corrigeable| stop[Pipeline arrêté]
    scan -->|conforme| sign[Signature Cosign]
    sign --> registry[(Registre GHCR)]
    registry --> kyverno{Kyverno<br/>signature valide ?}
    kyverno -->|oui| k8s[Déploiement]
    kyverno -->|non| refus[Refus]
    style kyverno stroke-dasharray: 5 5
    style k8s stroke-dasharray: 5 5
    style refus stroke-dasharray: 5 5
```

En pointillés : ce qui reste à construire.

## Choix techniques

| Choix | Raison |
| --- | --- |
| Signature sans clé (*keyless*) | Aucune clé privée à stocker ni à se faire voler |
| Image désignée par son digest | Un tag peut être déplacé vers une autre image, pas un digest |
| Outils en version fixe, avec contrôle SHA-256 | Un outil de sécurité peut lui aussi être compromis |
| Dépendances Python verrouillées par hash | `pip` refuse un paquet modifié |
| Signature seulement sur la branche principale | Une branche de travail ne peut pas produire d'image déployable |

## Attaques à bloquer

| Attaque | Barrière prévue | État |
| --- | --- | --- |
| Image non signée | Kyverno | À faire |
| Image signée par une autre identité | Kyverno | À faire |
| Tag déplacé vers une image modifiée | Vérification du digest signé | À faire |
| Dépendance avec une faille critique corrigée | Scan Grype | Écrit, à tester |
| Dépendance modifiée | Verrouillage par hash | Écrit, à tester |

## Organisation du dépôt

```text
app/               API de démonstration (FastAPI)
tests/             Tests de l'API
ci/                Installation contrôlée des outils
docs/              Cahier des charges
Dockerfile         Image multi-stage, sans droits root
.github/workflows/ Pipeline : tests, build, scan, signature
security/          Exceptions de sécurité versionnées
```

## Lancer l'application

```bash
docker build -t sealship .
docker run --rm -p 8000:8000 sealship
curl http://localhost:8000/health
```

## Lancer les tests

Avec Python 3.13 :

```bash
python -m venv .venv && source .venv/bin/activate
pip install --require-hashes -r requirements-dev.txt
python -m pytest
```

## Feuille de route

- [x] Application de démonstration et tests
- [x] Pipeline GitHub Actions : tests, build, SBOM, scan, signature
- [x] Images de base et actions épinglées par digest ou SHA
- [x] Exceptions de sécurité encadrées
- [ ] Cluster k3d et règle Kyverno `ImageValidatingPolicy`
- [ ] Cinq attaques simulées
- [ ] Mesures : attaques bloquées, durée du pipeline, temps pour retrouver une dépendance

## Auteur

Vaneck Minla'a Dongmo Mintidem, étudiant ingénieur à l'Université de Technologie de Troyes, orienté DevOps et Cloud.
