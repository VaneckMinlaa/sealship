#!/bin/sh
# Détruit le cluster de démonstration et nettoie les images de test locales.
set -eu
k3d cluster delete sealship
# Images construites par les attaques simulées (registre éphémère ttl.sh).
images="$(docker images --format '{{.Repository}}:{{.Tag}}' | grep -E '^ttl\.sh/sealship-' || true)"
[ -z "$images" ] || echo "$images" | xargs docker rmi
echo "Cluster et images de test supprimés."
