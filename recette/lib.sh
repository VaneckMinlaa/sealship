# Fonctions communes des scripts de recette. À sourcer : . "$(dirname "$0")/lib.sh"
#
# Chaque script écrit sa preuve dans docs/preuves/RC-XX.md : commandes exécutées,
# sorties brutes, codes de sortie et verdict. La preuve est ensuite commitée (section 9).
set -eu

RACINE="$(cd "$(dirname "$0")/.." && pwd)"
PREUVES="$RACINE/docs/preuves"
DEPOT="VaneckMinlaa/sealship"
IMAGE_NAME="ghcr.io/vaneckminlaa/sealship"
IDENTITE="https://github.com/$DEPOT/.github/workflows/livraison.yml@refs/heads/main"
EMETTEUR="https://token.actions.githubusercontent.com"
PYTHON="${PYTHON:-python3}"
ATTAQUANT="system:serviceaccount:attaque:attaquant"
RESULTAT="RÉUSSI"
export PIP_DISABLE_PIP_VERSION_CHECK=1

# preuve_debut RC-XX "Titre" "Exigences"
preuve_debut() {
  RC="$1"
  FICHIER="$PREUVES/$1.md"
  mkdir -p "$PREUVES"
  {
    printf '# %s : %s\n\n' "$1" "$2"
    printf '| Rubrique | Valeur |\n| --- | --- |\n'
    printf '| Exigences | %s |\n' "$3"
    printf '| Date | %s |\n' "$(date -u '+%Y-%m-%d %H:%M UTC')"
    printf '| Commit du dépôt | `%s` |\n' "$(git -C "$RACINE" rev-parse --short HEAD 2>/dev/null || echo inconnu)"
    printf '| Script | `recette/%s` |\n\n' "$(basename "$0")"
  } > "$FICHIER"
  printf '\n=== %s : %s\n' "$1" "$2"
}

# note "texte" : ajoute une phrase à la preuve et l'affiche.
note() {
  printf '%s\n\n' "$*" >> "$FICHIER"
  printf -- '-- %s\n' "$*"
}

# executer cmd... : exécute, consigne commande + sortie + code, renvoie le code.
# La sortie est aussi disponible dans $SORTIE.
executer() {
  printf '```console\n$ %s\n' "$*" >> "$FICHIER"
  set +e
  SORTIE="$("$@" 2>&1)"
  CODE=$?
  set -e
  printf '%s\n[code de sortie : %s]\n```\n\n' "$SORTIE" "$CODE" >> "$FICHIER"
  printf '%s\n' "$SORTIE" | tail -n 20
  return 0
}

# constat "description" vrai|faux : consigne une vérification.
constat() {
  if [ "$2" = vrai ]; then
    printf -- '- [x] %s\n\n' "$1" >> "$FICHIER"
    printf 'OK    %s\n' "$1"
  else
    printf -- '- [ ] **ÉCART** : %s\n\n' "$1" >> "$FICHIER"
    printf 'ÉCART %s\n' "$1"
    RESULTAT="ÉCHOUÉ"
  fi
}

# Vérifications sur la dernière commande exécutée.
code_nul()        { [ "$CODE" -eq 0 ] && echo vrai || echo faux; }
code_non_nul()    { [ "$CODE" -ne 0 ] && echo vrai || echo faux; }
sortie_contient() { printf '%s' "$SORTIE" | grep -qiE "$1" && echo vrai || echo faux; }

preuve_fin() {
  printf '**Résultat : %s**\n' "$RESULTAT" >> "$FICHIER"
  printf '=== %s : %s (preuve : docs/preuves/%s.md)\n' "$RC" "$RESULTAT" "$RC"
  [ "$RESULTAT" = "RÉUSSI" ]
}

exiger() {
  for outil in "$@"; do
    command -v "$outil" >/dev/null || { echo "Outil manquant : $outil (voir docs/installation.md)" >&2; exit 2; }
  done
}

