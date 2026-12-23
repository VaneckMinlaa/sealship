# sealship

**Seules les images testées, scannées et signées ont le droit d'être déployées.**

En mars 2026, des attaquants ont piégé [75 des 76 tags de l'action GitHub officielle de Trivy](https://snyk.io/articles/trivy-github-actions-supply-chain-compromise) pour voler des secrets. Un outil de confiance peut donc devenir une porte d'entrée. sealship construit une chaîne de livraison où chaque image porte la preuve de son origine et la liste de ses composants (SBOM), et où le cluster Kubernetes refuse tout le reste.

> **État :** la première image a été livrée, signée et attestée sur `main`. Kyverno l'accepte et refuse les images non signées ou signées par une autre identité. Les cinq attaques simulées sont bloquées, chacune avec sa preuve : voir [docs/recette.md](docs/recette.md).

Le besoin, les exigences et les critères de réussite sont dans le [cahier des charges](docs/cahier-des-charges.md). Le [bilan de validation](docs/bilan.md) relie chaque exigence à son test et à sa preuve.

## Architecture

```mermaid
flowchart LR
    dev[git push] --> test[Tests et contrôle du dépôt]
    test --> build[Build, image par digest]
    build --> scan[SBOM Syft<br/>+ scan Grype]
    scan -->|faille critique corrigeable<br/>sans exception valide| stop[Pipeline arrêté]
    scan -->|conforme| sign[Signature et attestation<br/>Cosign sans clé, main seulement]
    sign --> registry[(GHCR)]
    registry --> kyverno{Kyverno<br/>signature et SBOM<br/>du pipeline ?}
    kyverno -->|oui| k8s[Pod créé]
    kyverno -->|non, ou Kyverno arrêté| refus[Pod refusé]
```

## Choix techniques

| Choix | Raison |
| --- | --- |
| Signature sans clé (*keyless*), identité OIDC du workflow | Aucune clé privée à stocker ni à se faire voler |
| Image désignée par son digest, de bout en bout | Un tag peut être déplacé vers une autre image, pas un digest |
| Actions GitHub épinglées par SHA de commit | La parade directe à l'attaque Trivy : un tag d'action peut être réécrit |
| Outils et chart Kyverno en version fixe, contrôle SHA-256 | Un outil de sécurité peut lui aussi être compromis |
| Dépendances Python verrouillées par hash | `pip` refuse un paquet modifié |
| Blocage des seules failles critiques **corrigeables** | Bloquer ce qu'on peut corriger, signaler le reste sans paralyser la livraison |
| Exceptions versionnées, limitées à 30 jours, revues par un mainteneur | Une exception est une dette datée, pas un contournement |
| Signature seulement sur `main` | Une branche de travail ne peut pas produire d'image déployable |
| `ImageValidatingPolicy` avec `failurePolicy: Fail` | Si Kyverno tombe, les namespaces protégés refusent plutôt que d'accepter |

## Attaques simulées

| Attaque | Barrière | Test | État |
| --- | --- | --- | --- |
| 1. Dépendance avec une faille critique corrigée | Scan Grype et `ci/vuln_gate.py` | RC-03 | Bloquée, [preuve](docs/preuves/RC-03.md) |
| 2. Image non signée | Kyverno | RC-05 | Refusée par Kyverno, [preuve](docs/preuves/RC-05.md) |
| 3. Image signée par une autre identité | Kyverno, identité exacte du workflow | RC-06 | Refusée par Kyverno, [preuve](docs/preuves/RC-06.md) |
| 4. Tag déplacé vers une image modifiée | Kyverno vérifie le digest signé | RC-07 | Refusée par Kyverno, [preuve](docs/preuves/RC-07.md) |
| 5. Hash d'une dépendance modifié | `pip --require-hashes` | RC-08 | Bloquée, [preuve](docs/preuves/RC-08.md) |

## Mesures

| Indicateur | Cible | Mesure |
| --- | --- | --- |
| Attaques bloquées | 5 sur 5 | **5 sur 5** |
| Images légitimes refusées par erreur | 0 | **0 sur 10** |
| Durée du pipeline complet (médiane de 5 livraisons) | Moins de 10 min | **2,7 min** |
| Recherche d'un composant dans les versions livrées | Moins de 1 min | **11 s** à froid, 4 s avec cache |

Le détail, les écarts constatés et leur traitement sont dans le [bilan de validation](docs/bilan.md).

## Démarrage rapide

Sous Linux ou WSL 2, avec Docker :

```bash
git clone https://github.com/VaneckMinlaa/sealship.git && cd sealship
BIN_DIR=~/.local/bin sh ci/install-tools.sh k3d helm kubectl cosign
sh scripts/cluster-up.sh                         # cluster k3d + Kyverno + règle
sh scripts/deployer.sh                           # dernière image livrée
sh recette/rc-05-attaque2-image-non-signee.sh    # refusée, avec sa raison
```

Le guide complet est dans [docs/installation.md](docs/installation.md).

Pour retrouver les versions livrées qui contiennent un composant (CU-05) :

```bash
python3 tools/find_component.py starlette
python3 tools/find_component.py openssl --version 3.5.4
```

## Organisation du dépôt

```text
app/                      API de démonstration (FastAPI)
tests/                    Tests de l'API et des outils de la chaîne
.github/workflows/        Pipeline : tests, build, SBOM, scan, signature
ci/                       Installation contrôlée des outils, décision du scan, contrôle du dépôt
security/exceptions.toml  Exceptions de sécurité versionnées
cluster/                  Cluster k3d, valeurs Kyverno, namespaces, règle d'admission
deploy/                   Manifeste de l'API de démonstration
scripts/                  Créer, déployer, détruire
tools/                    Recherche d'un composant dans les versions livrées
recette/                  Tests de recette et attaques simulées
docs/                     Cahier des charges, installation, exploitation, recette, bilan, preuves
```

## Développer

Avec Python 3.13 :

```bash
python -m venv .venv && . .venv/bin/activate
pip install --require-hashes -r requirements-dev.txt
python -m pytest
python ci/check_repo.py
```

L'exploitation (mettre à jour un outil, traiter une alerte, accorder une exception) est décrite dans [docs/exploitation.md](docs/exploitation.md).

## Feuille de route

- [x] J1 : pipeline complet réussi, images de base par digest
- [x] J2 : cluster k3d, règle Kyverno `ImageValidatingPolicy`
- [x] J3 : exceptions, recherche de composant, cinq attaques et mesures écrites
- [x] Première livraison signée sur `main`, recette complète sur le cluster
- [ ] J4 : RC-13 par un relecteur, vidéo de moins de deux minutes ([déroulé](docs/video.md), `scripts/demo.sh`)

## Auteur

Vaneck Minla'a Dongmo Mintidem, étudiant ingénieur à l'Université de Technologie de Troyes, orienté DevOps et Cloud.
