import base64
import json

from tools import find_component as fc

SBOM = {
    "bomFormat": "CycloneDX",
    "specVersion": "1.6",
    "components": [
        {"name": "fastapi", "version": "0.168.4", "type": "library", "purl": "pkg:pypi/fastapi@0.168.4"},
        {"name": "debian-base", "version": "13", "components": [
            {"name": "openssl", "version": "3.5.4", "type": "library"},
        ]},
        {"name": "PyYAML", "version": "6.0.3", "type": "library"},
    ],
}
STATEMENT = {"_type": "https://in-toto.io/Statement/v1", "predicateType": "https://cyclonedx.org/bom", "predicate": SBOM}


def b64(obj):
    return base64.b64encode(json.dumps(obj).encode()).decode()


def test_extrait_enveloppe_dsse():
    sortie = "Verification for ... --\n" + json.dumps({"payloadType": "application/vnd.in-toto+json", "payload": b64(STATEMENT)})
    assert fc.extraire_sbom(sortie) == SBOM


def test_extrait_bundle_cosign3():
    sortie = json.dumps({"mediaType": "application/vnd.dev.sigstore.bundle.v0.3+json",
                         "dsseEnvelope": {"payload": b64(STATEMENT)}})
    assert fc.extraire_sbom(sortie) == SBOM


def test_ignore_autre_type_de_predicat():
    autre = dict(STATEMENT, predicateType="https://slsa.dev/provenance/v1")
    assert fc.extraire_sbom(json.dumps({"payload": b64(autre)})) is None
    assert fc.extraire_sbom("pas du json") is None


def test_composants_imbriques():
    noms = {c.nom for c in fc.composants_cyclonedx(SBOM)}
    assert noms == {"fastapi", "debian-base", "openssl", "PyYAML"}


def test_recherche_normalisee_et_par_version():
    versions = [fc.Version("sha256:aaa", ["c1"], fc.composants_cyclonedx(SBOM)),
                fc.Version("sha256:bbb", ["c2"], [fc.Composant("fastapi", "0.160.0")])]
    assert [v.digest for v, _ in fc.rechercher(versions, "FastAPI")] == ["sha256:aaa", "sha256:bbb"]
    assert [v.digest for v, _ in fc.rechercher(versions, "fastapi", "0.160.0")] == ["sha256:bbb"]
    assert [v.digest for v, _ in fc.rechercher(versions, "pyyaml")] == ["sha256:aaa"]
    assert fc.rechercher(versions, "log4j") == []


def test_cli_hors_ligne(tmp_path, capsys):
    (tmp_path / "sha256-aaa.json").write_text(json.dumps(STATEMENT), encoding="utf-8")
    (tmp_path / "sha256-bbb.json").write_text(json.dumps({"bomFormat": "CycloneDX", "components": []}), encoding="utf-8")
    assert fc.main(["openssl", "--sbom-dir", str(tmp_path), "--json"]) == 0
    resultat = json.loads(capsys.readouterr().out)
    assert resultat == [{"digest": "sha256-aaa", "tags": [], "composant": "openssl", "version": "3.5.4", "purl": ""}]
    assert fc.main(["absent", "--sbom-dir", str(tmp_path), "--json"]) == 0
    assert json.loads(capsys.readouterr().out) == []


def test_export_sbom_verifie(monkeypatch, capsys):
    appels = []

    def faux_sbom_verifie(image, digest):
        appels.append((image, digest))
        return SBOM if digest == "sha256:" + "a" * 64 else None

    monkeypatch.setattr(fc, "sbom_verifie", faux_sbom_verifie)
    assert fc.main(["--export-sbom", "ghcr.io/x/y@sha256:" + "a" * 64]) == 0
    assert json.loads(capsys.readouterr().out) == SBOM
    assert appels == [("ghcr.io/x/y", "sha256:" + "a" * 64)]
    assert fc.main(["--export-sbom", "ghcr.io/x/y@sha256:" + "b" * 64]) == 1
    assert fc.main(["--export-sbom", "ghcr.io/x/y:latest"]) == 2


def test_versions_livrees_associe_chaque_digest_a_ses_tags(monkeypatch):
    """Régression : chaque version doit porter son propre digest, pas celui du dernier tag lu."""
    livre, branche = "sha256:" + "1" * 64, "sha256:" + "2" * 64
    tags = {"a" * 40: livre, "b" * 40: branche, "sha256-" + "1" * 64: "sha256:" + "3" * 64}
    monkeypatch.setattr(fc.shutil, "which", lambda _: "/usr/bin/cosign")
    monkeypatch.setattr(fc, "jeton_registre", lambda image: "jeton")
    monkeypatch.setattr(fc, "lister_tags", lambda image, jeton: list(tags))
    monkeypatch.setattr(fc, "digest_du_tag", lambda image, tag, jeton: tags[tag])
    monkeypatch.setattr(fc, "sbom_verifie", lambda image, digest: SBOM if digest == livre else None)

    versions = fc.versions_livrees("ghcr.io/x/y")

    assert [(v.digest, v.tags) for v in versions] == [(livre, ["a" * 40])]


def test_cache_negatif_seulement_si_cosign_constate_l_absence(monkeypatch, tmp_path):
    import subprocess

    monkeypatch.setattr(fc, "CACHE", tmp_path)
    appels = []

    def faux_cosign(stderr):
        def run(commande, **_):
            appels.append(commande)
            return subprocess.CompletedProcess(commande, 10, stdout="", stderr=stderr)
        return run

    # Erreur réseau : rien n'est retenu, la vérification est refaite.
    monkeypatch.setattr(fc.subprocess, "run", faux_cosign("Error: dial tcp: i/o timeout"))
    assert fc.sbom_verifie("ghcr.io/x/y", "sha256:aa") is None
    assert fc.sbom_verifie("ghcr.io/x/y", "sha256:aa") is None
    assert len(appels) == 2

    # Absence de signature constatée : retenue, pas de nouvel appel.
    monkeypatch.setattr(fc.subprocess, "run", faux_cosign("Error: no signatures found"))
    assert fc.sbom_verifie("ghcr.io/x/y", "sha256:bb") is None
    assert fc.sbom_verifie("ghcr.io/x/y", "sha256:bb") is None
    assert len(appels) == 3
