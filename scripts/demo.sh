#!/bin/sh
# Démonstration de moins de deux minutes, pour la vidéo du jalon J4.
#
#   sh scripts/demo.sh preparer   # hors caméra : construit et signe les images d'attaque
#   sh scripts/demo.sh jouer      # devant la caméra : environ 90 s
#
# Prérequis : cluster prêt (scripts/cluster-up.sh), Docker, kubectl, cosign, python3.
# DEMO_PAUSE règle la pause entre les étapes (3 s par défaut).
set -eu
cd "$(dirname "$0")/.."
ETAT=.demo.env
PAUSE="${DEMO_PAUSE:-3}"
PYTHON="${PYTHON:-python3}"
k="kubectl --context k3d-sealship"

titre() { printf '\n\033[1;36m== %s\033[0m\n' "$*"; sleep 1; }
# Si Kyverno ne peut pas évaluer la règle à temps (réseau local lent), il refuse par prudence ;
# on relance alors pour montrer la vraie décision. Le refus d'une attaque n'en dépend pas.
commande() {
  printf '\033[1;33m$ %s\033[0m\n' "$*"
  for _ in 1 2 3; do
    sortie="$(sh -c "$*" 2>&1 || true)"
    printf '%s' "$sortie" | grep -qE "failed to evaluate policy|context deadline exceeded" || break
    sleep 3
  done
  printf '%s\n' "$sortie" | cut -c1-220
  sleep "$PAUSE"
}

preparer() {
  echo "Recherche de la dernière image livrée..."
  livree="$("$PYTHON" tools/find_component.py --latest)"
  base="ttl.sh/sealship-demo-$(date +%s)"
  echo "Image non signée..."
  docker build -q -t "$base-a:1h" . >/dev/null && docker push -q "$base-a:1h" >/dev/null
  non_signee="$(docker inspect --format '{{index .RepoDigests 0}}' "$base-a:1h")"
  echo "Image signée par une autre identité (clé jetable)..."
  docker build -q --label demo=autre -t "$base-b:1h" . >/dev/null && docker push -q "$base-b:1h" >/dev/null
  autre="$(docker inspect --format '{{index .RepoDigests 0}}' "$base-b:1h")"
  cles="$(mktemp -d)"
  (cd "$cles" && COSIGN_PASSWORD="" cosign generate-key-pair >/dev/null 2>&1 \
    && COSIGN_PASSWORD="" cosign sign --yes --key cosign.key "$autre" >/dev/null 2>&1)
  rm -rf "$cles"
  printf 'LIVREE=%s\nNON_SIGNEE=%s\nAUTRE=%s\n' "$livree" "$non_signee" "$autre" > "$ETAT"
  # Premiers appels hors caméra : Kyverno télécharge la racine de confiance Sigstore
  # et résout les registres une première fois.
  for image in "$livree" "$non_signee" "$autre"; do
    $k -n attaque run "demo-chauffe-$(date +%s%N)" --image="$image" --restart=Never >/dev/null 2>&1 || true
  done
  $k -n attaque delete pods --all --wait=false >/dev/null 2>&1 || true
  "$PYTHON" tools/find_component.py starlette >/dev/null 2>&1 || true
  echo "Prêt. Images enregistrées dans $ETAT (valables 1 h)."
}

jouer() {
  [ -f "$ETAT" ] || { echo "Lancer d'abord : sh scripts/demo.sh preparer" >&2; exit 1; }
  . "./$ETAT"
  $k -n attaque delete pods --all --wait=false >/dev/null 2>&1 || true
  clear

  titre "1. Le cluster n'accepte que les images signées par le pipeline sealship"
  commande "$k get imagevalidatingpolicy"

  titre "2. Une image livrée par le pipeline : acceptée"
  commande "$k -n attaque run demo-livree --image=$LIVREE --restart=Never"

  titre "3. Attaque : image construite par l'attaquant, non signée"
  commande "$k -n attaque run demo-non-signee --image=$NON_SIGNEE --restart=Never"

  titre "4. Attaque : image signée, mais par une autre identité"
  commande "$k -n attaque run demo-autre --image=$AUTRE --restart=Never"

  titre "5. Quelles versions livrées contiennent starlette ?"
  commande "$PYTHON tools/find_component.py starlette"

  titre "Seules les images testées, scannées et signées sont déployées."
  $k -n attaque delete pods --all --wait=false >/dev/null 2>&1 || true
}

case "${1:-}" in
  preparer) preparer ;;
  jouer) jouer ;;
  *) echo "Usage : sh scripts/demo.sh preparer|jouer" >&2; exit 2 ;;
esac
