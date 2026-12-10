"""Reversible masking in front of cloud models (LiteLLM callback). Detection: the Presidio service (presidio/serwis.py).

  * every route except `lokalny` (masking is on by default, not opted in by route name); the local route is
    untouched, the data does not leave the computer; only chat requests are accepted on the other routes
  * every text the provider would see (all roles, text parts) -> stable numbered tokens: [OSOBA_1], [PESEL_1] ...
    the same value gets the same token within a request
  * the reply gets the real values back before it reaches the employee (also when streamed: buffered, then sent)
  * team `kadry`: PESEL, account numbers and cards do not leave at all (HTTP 400), the rest is masked
  * Presidio unreachable -> HTTP 503, nothing is sent (fail closed)
  * cloud routes accept text only: images, files and tools would pass by the analyzer, so they are refused
  * nothing sensitive is logged; the token map lives in memory for one request; the last outgoing (masked)
    request is kept in $WSPOLNE_DIR/wyslane.json, so the demo can show what the provider got

Why not LiteLLM's built-in presidio guardrail: its output_parse_pii did not put the values back in the reply
(checked with LiteLLM 1.112), and its tokens are English entity names.
"""
import asyncio
import json
import os
import re
from typing import Any, AsyncGenerator

import httpx
from fastapi import HTTPException
from litellm.integrations.custom_logger import CustomLogger

PRESIDIO = os.environ.get("PRESIDIO_URL", "http://presidio:5002").rstrip("/")
SENT = os.path.join(os.environ.get("WSPOLNE_DIR", "/wspolne"), "wyslane.json")
POLISH = re.compile(r"[ąćęłńóśźżĄĆĘŁŃÓŚŹŻ]|\b(?:jest|nie|się|oraz|dla|czy|jak|proszę|napisz)\b", re.I)
LOCAL_ROUTES = {"lokalny"}          # everything else is treated as cloud: masked by default, not opt-in by name
CHAT_CALLS = {"completion", "acompletion", "anthropic_messages", "aanthropic_messages"}
# Provider key per cloud route (env names differ from the usual ones, so LiteLLM's raw /openai and /anthropic
# passthrough endpoints have no credentials and cannot be used to go around the masking).
PROVIDER_KEY = {"chmura-gpt": ("FAM_OPENAI_KEY", "OpenAI", "OPENAI_API_KEY"),
                "chmura-claude": ("FAM_ANTHROPIC_KEY", "Anthropic", "ANTHROPIC_API_KEY")}
# Presidio entity → token label shown to the audience; order = priority when two detections cover the same text.
LABELS = {
    "PL_PESEL": "PESEL", "PL_NIP": "NIP", "PL_BANK_ACCOUNT": "KONTO", "IBAN_CODE": "KONTO", "CREDIT_CARD": "KARTA",
    "EMAIL_ADDRESS": "EMAIL", "PHONE_NUMBER": "TELEFON", "STREET_ADDRESS": "ADRES", "PERSON": "OSOBA",
}
# LOCATION (cities, countries) is left out on purpose: the Polish model tagged "po polsku" as a place, which
# mangles ordinary sentences. Street addresses with postal code and city are covered by STREET_ADDRESS.
RANK = {e: i for i, e in enumerate(LABELS)}
BLOCK_FOR_TEAM = {"kadry": {"PL_PESEL", "PL_BANK_ACCOUNT", "IBAN_CODE", "CREDIT_CARD"}}
TOKEN = re.compile(r"\[(?:%s)_\d+\]" % "|".join(sorted(set(LABELS.values()))))
_maps: dict[str, dict[str, str]] = {}  # litellm_call_id → {token: value}, removed when the reply is restored


def _refuse(code: int, msg: str) -> HTTPException:
    return HTTPException(status_code=code, detail={"error": msg, "brama": "maskowanie"})


