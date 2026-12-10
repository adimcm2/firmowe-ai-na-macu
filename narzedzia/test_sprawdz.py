"""Unit tests of the health check messages (no running stack needed)."""
from sprawdz import opisz_lokalny


def test_model_answers():
    ok, msg = opisz_lokalny(200, "Dzień dobry")
    assert ok and "odpowiada" in msg


def test_omlx_not_running():
    ok, msg = opisz_lokalny(500, "Connection error: Cannot connect to host host.docker.internal:8000")
    assert not ok and "uruchom oMLX" in msg


def test_model_not_loaded():
    ok, msg = opisz_lokalny(404, "The model `Qwen3.5-4B-4bit` does not exist")
    assert not ok and "LOKALNY_MODEL" in msg


def test_wrong_omlx_key():
    ok, msg = opisz_lokalny(401, "AuthenticationError: OpenAIException - Invalid API key")
    assert not ok and "OMLX_API_KEY" in msg
