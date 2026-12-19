#!/usr/bin/env bash
# Pinned versions used by every script
export CLUSTER_NAME=lab3
export CILIUM_VERSION=1.16.5
export CERT_MANAGER_VERSION=v1.16.2
export KPS_VERSION=65.1.1          # prometheus-community/kube-prometheus-stack
export KPS_RELEASE=kps
export APP_VERSION=1.0.0
export HOSTS="grafana.lab3.local prometheus.lab3.local alertmanager.lab3.local shop.lab3.local"

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
export ROOT_DIR
