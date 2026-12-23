# Recette

Chaque test de la section 9 du cahier des charges est rejoué par un script, qui écrit sa preuve dans [`preuves/`](preuves/) : commandes exécutées, sorties brutes, codes de sortie et verdict.

## État des tests

| N° | Exigences | Test | Script | Où il tourne | État | Preuve |
| --- | --- | --- | --- | --- | --- | --- |
| RC-01 | EF-01 | Test volontairement faux | `rc-01-test-en-echec.sh` | GitHub Actions | Réussi | [RC-01](preuves/RC-01.md) |
| RC-02 | EF-02, EF-03, EF-06, EF-07, ENF-06 | Livraison depuis main, puis depuis une branche | `rc-02-signature-main-seulement.sh` | GitHub Actions et Cosign | Réussi | [RC-02](preuves/RC-02.md) |
| RC-03 | EF-04 | Attaque 1 : dépendance avec faille critique corrigée | `rc-03-attaque1-dependance-vulnerable.sh` | GitHub Actions | Réussi | [RC-03](preuves/RC-03.md) |
| RC-04 | EF-05 | Exception valide, puis expirée | `rc-04-exceptions.sh` | Poste local | Réussi | [RC-04](preuves/RC-04.md) |
| RC-05 | EF-08 | Attaque 2 : image non signée | `rc-05-attaque2-image-non-signee.sh` | Cluster k3d | Réussi | [RC-05](preuves/RC-05.md) |
| RC-06 | EF-08 | Attaque 3 : image signée par une autre identité | `rc-06-attaque3-autre-identite.sh` | Cluster k3d | Réussi | [RC-06](preuves/RC-06.md) |
| RC-07 | EF-02, EF-08 | Attaque 4 : tag déplacé vers une image modifiée | `rc-07-attaque4-tag-deplace.sh` | Cluster k3d, ttl.sh (ou GHCR) | Réussi | [RC-07](preuves/RC-07.md) |
| RC-08 | ENF-03 | Attaque 5 : hash de dépendance modifié | `rc-08-attaque5-hash-modifie.sh` | Poste local | Réussi | [RC-08](preuves/RC-08.md) |
| RC-09 | EF-09 | Composant présent, puis absent | `rc-09-recherche-composant.sh` | Poste local et GHCR | Réussi | [RC-09](preuves/RC-09.md) |
| RC-10 | ENF-01, ENF-02, ENF-04, ENF-05 | Dépôt, versions, digests, utilisateur | `rc-10-controle-depot.sh` | Poste local ; la partie dépôt tourne aussi à chaque push | Réussi, sur la dernière image livrée | [RC-10](preuves/RC-10.md) |
| RC-11 | ENF-07 | Kyverno ne répond pas | `rc-11-kyverno-arrete.sh` | Cluster k3d | Réussi, avec une observation (voir plus bas) | [RC-11](preuves/RC-11.md) |
| RC-12 | ENF-08 | Médiane de cinq pipelines complets | `mesurer_pipeline.py` | API GitHub | En cours : 1 pipeline complet sur 5 (2,8 min) ; à remesurer après quatre autres livraisons | [RC-12](preuves/RC-12.md) |
| RC-13 | ENF-09 | Installation par une autre personne | Procédure ci-dessous | Poste d'un relecteur | Relecteur à désigner (point ouvert n° 2) | — |

Les scripts se lancent depuis la racine du dépôt, sous Linux ou WSL : `sh recette/<script>`. Les prérequis sont dans [installation.md](installation.md).

## Indicateurs (section 10)

