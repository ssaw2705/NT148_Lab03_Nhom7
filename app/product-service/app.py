"""product-service: product catalog (in-memory)."""
import os
import random
import time

from flask import Flask, jsonify

from common.observability import init_observability

SERVICE = "product-service"
app = Flask(__name__)
init_observability(app, SERVICE, os.getenv("APP_VERSION", "1.0.0"))

PRODUCTS = {
    1: {"id": 1, "name": "Mechanical Keyboard", "price": 79.0, "stock": 25},
    2: {"id": 2, "name": "Wireless Mouse", "price": 29.0, "stock": 60},
    3: {"id": 3, "name": "27-inch Monitor", "price": 219.0, "stock": 12},
    4: {"id": 4, "name": "USB-C Hub", "price": 39.0, "stock": 40},
    5: {"id": 5, "name": "Laptop Stand", "price": 25.0, "stock": 33},
}


def _simulate_work():
    time.sleep(random.uniform(0.005, 0.05))


@app.route("/products")
def list_products():
    _simulate_work()
    return jsonify(list(PRODUCTS.values()))


@app.route("/products/<int:product_id>")
def get_product(product_id):
    _simulate_work()
    product = PRODUCTS.get(product_id)
    if product is None:
        return jsonify(error="product not found", id=product_id), 404
    return jsonify(product)


if __name__ == "__main__":
    app.run(host="0.0.0.0", port=int(os.getenv("PORT", "8080")))
