# Installation

Ce guide installe le cluster de démonstration, déploie une image livrée par le pipeline et rejoue les attaques. Il suffit à lui seul (exigence ENF-09, test RC-13). Comptez 30 minutes, dont une bonne part de téléchargements.

Vous n'avez pas besoin de compte GitHub pour suivre les étapes 1 à 5. Les images livrées sont publiques sur `ghcr.io/vaneckminlaa/sealship`.

## 1. Prérequis

| Élément | Minimum | Vérification |
| --- | --- | --- |
| Système | Linux, ou Windows 11 avec WSL 2 (Ubuntu) | `uname -a` |
| Mémoire | 8 Go (16 Go recommandés) | `free -g` |
| Disque libre | 20 Go | `df -h ~` |
| Docker | Docker Engine, ou Docker Desktop avec l'intégration WSL activée | `docker info` |
| Python | 3.11 ou plus récent | `python3 --version` |
| Outils de base | `git`, `curl`, `sha256sum`, `tar` | présents sur Ubuntu |

Sous Windows, ouvrez un terminal Ubuntu (WSL) et faites **toutes** les commandes qui suivent dans ce terminal, dans le système de fichiers Linux (`~/`), pas dans `/mnt/c`.

## 2. Récupérer le projet

```bash
git clone https://github.com/VaneckMinlaa/sealship.git
cd sealship
```

## 3. Installer les outils, en version fixe et vérifiés

Le script télécharge chaque outil dans la version prévue et refuse le fichier si son SHA-256 ne correspond pas à la valeur inscrite dans le dépôt.

```bash
mkdir -p ~/.local/bin
BIN_DIR=~/.local/bin sh ci/install-tools.sh k3d helm kubectl cosign oras
export PATH="$HOME/.local/bin:$PATH"     # à ajouter aussi à ~/.bashrc
k3d version && helm version --short && kubectl version --client && cosign version && oras version
```

| Outil | Version | Rôle |
| --- | --- | --- |
| k3d | 5.9.0 | Cluster Kubernetes dans Docker (k3s 1.35.12) |
| Helm | 4.3.3 | Installation de Kyverno |
| kubectl | 1.35.12 | Pilotage du cluster |
| Cosign | 3.1.7 | Vérification des signatures et attestations |
| ORAS | 1.5.0 | Copie d'une image avec sa signature (recette RC-07) |
| Kyverno | 1.20.0 (chart 3.10.0) | Contrôle d'admission, installé par le script de l'étape 4 |

## 4. Créer le cluster et installer la règle

```bash
sh scripts/cluster-up.sh
```

Le script crée le cluster `sealship`, vérifie le SHA-256 du chart Kyverno, installe Kyverno, crée les namespaces protégés `sealship` et `attaque`, puis applique la règle `sealship-images-signees`. Il se termine par :

```text
== Cluster prêt
NAME                      ...   READY
sealship-images-signees   ...   true
```

## 5. Déployer une image livrée

```bash
sh scripts/deployer.sh                    # dernière image livrée sur main
kubectl -n sealship port-forward svc/sealship-demo 8000:80 &
curl http://localhost:8000/version        # renvoie le commit de l'image
```

Avant tout déploiement, vous pouvez vérifier vous-même l'origine de l'image :

```bash
IMAGE="$(python3 tools/find_component.py --latest)"
cosign verify "$IMAGE" \
  --certificate-identity https://github.com/VaneckMinlaa/sealship/.github/workflows/livraison.yml@refs/heads/main \
  --certificate-oidc-issuer https://token.actions.githubusercontent.com
```

## 6. Rejouer les attaques et la recette

Chaque script écrit sa preuve dans `docs/preuves/`. Le tableau complet est dans [recette.md](recette.md).

```bash
sh recette/rc-05-attaque2-image-non-signee.sh    # image non signée : refusée
sh recette/rc-06-attaque3-autre-identite.sh      # signée par une autre identité : refusée
sh recette/rc-07-attaque4-tag-deplace.sh         # tag déplacé vers une image modifiée : refusée
sh recette/rc-08-attaque5-hash-modifie.sh        # hash de dépendance modifié : refusé par pip
sh recette/rc-09-recherche-composant.sh          # composant présent, puis absent
sh recette/rc-10-controle-depot.sh               # secrets, versions, digests, utilisateur
sh recette/rc-11-kyverno-arrete.sh               # Kyverno arrêté : refus dans les namespaces protégés
sh recette/indicateur-faux-refus.sh              # dix images conformes : aucun refus
```

Les attaques 2, 3 et 4 publient des images de test sur `ttl.sh`, un registre public et anonyme qui efface les images après une heure (24 h pour l'attaque 4).

Ces recettes demandent des droits sur le dépôt GitHub et ne sont donc pas faites pour une personne extérieure :

- RC-01, RC-02 et RC-03 poussent des branches temporaires (outil `gh` connecté au compte du mainteneur) ;
- RC-07 peut aussi être joué sur GHCR même, au lieu de ttl.sh : `docker login ghcr.io` avec un jeton qui a le droit `write:packages`, puis `DEPOT_ATTAQUE=ghcr.io/vaneckminlaa/sealship`.

## 7. Tout supprimer

```bash
sh scripts/cluster-down.sh
```

## Problèmes fréquents

| Symptôme | Cause probable | Solution |
| --- | --- | --- |
| `Outil manquant : k3d` | `~/.local/bin` absent du `PATH` | `export PATH="$HOME/.local/bin:$PATH"` |
| `sha256sum: WARNING: 1 computed checksum did NOT match` | Téléchargement corrompu ou fichier modifié | Relancer ; si l'erreur persiste, ne pas contourner et ouvrir une issue |
| `Cannot connect to the Docker daemon` | Docker arrêté, ou intégration WSL désactivée | Démarrer Docker ; Docker Desktop > Settings > Resources > WSL integration |
| Pod refusé avec `failed calling webhook` | Kyverno pas encore prêt | `kubectl -n kyverno get pods`, attendre `Running`, relancer |
| `Aucune image livrée parmi les ... derniers commits` | Aucun pipeline n'a encore signé d'image sur `main` | Voir l'état des workflows sur GitHub |

## Adapter le projet à un autre dépôt

L'identité de signature contient le nom du dépôt. Pour un fork, remplacez `VaneckMinlaa/sealship` et `vaneckminlaa/sealship` dans :

- `.github/workflows/livraison.yml` (`IMAGE_NAME`) ;
- `cluster/policy/sealship-images-signees.yaml` (`subject`) ;
- `tools/find_component.py` et `recette/lib.sh` (constantes en tête de fichier) ;
- `security/exceptions.toml` et `.github/CODEOWNERS` (mainteneurs).

Côté GitHub, réglez ensuite :

1. **Settings > Branches** : protéger `main`, exiger une pull request, la revue des *Code Owners* et le succès du job « Tests et conformité ».
2. **Packages > sealship > Package settings** : passer l'image en visibilité publique, sinon le cluster ne peut pas la lire.
