#!/usr/bin/env bash
# Everything from zero: cluster -> images -> monitoring -> app -> verify
set -euo pipefail
DIR="$(dirname "$0")"
"$DIR/00-create-cluster.sh"
"$DIR/01-build-images.sh"
"$DIR/02-install-monitoring.sh"
"$DIR/03-deploy-app.sh"
echo ">> Waiting 60s for the first scrapes..."
sleep 60
"$DIR/04-verify.sh"
