#!/bin/sh
# Déploie l'API de démonstration dans le namespace protégé « sealship » (CU-01).
# Usage : sh scripts/deployer.sh ghcr.io/vaneckminlaa/sealship@sha256:<digest>
#         sh scripts/deployer.sh          (dernière image livrée sur main)
set -eu
cd "$(dirname "$0")/.."
image="${1:-$(python3 tools/find_component.py --latest)}"
echo "Déploiement de $image"
sed "s|IMAGE_A_DEPLOYER|$image|" deploy/demo.yaml | kubectl apply -f -
kubectl -n sealship rollout status deployment/sealship-demo --timeout=120s
