#!/usr/bin/env bash
# Delete the whole kind cluster
set -euo pipefail
source "$(dirname "$0")/versions.sh"
kind delete cluster --name "$CLUSTER_NAME"
