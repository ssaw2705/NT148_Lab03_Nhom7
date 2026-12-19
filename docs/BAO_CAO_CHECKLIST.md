# Checklist minh chứng cho báo cáo Word (phần B – Báo cáo chi tiết)

Sau khi `./scripts/deploy-all.sh` chạy xong, chụp màn hình theo danh sách dưới đây và dán vào mục tương ứng của báo cáo.

## Câu 1 – kube-prometheus-stack (Helm)
- [ ] 1.1 Nội dung `monitoring/helm/values.yaml`: phần header ghi rõ chart version **65.1.1**, và dòng `existingSecret` / `*_file` cho thấy file không chứa mật khẩu
- [ ] 1.2 Output `helm list -n monitoring` (cột CHART = `kube-prometheus-stack-65.1.1`)
- [ ] 1.3 Output `kubectl -n monitoring get pods -o wide`: có operator, prometheus, alertmanager, grafana, node-exporter (mỗi node 1 pod), kube-state-metrics

## Câu 2 – cert-manager + Cilium Ingress TLS
- [ ] 2.1 `kubectl -n kube-system get pods -l k8s-app=cilium` và `kubectl get ingressclass` (có `cilium`)
- [ ] 2.2 `kubectl get clusterissuer` (READY=True) và nội dung file `cluster-issuer.yaml`
- [ ] 2.3 `kubectl get ingress -A` (CLASS=cilium, 3 hostname riêng) và `kubectl get certificate -A` (READY=True)
- [ ] 2.4 Trình duyệt mở được 3 URL https: Grafana, Prometheus, Alertmanager (có ổ khoá; xem chi tiết certificate, issuer là self-signed)

## Câu 3 – ServiceMonitor
- [ ] 3.1 Nội dung `servicemonitor.yaml` (label `release: kps`, `port: http`) và Service có port tên `http`
- [ ] 3.2 Prometheus → Status → Targets: `serviceMonitor/demo-app/lab3-shop/0` có 6/6 **UP**
- [ ] 3.3 Truy vấn `http_requests_total{namespace="demo-app"}` trong Prometheus có dữ liệu

## Câu 4 – Alert rules + Slack/Email
- [ ] 4.1 Nội dung `prometheusrule.yaml`; Prometheus → Alerts hiện 7 rule `Lab3*`
- [ ] 4.2 `kubectl -n monitoring get secret alertmanager-notify` và cho thấy values.yaml chỉ tham chiếu file `/etc/alertmanager/secrets/...`
- [ ] 4.3 Chạy `./scripts/chaos.sh errors`: chụp alert ở trạng thái **Pending**, sau đó **Firing**
- [ ] 4.4 Alertmanager UI hiện alert đang firing
- [ ] 4.5 Tin nhắn trên kênh Slack (FIRING)
- [ ] 4.6 Email nhận được (FIRING)
- [ ] 4.7 (thêm) `./scripts/chaos.sh down` cho `Lab3AppNoReplicasAvailable`; `./scripts/chaos.sh restore` cho thông báo **RESOLVED** trên Slack/Email

## Câu 5 – Dashboard Grafana
- [ ] 5.1 `kubectl -n monitoring get cm -l grafana_dashboard=1` và kustomization.yaml
- [ ] 5.2 Grafana → thư mục Lab3 có 2 dashboard
- [ ] 5.3 Dashboard "Kubernetes Namespaces Overview": để namespace=All, sau đó lọc riêng `demo-app` (2 ảnh)
- [ ] 5.4 Dashboard "Demo Shop Application" lúc bình thường, và lúc đang chạy chaos (error rate, latency tăng; replica = 0)

## Thông tin khác cần điền
- Link GitHub repository
- Phân chia công việc, tổng thời gian, khó khăn (ví dụ: kind trên Docker Desktop cần tắt `hostRootFsMount` của node-exporter; control-plane metrics của kind bind 127.0.0.1 nên phải tắt scrape)
