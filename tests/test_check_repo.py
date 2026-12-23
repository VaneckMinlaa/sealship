from pathlib import Path

from ci import check_repo

RACINE = Path(__file__).parent.parent
DIGEST = "@sha256:" + "a" * 64


def projet_minimal(tmp_path):
    (tmp_path / "Dockerfile").write_text(
        f"FROM python:3.13-slim{DIGEST} AS build\nFROM python:3.13-slim{DIGEST}\nUSER 10001\n",
        encoding="utf-8",
    )
    (tmp_path / "ci").mkdir()
    (tmp_path / "ci" / "install-tools.sh").write_text(
        "SYFT_VERSION=1.0.0\nSYFT_SHA256=" + "b" * 64 + "\n", encoding="utf-8"
    )
    (tmp_path / "requirements.txt").write_text(
        "# commentaire\nfastapi==1.0 \\\n    --hash=sha256:" + "c" * 64 + "\n    # via -r requirements.in\n",
        encoding="utf-8",
    )
    workflows = tmp_path / ".github" / "workflows"
    workflows.mkdir(parents=True)
    (workflows / "ci.yml").write_text(
        "jobs:\n  t:\n    container:\n      image: python:3.13-slim" + DIGEST + "\n"
        "    steps:\n      - uses: actions/checkout@" + "d" * 40 + " # v7\n",
        encoding="utf-8",
    )
    return tmp_path


def test_depot_reel_conforme():
    assert check_repo.controler(RACINE) == []


def test_projet_minimal_conforme(tmp_path):
    assert check_repo.controler(projet_minimal(tmp_path)) == []


def test_image_de_base_sans_digest(tmp_path):
    racine = projet_minimal(tmp_path)
    (racine / "Dockerfile").write_text("FROM python:3.13-slim\nUSER 10001\n", encoding="utf-8")
    assert any("ENF-04" in e for e in check_repo.controler(racine))


def test_utilisateur_root_refuse(tmp_path):
    racine = projet_minimal(tmp_path)
    for user in ("root", "0", None):
        texte = f"FROM python{DIGEST}\n" + (f"USER {user}\n" if user else "")
        (racine / "Dockerfile").write_text(texte, encoding="utf-8")
        assert any("ENF-05" in e for e in check_repo.controler(racine)), user


def test_action_non_epinglee(tmp_path):
    racine = projet_minimal(tmp_path)
    (racine / ".github" / "workflows" / "ci.yml").write_text(
        "steps:\n  - uses: aquasecurity/trivy-action@v0.35.0\n", encoding="utf-8"
    )
    assert any("ENF-02" in e for e in check_repo.controler(racine))


def test_conteneur_sans_digest(tmp_path):
    racine = projet_minimal(tmp_path)
    (racine / ".github" / "workflows" / "ci.yml").write_text(
        "jobs:\n  t:\n    container:\n      image: python:3.13-slim\n", encoding="utf-8"
    )
    assert any("ENF-04" in e for e in check_repo.controler(racine))


def test_dependance_sans_hash(tmp_path):
    racine = projet_minimal(tmp_path)
    (racine / "requirements.txt").write_text("fastapi==1.0\nuvicorn>=0.1\n", encoding="utf-8")
    ecarts = check_repo.controler(racine)
    assert sum("ENF-03" in e for e in ecarts) == 3


def test_outil_sans_sha(tmp_path):
    racine = projet_minimal(tmp_path)
    (racine / "ci" / "install-tools.sh").write_text("SYFT_VERSION=latest\n", encoding="utf-8")
    assert sum("ENF-02" in e for e in check_repo.controler(racine)) == 2


def test_secrets_detectes(tmp_path):
    racine = projet_minimal(tmp_path)
    cle = "-----BEGIN " + "EC PRIVATE KEY-----\nabc\n"
    (racine / "config.txt").write_text(cle + "token = gh" + "p_" + "A" * 36 + "\n", encoding="utf-8")
    (racine / "cosign.key").write_text("x", encoding="utf-8")
    ecarts = check_repo.controler(racine)
    assert sum("ENF-01" in e for e in ecarts) == 3


def test_image_python_incoherente(tmp_path):
    racine = projet_minimal(tmp_path)
    autre = "@sha256:" + "e" * 64
    (racine / "Dockerfile").write_text(f"FROM python:3.13-slim{autre}\nUSER 10001\n", encoding="utf-8")
    assert any("images Python différentes" in e for e in check_repo.controler(racine))
