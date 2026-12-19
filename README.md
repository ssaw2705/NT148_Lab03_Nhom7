# Lab 3 – Giám sát ứng dụng microservices trên Kubernetes với Prometheus, Grafana, Alertmanager

Môn NT548 – Công nghệ DevOps và Ứng dụng.

Hệ thống gồm:

| Thành phần | Công cụ / phiên bản |
|---|---|
| Cluster | kind (1 control-plane + 2 worker), **Cilium 1.16.5** làm CNI + kube-proxy replacement + Ingress Controller (`ingressClassName: cilium`) |
| Giám sát | Helm chart **`prometheus-community/kube-prometheus-stack` 65.1.1** (Prometheus Operator, Prometheus, Alertmanager, Grafana, node-exporter, kube-state-metrics), namespace `monitoring`, release `kps` |
| TLS | **cert-manager v1.16.2**, `ClusterIssuer` self-signed `selfsigned-cluster-issuer` |
| Ứng dụng | "Lab3 Shop": 3 service Python/Flask (`api-gateway`, `product-service`, `order-service`) + `loadgen`, namespace `demo-app`. Cả 3 service đều expose `/metrics` |

```
                 https://shop.lab3.local          https://grafana|prometheus|alertmanager.lab3.local
                           │                                         │
                 ┌─────────▼─────────────────────────────────────────▼──────────┐
                 │        Cilium Ingress (NodePort 30080/30443 → host 80/443)  │
                 └─────────┬─────────────────────────────────────────┬──────────┘
  ns demo-app              │                     ns monitoring       │
  loadgen ──► api-gateway ─┼─► product-service   Grafana ◄── Prometheus ──► Alertmanager ──► Slack + Email
                    └──────┴─► order-service ──►┘     ▲ (ConfigMap     ▲  │ ServiceMonitor / PrometheusRule (release=kps)
                                                      │  dashboards)   └──┘ node-exporter, kube-state-metrics
```

## 1. Cấu trúc thư mục

```
app/                         Mã nguồn 3 service + Dockerfile dùng chung
  common/observability.py    Metrics HTTP (Counter, Histogram) + fault injection (chaos)
k8s/cluster/kind-config.yaml Cluster kind không CNI mặc định, không kube-proxy
k8s/cilium/values.yaml       Values Helm của Cilium (bật Ingress Controller)
k8s/app/                     Deployment/Service (port tên "http") của ứng dụng, Ingress shop, loadgen
k8s/monitoring/              ServiceMonitor + PrometheusRule (label release: kps)
monitoring/helm/values.yaml  Values của kube-prometheus-stack (KHÔNG chứa token/mật khẩu)
monitoring/cert-manager/     ClusterIssuer self-signed
monitoring/dashboards/       2 dashboard JSON + kustomization tạo ConfigMap
scripts/                     Script cài đặt / kiểm tra / gây lỗi
.env.example                 Mẫu biến bí mật (copy thành .env, không commit)
```

## 2. Cài đặt môi trường

Yêu cầu: máy có ≥ 4 CPU, ≥ 8 GB RAM trống cho Docker.

| Công cụ | Windows (PowerShell) | Linux / macOS |
|---|---|---|
| Docker | Docker Desktop (bật WSL2) | Docker Engine |
| kind ≥ 0.24 | `winget install Kubernetes.kind` | `go install sigs.k8s.io/kind@latest` hoặc tải binary |
| kubectl ≥ 1.30 | đi kèm Docker Desktop / `winget install Kubernetes.kubectl` | gói của distro |
| Helm ≥ 3.14 | `winget install Helm.Helm` | `curl https://raw.githubusercontent.com/helm/helm/main/scripts/get-helm-3 \| bash` |
| Bash, curl, openssl, python3 | Git Bash (đi kèm Git for Windows) | có sẵn |

Trên Windows, chạy các script bằng **Git Bash**.

Thêm hostname vào file hosts (`C:\Windows\System32\drivers\etc\hosts` mở bằng quyền Administrator, hoặc `/etc/hosts`):

```
127.0.0.1  grafana.lab3.local prometheus.lab3.local alertmanager.lab3.local shop.lab3.local
```

### Chuẩn bị Slack và Email

1. **Slack**: tạo App → *Incoming Webhooks* → *Add New Webhook to Workspace*, chọn kênh (ví dụ `#lab3-alerts`), lấy URL webhook.
2. **Email (Gmail)**: bật xác minh 2 bước → tạo *App Password* (16 ký tự).
3. Sửa các giá trị **không bí mật** trong [monitoring/helm/values.yaml](monitoring/helm/values.yaml), ở các dòng có ghi chú `<-- change`: `smtp_from`, `smtp_auth_username`, `to`, `channel`.
4. Tạo file bí mật:

