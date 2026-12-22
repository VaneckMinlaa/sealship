#!/bin/sh
# RC-11 (ENF-07) : Kyverno arrêté, un pod est refusé dans un namespace protégé ;
# les namespaces système restent utilisables.
. "$(dirname "$0")/lib.sh"
exiger kubectl "$PYTHON"
preuve_debut RC-11 "Kyverno arrêté : refus dans les namespaces protégés" "ENF-07"
k="kubectl --context k3d-sealship"
image="${IMAGE:-$(image_livree)}"
note "Image utilisée, signée et normalement acceptée : \`$image\`."

restaurer() { $k -n kyverno scale deployment kyverno-admission-controller --replicas=1 >/dev/null 2>&1 || true; }
trap restaurer EXIT

executer $k -n kyverno scale deployment kyverno-admission-controller --replicas=0
$k -n kyverno wait --for=delete pod -l app.kubernetes.io/component=admission-controller --timeout=120s >/dev/null 2>&1 || true
executer $k -n kyverno get pods -l app.kubernetes.io/component=admission-controller
constat "Le contrôleur d'admission de Kyverno est arrêté" "$(sortie_contient 'No resources found')"

executer $k -n sealship run rc11-protege --image="$image" --restart=Never \
  --overrides='{"spec":{"securityContext":{"runAsNonRoot":true,"seccompProfile":{"type":"RuntimeDefault"}},"containers":[{"name":"rc11-protege","image":"'"$image"'","securityContext":{"allowPrivilegeEscalation":false,"capabilities":{"drop":["ALL"]}}}]}}'
constat "Pod refusé dans le namespace protégé « sealship », même avec une image signée" "$(code_non_nul)"
constat "Le refus vient de l'appel au webhook qui échoue" "$(sortie_contient 'failed calling webhook|no endpoints available|connection refused')"

executer $k -n kube-system run rc11-systeme --image="$image" --restart=Never
constat "Pod accepté dans le namespace système « kube-system » (exclu)" "$(code_nul)"
$k -n kube-system delete pod rc11-systeme --wait=false >/dev/null 2>&1 || true

note "Remise en service de Kyverno."
restaurer
executer $k -n kyverno rollout status deployment/kyverno-admission-controller --timeout=180s
constat "Kyverno est de nouveau disponible" "$(code_nul)"
preuve_fin
