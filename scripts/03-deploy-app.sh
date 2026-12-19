#!/usr/bin/env bash
# Deploy the shop (3 services + loadgen), ServiceMonitor, PrometheusRule and dashboards.
set -euo pipefail
source "$(dirname "$0")/versions.sh"

echo ">> Deploying demo application"
kubectl apply -f "$ROOT_DIR/k8s/app/"
for d in product-service order-service api-gateway loadgen; do
  kubectl -n demo-app rollout status deploy/"$d" --timeout=5m
done

echo ">> ServiceMonitor + PrometheusRule"
kubectl apply -f "$ROOT_DIR/k8s/monitoring/"

echo ">> Grafana dashboards (ConfigMaps)"
kubectl apply -k "$ROOT_DIR/monitoring/dashboards"

kubectl -n demo-app get deploy,svc,ingress,servicemonitor,prometheusrule
kubectl -n monitoring get configmap -l grafana_dashboard=1
