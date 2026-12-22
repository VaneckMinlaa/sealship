import datetime as dt
import json
from pathlib import Path

import pytest

from ci import vuln_gate

FIXTURE = Path(__file__).parent / "fixtures" / "grype-rapport.json"
AUJOURDHUI = dt.date(2027, 1, 5)


def ecrire_exceptions(tmp_path, corps, mainteneurs='["VaneckMinlaa"]'):
    chemin = tmp_path / "exceptions.toml"
    chemin.write_text(f"mainteneurs = {mainteneurs}\n{corps}", encoding="utf-8")
    return chemin


def exception(id_="CVE-2020-14343", accordee="2027-01-01", expire="2027-01-20", **extra):
    lignes = [
        "[[exception]]",
        f'id = "{id_}"',
        'justification = "Paquet utilisé seulement dans les tests"',
        'approbateur = "VaneckMinlaa"',
        f"accordee_le = {accordee}",
        f"expire_le = {expire}",
    ]
    lignes += [f'{k} = "{v}"' for k, v in extra.items()]
    return "\n".join(lignes) + "\n"


def gate(tmp_path, exceptions_toml, rapport=FIXTURE):
    resume = tmp_path / "rapport.md"
    code = vuln_gate.main([
        "gate", "--report", str(rapport), "--exceptions", str(exceptions_toml),
        "--summary", str(resume), "--today", AUJOURDHUI.isoformat(),
    ])
    return code, resume.read_text(encoding="utf-8")


def test_critique_corrigeable_bloque(tmp_path):
    code, rapport = gate(tmp_path, ecrire_exceptions(tmp_path, ""))
    assert code == 1
    assert "livraison bloquée" in rapport
    assert "GHSA-8q59-q68h-6hv4" in rapport


def test_critique_sans_correctif_signale_sans_bloquer(tmp_path):
    vide = tmp_path / "vide.json"
    data = json.loads(FIXTURE.read_text(encoding="utf-8"))
    data["matches"] = data["matches"][1:]
    vide.write_text(json.dumps(data), encoding="utf-8")
    code, rapport = gate(tmp_path, ecrire_exceptions(tmp_path, ""), vide)
    assert code == 0
    assert "CVE-2025-0001" in rapport
    assert "à revoir chaque semaine" in rapport


def test_exception_valide_par_alias_cve(tmp_path):
    code, rapport = gate(tmp_path, ecrire_exceptions(tmp_path, exception()))
    assert code == 0
    assert "livraison autorisée" in rapport
    assert "VaneckMinlaa, jusqu'au 2027-01-20" in rapport


def test_exception_expiree_bloque(tmp_path):
    corps = exception(accordee="2026-12-01", expire="2026-12-31")
    code, rapport = gate(tmp_path, ecrire_exceptions(tmp_path, corps))
    assert code == 1
    assert "expirée le 2026-12-31" in rapport


def test_exception_expiree_bloque_meme_sans_faille(tmp_path):
    corps = exception(accordee="2026-12-01", expire="2026-12-31")
    code = vuln_gate.main([
        "check-exceptions", "--exceptions", str(ecrire_exceptions(tmp_path, corps)),
        "--today", AUJOURDHUI.isoformat(),
    ])
    assert code == 1


def test_exception_limitee_a_un_autre_paquet_ne_couvre_pas(tmp_path):
    code, _ = gate(tmp_path, ecrire_exceptions(tmp_path, exception(paquet="requests")))
    assert code == 1


@pytest.mark.parametrize(
    ("corps", "message"),
    [
        (exception(accordee="2027-01-01", expire="2027-02-15"), "30 au plus"),
        (exception().replace('approbateur = "VaneckMinlaa"', 'approbateur = "inconnu"'), "n'est pas mainteneur"),
        (exception().replace('justification = "Paquet utilisé seulement dans les tests"', 'justification = ""'), "manquant"),
        (exception(accordee="2027-01-10", expire="2027-01-20"), "dans le futur"),
        (exception(accordee="2027-01-04", expire="2027-01-02"), "expire avant"),
        (exception() + exception(), "deux fois"),
    ],
)
def test_exceptions_mal_formees_refusees(tmp_path, corps, message):
    _, erreurs = vuln_gate.charger_exceptions(ecrire_exceptions(tmp_path, corps), AUJOURDHUI)
    assert any(message in e for e in erreurs), erreurs


def test_mainteneurs_obligatoires(tmp_path):
    chemin = tmp_path / "exceptions.toml"
    chemin.write_text(exception(), encoding="utf-8")
    _, erreurs = vuln_gate.charger_exceptions(chemin, AUJOURDHUI)
    assert erreurs


def test_fichier_du_depot_valide():
    racine = Path(__file__).parent.parent
    exceptions, erreurs = vuln_gate.charger_exceptions(racine / "security" / "exceptions.toml", dt.date.today())
    assert erreurs == []
