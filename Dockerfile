# Image de base désignée par son digest (ENF-04) : le tag sert seulement à la lecture.
# Pour la mettre à jour, changer le tag et le digest ensemble (voir docs/exploitation.md).
FROM python:3.13.18-slim@sha256:8ecf205d1da0963036b80808e1d91b2a92c6eb305ecf9e663b5b4934e33d0f1f AS build
WORKDIR /build
COPY requirements.txt .
# --require-hashes : pip refuse tout paquet dont l'empreinte diffère du verrou (ENF-03).
RUN python -m venv /venv \
    && /venv/bin/pip install --no-cache-dir --require-hashes -r requirements.txt

FROM python:3.13.18-slim@sha256:8ecf205d1da0963036b80808e1d91b2a92c6eb305ecf9e663b5b4934e33d0f1f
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
