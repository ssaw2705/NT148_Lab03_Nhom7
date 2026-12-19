"""api-gateway: public entry point, proxies to product-service and order-service."""
import os

import requests
from flask import Flask, Response, jsonify, request

from common.observability import init_observability

SERVICE = "api-gateway"
PRODUCT_URL = os.getenv("PRODUCT_SERVICE_URL", "http://product-service:8080")
ORDER_URL = os.getenv("ORDER_SERVICE_URL", "http://order-service:8080")

app = Flask(__name__)
init_observability(app, SERVICE, os.getenv("APP_VERSION", "1.0.0"))


def _proxy(method, url, **kwargs):
    try:
        upstream = requests.request(method, url, timeout=3, **kwargs)
    except requests.RequestException as exc:
        return jsonify(error="upstream unavailable", detail=str(exc)), 502
    return Response(upstream.content, status=upstream.status_code,
                    content_type=upstream.headers.get("Content-Type", "application/json"))


@app.route("/")
def index():
    return jsonify(
        service=SERVICE,
        endpoints=["GET /api/products", "GET /api/products/<id>", "GET /api/orders", "POST /api/orders"],
    )


@app.route("/api/products")
def products():
    return _proxy("GET", f"{PRODUCT_URL}/products")


@app.route("/api/products/<int:product_id>")
def product(product_id):
    return _proxy("GET", f"{PRODUCT_URL}/products/{product_id}")


@app.route("/api/orders", methods=["GET"])
def list_orders():
    return _proxy("GET", f"{ORDER_URL}/orders")


@app.route("/api/orders", methods=["POST"])
def create_order():
    return _proxy("POST", f"{ORDER_URL}/orders", json=request.get_json(silent=True) or {})


if __name__ == "__main__":
    app.run(host="0.0.0.0", port=int(os.getenv("PORT", "8080")))