| Indicateur | Cible | Mesure | Valeur | Source |
| --- | --- | --- | --- | --- |
| Attaques bloquées | 5 sur 5 | RC-03, RC-05 à RC-08 | **5 sur 5** (RC-03, RC-05, RC-06, RC-07, RC-08) | Preuves ci-dessus |
| Images légitimes refusées par erreur | 0 | `indicateur-faux-refus.sh` (dix déploiements) | 0 sur 10 | [IND-faux-refus](preuves/IND-faux-refus.md) |
| Durée du pipeline | Moins de 10 minutes | Médiane de cinq runs complets (RC-12) | 2,8 min pour le seul pipeline complet mesuré sur main (médiane de cinq à compléter) ; environ 2,5 min sur les runs de branche | [RC-12](preuves/RC-12.md) |
| Recherche d'un composant | Moins de 1 minute | RC-09 | 9 s à froid, 5 s avec cache | [RC-09](preuves/RC-09.md) |

## Écarts et observations

**RC-11 : interprétation de « arrêter Kyverno ».** Le premier passage mettait le déploiement de Kyverno à 0 réplique. Le pod a alors été **accepté** : Kyverno 1.20 interprète `replicas: 0` comme une désinstallation et retire ses webhooks en s'arrêtant. Le test simule donc désormais une vraie panne : Kyverno reste déployé, mais son Service ne désigne plus aucun pod. Dans ce cas, le pod est bien refusé, ce qui satisfait ENF-07. Le comportement à 0 réplique reste consigné dans la preuve. Il est inscrit comme risque au cahier des charges (section 13) et traité dans [exploitation.md](exploitation.md#risque-résiduel--kyverno-mis-à-0-réplique).

**EF-09 : digest erroné, corrigé.** Pendant la préparation de la vidéo, la recherche de composant a affiché, pour la version livrée, le digest d'une image de branche. La fonction `versions_livrees` réutilisait une variable de boucle au lieu du digest de chaque version. Le défaut est corrigé et couvert par un test de régression. RC-09 vérifie désormais que le digest de la dernière image livrée figure dans les résultats. Les preuves RC-09 et IND-faux-refus ont été rejouées après la correction.

**RC-07 : registre attaqué.** Le scénario demande d'écrire dans le registre. Faute de jeton avec le droit `write:packages`, il est joué sur un dépôt ttl.sh, qui reçoit une copie exacte de l'image livrée avec sa signature et son attestation (`oras cp -r`, digest inchangé). Le mécanisme testé ne dépend pas du registre : Kyverno vérifie la signature attachée au digest, pas l'emplacement de l'image. Le même script joue le scénario sur GHCR avec `DEPOT_ATTAQUE=ghcr.io/vaneckminlaa/sealship`.

**Erreurs transitoires de l'environnement local.** Avec Docker Desktop sous Windows, le cluster a parfois échoué à résoudre un nom DNS ou dépassé le délai du webhook lors de la première vérification Sigstore. Kyverno a alors refusé le pod par prudence (`failurePolicy: Fail`). Les scripts relancent la tentative et consignent chaque essai dans la preuve (RC-06 : deux relances).

## RC-13 : procédure pour le relecteur

1. Partir d'une machine qui n'a jamais servi au projet : Linux, ou Windows 11 avec WSL 2.
2. Suivre [installation.md](installation.md), **sans aide**, de l'étape 1 à l'étape 6.
3. Noter dans une issue GitHub : la durée totale, chaque blocage, chaque passage ambigu.
4. Critère de réussite : `sh scripts/deployer.sh` réussit, et les attaques RC-05 et RC-06 sont refusées.

## Rejouer toute la recette

```bash
export PYTHON=python3
sh recette/rc-04-exceptions.sh
sh recette/rc-08-attaque5-hash-modifie.sh
sh recette/rc-10-controle-depot.sh
sh recette/rc-09-recherche-composant.sh
sh scripts/cluster-up.sh
sh recette/rc-05-attaque2-image-non-signee.sh
sh recette/rc-06-attaque3-autre-identite.sh
sh recette/rc-07-attaque4-tag-deplace.sh
sh recette/rc-11-kyverno-arrete.sh
sh recette/indicateur-faux-refus.sh
sh recette/rc-01-test-en-echec.sh             # gh connecté au compte du mainteneur
sh recette/rc-02-signature-main-seulement.sh
sh recette/rc-03-attaque1-dependance-vulnerable.sh
python3 recette/mesurer_pipeline.py
```
