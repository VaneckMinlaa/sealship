# Vidéo de démonstration (jalon J4)

Objectif : montrer en moins de deux minutes qu'une image non conforme ne peut pas tourner dans le cluster. Le script `scripts/demo.sh` enchaîne les commandes. Ce document donne le texte à dire.

## Avant d'enregistrer

1. Le cluster est prêt : `sh scripts/cluster-up.sh`.
2. Au moins une image a été livrée sur `main` (job « Signature et attestation » réussi).
3. Hors caméra : `sh scripts/demo.sh preparer`. Le script construit les deux images d'attaque, puis fait une première vérification qui réchauffe Kyverno. Les images expirent au bout d'une heure.
4. Terminal en plein écran, police d'au moins 18 points, et `DEMO_PAUSE=4` si vous parlez lentement.

## Déroulé

| Temps | À l'écran | À dire |
| --- | --- | --- |
| 0:00 – 0:15 | Page GitHub d'un run vert : tests, build, scan, signature | « En mars 2026, l'action GitHub de Trivy a été piégée pour voler des secrets. sealship garantit qu'une image n'est déployée que si elle a été testée, scannée et signée par ce pipeline. » |
| 0:15 – 0:25 | `sh scripts/demo.sh jouer`, étape 1 | « Dans le cluster, Kyverno applique une règle : chaque image doit porter la signature du workflow, sur la branche main, et son SBOM attesté. » |
| 0:25 – 0:40 | Étape 2 : pod créé | « Une image livrée par le pipeline est acceptée. Kyverno a remplacé son tag par le digest vérifié. » |
| 0:40 – 1:00 | Étape 3 : refus | « Un attaquant construit sa propre image et la publie. Refusée : elle n'est pas signée par le pipeline, et le message le dit. » |
| 1:00 – 1:20 | Étape 4 : refus | « Il la signe avec sa propre clé. Refusée aussi : la signature est valide, mais ce n'est pas la bonne identité. » |
| 1:20 – 1:40 | Étape 5 : liste des digests | « Si une faille touche starlette demain, je sais en quelques secondes quelles versions livrées la contiennent, grâce au SBOM attaché à chaque image. » |
| 1:40 – 1:55 | Tableau de `docs/recette.md` | « Cinq attaques simulées, toutes bloquées, et chaque test a sa preuve dans le dépôt. Le code est sur GitHub. » |

## Après l'enregistrement

- Vérifier que la vidéo dure moins de deux minutes.
- Ne montrer aucun jeton : le script n'en affiche pas, mais attention aux onglets du navigateur.
- Ajouter le lien de la vidéo dans le README.
