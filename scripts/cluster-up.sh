#!/bin/sh
# Installe le cluster de démonstration : k3d, Kyverno 1.20.0, namespaces et règle sealship.
# Prérequis : Docker, k3d, kubectl, helm (voir docs/installation.md).
set -eu
cd "$(dirname "$0")/.."
. cluster/kyverno.env

for outil in docker k3d kubectl helm curl sha256sum; do
  command -v "$outil" >/dev/null || { echo "Outil manquant : $outil (voir docs/installation.md)" >&2; exit 1; }
done

if k3d cluster list sealship >/dev/null 2>&1; then
  echo "== Cluster sealship déjà présent"
else
  echo "== Création du cluster k3d"
  k3d cluster create --config cluster/k3d.yaml --wait
fi
kubectl config use-context k3d-sealship >/dev/null

echo "== Installation de Kyverno (chart $KYVERNO_CHART_VERSION, SHA-256 contrôlé)"
tmp="$(mktemp -d)"
trap 'rm -rf "$tmp"' EXIT
chart="$tmp/kyverno-$KYVERNO_CHART_VERSION.tgz"
curl -fsSL --retry 3 -o "$chart" "https://kyverno.github.io/kyverno/kyverno-$KYVERNO_CHART_VERSION.tgz"
echo "$KYVERNO_CHART_SHA256  $chart" | sha256sum -c -
helm upgrade --install kyverno "$chart" --namespace kyverno --create-namespace \
  --values cluster/kyverno-values.yaml --wait --timeout 10m

echo "== Namespaces protégés et règle d'admission"
kubectl apply -f cluster/namespaces.yaml
kubectl apply -f cluster/policy/
kubectl wait --for=jsonpath='{.status.conditionStatus.ready}'=true \
  imagevalidatingpolicy/sealship-images-signees --timeout=120s

echo "== Cluster prêt"
kubectl get imagevalidatingpolicy