```bash
cp .env.example .env     # rồi điền GRAFANA_ADMIN_PASSWORD, SLACK_WEBHOOK_URL, SMTP_PASSWORD
```

`.env` nằm trong `.gitignore`. Script chỉ dùng file này để tạo các Kubernetes Secret:

| Secret (ns `monitoring`) | Key | Dùng bởi |
|---|---|---|
| `grafana-admin` | `admin-user`, `admin-password` | `grafana.admin.existingSecret` |
| `alertmanager-notify` | `slack-webhook-url`, `smtp-password` | `alertmanagerSpec.secrets`, mount vào `/etc/alertmanager/secrets/alertmanager-notify/`, đọc bằng `api_url_file` và `smtp_auth_password_file` |

## 3. Chạy

Chạy một lệnh cho toàn bộ quá trình (khoảng 10–15 phút):

```bash
./scripts/deploy-all.sh
```

Hoặc chạy từng bước:

```bash
./scripts/00-create-cluster.sh      # kind + Cilium (CNI, kube-proxy replacement, Ingress)
./scripts/01-build-images.sh        # build 3 image, nạp vào kind
./scripts/02-install-monitoring.sh  # cert-manager + ClusterIssuer + Secrets + kube-prometheus-stack 65.1.1
./scripts/03-deploy-app.sh          # app + ServiceMonitor + PrometheusRule + dashboards
./scripts/04-verify.sh              # kiểm tra tất cả yêu cầu
```

Các lệnh Helm chính (đã có sẵn trong script):

```bash
helm upgrade --install kps prometheus-community/kube-prometheus-stack \
  --version 65.1.1 -n monitoring -f monitoring/helm/values.yaml
```

Xoá toàn bộ: `./scripts/99-cleanup.sh`.

## 4. Kiểm tra kết quả theo từng yêu cầu

Trình duyệt sẽ cảnh báo vì chứng chỉ là self-signed. Bấm *Advanced → Proceed* để vào.

### Yêu cầu 1: kube-prometheus-stack

```bash
helm list -n monitoring                      # kps  kube-prometheus-stack-65.1.1
kubectl -n monitoring get pods               # operator, prometheus, alertmanager, grafana, node-exporter (mỗi node 1 pod), kube-state-metrics
```

### Yêu cầu 2: cert-manager, ClusterIssuer, Ingress TLS qua Cilium

```bash
kubectl get clusterissuer                    # selfsigned-cluster-issuer  READY=True
kubectl get certificate -A                   # grafana-tls, prometheus-tls, alertmanager-tls, shop-tls  READY=True
kubectl get ingress -A                       # CLASS = cilium, mỗi UI một hostname
curl -kI https://grafana.lab3.local
```

| UI | URL |
|---|---|
| Grafana | https://grafana.lab3.local (user/pass trong `.env`) |
| Prometheus | https://prometheus.lab3.local |
| Alertmanager | https://alertmanager.lab3.local |
| Shop API | https://shop.lab3.local/api/products |

### Yêu cầu 3: ServiceMonitor, target UP

- Mở Prometheus → *Status → Targets* → `serviceMonitor/demo-app/lab3-shop/0`: 6 endpoint (3 service × 2 replica) đều **UP**.
- Truy vấn mẫu: `sum by (job, status_code) (rate(http_requests_total{namespace="demo-app"}[2m]))`.

Những điểm làm cho ServiceMonitor được Prometheus chọn: label `release: kps`; selector `app.kubernetes.io/part-of: lab3-shop`; endpoint dùng port có tên `http`.

### Yêu cầu 4: PrometheusRule và Alertmanager (Slack + Email)

PrometheusRule `demo-app/lab3-alert-rules` (label `release: kps`) có 7 rule, rule nào cũng có `expr`, `for`, `labels.severity`, `annotations.summary/description`:

| Rule | Ý nghĩa | Severity |
|---|---|---|
| `Lab3AppTargetDown` | `up == 0` của target ứng dụng | critical |
| `Lab3AppNoReplicasAvailable` | Deployment ứng dụng còn 0 replica sẵn sàng | critical |
| `Lab3AppHighErrorRate` | Tỉ lệ 5xx > 5% | warning |
| `Lab3AppHighLatencyP95` | Độ trễ p95 > 500ms | warning |
| `Lab3NodeCPUHigh` | CPU node > 80% | warning |
| `Lab3NodeMemoryHigh` | RAM node > 90% | warning |
| `Lab3PodRestartingTooOften` | Pod restart > 3 lần/10 phút | warning |