# Dernière image livrée (signée et attestée) sur main.
image_livree() {
  "$PYTHON" "$RACINE/tools/find_component.py" --latest
}

# Construit l'application telle quelle et la publie sur le registre éphémère ttl.sh
# (images anonymes, supprimées après 1 h). Affiche la référence par digest.
publier_image_attaquant() {
  nom="ttl.sh/sealship-$(date +%s)-$$:1h"
  docker build -q -t "$nom" "$RACINE" >/dev/null || { echo "Échec du build de l'image d'attaque" >&2; return 1; }
  # ttl.sh refuse parfois un push de façon transitoire : trois tentatives.
  for tentative in 1 2 3; do
    docker push -q "$nom" >/dev/null 2>&1 && break
    [ "$tentative" = 3 ] && { echo "Échec du push vers ttl.sh après 3 tentatives" >&2; return 1; }
    sleep 5
  done
  docker inspect --format '{{index .RepoDigests 0}}' "$nom"
}

# pod_attaquant <nom> <image> : l'attaquant simulé tente de créer un pod.
# Si Kyverno ne peut pas évaluer la règle à temps (registre, DNS ou Sigstore lents),
# le pod est refusé par prudence ; on relance alors pour obtenir la vraie décision.
# Chaque tentative reste consignée dans la preuve.
pod_attaquant() {
  for tentative in 1 2 3; do
    executer kubectl --context k3d-sealship -n attaque --as="$ATTAQUANT" \
      run "$1" --image="$2" --restart=Never
    printf '%s' "$SORTIE" | grep -qE "failed to evaluate policy|context deadline exceeded" || return 0
    note "Tentative $tentative : erreur d'évaluation transitoire, nouvelle tentative."
    sleep 5
  done
}

nettoyer_pods_attaque() {
  kubectl --context k3d-sealship -n attaque delete pods --all --wait=false >/dev/null 2>&1 || true
}

# attendre_run <sha> : attend la fin du workflow livraison.yml pour ce commit.
# Affiche l'identifiant du run.
attendre_run() {
  id=""
  for _ in $(seq 1 40); do
    id="$(gh run list -R "$DEPOT" --workflow livraison.yml --commit "$1" --limit 1 --json databaseId --jq '.[0].databaseId // empty')"
    [ -n "$id" ] && break
    sleep 5
  done
  [ -n "$id" ] || { echo "Aucun run trouvé pour $1" >&2; exit 2; }
  gh run watch -R "$DEPOT" "$id" --interval 15 >/dev/null 2>&1 || true
  echo "$id"
}

# conclusion_job <run> <début du nom du job>
conclusion_job() {
  gh run view -R "$DEPOT" "$1" --json jobs --jq ".jobs[] | select(.name | startswith(\"$2\")) | .conclusion"
}

# nom_branche <RC> : nom unique de branche temporaire. À appeler hors de $(...) :
#   BRANCHE="$(nom_branche RC-01)"; sha="$(branche_temporaire RC-01 "<modification>")"
nom_branche() {
  echo "recette/$(echo "$1" | tr 'A-Z' 'a-z')-$(date +%s)"
}

# branche_temporaire <RC> <commande de modification> : crée la branche $BRANCHE à partir
# de HEAD dans un worktree, applique la modification, commite et pousse. Affiche le SHA.
# La branche distante est à supprimer avec supprimer_branche "$BRANCHE".
branche_temporaire() {
  wt="$(mktemp -d)"
  git -C "$RACINE" worktree add -q -b "$BRANCHE" "$wt" HEAD
  (cd "$wt" && sh -c "$2" && git add -A && git commit -q -m "Recette $1 : modification volontaire" \
    && git push -q origin "$BRANCHE") >&2
  sha="$(git -C "$wt" rev-parse HEAD)"
  git -C "$RACINE" worktree remove --force "$wt"
  git -C "$RACINE" branch -q -D "$BRANCHE"
  echo "$sha"
}

supprimer_branche() {
  git -C "$RACINE" push -q origin --delete "$1" 2>/dev/null || true
}