async def _analyze(client: httpx.AsyncClient, text: str) -> list[dict]:
    r = await client.post(f"{PRESIDIO}/analyze", json={"text": text, "language": "pl" if POLISH.search(text) else "en"})
    r.raise_for_status()
    # The name model (NER) sometimes takes ordinary lowercase words for a person ("sprawdz jaka" → [OSOBA_1]),
    # which garbles the question. Names in Polish start with a capital letter, so a lowercase PERSON hit is dropped.
    # Only PERSON: numbers, e-mails and phones are always masked.
    hits = [d for d in r.json() if not (d["entity_type"] == "PERSON" and not text[d["start"]:d["end"]][:1].isupper())]
    found = sorted(hits, key=lambda d: (d["start"], -(d["end"] - d["start"]), RANK.get(d["entity_type"], 99)))
    kept, end = [], -1
    for d in found:  # longest, most specific detection wins; overlapping ones are dropped
        if d["start"] >= end:
            kept.append(d)
            end = d["end"]
    return kept


def _trace_by_session(data: dict) -> None:
    """For Phoenix (agent traces, :6006). opencode sends a W3C traceparent whose parent span it never exports, so
    Phoenix shows no root and an empty trace list. Drop the incoming trace context: each model call becomes its own
    trace. The opencode session id goes in as the session, so Phoenix → Sessions groups all steps of one agent task."""
    headers = (data.get("proxy_server_request") or {}).get("headers") or {}
    for h in ("traceparent", "tracestate", "b3"):
        headers.pop(h, None)
    session = headers.get("x-opencode-session") or headers.get("x-session-id")
    if session:
        data.setdefault("metadata", {})["user_api_key_end_user_id"] = str(session)


