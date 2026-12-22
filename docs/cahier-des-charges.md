# Cahier des charges : sealship

**Chaîne de livraison sécurisée pour Kubernetes**

## Identification du document

| Rubrique | Contenu |
| --- | --- |
| Référence | CDC-SEALSHIP |
| Version | 2.1 |
| Date | 22 décembre 2026 |
| Statut | À valider |
| Auteur et porteur | Vaneck Minla'a Dongmo Mintidem |
| Nature | Projet personnel, à visée professionnelle |
| Dépôt | [github.com/VaneckMinlaa/sealship](https://github.com/VaneckMinlaa/sealship) |
| Période visée | 22 décembre 2026 – 17 janvier 2027 |
| Charge estimée | 40 heures |
| Budget | 0 € |

### Historique des versions

| Version | Date | Modification |
| --- | --- | --- |
| 1.0 | 22 décembre 2026 | Première rédaction |
| 2.0 | 22 décembre 2026 | Version formelle : acteurs, architecture, contraintes, recette, exploitation et validation |
| 2.1 | 22 décembre 2026 | Le projet est hébergé sur GitHub : GitHub Actions remplace GitLab CI, GHCR remplace le registre GitLab, la signature utilise l'identité OIDC de GitHub Actions. Ajout de l'épinglage des actions par SHA de commit (ENF-02) et d'un risque constaté en recette (section 13) |

### Conventions

- **EF** : exigence fonctionnelle. **ENF** : exigence non fonctionnelle. **RC** : test de recette.
- **Obligatoire** : sans elle, le projet n'est pas accepté. **Souhaitable** : réalisée si le planning le permet.
- « Doit » exprime une obligation.

## 1. Présentation du projet

### 1.1 Contexte

Les chaînes de livraison logicielle sont devenues une cible. En mars 2026, des attaquants ont remplacé [75 des 76 tags de l'action GitHub officielle de Trivy](https://snyk.io/articles/trivy-github-actions-supply-chain-compromise) par du code qui volait les secrets des pipelines.

Dans l'Union européenne, le Cyber Resilience Act impose depuis le 11 septembre 2026 aux fabricants de [signaler les vulnérabilités activement exploitées](https://ncsc.gov.ie/cra/). Ils doivent donc savoir rapidement quels composants contient chaque version livrée.

### 1.2 Problématique

Sans contrôle, un cluster Kubernetes exécute toute image qu'il peut télécharger. L'équipe ne peut alors prouver ni l'origine d'une image, ni son contenu, ni l'absence de modification.

### 1.3 Objectifs

- **Objectif général :** garantir que seules les images testées, scannées et signées par le pipeline s'exécutent dans le cluster.
- **O1 :** bloquer cinq attaques simulées sur cinq.
- **O2 :** rattacher à chaque image livrée la liste de ses composants.
- **O3 :** retrouver en moins d'une minute les images qui contiennent un composant donné.

## 2. Périmètre

**Inclus :** API de démonstration, pipeline GitHub Actions, SBOM, scan, signature, contrôle d'admission, attaques simulées et mesures.

**Exclu :** production réelle, détection d'intrusion pendant l'exécution, gestion des secrets applicatifs et conformité juridique complète au Cyber Resilience Act.

## 3. Acteurs

| Acteur | Rôle | Droits |
| --- | --- | --- |
| Développeur | Propose du code et lit les résultats du pipeline | Branches de travail |
| Mainteneur | Valide les changements et les exceptions de sécurité | Branche principale |
| Pipeline | Teste, construit, scanne et signe | Registre d'images et identité de signature |
| Administrateur du cluster | Installe Kyverno et ses règles | Administration du cluster |
| Attaquant simulé | Tente de déployer une image non conforme | Création de pods dans un namespace de test |

Le porteur du projet assure tous ces rôles. Ils restent séparés par leurs droits techniques.

## 4. Cas d'utilisation

| N° | Cas | Déroulement attendu |
| --- | --- | --- |
| CU-01 | Livrer une version | Le mainteneur fusionne le code, le pipeline signe l'image, le cluster l'accepte |
| CU-02 | Bloquer une version vulnérable | Le scan détecte une faille critique corrigeable et arrête le pipeline |
| CU-03 | Refuser une image inconnue | Kyverno refuse le pod et indique la raison |
| CU-04 | Accorder une exception | Le mainteneur approuve une exception justifiée et limitée dans le temps |
| CU-05 | Rechercher un composant | L'administrateur obtient la liste des images concernées |

## 5. Exigences fonctionnelles

| N° | Exigence | Priorité | Critère d'acceptation |
| --- | --- | --- | --- |
| EF-01 | Le pipeline doit tester le code à chaque push | Obligatoire | Un test en échec arrête le pipeline |
| EF-02 | Le pipeline doit construire et publier l'image | Obligatoire | Les étapes suivantes utilisent le digest, jamais le tag |
| EF-03 | Le pipeline doit produire un SBOM CycloneDX | Obligatoire | Le fichier est téléchargeable depuis le pipeline |
| EF-04 | Le pipeline doit scanner les vulnérabilités | Obligatoire | Une faille critique qui possède un correctif bloque la livraison |
| EF-05 | Les exceptions de sécurité doivent être encadrées | Obligatoire | Chaque exception a une justification, un approbateur et une date de fin ; une exception expirée bloque le pipeline |
| EF-06 | Le pipeline doit signer l'image sans clé privée | Obligatoire | La vérification réussit avec l'identité exacte du pipeline |
| EF-07 | Le SBOM doit être attesté et rattaché à l'image | Obligatoire | L'attestation est vérifiable à partir du digest |
| EF-08 | Le cluster doit refuser toute image non conforme | Obligatoire | Le pod n'est pas créé et le message indique la cause |
| EF-09 | Une commande doit rechercher un composant dans les versions livrées | Souhaitable | Elle donne les digests concernés |

## 6. Exigences non fonctionnelles

| N° | Domaine | Exigence |
| --- | --- | --- |
| ENF-01 | Sécurité | Aucun secret dans le dépôt, aucune clé de signature stockée |
| ENF-02 | Sécurité | Outils du pipeline en version fixe, contrôlés par SHA-256 ; actions GitHub épinglées par SHA de commit |
| ENF-03 | Sécurité | Dépendances Python verrouillées par hash |
| ENF-04 | Sécurité | Images de base désignées par digest |
| ENF-05 | Sécurité | Conteneur exécuté sans droits root |
| ENF-06 | Sécurité | Signature possible uniquement sur la branche principale |
| ENF-07 | Disponibilité | Si Kyverno ne répond pas, les pods des namespaces protégés sont refusés ; les namespaces système restent exclus |
| ENF-08 | Performance | Pipeline complet en moins de 10 minutes |
| ENF-09 | Reproductibilité | Installation complète possible à partir de la seule documentation |

## 7. Architecture

```mermaid
flowchart LR
    dev[Développeur] -->|push| test[Tests]
    test --> build[Build]
    build --> scan[SBOM et scan]
    scan -->|faille critique corrigeable| stop[Arrêt]
    scan -->|conforme| sign[Signature et attestation]
    sign --> reg[(Registre GHCR)]
    reg --> kyv{Kyverno}
    kyv -->|signature valide| run[Pod créé]
    kyv -->|sinon| refus[Pod refusé]
```

| Composant | Version | Rôle | Raison du choix |
| --- | --- | --- | --- |
| GitHub Actions | Service en ligne | Exécuter le pipeline | Intégré au dépôt, gratuit pour un dépôt public |
| GitHub Container Registry (GHCR) | Service en ligne | Stocker les images, signatures et attestations | Lié au dépôt, gratuit pour une image publique |
| Syft | 1.58.0 | Produire le SBOM | Format CycloneDX reconnu |
| Grype | 0.124.0 | Scanner le SBOM | Peut bloquer seulement les failles corrigeables |
| Cosign | 3.1.7 | Signer et attester | Signature sans clé avec l'identité du workflow GitHub Actions |
| Kyverno | 1.20.0 | Contrôler l'admission | Règles écrites en YAML, sans développer de composant |
| k3d | Figée au jalon J2 | Fournir le cluster local | Léger et gratuit |
| FastAPI | 0.168.4 | API de démonstration | Peu de code, vraies dépendances à analyser |

La règle d'admission utilise le format `ImageValidatingPolicy`, car `ClusterPolicy` est obsolète.

### Traitement des vulnérabilités

- **Critique avec correctif :** la livraison est bloquée.
- **Critique sans correctif :** la livraison est permise, mais la faille est inscrite au rapport et revue chaque semaine.
- **Exception :** elle est ajoutée dans un fichier versionné, approuvée par le mainteneur et valable 30 jours au maximum.

## 8. Contraintes, hypothèses et prérequis

- **Contraintes :** aucun coût, un seul contributeur, uniquement des outils utilisables gratuitement.
- **Hypothèse 1 :** le dépôt GitHub est public, donc les runners hébergés par GitHub sont gratuits et sans limite mensuelle.
- **Hypothèse 2 :** l'image GHCR du projet est publique et lisible par le cluster sans identifiant.
- **Données :** aucune donnée personnelle ni réelle.

| Prérequis | Minimum | Recommandé |
| --- | --- | --- |
| Mémoire du PC | 8 Go | 16 Go |
| Espace disque libre | 20 Go | 40 Go |
| Système | Linux, ou Windows avec WSL 2 | Fedora ou Ubuntu |
| Logiciels | Docker, k3d, kubectl, Helm, Cosign | Versions figées dans la documentation |
| Comptes | GitHub | Identique |

## 9. Recette

Chaque test est rejoué par un script ou une procédure écrite. Sa preuve est conservée dans le dépôt.

| N° | Exigences | Test | Résultat attendu |
| --- | --- | --- | --- |
| RC-01 | EF-01 | Pousser un test volontairement faux | Pipeline arrêté avant le build |
| RC-02 | EF-02, EF-03, EF-06, EF-07, ENF-06 | Livrer depuis la branche principale, puis relancer depuis une autre branche | Image signée et attestée dans le premier cas seulement |
| RC-03 | EF-04 | **Attaque 1 :** ajouter une dépendance avec une faille critique corrigée | Pipeline arrêté au scan |
| RC-04 | EF-05 | Utiliser une exception valide, puis expirée | Acceptée, puis refusée |
| RC-05 | EF-08 | **Attaque 2 :** déployer une image non signée | Pod refusé avec sa raison |
| RC-06 | EF-08 | **Attaque 3 :** déployer une image signée par une autre identité | Pod refusé avec sa raison |
| RC-07 | EF-02, EF-08 | **Attaque 4 :** déplacer un tag vers une image modifiée | Pod refusé, car le nouveau digest n'est pas signé |
| RC-08 | ENF-03 | **Attaque 5 :** modifier le hash d'une dépendance | Installation refusée |
| RC-09 | EF-09 | Rechercher une dépendance présente, puis une absente | Liste exacte, puis liste vide |
| RC-10 | ENF-01, ENF-02, ENF-04, ENF-05 | Contrôler le dépôt, les versions, les digests et l'utilisateur du conteneur | Aucun écart |
| RC-11 | ENF-07 | Arrêter Kyverno, puis créer un pod | Pod refusé dans un namespace protégé |
| RC-12 | ENF-08 | Mesurer cinq pipelines complets | Médiane sous 10 minutes |
| RC-13 | ENF-09 | Faire installer le projet par une autre personne | Installation réussie sans aide |

## 10. Indicateurs

| Indicateur | Cible | Méthode de mesure |
| --- | --- | --- |
| Attaques bloquées | 5 sur 5 | Résultats de RC-03 et RC-05 à RC-08 |
| Images légitimes refusées par erreur | 0 | Dix déploiements d'images conformes |
| Durée du pipeline | Moins de 10 minutes | Médiane de cinq exécutions |
| Recherche d'un composant | Moins de 1 minute | Temps de la commande |

## 11. Livrables et planning

| Jalon | Livrables | Charge | Date visée |
| --- | --- | --- | --- |
| J1 | Premier pipeline complet réussi, images de base par digest | 10 h | 27 décembre 2026 |
| J2 | Cluster, règle Kyverno, image non signée bloquée | 10 h | 4 janvier 2027 |
| J3 | Exceptions, recherche de composant, cinq attaques et mesures | 12 h | 11 janvier 2027 |
| J4 | Recette complète, documentation et vidéo de moins de deux minutes | 8 h | 17 janvier 2027 |

## 12. Exploitation

| Opération | Procédure à fournir |
| --- | --- |
| Installer | Créer le cluster, installer Kyverno, appliquer la règle |
| Mettre à jour un outil | Changer la version et le SHA-256 ensemble, puis rejouer la recette |
| Traiter une alerte | Mettre à jour la dépendance ou demander une exception |
| Arrêter et supprimer | Détruire le cluster et nettoyer les images de test |
| Surveiller | Consulter les refus de Kyverno et relancer un scan chaque semaine |

## 13. Risques

| Risque | Probabilité | Impact | Réponse |
| --- | --- | --- | --- |
| Kyverno ne lit pas le format de signature de Cosign 3 | Moyenne | Fort | Tester au début de J2 et figer deux versions compatibles |
| Identité du projet visible dans le journal public de signature | Certaine | Faible | Accepté pour un projet public, signalé dans la documentation |
| Trop de blocages au scan | Moyenne | Moyen | Bloquer uniquement le critique corrigeable et encadrer les exceptions |
| Service de signature ou registre indisponible | Faible | Moyen | Relancer le pipeline, sans jamais contourner la signature |
| Retard dû aux examens ou aux entretiens | Moyenne | Moyen | Reporter EF-09, seule exigence souhaitable |
| Kyverno mis à 0 réplique : il retire ses webhooks et le contrôle disparaît (constaté en recette RC-11) | Faible | Fort | Droits d'administration du namespace `kyverno` limités, surveillance du webhook, procédure dans `docs/exploitation.md` |

## 14. Conditions de validation

Le projet est accepté si les trois conditions suivantes sont réunies :

1. Tous les tests liés à une exigence obligatoire sont réussis, avec leur preuve dans le dépôt.
2. Les indicateurs sont mesurés et publiés, même si une cible n'est pas atteinte. Tout écart est expliqué.
3. Une personne extérieure au projet peut l'installer en suivant uniquement la documentation.

Toute modification du périmètre ou d'une exigence obligatoire donne lieu à une nouvelle version de ce document.

| Rôle | Nom | Date | Décision |
| --- | --- | --- | --- |
| Porteur du projet | Vaneck Minla'a Dongmo Mintidem | À compléter | À compléter |
| Relecteur technique | À désigner | À compléter | À compléter |

## 15. Points ouverts

| N° | Question | Échéance |
| --- | --- | --- |
| 1 | Quelle licence pour le code ? | J1 |
| 2 | Qui fera la relecture technique et le test RC-13 ? | J3 |

## Annexe A. Glossaire

| Terme | Définition |
| --- | --- |
| SBOM | Liste des composants logiciels contenus dans une version livrée |
| Digest | Empreinte unique d'une image ; elle change dès que le contenu change |
| Signature sans clé | Signature liée à l'identité du pipeline, sans clé privée à conserver |
| Attestation | Document signé rattaché à une image, par exemple son SBOM |
| Contrôle d'admission | Vérification faite par Kubernetes avant d'accepter une ressource |
| Namespace | Espace logique qui sépare des ressources dans un cluster |
| Runner | Machine qui exécute les tâches d'un workflow GitHub Actions |

## Annexe B. Références

- [Snyk : compromission de l'action GitHub de Trivy](https://snyk.io/articles/trivy-github-actions-supply-chain-compromise)
- [NCSC Irlande : Cyber Resilience Act](https://ncsc.gov.ie/cra/)
- [Kyverno : ImageValidatingPolicy](https://kyverno.io/docs/policy-types/image-validating-policy/)
- [GitHub : durcissement de la sécurité des GitHub Actions](https://docs.github.com/actions/security-for-github-actions/security-guides/security-hardening-for-github-actions)
- [Sigstore : signature sans clé de conteneurs](https://docs.sigstore.dev/cosign/signing/signing_with_containers/)
