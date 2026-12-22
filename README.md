# sealship

**Seules les images testées, scannées et signées ont le droit d'être déployées.**

Les attaques récentes contre les pipelines montrent qu'un tag ou un outil de confiance peut être piégé. sealship construit une chaîne de livraison où chaque image porte la preuve de son origine et la liste de ses composants (SBOM), et où le cluster Kubernetes refusera tout le reste.

> **État : en construction.** Le pipeline est écrit, mais n'a pas encore tourné sur GitLab. Le blocage par Kyverno est l'étape suivante.

## Architecture

```mermaid
flowchart LR
    dev[git push] --> test[Tests]
    test --> build[Build de l'image]
    build --> scan[SBOM Syft<br/>+ scan Grype]
    scan -->|faille critique corrigeable| stop[Pipeline arrêté]
    scan -->|conforme| sign[Signature Cosign]
    sign --> registry[(Registre GitLab)]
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
- [x] Pipeline GitLab CI écrit : tests, build, SBOM, scan, signature
- [ ] Premier pipeline réussi sur GitLab
- [ ] Images de base épinglées par digest
- [ ] Cluster k3d et règle Kyverno `ImageValidatingPolicy`
- [ ] Attaques simulées : image non signée, tag déplacé, dépendance vulnérable
- [ ] Mesures : attaques bloquées, durée du pipeline, temps pour retrouver une dépendance
