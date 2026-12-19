# One Dockerfile for all 3 services. Build from the app/ folder:
#   docker build --build-arg SERVICE=api-gateway     -t lab3/api-gateway:1.0.0 app
#   docker build --build-arg SERVICE=product-service -t lab3/product-service:1.0.0 app
#   docker build --build-arg SERVICE=order-service   -t lab3/order-service:1.0.0 app
FROM python:3.12-slim

ARG SERVICE
ENV PYTHONDONTWRITEBYTECODE=1 \
    PYTHONUNBUFFERED=1 \
    PORT=8080

WORKDIR /app
COPY requirements.txt .
RUN pip install --no-cache-dir -r requirements.txt

COPY common/ ./common/
COPY ${SERVICE}/app.py ./app.py

RUN useradd --uid 10001 --no-create-home appuser
USER 10001
EXPOSE 8080

# 1 worker (prometheus_client keeps metrics in process memory), many threads
CMD ["sh", "-c", "exec gunicorn --bind 0.0.0.0:${PORT} --workers 1 --threads 8 --access-logfile - app:app"]
