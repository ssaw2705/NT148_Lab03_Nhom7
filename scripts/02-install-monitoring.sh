#!/usr/bin/env bash
# 1) cert-manager + self-signed ClusterIssuer
# 2) Secrets (Grafana admin, Slack webhook, SMTP password) from .env
# 3) kube-prometheus-stack (pinned version) with monitoring/helm/values.yaml
set -euo pipefail
source "$(dirname "$0")/versions.sh"

# ---------------------------------------------------------------- read .env (KEY=VALUE, values may contain spaces)
ENV_FILE="$ROOT_DIR/.env"
if [[ ! -f "$ENV_FILE" ]]; then
  echo "!! $ENV_FILE not found. Copy .env.example to .env and fill it in." >&2
  exit 1
fi
while IFS='=' read -r key value; do
  [[ -z "$key" || "$key" =~ ^[[:space:]]*# ]] && continue
  value="${value%$'\r'}"
  export "$key=$value"
done < "$ENV_FILE"
: "${GRAFANA_ADMIN_USER:?}" "${GRAFANA_ADMIN_PASSWORD:?}" "${SLACK_WEBHOOK_URL:?}" "${SMTP_PASSWORD:?}"

# ---------------------------------------------------------------- cert-manager
echo ">> Installing cert-manager $CERT_MANAGER_VERSION"
helm repo add jetstack https://charts.jetstack.io >/dev/null 2>&1 || true
helm repo add prometheus-community https://prometheus-community.github.io/helm-charts >/dev/null 2>&1 || true
helm repo update jetstack prometheus-community
helm upgrade --install cert-manager jetstack/cert-manager \
  --version "$CERT_MANAGER_VERSION" \
  --namespace cert-manager --create-namespace \
  --set crds.enabled=true \
  --wait --timeout 10m

echo ">> Creating self-signed ClusterIssuer"
for i in $(seq 1 20); do   # webhook may need a few seconds after install
  kubectl apply -f "$ROOT_DIR/monitoring/cert-manager/cluster-issuer.yaml" && break
  sleep 5
done
kubectl wait --for=condition=Ready clusterissuer/selfsigned-cluster-issuer --timeout=2m

# ---------------------------------------------------------------- secrets (never stored in git / values.yaml)
kubectl create namespace monitoring --dry-run=client -o yaml | kubectl apply -f -

kubectl -n monitoring create secret generic grafana-admin \
  --from-literal=admin-user="$GRAFANA_ADMIN_USER" \
  --from-literal=admin-password="$GRAFANA_ADMIN_PASSWORD" \
  --dry-run=client -o yaml | kubectl apply -f -

kubectl -n monitoring create secret generic alertmanager-notify \
  --from-literal=slack-webhook-url="$SLACK_WEBHOOK_URL" \
  --from-literal=smtp-password="$SMTP_PASSWORD" \
  --dry-run=client -o yaml | kubectl apply -f -

# ---------------------------------------------------------------- kube-prometheus-stack
echo ">> Installing kube-prometheus-stack $KPS_VERSION (release $KPS_RELEASE)"
helm upgrade --install "$KPS_RELEASE" prometheus-community/kube-prometheus-stack \
  --version "$KPS_VERSION" \
  --namespace monitoring \
  -f "$ROOT_DIR/monitoring/helm/values.yaml" \
  --wait --timeout 15m

kubectl -n monitoring get pods
kubectl -n monitoring get ingress
kubectl -n monitoring get certificate
