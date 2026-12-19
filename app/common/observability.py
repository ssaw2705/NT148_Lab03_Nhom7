"""Shared Prometheus metrics + chaos (fault injection) helpers for all services.

Metrics exposed at /metrics:
  http_requests_total{method, endpoint, status_code}          - number of requests
  http_request_duration_seconds_bucket{method, endpoint, le}  - latency histogram
  http_requests_in_progress                                   - in-flight requests
  app_info{service, version}                                  - static info
  app_chaos_error_rate / app_chaos_latency_seconds            - current chaos settings
"""
import os
import random
import time

from flask import Response, g, jsonify, request
from prometheus_client import CONTENT_TYPE_LATEST, Counter, Gauge, Histogram, generate_latest

REQUESTS = Counter(
    "http_requests_total",
    "Total number of HTTP requests",
    ["method", "endpoint", "status_code"],
)
LATENCY = Histogram(
    "http_request_duration_seconds",
    "HTTP request latency in seconds",
    ["method", "endpoint"],
    buckets=(0.005, 0.01, 0.025, 0.05, 0.1, 0.25, 0.5, 1.0, 2.5, 5.0),
)
IN_PROGRESS = Gauge("http_requests_in_progress", "HTTP requests currently being served")
APP_INFO = Gauge("app_info", "Application information", ["service", "version"])
CHAOS_ERROR_RATE = Gauge("app_chaos_error_rate", "Configured fraction of requests that fail with HTTP 500")
CHAOS_LATENCY = Gauge("app_chaos_latency_seconds", "Configured extra latency added to each request")

# Endpoints that are not counted as business traffic
_SKIP = {"/metrics", "/healthz", "/readyz", "/admin/chaos"}

# Fault injection state; initial values come from env so `kubectl set env` works on every replica
CHAOS = {
    "error_rate": float(os.getenv("ERROR_RATE", "0")),
    "latency_ms": int(os.getenv("LATENCY_MS", "0")),
}


def _publish_chaos():
    CHAOS_ERROR_RATE.set(CHAOS["error_rate"])
    CHAOS_LATENCY.set(CHAOS["latency_ms"] / 1000.0)


def init_observability(app, service_name, version="1.0.0"):
    APP_INFO.labels(service=service_name, version=version).set(1)
    _publish_chaos()

    @app.before_request
    def _start_timer():
        g.track = request.path not in _SKIP
        if g.track:
            g.start = time.perf_counter()
            IN_PROGRESS.inc()

    @app.before_request
    def _inject_chaos():
        if not g.track:
            return None
        if CHAOS["latency_ms"] > 0:
            time.sleep(CHAOS["latency_ms"] / 1000.0)
        if CHAOS["error_rate"] > 0 and random.random() < CHAOS["error_rate"]:
            return jsonify(error="injected failure", service=service_name), 500
        return None

    @app.after_request
    def _record(response):
        if getattr(g, "track", False):
            endpoint = request.url_rule.rule if request.url_rule else "unmatched"
            REQUESTS.labels(request.method, endpoint, str(response.status_code)).inc()
            LATENCY.labels(request.method, endpoint).observe(time.perf_counter() - g.start)
            IN_PROGRESS.dec()
            g.track = False
        return response

    @app.route("/metrics")
    def metrics():
        return Response(generate_latest(), mimetype=CONTENT_TYPE_LATEST)

    @app.route("/healthz")
    def healthz():
        return jsonify(status="ok", service=service_name)

    @app.route("/readyz")
    def readyz():
        return jsonify(status="ready", service=service_name)

    @app.route("/admin/chaos", methods=["GET", "POST"])
    def chaos():
        if request.method == "POST":
            body = request.get_json(silent=True) or {}
            if "error_rate" in body:
                CHAOS["error_rate"] = max(0.0, min(1.0, float(body["error_rate"])))
            if "latency_ms" in body:
                CHAOS["latency_ms"] = max(0, int(body["latency_ms"]))
            _publish_chaos()
        return jsonify(service=service_name, **CHAOS)
