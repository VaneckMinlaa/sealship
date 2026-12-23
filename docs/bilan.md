# Bilan de validation

Ce document confronte le projet aux conditions de validation de la section 14 du [cahier des charges](cahier-des-charges.md) (version 2.1). Le détail des tests et des écarts est dans [recette.md](recette.md), les sorties brutes dans [preuves/](preuves/).

## Condition 1 : tests des exigences obligatoires réussis, preuves dans le dépôt

| Exigence | Priorité | Test | Résultat | Preuve |
| --- | --- | --- | --- | --- |
| EF-01 Tests à chaque push | Obligatoire | RC-01 | Réussi | [RC-01](preuves/RC-01.md) |
| EF-02 Image publiée, suite par digest | Obligatoire | RC-02, RC-07 | Réussi | [RC-02](preuves/RC-02.md), [RC-07](preuves/RC-07.md) |
| EF-03 SBOM CycloneDX téléchargeable | Obligatoire | RC-02 | Réussi | [RC-02](preuves/RC-02.md) |
| EF-04 Faille critique corrigeable bloquante | Obligatoire | RC-03 | Réussi | [RC-03](preuves/RC-03.md) |
| EF-05 Exceptions encadrées | Obligatoire | RC-04 | Réussi | [RC-04](preuves/RC-04.md) |
| EF-06 Signature sans clé, identité exacte | Obligatoire | RC-02 | Réussi | [RC-02](preuves/RC-02.md) |
| EF-07 SBOM attesté, vérifiable par digest | Obligatoire | RC-02 | Réussi | [RC-02](preuves/RC-02.md) |
| EF-08 Refus de toute image non conforme | Obligatoire | RC-05, RC-06, RC-07 | Réussi | [RC-05](preuves/RC-05.md), [RC-06](preuves/RC-06.md), [RC-07](preuves/RC-07.md) |
| EF-09 Recherche d'un composant | Souhaitable | RC-09 | Réussi | [RC-09](preuves/RC-09.md) |
| ENF-01 Aucun secret, aucune clé stockée | Obligatoire | RC-10 | Réussi | [RC-10](preuves/RC-10.md) |
| ENF-02 Outils figés, SHA-256 | Obligatoire | RC-10 | Réussi | [RC-10](preuves/RC-10.md) |
| ENF-03 Dépendances verrouillées par hash | Obligatoire | RC-08 | Réussi | [RC-08](preuves/RC-08.md) |
| ENF-04 Images de base par digest | Obligatoire | RC-10 | Réussi | [RC-10](preuves/RC-10.md) |
| ENF-05 Conteneur sans droits root | Obligatoire | RC-10 | Réussi | [RC-10](preuves/RC-10.md) |
| ENF-06 Signature sur main uniquement | Obligatoire | RC-02 | Réussi | [RC-02](preuves/RC-02.md) |
| ENF-07 Refus si Kyverno ne répond pas | Obligatoire | RC-11 | Réussi, avec une observation | [RC-11](preuves/RC-11.md) |
| ENF-08 Pipeline en moins de 10 minutes | Obligatoire | RC-12 | Réussi : médiane 2,7 min | [RC-12](preuves/RC-12.md) |
| ENF-09 Installation depuis la documentation | Obligatoire | RC-13 | **Non réalisé** : relecteur à désigner | — |

ENF-01, ENF-02 et ENF-04 sont en plus contrôlées automatiquement à chaque push (`ci/check_repo.py`) : un écart arrête le pipeline.

**Condition 1 : remplie, sauf RC-13**, qui dépend d'une personne extérieure (point ouvert n° 2).

## Condition 2 : indicateurs mesurés et publiés

| Indicateur | Cible | Valeur mesurée | Atteint | Preuve |
| --- | --- | --- | --- | --- |
| Attaques bloquées | 5 sur 5 | 5 sur 5 | Oui | RC-03, RC-05 à RC-08 |
| Images légitimes refusées par erreur | 0 | 0 sur 10, avec cinq versions livrées | Oui | [IND-faux-refus](preuves/IND-faux-refus.md) |
| Durée du pipeline | Moins de 10 minutes | 2,7 min (médiane de cinq pipelines complets sur main) | Oui | [RC-12](preuves/RC-12.md) |
| Recherche d'un composant | Moins de 1 minute | 11 s à froid, 4 s avec cache, sur cinq versions livrées | Oui | [RC-09](preuves/RC-09.md) |

**Condition 2 : remplie.** Les quatre cibles sont atteintes.

## Condition 3 : installation par une personne extérieure

**Non remplie à ce jour.** La procédure est prête dans [installation.md](installation.md), et le déroulé du test dans [recette.md](recette.md#rc-13--procédure-pour-le-relecteur). Les étapes 4 à 6 (cluster, déploiement, recette) ont été exécutées sur le poste du porteur, sous Windows avec Docker Desktop et les versions Windows des mêmes outils. L'écart trouvé à cette occasion, l'adresse de l'API k3d injoignable sous Docker Desktop, est corrigé dans `cluster/k3d.yaml`. Il reste à faire suivre le guide en entier par une autre personne, sous Linux ou WSL, comme il est écrit.

## Écarts et constats

| Constat | Traitement |
| --- | --- |
| Kyverno mis à 0 réplique retire ses webhooks : le cluster accepte alors tout | Inscrit au cahier des charges (section 13). RC-11 teste une vraie panne. Procédure et surveillance dans [exploitation.md](exploitation.md#risque-résiduel--kyverno-mis-à-0-réplique) |
| Le scan hebdomadaire écrasait le tag de l'image livrée | Corrigé avant la première livraison : rescan du SBOM attesté de la dernière image livrée |
| La recherche de composant affichait un digest erroné | Corrigé, test de régression, RC-09 vérifie le digest exact |
| RC-07 joué sur ttl.sh plutôt que GHCR | Copie exacte avec signature ; même mécanisme. Variante GHCR disponible |
| La recherche à froid revérifie chaque image de branche : sa durée croît avec leur nombre | Cache négatif de 24 h ; purge périodique des images de branche (exploitation) |
| Erreurs réseau transitoires du cluster local (Docker Desktop) | Refus par prudence (`failurePolicy: Fail`). Les scripts relancent et consignent chaque tentative |

## Reste à faire par le porteur

1. Faire réaliser RC-13 par un relecteur (point ouvert n° 2).
2. Choisir la licence du code (point ouvert n° 1).
3. Protéger la branche `main` : pull request obligatoire, revue des Code Owners, job « Tests et conformité » requis.
4. Enregistrer la vidéo ([video.md](video.md)) et ajouter son lien au README.
5. Compléter le tableau de décision de la section 14 du cahier des charges.