Gây lỗi để alert chuyển sang Firing:

```bash
./scripts/chaos.sh errors    # product-service trả 500 cho 60% request → Lab3AppHighErrorRate (sau ~1–2 phút)
./scripts/chaos.sh down      # scale order-service về 0           → Lab3AppNoReplicasAvailable
./scripts/chaos.sh latency   # thêm 800ms mỗi request             → Lab3AppHighLatencyP95
./scripts/chaos.sh cpu       # đốt CPU                            → Lab3NodeCPUHigh (sau ~5 phút)
./scripts/chaos.sh restore   # khôi phục → nhận thông báo RESOLVED
```

Quan sát lần lượt ở: Prometheus *Alerts* (Pending → **Firing**) → Alertmanager UI → kênh Slack → hộp thư email.

Kiểm tra secret không nằm trong values.yaml:

```bash
grep -nE "hooks.slack.com|password:" monitoring/helm/values.yaml   # không ra kết quả
kubectl -n monitoring get secret alertmanager-notify grafana-admin
```

### Yêu cầu 5: Dashboard Grafana (ConfigMap)

```bash
kubectl -n monitoring get cm -l grafana_dashboard=1
```

Trong Grafana → *Dashboards → thư mục **Lab3***:

- **Lab3 - Kubernetes Namespaces Overview** (`k8s-namespaces-overview.json`): biến `namespace` (chọn được nhiều), số pod Running/Pending/Failed, CPU và RAM theo namespace, % so với request/limit, số pod và trạng thái pod (phase) theo namespace, restart, pod chưa ready.
- **Lab3 - Demo Shop Application** (`demo-app.json`): biến `service`, request rate, error rate 5xx, latency p50/p95/p99, request theo status code/endpoint, số replica desired/available, CPU/RAM theo pod, số request đang xử lý, trạng thái chaos.

Hai dashboard này tự viết, không dùng dashboard có sẵn của chart (đã đặt `grafana.defaultDashboardsEnabled: false`).

## 5. Ứng dụng mẫu

| Service | Endpoint |
|---|---|
| api-gateway | `GET /api/products`, `GET /api/products/<id>`, `GET/POST /api/orders` |
| product-service | `GET /products`, `GET /products/<id>` |
| order-service | `GET /orders`, `POST /orders` (gọi product-service để kiểm tra sản phẩm) |

Service nào cũng có thêm `/metrics`, `/healthz`, `/readyz` và `GET|POST /admin/chaos` (`{"error_rate":0.5,"latency_ms":300}`). Biến môi trường `ERROR_RATE` và `LATENCY_MS` cũng bật được chaos.

Metrics:

| Metric | Loại | Label |
|---|---|---|
| `http_requests_total` | counter | `method`, `endpoint`, `status_code` |
| `http_request_duration_seconds` | histogram | `method`, `endpoint` |
| `http_requests_in_progress` | gauge | |
| `app_info`, `app_chaos_error_rate`, `app_chaos_latency_seconds` | gauge | |

Chạy thử cục bộ không cần Kubernetes:

```bash
cd app && pip install -r requirements.txt
PYTHONPATH=. PORT=8081 python product-service/app.py
```

## 6. Xử lý sự cố

| Hiện tượng | Cách xử lý |
|---|---|
| Không mở được `https://*.lab3.local` | Kiểm tra file hosts. Chạy `kubectl -n kube-system get svc cilium-ingress` (phải là NodePort 30080/30443). Kiểm tra port 80/443 trên host chưa bị chiếm |
| Certificate chưa READY | `kubectl describe certificate -A`, `kubectl -n cert-manager logs deploy/cert-manager` |
| Target không xuất hiện | `kubectl get servicemonitor -A --show-labels` phải có `release=kps`. Service phải có port tên `http` |
| Không nhận Slack/Email | `kubectl -n monitoring logs alertmanager-kps-alertmanager-0 -c alertmanager`. Kiểm tra webhook, App Password và các trường `<-- change` |
| node-exporter lỗi mount trên Docker Desktop | Đã tắt `hostRootFsMount` trong values |
| Không tìm thấy chart 65.1.1 | `helm search repo prometheus-community/kube-prometheus-stack --versions` rồi sửa `KPS_VERSION` trong `scripts/versions.sh` và ghi chú trong values.yaml |
