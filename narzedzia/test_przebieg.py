"""Tests of the Polish summary of what Phoenix recorded (python3 narzedzia/test_przebieg.py, or pytest)."""
import re

from przebieg import kroki_sesji, opis_zapytania


def plain(lines):
    return re.sub(r"\x1b\[[0-9;]*m", "", "\n".join(lines))


def span(name="litellm_proxy_request", status="OK", start="2026-12-10T16:27:22.500000+00:00",
         end="2026-12-10T16:27:24.000000+00:00", trace="abc123", parent=None, **attrs):
    return {"name": name, "status_code": status, "start_time": start, "end_time": end, "parent_id": parent,
            "context": {"trace_id": trace, "span_id": "s1"}, "attributes": attrs}


def test_masked_cloud_request_lists_team_model_and_hidden_data():
    text = "\n".join(opis_zapytania(span(**{
        "litellm.team_alias": "zarzad", "litellm.key_alias": "zarzad", "llm.model_name": "podglad",
        "llm.token_count.total": "112", "input.value": "Klientka: [OSOBA_1], PESEL [PESEL_1]",
        "metadata.spend_logs_metadata.zamaskowano.OSOBA": 1, "metadata.spend_logs_metadata.zamaskowano.PESEL": 1})))
    assert "✓" in text and "zespół zarzad" in text and "model podglad" in text and "112 tokenów" in text
    assert "ukryte dane: OSOBA 1, PESEL 1" in text
    assert "do modelu poszło: Klientka: [OSOBA_1], PESEL [PESEL_1]" in text
    assert "http://localhost:6006/redirects/traces/abc123" in text


def test_blocked_request_says_model_got_nothing():
    text = "\n".join(opis_zapytania(span(status="ERROR", **{
        "litellm.team_alias": "kadry", "llm.model_name": "chmura-podglad",
        "error.message": "400: {'error': 'Zespół kadry: dane typu KONTO, PESEL nie mogą wyjść do chmury.'}"})))
    assert "✗" in text and "zespół kadry" in text and "model chmura-podglad" in text
    assert "zatrzymane przez bramę" in text and "nie mogą wyjść do chmury" in text
    assert "tokenów" not in text


def test_key_alias_shown_when_it_differs_from_team():
    text = "\n".join(opis_zapytania(span(**{"litellm.team_alias": "sprzedaz", "litellm.key_alias": "demo-budzet",
                                           "llm.model_name": "podglad"})))
    assert "zespół sprzedaz (klucz demo-budzet)" in text


def test_session_steps_show_tool_calls_and_results_in_order():
    sid = {"session.id": "ses_1", "litellm.team_alias": "sprzedaz", "llm.model_name": "Qwen3.5-4B-4bit"}
    spans = [
        span(start="2026-12-10T16:27:27.000000+00:00", end="2026-12-10T16:27:38.000000+00:00", **sid, **{
            "llm.input_messages.5.message.role": "tool",
            "llm.input_messages.5.message.content": "Odnowienie (zasady…)\nRazem brutto: 61 825,02 zł",
            "llm.output_messages.0.message.tool_calls.0.tool_call.function.name": "write",
            "llm.output_messages.0.message.tool_calls.0.tool_call.function.arguments":
                '{"path": "oferty/K003-oferta.md", "content": "Klient: K003…"}'}),
        span(start="2026-12-10T16:27:22.400000+00:00", **sid, **{   # session title, not a step of the work
            "llm.input_messages.1.message.role": "user",
            "llm.input_messages.1.message.content": "Here is the first message of the conversation:\n<message>…",
            "output.value": "Nowak offer"}),
        span(start="2026-12-10T16:27:22.500000+00:00", **sid, **{
            "llm.input_messages.1.message.role": "user",
            "llm.input_messages.1.message.content": "Przygotuj ofertę odnowienia sprzętu dla Kancelarii Nowak.",
            "llm.output_messages.0.message.tool_calls.0.tool_call.function.name": "grep",
            "llm.output_messages.0.message.tool_calls.0.tool_call.function.arguments":
                '{"include": "dane/klienci.csv", "pattern": "Nowak"}'}),
        span(start="2026-12-10T16:27:38.100000+00:00", end="2026-12-10T16:27:42.000000+00:00", **sid, **{
            "llm.input_messages.7.message.role": "tool",
            "llm.input_messages.7.message.content": "Created file successfully: oferty/K003-oferta.md",
            "output.value": "Oferta została przygotowana i zapisana."}),
        span(name="guardrail", parent="p1", **sid),
        span(**{"session.id": "ses_0", "output.value": "inna rozmowa"}),
    ]
    lines = kroki_sesji(spans, "ses_1")
    text = plain(lines)
    assert "Pytanie pracownika: Przygotuj ofertę odnowienia sprzętu dla Kancelarii Nowak." in text
    assert "Krok 1" in text and "Krok 3" in text and "Krok 4" not in text
    assert text.index("grep") < text.index("write") < text.index("Oferta została przygotowana")
    assert 'model prosi o narzędzie grep (include: dane/klienci.csv, pattern: Nowak)' in text
    assert "dostał wynik: Odnowienie (zasady…) Razem brutto: 61 825,02 zł" in text
    assert "model odpowiada pracownikowi: Oferta została przygotowana i zapisana." in text
    assert "Nowak offer" not in text and "inna rozmowa" not in text
    assert "3 zapytania do modelu" in text
    assert "http://localhost:6006/redirects/sessions/ses_1" in text


def test_session_without_spans_explains_what_to_do():
    assert "nie zapisał" in plain(kroki_sesji([], None))


def test_seed_examples_cover_every_mechanism_once_or_more():
    import pokaz
    kinds = [p[0] for p in pokaz.PRZYKLADY]
    for kind in ("zwykłe, lokalnie", "zwykłe, chmura", "anonimizacja", "guardrail zespołu", "brak dostępu",
                 "guardrail treści"):
        assert kind in kinds
    assert all(team in pokaz.KLUCZE for _, team, _, _ in pokaz.PRZYKLADY)
    assert not any(team == "budzet" for _, team, _, _ in pokaz.PRZYKLADY)   # seeding must not touch budgets


if __name__ == "__main__":
    for name, fn in sorted(globals().items()):
        if name.startswith("test_"):
            fn()
    print("ok")
