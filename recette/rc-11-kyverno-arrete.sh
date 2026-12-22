#!/bin/sh
# RC-11 (ENF-07) : si Kyverno ne répond pas, un pod est refusé dans un namespace protégé ;
# les namespaces système restent utilisables.
#
# La panne est simulée en rendant Kyverno injoignable : son Service ne désigne plus aucun
# pod, comme après un plantage ou une coupure réseau. On ne met PAS le déploiement à
# 0 réplique : Kyverno 1.20 interprète replicas=0 comme une désinstallation et retire
# alors ses webhooks (fonction IsGoingDown). Ce cas est consigné à la fin, en observation.
. "$(dirname "$0")/lib.sh"
exiger kubectl "$PYTHON"
preuve_debut RC-11 "Kyverno ne répond pas : refus dans les namespaces protégés" "ENF-07"
k="kubectl --context k3d-sealship"
image="${IMAGE:-$(image_livree)}"
note "Image utilisée : \`$image\`. Quand Kyverno ne répond pas, le refus ne dépend pas de l'image : il vient de l'échec de l'appel au webhook."

selecteur="$($k -n kyverno get svc kyverno-svc -o jsonpath='{.spec.selector}')"
restaurer() {
  $k -n kyverno patch svc kyverno-svc --type=json \
    -p "[{\"op\":\"replace\",\"path\":\"/spec/selector\",\"value\":$selecteur}]" >/dev/null 2>&1 || true
  $k -n kyverno scale deployment kyverno-admission-controller --replicas=1 >/dev/null 2>&1 || true
}
trap restaurer EXIT

pod_securise() { # pod_securise <namespace> <nom> : pod conforme au profil « restricted »
  executer $k -n "$1" run "$2" --image="$image" --restart=Never \
    --overrides='{"spec":{"securityContext":{"runAsNonRoot":true,"seccompProfile":{"type":"RuntimeDefault"}},"containers":[{"name":"'"$2"'","image":"'"$image"'","securityContext":{"allowPrivilegeEscalation":false,"capabilities":{"drop":["ALL"]}}}]}}'
}

note "Panne simulée : le Service de Kyverno ne désigne plus aucun pod."
executer $k -n kyverno patch svc kyverno-svc --type=json \
  -p '[{"op":"replace","path":"/spec/selector","value":{"sealship.io/recette":"kyverno-injoignable"}}]'
sleep 5
executer $k -n kyverno get endpointslices -l kubernetes.io/service-name=kyverno-svc \
  -o jsonpath='{range .items[*]}{.metadata.name}{" : "}{.endpoints}{"\n"}{end}'
constat "Kyverno n'a plus aucun point d'accès" "$(printf '%s' "$SORTIE" | grep -q 'addresses' && echo faux || echo vrai)"
executer $k get validatingwebhookconfiguration kyverno-resource-validating-webhook-cfg \
  -o jsonpath='{range .webhooks[*]}{.name}{" failurePolicy="}{.failurePolicy}{"\n"}{end}'
constat "Le webhook de la règle sealship est toujours déclaré, avec failurePolicy=Fail" \
  "$(sortie_contient 'sealship-images-signees failurePolicy=Fail')"

pod_securise sealship rc11-protege
constat "Pod refusé dans le namespace protégé « sealship »" "$(code_non_nul)"
constat "Le refus vient de l'appel au webhook qui échoue" "$(sortie_contient 'failed calling webhook|no endpoints available|connection refused')"

executer $k -n kube-system run rc11-systeme --image="$image" --restart=Never
constat "Pod accepté dans le namespace système « kube-system » (exclu)" "$(code_nul)"
$k -n kube-system delete pod rc11-systeme --wait=false >/dev/null 2>&1 || true

note "Fin de la panne : le Service désigne de nouveau Kyverno."
restaurer
sleep 5
pod_securise sealship rc11-retour
constat "Kyverno répond de nouveau : la décision vient de la règle, plus d'un échec d'appel" \
  "$(printf '%s' "$SORTIE" | grep -qE 'failed calling webhook|no endpoints' && echo faux || echo vrai)"
$k -n sealship delete pod rc11-retour --wait=false >/dev/null 2>&1 || true

note "## Observation : Kyverno mis à 0 réplique"
note "Ce cas n'est pas une panne mais une action d'administration. Il est consigné pour documenter le risque résiduel (voir docs/exploitation.md)."
executer $k -n kyverno scale deployment kyverno-admission-controller --replicas=0
$k -n kyverno wait --for=delete pod -l app.kubernetes.io/component=admission-controller --timeout=120s >/dev/null 2>&1 || true
sleep 3
executer $k get validatingwebhookconfiguration kyverno-resource-validating-webhook-cfg
note "Webhook de ressources présent après la mise à 0 : $( [ "$CODE" -eq 0 ] && echo oui || echo 'non, Kyverno l’a retiré en s’arrêtant')."
pod_securise sealship rc11-zero-replique
note "Création d'un pod dans « sealship » avec Kyverno à 0 réplique : $( [ "$CODE" -eq 0 ] && echo 'acceptée, sans contrôle' || echo refusée)."
$k -n sealship delete pod rc11-zero-replique --wait=false >/dev/null 2>&1 || true

restaurer
executer $k -n kyverno rollout status deployment/kyverno-admission-controller --timeout=180s
constat "Kyverno est remis en service à la fin du test" "$(code_nul)"
preuve_fin
