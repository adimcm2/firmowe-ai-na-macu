"""Presidio for the gateway: finds personal data in Polish and English text.

Endpoints (both used by brama/maskowanie.py):
  POST /analyze    {"text", "language"}                    -> [{"entity_type", "start", "end", "score"}]
  POST /anonymize  {"text", "analyzer_results", "anonymizers"} -> {"text", "items"}
  GET  /health     200 once the language models are loaded

Polish identifiers count only when their checksum is right, so random numbers are not masked:
  PESEL (11 digits), NIP (10 digits, also with dashes), bank account (26 digits, also with spaces or "PL").
Names come from the spaCy model of the text's language only: each model "finds" names in the other language.
"""

from flask import Flask, jsonify, request
from presidio_analyzer import AnalyzerEngine, Pattern, PatternRecognizer
from presidio_analyzer.nlp_engine import NlpEngineProvider
from presidio_anonymizer import AnonymizerEngine
from presidio_anonymizer.entities import OperatorConfig
from presidio_anonymizer.entities import RecognizerResult as AnonResult

LANGS = ("pl", "en")
MODELS = {"pl": "pl_core_news_md", "en": "en_core_web_md"}
NER_TO_ENTITY = {"PERSON": "PERSON", "persName": "PERSON", "GPE": "LOCATION", "LOC": "LOCATION",
                 "placeName": "LOCATION", "geogName": "LOCATION", "ORG": "ORGANIZATION", "orgName": "ORGANIZATION"}
ENTITIES = ["PL_PESEL", "PL_NIP", "PL_BANK_ACCOUNT", "IBAN_CODE", "CREDIT_CARD", "EMAIL_ADDRESS",
            "PHONE_NUMBER", "STREET_ADDRESS", "PERSON"]


def digits(text):
    return [int(c) for c in text if c.isdigit()]


def pesel_ok(text):
    d = digits(text)
    if len(d) != 11:
        return False
    s = sum(w * x for w, x in zip((1, 3, 7, 9, 1, 3, 7, 9, 1, 3), d))
    return (10 - s % 10) % 10 == d[10]


def nip_ok(text):
    d = digits(text)
    if len(d) != 10:
        return False
    s = sum(w * x for w, x in zip((6, 5, 7, 2, 3, 4, 5, 6, 7), d)) % 11
    return s != 10 and s == d[9]


def account_ok(text):
    d = "".join(str(x) for x in digits(text))
    if len(d) != 26:
        return False
    return int(d[2:] + "2521" + d[:2]) % 97 == 1   # "PL" = 25 21


class Checksummed(PatternRecognizer):
    """Pattern recognizer that keeps a match only if `check` accepts it."""

    def __init__(self, entity, regex, check, language):
        super().__init__(supported_entity=entity, patterns=[Pattern(entity, regex, 0.6)],
                         supported_language=language)
        self.check = check

    def validate_result(self, pattern_text):
        return self.check(pattern_text)


def build_analyzer():
    nlp = NlpEngineProvider(nlp_configuration={
        "nlp_engine_name": "spacy",
        "models": [{"lang_code": l, "model_name": MODELS[l]} for l in LANGS],
        "ner_model_configuration": {
            "model_to_presidio_entity_mapping": NER_TO_ENTITY,
            "labels_to_ignore": ["CARDINAL", "ORDINAL", "MONEY", "DATE", "TIME", "QUANTITY", "PERCENT"],
        },
    }).create_engine()
    engine = AnalyzerEngine(nlp_engine=nlp, supported_languages=list(LANGS))
    for lang in LANGS:
        engine.registry.add_recognizer(Checksummed("PL_PESEL", r"\b\d{11}\b", pesel_ok, lang))
        engine.registry.add_recognizer(Checksummed(
            "PL_NIP", r"\b(?:\d{10}|\d{3}-\d{3}-\d{2}-\d{2}|\d{3}-\d{2}-\d{2}-\d{3})\b", nip_ok, lang))
        engine.registry.add_recognizer(Checksummed(
            "PL_BANK_ACCOUNT", r"\b(?:PL\s?)?\d{2}(?:\s?\d{4}){6}\b", account_ok, lang))
        engine.registry.add_recognizer(PatternRecognizer(
            supported_entity="PHONE_NUMBER", supported_language=lang, patterns=[
                Pattern("telefon PL", r"(?<!\d)(?:\+48[\s-]?)?\d{3}[\s-]\d{3}[\s-]\d{3}(?!\d)", 0.7),
                Pattern("komórka PL bez spacji", r"(?<![\d-])(?:\+?48)?[4-8]\d{8}(?![\d-])", 0.6)]))
        engine.registry.add_recognizer(PatternRecognizer(
            supported_entity="STREET_ADDRESS", supported_language=lang, patterns=[
                Pattern("adres PL", r"\b(?:ul\.|al\.|pl\.|os\.)\s?[A-ZŁŚŻŹĆŃÓĘĄ][\wąćęłńóśźżĄĆĘŁŃÓŚŹŻ.\- ]{1,40}?"
                                    r"\s\d+[a-zA-Z]?(?:/\d+)?(?:,\s?\d{2}-\d{3}\s[A-ZŁŚŻŹĆŃÓĘĄ][\wąćęłńóśźż\-]+)?", 0.7)]))
    return engine


analyzer = build_analyzer()
anonymizer = AnonymizerEngine()
app = Flask(__name__)
app.config["MAX_CONTENT_LENGTH"] = 1_000_000


def analyze(text, language):
    language = language if language in LANGS else "pl"
    results = analyzer.analyze(text=text, language=language, entities=ENTITIES)
    # Checksummed numbers win over generic matches on the same text (a PESEL is not a phone number).
    strong = [r for r in results if r.entity_type.startswith("PL_")]
    keep = [r for r in results if r.entity_type.startswith("PL_")
            or not any(s.start < r.end and r.start < s.end for s in strong)]
    return [{"entity_type": r.entity_type, "start": r.start, "end": r.end, "score": round(r.score, 2)}
            for r in sorted(keep, key=lambda r: r.start)]


@app.get("/health")
def health():
    return jsonify({"status": "ok"})


@app.post("/analyze")
def analyze_route():
    body = request.get_json(force=True, silent=True) or {}
    if not isinstance(body.get("text"), str):
        return jsonify({"error": "pole text jest wymagane"}), 400
    return jsonify(analyze(body["text"], body.get("language", "pl")))


@app.post("/anonymize")
def anonymize_route():
    body = request.get_json(force=True, silent=True) or {}
    if not isinstance(body.get("text"), str):
        return jsonify({"error": "pole text jest wymagane"}), 400
    found = [AnonResult(r["entity_type"], r["start"], r["end"], r.get("score", 1.0))
             for r in body.get("analyzer_results", [])]
    ops = {k: OperatorConfig(v.get("type", "replace"), {x: y for x, y in v.items() if x != "type"})
           for k, v in (body.get("anonymizers") or {}).items()}
    out = anonymizer.anonymize(text=body["text"], analyzer_results=found, operators=ops or None)
    return jsonify({"text": out.text, "items": [i.to_dict() for i in out.items]})
