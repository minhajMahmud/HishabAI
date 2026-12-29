"""Voice draft safety rules: ambiguity asks, promises are not transactions, methods/dates only when spoken."""
from datetime import date

import numpy as np
import pytest

from ai_services.transaction_parser.parser import parse
from ai_services.transcription.whisper import AudioRejected, check_audio
from app.tests.conftest import API
from app.tests.test_bookkeeping import make_customer

TODAY = date(2026, 12, 22)  # a Tuesday
CUSTOMERS = [("c1", "মোঃ আব্দুর রহিম"), ("c2", "আব্দুর রহিম ট্রেডার্স"), ("c3", "রহিম উদ্দিন"), ("c4", "করিম")]


@pytest.fixture(autouse=True)
def no_llm(monkeypatch):
    monkeypatch.setenv("OLLAMA_ENABLED", "false")


def p(text, customers=CUSTOMERS, products=(), suppliers=()):
    return parse(text, list(customers), list(products), list(suppliers), today=TODAY)


def test_partial_name_offers_every_candidate_and_picks_none():
    r = p("রহিমের কাছে ৫০০০ টাকা বাকি দিলাম")
    assert r["customer"] is None
    assert {c["id"] for c in r["customer_candidates"]} == {"c1", "c2", "c3"}
    assert "ambiguous_customer" in r["warnings"] and "customer" in r["missing_fields"]


def test_close_names_are_ambiguous_but_a_clear_match_is_picked():
    close = p("Rahim ke 500 taka baki dilam", customers=[("a", "Rahim"), ("b", "Rahima")])
    assert close["customer"] is None and len(close["customer_candidates"]) == 2
    clear = p("করিমকে ৫০০ টাকার মাল বাকি দিলাম")
    assert clear["customer"]["id"] == "c4" and clear["customer_candidates"] == []


def test_same_name_twice_is_ambiguous():
    r = p("Rahim ke 500 taka baki dilam", customers=[("a", "Rahim"), ("b", "Rahim")])
    assert r["customer"] is None and {c["id"] for c in r["customer_candidates"]} == {"a", "b"}


def test_bangla_speech_matches_banglish_names():
    r = p("ফাতেমা ৫ লিটার সয়াবিন তেল কিনেছে", customers=[("c", "Fatama")],
          products=[("p1", "Soyabin Oil"), ("p2", "Mug Dal")])
    assert r["customer"]["id"] == "c" and r["product"]["id"] == "p1"
    # Same-script names still compare letter by letter: রহিম is not রহমান.
    assert p("রহিমকে ৫০০ টাকা বাকি দিলাম", customers=[("x", "রহমান")])["customer"] is None


def test_new_customer_name_is_offered_not_created():
    r = p("রহিমকে ৫০০ টাকার মাল বাকি দিলাম", customers=[("c", "Fatama")])
    assert r["customer"] is None and r["spoken_party_name"] == "রহিম"
    assert p("আমাকে ৫০০ টাকা দিয়েছে", customers=[("c", "Fatama")])["spoken_party_name"] is None
    assert p("ফাতেমাকে ৫০০ টাকা বাকি দিলাম", customers=[("c", "Fatama")])["spoken_party_name"] is None


def test_spoken_names_for_new_customer_supplier_and_product():
    r = p("বিকি এক কেজি চাল কিনেছে", customers=[("c", "Sania")], products=[("p1", "Test Rice")])
    assert r["kind"] == "sale" and r["spoken_party_name"] == "বিকি"
    assert [c["id"] for c in r["product_candidates"]] == ["p1"]  # চাল = rice, offered for selection
    r = p("করিম থেকে ১০ কেজি চিনি ৮০ টাকা করে কিনলাম", products=[("p1", "Test Rice")], suppliers=[("s", "Foton")])
    assert r["kind"] == "purchase" and r["spoken_party_name"] == "করিম" and r["spoken_product_name"] == "চিনি"
    assert p("আমি ৫ লিটার সরিষা তেল কিনলাম")["spoken_party_name"] is None
    r = p("আরমান থেকে দশ টাকা কেজি দরে পঞ্চাশ কেজি চাল কিনলাম", suppliers=[("s", "Foton")])
    assert (r["quantity"], r["unit"], r["unit_price_paisa"], r["total_paisa"]) == (50, "kg", 1000, 50000)
    assert p("২ কেজি চাল বিক্রি", products=[("p0", "চাল")])["spoken_product_name"] is None


