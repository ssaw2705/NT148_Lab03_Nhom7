#!/usr/bin/env bash
# Create a kind cluster (no default CNI, no kube-proxy) and install Cilium
# as CNI + kube-proxy replacement + Ingress Controller.
set -euo pipefail
source "$(dirname "$0")/versions.sh"

if kind get clusters | grep -qx "$CLUSTER_NAME"; then
  echo ">> kind cluster '$CLUSTER_NAME' already exists"
else
  echo ">> Creating kind cluster '$CLUSTER_NAME'"
  kind create cluster --config "$ROOT_DIR/k8s/cluster/kind-config.yaml"
fi
kubectl config use-context "kind-$CLUSTER_NAME"

echo ">> Installing Cilium $CILIUM_VERSION"
helm repo add cilium https://helm.cilium.io >/dev/null 2>&1 || true
helm repo update cilium
helm upgrade --install cilium cilium/cilium \
  --version "$CILIUM_VERSION" \
  --namespace kube-system \
  -f "$ROOT_DIR/k8s/cilium/values.yaml" \
  --wait --timeout 10m

kubectl -n kube-system rollout status ds/cilium --timeout=5m
kubectl -n kube-system rollout status deploy/cilium-operator --timeout=5m
kubectl wait --for=condition=Ready nodes --all --timeout=5m
kubectl get ingressclass
echo ">> Cluster ready"
