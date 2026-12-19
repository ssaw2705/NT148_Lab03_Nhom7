"""order-service: creates/list orders, validates products against product-service."""
import itertools
import os
import random
import threading
import time

import requests
from flask import Flask, jsonify, request

from common.observability import init_observability

SERVICE = "order-service"
PRODUCT_URL = os.getenv("PRODUCT_SERVICE_URL", "http://product-service:8080")

app = Flask(__name__)
init_observability(app, SERVICE, os.getenv("APP_VERSION", "1.0.0"))

_orders = []
_ids = itertools.count(1)
_lock = threading.Lock()


@app.route("/orders", methods=["GET"])
def list_orders():
    time.sleep(random.uniform(0.005, 0.03))
    with _lock:
        return jsonify(_orders[-50:])


@app.route("/orders", methods=["POST"])
def create_order():
    body = request.get_json(silent=True) or {}
    product_id = body.get("product_id")
    quantity = int(body.get("quantity", 1))
    if product_id is None or quantity <= 0:
        return jsonify(error="product_id and positive quantity are required"), 400

    try:
        resp = requests.get(f"{PRODUCT_URL}/products/{product_id}", timeout=2)
    except requests.RequestException as exc:
        return jsonify(error="product-service unavailable", detail=str(exc)), 503
    if resp.status_code == 404:
        return jsonify(error="unknown product", product_id=product_id), 404
    if resp.status_code != 200:
        return jsonify(error="product-service error", upstream_status=resp.status_code), 502

    product = resp.json()
    with _lock:
        order = {
            "id": next(_ids),
            "product_id": product["id"],
            "product_name": product["name"],
            "quantity": quantity,
            "total": round(product["price"] * quantity, 2),
        }
        _orders.append(order)
        del _orders[:-1000]
    return jsonify(order), 201


if __name__ == "__main__":
    app.run(host="0.0.0.0", port=int(os.getenv("PORT", "8080")))
