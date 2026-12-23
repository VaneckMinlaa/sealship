#!/bin/sh
# Installe les outils demandés dans une version fixe, après contrôle du SHA-256.
# Usage : BIN_DIR=/chemin sh ci/install-tools.sh syft grype cosign
#         BIN_DIR="$HOME/.local/bin" sh ci/install-tools.sh k3d helm kubectl cosign oras   (poste local)
# Mettre à jour un outil : changer sa version ET son SHA-256 ensemble (ENF-02),
# en reprenant la somme publiée dans le fichier checksums de la version.
set -eu

SYFT_VERSION=1.58.0
SYFT_SHA256=8bf6b1b9f1cd0b9eaca595f8f4b45f5d2815850a5b0f78d31fac0023772d24e8
GRYPE_VERSION=0.124.0
GRYPE_SHA256=eac3d7bfde660dcf286c32da3e470e1dd957fe5fe31bf4b32967587b35fb28fe
COSIGN_VERSION=3.1.7
COSIGN_SHA256=51c91de4d1a42872db0067b48518175e8cb08f6c1d53c21bdc8cb1c552f53afe
# Outils du poste local (cluster de démonstration), figés au jalon J2.
K3D_VERSION=5.9.0
K3D_SHA256=06d8f25bc3a971c4eb29e0ff08429b180402db0f4dec838c9eac427e296800a0
HELM_VERSION=4.3.3
HELM_SHA256=6cdf79e68da335e67f615c89c9ff090ff4733dbfef5ee8fd5f93ffbdd7460656
KUBECTL_VERSION=1.35.12
KUBECTL_SHA256=8f92535a14b567adbda5b48f8192105ad42f53027d9b5f9edb869451809917e6
# ORAS : copie d'une image avec ses référents (signature, attestation), pour la recette RC-07.
ORAS_VERSION=1.5.0
ORAS_SHA256=a3f9600ede822fa0eacc1160cb27243c1253f62cf2ddada7bebe203c551e6bb6

BIN_DIR="${BIN_DIR:-/usr/local/bin}"
mkdir -p "$BIN_DIR"
TMP_DIR="$(mktemp -d)"
trap 'rm -rf "$TMP_DIR"' EXIT

# download <url> <sha256> <fichier>
download() {
  curl -fsSL --retry 3 -o "$3" "$1"
  echo "$2  $3" | sha256sum -c -
}

for tool in "$@"; do
  case "$tool" in
    syft)
      download "https://github.com/anchore/syft/releases/download/v${SYFT_VERSION}/syft_${SYFT_VERSION}_linux_amd64.tar.gz" "$SYFT_SHA256" "$TMP_DIR/syft.tgz"
      tar -xzf "$TMP_DIR/syft.tgz" -C "$BIN_DIR" syft
      ;;
    grype)
      download "https://github.com/anchore/grype/releases/download/v${GRYPE_VERSION}/grype_${GRYPE_VERSION}_linux_amd64.tar.gz" "$GRYPE_SHA256" "$TMP_DIR/grype.tgz"
      tar -xzf "$TMP_DIR/grype.tgz" -C "$BIN_DIR" grype
      ;;
    cosign)
      download "https://github.com/sigstore/cosign/releases/download/v${COSIGN_VERSION}/cosign-linux-amd64" "$COSIGN_SHA256" "$TMP_DIR/cosign"
      mv "$TMP_DIR/cosign" "$BIN_DIR/cosign"
      chmod 0755 "$BIN_DIR/cosign"
      ;;
    k3d)
      download "https://github.com/k3d-io/k3d/releases/download/v${K3D_VERSION}/k3d-linux-amd64" "$K3D_SHA256" "$TMP_DIR/k3d"
      install -m 0755 "$TMP_DIR/k3d" "$BIN_DIR/k3d"
      ;;
    helm)
      download "https://get.helm.sh/helm-v${HELM_VERSION}-linux-amd64.tar.gz" "$HELM_SHA256" "$TMP_DIR/helm.tgz"
      tar -xzf "$TMP_DIR/helm.tgz" -C "$TMP_DIR" linux-amd64/helm
      install -m 0755 "$TMP_DIR/linux-amd64/helm" "$BIN_DIR/helm"
      ;;
    kubectl)
      download "https://dl.k8s.io/release/v${KUBECTL_VERSION}/bin/linux/amd64/kubectl" "$KUBECTL_SHA256" "$TMP_DIR/kubectl"
      install -m 0755 "$TMP_DIR/kubectl" "$BIN_DIR/kubectl"
      ;;
    oras)
      download "https://github.com/oras-project/oras/releases/download/v${ORAS_VERSION}/oras_${ORAS_VERSION}_linux_amd64.tar.gz" "$ORAS_SHA256" "$TMP_DIR/oras.tgz"
      tar -xzf "$TMP_DIR/oras.tgz" -C "$TMP_DIR" oras
      install -m 0755 "$TMP_DIR/oras" "$BIN_DIR/oras"
      ;;
    *)
      echo "Outil inconnu : $tool" >&2
      exit 1
      ;;
  esac
done