def test_bottle_unit_price_of_one_and_several_products():
    r = p("ফাতেমা এক বোতল প্যারাসুট তেল কিনেছে একশ টাকায়", customers=[("c", "Fatama")],
          products=[("o1", "Soyabin Oil"), ("o2", "Test Oil")])
    assert (r["quantity"], r["unit"], r["unit_price_paisa"]) == (1, "bottle", 10000)
    assert r["product"] is None and r["spoken_product_name"] == "প্যারাসুট তেল"
    r = p("ফাতেমার কাছে পাঁচ পিস বিশ টাকার ডাব শ্যাম্পু বিক্রি করেছি এবং পাঁচ পিস দশ টাকার সানসিল্ক শ্যাম্পু বিক্রি করেছি",
          customers=[("c", "Fatama")])
    assert [(i["spoken_product_name"], i["quantity"], i["unit_price_paisa"]) for i in r["items"]] == [
        ("ডাব শ্যাম্পু", 5, 2000), ("সানসিল্ক শ্যাম্পু", 5, 1000)]
    assert r["total_paisa"] == 15000
    # "<n> টাকায়" after a quantity may be the whole price or one unit's: flagged for the app to check.
    r = p("ফাতেমা পাঁচ কেজি মুগ ডাল একশ টাকায় কিনেছে", customers=[("c", "Fatama")], products=[("d", "Mug Dal")])
    assert r["product"]["id"] == "d" and r["price_from_total"] and r["items"] == []
    assert p("রহিমকে ৫০০ টাকার মাল বাকি দিলাম")["total_paisa"] == 50000


def test_english_product_names_heard_in_bangla():
    products = [("o", "Soyabin Oil"), ("d", "Mug Dal"), ("dv", "Dove Shampoo"), ("s", "Sunsilk Shampoo")]
    r = p("ফাতেমার কাছে দুই পিস ডাব শ্যাম্পু আর তিন পিস সানসিল্ক শ্যাম্পু বিক্রি করেছি", products=products)
    assert [(i["product"]["id"], i["quantity"]) for i in r["items"]] == [("dv", 2), ("s", 3)]
    assert p("পাঁচ পিস ডাবসিম্পু বিক্রি করেছি", products=products)["product"]["id"] == "dv"  # run together
    shampoo = p("পাঁচ পিস শ্যাম্পু বিক্রি করেছি", products=products)  # which one? ask
    assert shampoo["product"] is None and {c["id"] for c in shampoo["product_candidates"]} == {"dv", "s"}


def test_product_ambiguity():
    products = [("p1", "মিনিকেট চাল"), ("p2", "নাজির চাল")]
    r = p("২ কেজি চাল ১৫০ টাকা করে বিক্রি করলাম", products=products)
    assert r["product"] is None and len(r["product_candidates"]) == 2 and "ambiguous_product" in r["warnings"]
    exact = p("২ কেজি চাল বিক্রি", products=[("p0", "চাল"), *products])
    assert exact["product"]["id"] == "p0"


@pytest.mark.parametrize("text", ["করিমকে পাঁচ হাজার টাকা দেবো", "করিমের কাছে ৫০০০ টাকা পাবো",
                                  "Karim ke 5000 taka debo", "I will pay Karim 500 taka"])
def test_first_person_future_is_not_a_transaction(text):
    r = p(text, customers=[("c4", "করিম"), ("k", "Karim")])
    assert r["kind"] is None and "future_intent" in r["warnings"]


def test_customer_paying_later_is_still_a_credit_sale():
    r = p("করিম ৫০০ টাকার মাল নিছে, পরে দিবে")
    assert r["kind"] == "sale" and "future_intent" not in r["warnings"]


@pytest.mark.parametrize("text, method", [
    ("করিম বিকাশে ২০০০ টাকা দিয়েছে", "MOBILE_BANKING"), ("karim rocket e 500 taka dise", "MOBILE_BANKING"),
    ("করিম নগদে ৫০০ টাকা দিল", "CASH"), ("ব্যাংকে ১০০০ টাকা জমা দিল করিম", "BANK"), ("করিম ৫০০ টাকা দিল", None),
])
def test_payment_method_only_when_spoken(text, method):
    assert p(text)["payment_method"] == method


def test_split_payment_needs_clarification():
    r = p("করিম এক হাজার নগদ আর দুই হাজার বিকাশে দিয়েছে")
    assert r["payment_method"] is None and "split_payment" in r["warnings"]