class ReversibleMasking(CustomLogger):
    async def async_pre_call_hook(self, user_api_key_dict, cache, data: dict, call_type):
        _trace_by_session(data)
        model = data.get("model")
        if isinstance(model, str) and model in LOCAL_ROUTES:
            return data
        if str(getattr(call_type, "value", call_type)) not in CHAT_CALLS:
            raise _refuse(400, "Modele chmurowe przyjmują tylko rozmowę tekstową.")
        need = PROVIDER_KEY.get(model)
        if need and os.environ.get(need[0], "brak-klucza") in ("", "brak-klucza"):
            raise _refuse(400, f"Brak klucza {need[1]} w .env ({need[2]}), więc model {model} jest niedostępny. "
                               "Model chmura-podglad działa bez klucza.")
        messages = data.get("messages")
        if not isinstance(messages, list):
            raise _refuse(400, "Modele chmurowe przyjmują tylko rozmowę tekstową.")
        if any(data.get(k) is not None for k in ("tools", "tool_choice", "functions", "function_call")):
            raise _refuse(400, "Modele chmurowe nie przyjmują narzędzi, bo ochrona danych ich nie sprawdza.")

        texts: list[tuple[Any, Any]] = []  # (container, key) of every string the provider would read
        system = data.get("system")  # Anthropic-format requests (/v1/messages) carry the system prompt here
        if isinstance(system, str):
            texts.append((data, "system"))
        elif isinstance(system, list):
            for part in system:
                if not (isinstance(part, dict) and part.get("type") == "text" and isinstance(part.get("text"), str)):
                    raise _refuse(400, "Modele chmurowe przyjmują tylko tekst (bez obrazów i plików).")
                texts.append((part, "text"))
        elif system is not None:
            raise _refuse(400, "Modele chmurowe przyjmują tylko rozmowę tekstową.")
        for m in messages:
            if not isinstance(m, dict) or set(m) - {"role", "content"}:
                raise _refuse(400, "Modele chmurowe przyjmują tylko wiadomości tekstowe.")
            c = m.get("content")
            if isinstance(c, str):
                texts.append((m, "content"))
            elif isinstance(c, list):
                for part in c:
                    if not (isinstance(part, dict) and part.get("type") == "text" and isinstance(part.get("text"), str)):
                        raise _refuse(400, "Modele chmurowe przyjmują tylko tekst (bez obrazów i plików).")
                    texts.append((part, "text"))

        team = getattr(user_api_key_dict, "team_alias", None) or ""
        blocked = BLOCK_FOR_TEAM.get(team, set())
        value_to_token: dict[str, str] = {}
        counters: dict[str, int] = {}
        try:
            async with httpx.AsyncClient(timeout=20) as client:
                results = await asyncio.gather(*(_analyze(client, obj[key]) for obj, key in texts))
        except Exception:
            raise _refuse(503, "Ochrona danych niedostępna (może się jeszcze uruchamia, ok. minuty po starcie): "
                                "zapytanie NIE zostało wysłane do chmury.")

        hits = {d["entity_type"] for found in results for d in found}
        if hits & blocked:
            names = ", ".join(sorted(LABELS[e] for e in hits & blocked))
            raise _refuse(400, f"Zespół {team}: dane typu {names} nie mogą wyjść do chmury. Użyj modelu lokalnego.")

        for (obj, key), found in zip(texts, results):
            text = obj[key]
            for d in reversed(found):
                value = text[d["start"]:d["end"]]
                token = value_to_token.get(value)
                if token is None:
                    label = LABELS[d["entity_type"]]
                    counters[label] = counters.get(label, 0) + 1
                    token = value_to_token[value] = f"[{label}_{counters[label]}]"
                text = text[:d["start"]] + token + text[d["end"]:]
            obj[key] = text

        # What goes out, after masking (so without the values): wyslane.json, overwritten each time.
        # Lets the stage show "this is what the provider got" for a real provider too.
        try:
            with open(SENT, "w", encoding="utf-8") as f:
                json.dump({"model": model, "zespol": team, "zamaskowano": counters, "messages": messages}, f, ensure_ascii=False, indent=2)
        except OSError:
            pass

        call_id = data.get("litellm_call_id")
        if value_to_token and call_id:
            _maps[call_id] = {t: v for v, t in value_to_token.items()}
        meta = data.setdefault("metadata", {})
        meta["zamaskowano"] = {lbl: n for lbl, n in counters.items()}  # counts only, never values
        # LiteLLM stores only spend_logs_metadata and tags in the request log, so put the counts there too:
        # Logs → request details (metadata) and the Tags column of the list, e.g. "zamaskowano: PESEL 1".
        if counters:
            meta.setdefault("spend_logs_metadata", {})["zamaskowano"] = dict(counters)
            tags = meta.get("tags") if isinstance(meta.get("tags"), list) else []
            meta["tags"] = tags + ["zamaskowano: " + ", ".join(f"{lbl} {n}" for lbl, n in counters.items())]
        return data

    @staticmethod
    def _restore(text: str, mapping: dict[str, str]) -> str:
        return TOKEN.sub(lambda m: mapping.get(m.group(0), m.group(0)), text)

    async def async_post_call_success_hook(self, data: dict, user_api_key_dict, response):
        mapping = _maps.pop(data.get("litellm_call_id"), None)
        if mapping:
            for choice in getattr(response, "choices", []) or []:
                msg = getattr(choice, "message", None)
                if msg is not None and isinstance(getattr(msg, "content", None), str):
                    msg.content = self._restore(msg.content, mapping)
        return response

    async def async_post_call_failure_hook(self, request_data: dict, original_exception, user_api_key_dict, traceback_str=None):
        _maps.pop(request_data.get("litellm_call_id"), None)  # failed call: drop the map, nothing to restore

    async def async_post_call_streaming_iterator_hook(self, user_api_key_dict, response, request_data: dict) -> AsyncGenerator:
        mapping = _maps.pop(request_data.get("litellm_call_id"), None)
        if not mapping:
            async for chunk in response:
                yield chunk
            return
        # A token can be split across chunks, so the reply is collected, restored and sent in one piece.
        chunks, text = [], ""
        async for chunk in response:
            chunks.append(chunk)
            for ch in getattr(chunk, "choices", []) or []:
                delta = getattr(ch, "delta", None)
                if delta is not None and isinstance(getattr(delta, "content", None), str):
                    text += delta.content
                    delta.content = ""
        restored = self._restore(text, mapping)
        for i, chunk in enumerate(chunks):
            if i == 0:
                for ch in getattr(chunk, "choices", []) or []:
                    if getattr(ch, "delta", None) is not None:
                        ch.delta.content = restored
            yield chunk


handler = ReversibleMasking()
