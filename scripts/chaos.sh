#!/usr/bin/env bash
# Fault injection to make the Lab3 alerts fire.
#   ./scripts/chaos.sh errors   -> product-service returns 500 for 60% of requests  => Lab3AppHighErrorRate
#   ./scripts/chaos.sh latency  -> product-service +800ms per request               => Lab3AppHighLatencyP95
#   ./scripts/chaos.sh down     -> scale order-service to 0                         => Lab3AppNoReplicasAvailable
#   ./scripts/chaos.sh cpu      -> burn CPU on the nodes for 10 minutes             => Lab3NodeCPUHigh
#   ./scripts/chaos.sh restore  -> undo everything
set -euo pipefail
NS=demo-app

case "${1:-}" in
  errors)
    kubectl -n $NS set env deploy/product-service ERROR_RATE=0.6 ;;
  latency)
    kubectl -n $NS set env deploy/product-service LATENCY_MS=800 ;;
  down)
    kubectl -n $NS scale deploy/order-service --replicas=0 ;;
  cpu)
    kubectl -n $NS create deployment cpu-burner --image=busybox:1.36 --replicas=3 \
      -- sh -c 'for i in 1 2 3 4; do (while :; do :; done) & done; sleep 600' \
      --dry-run=client -o yaml | kubectl apply -f - ;;
  restore)
    kubectl -n $NS set env deploy/product-service ERROR_RATE=0 LATENCY_MS=0
    kubectl -n $NS scale deploy/order-service --replicas=2
    kubectl -n $NS delete deploy/cpu-burner --ignore-not-found ;;
  *)
    echo "usage: $0 {errors|latency|down|cpu|restore}"; exit 1 ;;
esac
echo ">> done. Watch: https://prometheus.lab3.local/alerts  and  https://alertmanager.lab3.local"
