#!/bin/sh
# Installe les outils demandés dans une version fixe, après contrôle du SHA-256.
# Usage : BIN_DIR=/chemin sh ci/install-tools.sh syft grype cosign
# Mettre à jour un outil : changer sa version ET son SHA-256 ensemble (ENF-02),
# en reprenant la somme publiée dans le fichier checksums de la version.
set -eu

SYFT_VERSION=1.58.0
SYFT_SHA256=8bf6b1b9f1cd0b9eaca595f8f4b45f5d2815850a5b0f78d31fac0023772d24e8
GRYPE_VERSION=0.124.0
GRYPE_SHA256=eac3d7bfde660dcf286c32da3e470e1dd957fe5fe31bf4b32967587b35fb28fe
COSIGN_VERSION=3.1.7
COSIGN_SHA256=51c91de4d1a42872db0067b48518175e8cb08f6c1d53c21bdc8cb1c552f53afe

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
    *)
      echo "Outil inconnu : $tool" >&2
      exit 1
      ;;
  esac
done
