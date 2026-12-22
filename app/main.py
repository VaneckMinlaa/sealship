"""Petite API de démonstration : c'est la chaîne de livraison qui compte ici."""

import os

from fastapi import FastAPI

app = FastAPI(title="sealship-demo")


@app.get("/health")
def health() -> dict[str, str]:
    return {"status": "ok"}


@app.get("/version")
def version() -> dict[str, str]:
    """Renvoie le commit dont est issue l'image, pour relier le code au déploiement."""
    return {"commit": os.getenv("APP_COMMIT", "dev")}