def test_credit_without_payment_means_nothing_paid():
    r = p("করিমকে ৫০০০ টাকার মাল বাকি দিলাম")
    assert (r["kind"], r["total_paisa"], r["paid_paisa"], r["due_paisa"]) == ("sale", 500000, 0, 500000)


@pytest.mark.parametrize("text, day", [
    ("আজ ৫০০ টাকা খরচ", "2026-12-22"), ("গতকাল ৫০০ টাকা খরচ", "2026-12-21"), ("গত কাল ৫০০ টাকা খরচ", "2026-12-21"),
    ("গত পরশু ৫০০ টাকা খরচ", "2026-12-20"), ("শুক্রবারে ৫০০ টাকা খরচ", "2026-12-18"),
    ("গত মঙ্গলবার ৫০০ টাকা খরচ", "2026-12-15"), ("yesterday 500 taka expense", "2026-12-21"),
    ("৫০০ টাকা খরচ", None),
])
def test_spoken_dates(text, day):
    r = p(text)
    assert r["occurred_on"] == day and "ambiguous_date" not in r["warnings"]


@pytest.mark.parametrize("text", ["আজ করিম মাল নিল, কাল দিবে ৫০০ টাকা", "আগামীকাল ৫০০ টাকা খরচ"])
def test_unclear_or_future_dates_ask(text):
    r = p(text)
    assert r["occurred_on"] is None and "ambiguous_date" in r["warnings"]


def test_audio_checks():
    speech = np.sin(np.linspace(0, 2000, 16000)).astype(np.float32) * 0.3
    check_audio(speech)
    for samples, error in ((speech[:4000], "ERR-VOICE-012"), (speech * 0.001, "ERR-VOICE-013"),
                           (np.tile(speech, 121), "ERR-VOICE-014")):
        with pytest.raises(AudioRejected) as exc:
            check_audio(samples)
        assert exc.value.error_id == error


def test_api_returns_candidates_and_clarification(client, merchant):
    a = make_customer(client, merchant, name="Rahim")
    b = make_customer(client, merchant, name="Rahima")
    r = client.post(f"{API}/voice/parse", json={"text": "Rahim ke 500 taka baki dilam bkash e"},
                    headers=merchant).json()
    data = r["extracted_data"]
    assert r["status"] == "requires_clarification" and "ERR-VOICE-011" in r["validation"]["error_ids"]
    assert data["customer"] is None and {c["id"] for c in data["customer_candidates"]} == {a["id"], b["id"]}
    assert data["payment_method"] == "MOBILE_BANKING"


def test_api_rejects_silent_audio(client, merchant, monkeypatch):
    from app.services import voice

    def silent(*_a, **_k):
        raise AudioRejected("ERR-VOICE-013")

    monkeypatch.setattr(voice, "transcribe", silent)
    r = client.post(f"{API}/voice/transcriptions", files={"audio": ("a.wav", b"RIFF0000WAVE", "audio/wav")},
                    headers=merchant)
    assert r.status_code == 422 and r.json()["error"]["id"] == "ERR-VOICE-013"


def test_ai_numbers_must_have_been_said(monkeypatch):
    from ai_services.shared import ollama
    monkeypatch.setenv("OLLAMA_ENABLED", "true")
    monkeypatch.setattr(ollama, "chat_json", lambda *_a, **_k: None)
    from ai_services.transaction_parser import parser
    monkeypatch.setattr(parser, "chat_json", lambda *_a, **_k: {
        "kind": "sale", "quantity": 3, "unit_price_taka": 999, "total_taka": 500, "paid_taka": 120})
    r = parser.parse("করিমকে চাল দিলাম 500 টাকার", [("c4", "করিম")], [], [], today=TODAY)
    assert r["total_paisa"] == 50000 and r["quantity"] is None and r["unit_price_paisa"] is None
    assert r["paid_paisa"] is None and "ai_value_not_in_text" in r["warnings"]


def test_ai_names_must_have_been_said(monkeypatch):
    from ai_services.transaction_parser import parser
    monkeypatch.setenv("OLLAMA_ENABLED", "true")
    monkeypatch.setattr(parser, "chat_json", lambda *_a, **_k: {
        "kind": "sale", "party_name": "Sania", "product_name": "Test product"})
    r = parser.parse("রহিম ৫ লিটার তেল কিনেছে", [("c5", "Sania")], [("p2", "Test product")], [], today=TODAY)
    assert r["customer"] is None and r["product"] is None and "ai_value_not_in_text" in r["warnings"]
