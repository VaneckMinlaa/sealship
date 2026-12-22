# Cahier des charges : sealship

**Chaîne de livraison sécurisée pour Kubernetes**

| | |
| --- | --- |
| Porteur | Vaneck Minla'a Dongmo Mintidem |
| Version | 1.0, 22 décembre 2026 |
| Période visée | 22 décembre 2026 – 17 janvier 2027 |
| Budget | 0 € : cluster local et offre gratuite de GitLab |

## 1. Contexte et besoin

Les pipelines sont devenus une cible. En mars 2026, des attaquants ont remplacé [75 des 76 tags de l'action GitHub officielle de Trivy](https://snyk.io/articles/trivy-github-actions-supply-chain-compromise) par du code qui volait les secrets. Les équipes utilisaient pourtant un outil de sécurité reconnu.

En Europe, le Cyber Resilience Act oblige depuis le 11 septembre 2026 les fabricants à [signaler les vulnérabilités activement exploitées](https://ncsc.gov.ie/cra/). Il faut donc savoir vite quels composants contient chaque version livrée.

Une équipe doit pouvoir répondre à trois questions :

1. Cette image vient-elle bien de notre pipeline ?
2. Que contient-elle ?
3. Que se passe-t-il si quelqu'un essaie d'en déployer une autre ?

## 2. Objectif

Garantir que seules les images testées, scannées et signées par le pipeline peuvent s'exécuter dans le cluster.

## 3. Périmètre

**Inclus :** une API de démonstration, le pipeline GitLab CI, la signature, la liste des composants (SBOM), le contrôle d'admission dans Kubernetes et cinq attaques simulées.

**Exclu :** le déploiement en production, la détection d'intrusion pendant l'exécution et la conformité juridique complète au Cyber Resilience Act.

## 4. Exigences fonctionnelles

| N° | Exigence | Priorité | Critère d'acceptation |
| --- | --- | --- | --- |
| F1 | Tester le code à chaque push | Obligatoire | Un test en échec arrête le pipeline |
| F2 | Construire et publier l'image | Obligatoire | L'image est désignée par son digest dans toutes les étapes suivantes |
| F3 | Produire un SBOM CycloneDX | Obligatoire | Le SBOM est téléchargeable et attaché à l'image signée |
| F4 | Scanner les vulnérabilités | Obligatoire | Une faille critique déjà corrigée par l'éditeur bloque la livraison |
| F5 | Signer l'image sans clé privée | Obligatoire | `cosign verify` réussit avec l'identité du pipeline |
| F6 | Refuser les images non conformes | Obligatoire | Kyverno bloque la création du pod avec un message clair |
| F7 | Rechercher un composant dans les versions livrées | Souhaitable | Une commande donne les images qui contiennent une dépendance |

## 5. Exigences techniques

| N° | Exigence |
| --- | --- |
| T1 | Aucun secret dans le dépôt, aucune clé de signature stockée |
| T2 | Outils du pipeline en version fixe, avec contrôle SHA-256 |
| T3 | Dépendances Python verrouillées par hash |
| T4 | Images de base épinglées par digest |
| T5 | Conteneur exécuté sans droits root |
| T6 | Signature réservée à la branche principale |
| T7 | Règle Kyverno au format `ImageValidatingPolicy`, car `ClusterPolicy` est obsolète |

**Outils :** GitLab CI, Docker, Syft, Grype, Cosign, Kyverno, k3d, Python (FastAPI).

## 6. Attaques à simuler

| Scénario | Résultat attendu |
| --- | --- |
| Déployer une image non signée | Refus par Kyverno |
| Déployer une image signée par une autre identité | Refus par Kyverno |
| Déplacer un tag vers une image modifiée | Refus : le nouveau digest n'est pas signé |
| Ajouter une dépendance avec une faille critique corrigée | Pipeline arrêté au scan |
| Modifier le hash d'une dépendance | Installation refusée |

## 7. Indicateurs

Les cibles seront comparées aux mesures réelles à la fin du projet.

| Indicateur | Cible |
| --- | --- |
| Attaques simulées bloquées | 5 sur 5 |
| Durée totale du pipeline | Moins de 10 minutes |
| Temps pour retrouver une dépendance | Moins de 1 minute |
| Image légitime refusée par erreur | 0 |

## 8. Livrables

- Code source et pipeline GitLab CI
- Règle Kyverno et script de création du cluster
- Scripts rejouant les cinq attaques
- Tableau des mesures
- README et vidéo de démonstration de moins de deux minutes

## 9. Planning

| Jalon | Contenu | Date visée |
| --- | --- | --- |
| J1 | Premier pipeline complet réussi sur GitLab | 27 décembre |
| J2 | Kyverno bloque une image non signée | 4 janvier |
| J3 | Cinq attaques jouées et mesurées | 11 janvier |
| J4 | Documentation et vidéo terminées | 17 janvier |

## 10. Risques

| Risque | Réponse prévue |
| --- | --- |
| Kyverno ne lit pas le format de signature de Cosign 3 | Tester dès le début du J2 et figer un couple de versions compatible |
| La signature sans clé publie l'identité du projet dans un journal public | Acceptable pour un projet public ; à signaler pour un usage privé |
| Le scan bloque trop souvent | Bloquer seulement les failles critiques corrigeables et documenter les exceptions |
| Registre ou service de signature indisponible | Définir et documenter le comportement : refus par défaut |
