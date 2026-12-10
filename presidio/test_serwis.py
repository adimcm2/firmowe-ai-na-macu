"""Tests for the Presidio service (run inside the image: pytest -q). All identifiers are fictional."""
import pytest

from serwis import app


@pytest.fixture(scope="module")
def client():
    return app.test_client()


def found(client, text, language="pl"):
    r = client.post("/analyze", json={"text": text, "language": language})
    assert r.status_code == 200
    return {(e["entity_type"], text[e["start"]:e["end"]]) for e in r.get_json()}


def types(client, text, language="pl"):
    return {t for t, _ in found(client, text, language)}


def test_health(client):
    assert client.get("/health").status_code == 200


def test_pesel_with_valid_checksum_is_found(client):
    assert ("PL_PESEL", "44051401458") in found(client, "Mój PESEL to 44051401458.")


def test_pesel_with_wrong_checksum_is_ignored(client):
    assert "PL_PESEL" not in types(client, "Numer 44051401459 w tekście.")


def test_nip_with_valid_checksum_is_found(client):
    assert ("PL_NIP", "725-100-02-31") in found(client, "NIP firmy: 725-100-02-31.")


def test_nip_with_wrong_checksum_is_ignored(client):
    assert "PL_NIP" not in types(client, "NIP firmy: 7251000232.")


def test_polish_account_with_valid_checksum_is_found(client):
    text = "Konto: 26 1090 1014 0000 0001 2345 6700."
    assert "PL_BANK_ACCOUNT" in types(client, text)


def test_polish_account_with_wrong_checksum_is_ignored(client):
    assert "PL_BANK_ACCOUNT" not in types(client, "Konto: 26 1090 1014 0000 0001 2345 6701.")


def test_person_in_polish_sentence(client):
    assert ("PERSON", "Jan Kowalski") in found(client, "Umowę podpisał Jan Kowalski w poniedziałek.")


def test_plain_polish_sentence_has_no_person_or_location(client):
    t = types(client, "Napisz jedno zdanie po polsku o pogodzie.")
    assert "PERSON" not in t and "LOCATION" not in t


def test_email_and_phone(client):
    t = types(client, "Pisz na jan.kowalski@example.com albo dzwoń: +48 601 234 567.")
    assert {"EMAIL_ADDRESS", "PHONE_NUMBER"} <= t


def test_mobile_number_without_separators(client):
    assert ("PHONE_NUMBER", "601234567") in found(client, "Zadzwoń: 601234567.")


def test_pesel_is_not_taken_for_a_phone(client):
    assert "PHONE_NUMBER" not in types(client, "PESEL 44051401458")


def test_street_address(client):
    assert "STREET_ADDRESS" in types(client, "Adres: ul. Długa 15/3, 00-238 Warszawa.")


def test_anonymize_replaces_found_items(client):
    text = "PESEL 44051401458"
    res = client.post("/analyze", json={"text": text, "language": "pl"}).get_json()
    r = client.post("/anonymize", json={"text": text, "analyzer_results": res,
                                        "anonymizers": {"DEFAULT": {"type": "replace", "new_value": "<X>"}}})
    assert r.status_code == 200 and "44051401458" not in r.get_json()["text"]
