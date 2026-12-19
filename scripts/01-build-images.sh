#!/usr/bin/env bash
# Build the 3 service images and load them into the kind nodes.
set -euo pipefail
source "$(dirname "$0")/versions.sh"

for svc in api-gateway product-service order-service; do
  echo ">> Building lab3/$svc:$APP_VERSION"
  docker build --build-arg SERVICE="$svc" -t "lab3/$svc:$APP_VERSION" "$ROOT_DIR/app"
  kind load docker-image "lab3/$svc:$APP_VERSION" --name "$CLUSTER_NAME"
done
