# Image de base désignée par son digest (ENF-04) : le tag sert seulement à la lecture.
# Pour la mettre à jour, changer le tag et le digest ensemble (voir docs/exploitation.md).
FROM python:3.13.18-slim@sha256:608ead88b4be5e5f73e861b3fc7cc07076c9565a907051140a252e4d7be36534 AS build
WORKDIR /build
COPY requirements.txt .
# --require-hashes : pip refuse tout paquet dont l'empreinte diffère du verrou (ENF-03).
RUN python -m venv /venv \
    && /venv/bin/pip install --no-cache-dir --require-hashes -r requirements.txt

FROM python:3.13.18-slim@sha256:608ead88b4be5e5f73e861b3fc7cc07076c9565a907051140a252e4d7be36534
ARG APP_COMMIT=dev
LABEL org.opencontainers.image.source="https://github.com/VaneckMinlaa/sealship" \
      org.opencontainers.image.description="API de démonstration de la chaîne de livraison sealship"
ENV APP_COMMIT=$APP_COMMIT PATH=/venv/bin:$PATH PYTHONUNBUFFERED=1 PYTHONDONTWRITEBYTECODE=1
RUN useradd --uid 10001 --no-create-home --shell /usr/sbin/nologin app
WORKDIR /srv
COPY --from=build /venv /venv
COPY app ./app
# Utilisateur non root, désigné par son UID pour que Kubernetes puisse le vérifier (ENF-05).
USER 10001
EXPOSE 8000
HEALTHCHECK --interval=30s --timeout=3s CMD ["python", "-c", "import urllib.request; urllib.request.urlopen('http://127.0.0.1:8000/health', timeout=2)"]
CMD ["uvicorn", "app.main:app", "--host", "0.0.0.0", "--port", "8000"]
