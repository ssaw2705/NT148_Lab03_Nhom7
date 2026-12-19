#!/usr/bin/env bash
# Quick checks of every requirement. Needs the hosts-file entries (see README),
# or uses curl --resolve to 127.0.0.1 so it works without them.
set -uo pipefail
source "$(dirname "$0")/versions.sh"

PY=$(command -v python3 || command -v python)
c() { curl -sk --max-time 10 --resolve "$1:443:127.0.0.1" "https://$1$2"; }

echo "===== [1] Helm releases / monitoring pods"
helm list -A
kubectl -n monitoring get pods

echo; echo "===== [2] Certificates, Ingress (class cilium) and HTTPS"
kubectl get clusterissuer
kubectl get certificate -A
kubectl get ingress -A
for h in grafana.lab3.local prometheus.lab3.local alertmanager.lab3.local shop.lab3.local; do
  code=$(curl -sk -o /dev/null -w '%{http_code}' --max-time 10 --resolve "$h:443:127.0.0.1" "https://$h/")
  issuer=$(echo | openssl s_client -connect 127.0.0.1:443 -servername "$h" 2>/dev/null | openssl x509 -noout -issuer 2>/dev/null)
  echo "https://$h -> HTTP $code | $issuer"
done

echo; echo "===== [3] Prometheus targets of demo-app"
c prometheus.lab3.local '/api/v1/targets?state=active' | "$PY" -c '
import json,sys
for t in json.load(sys.stdin)["data"]["activeTargets"]:
    l=t["labels"]
    if l.get("namespace")=="demo-app":
        print("%-16s %-40s %s" % (l.get("job"), l.get("pod"), t["health"].upper()))'

echo; echo "===== [4] Lab3 alert rules and their state"
c prometheus.lab3.local '/api/v1/rules?type=alert' | "$PY" -c '
import json,sys
for g in json.load(sys.stdin)["data"]["groups"]:
    for r in g["rules"]:
        if r["name"].startswith("Lab3"):
            print("%-30s %-9s severity=%s" % (r["name"], r["state"], r["labels"].get("severity")))'
echo "-- Alerts currently in Alertmanager:"
c alertmanager.lab3.local '/api/v2/alerts' | "$PY" -c '
import json,sys
for a in json.load(sys.stdin):
    print(a["labels"]["alertname"], a["status"]["state"], a["labels"].get("severity"))'

echo; echo "===== [5] Dashboards ConfigMaps"
kubectl -n monitoring get configmap -l grafana_dashboard=1
