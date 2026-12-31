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
    # "<name>র/এর কাছে ... বিক্রি", incl. a name Whisper split in two.
    assert p("রহিমের কাছে ২ কেজি চাল বিক্রি করলাম", customers=[("c", "Fatama")])["spoken_party_name"] == "রহিম"
    assert p("মুন তাহার কাছে এক কেজি চাল বিক্রি করলাম", products=[("p0", "চাল")])["spoken_party_name"] == "মুন তাহা"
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
    r = p("দুই কেজি চাল ও এক পিস ক্যাটফুট বিক্রি করলাম", products=[("r", "চাল"), ("c", "cat food")])
    assert [i["product"]["id"] for i in r["items"]] == ["r", "c"]  # "food" heard as ফুট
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


def test_bangla_hundreds_and_heard_variants():
    """Transcripts from real Bangla speech that used to parse wrong."""
    r = p("তিন কেজি চিনি তিনশ নব্বই টাকা বিক্রি")
    assert r["total_paisa"] == 39000
    assert p("দুই লিটার সয়াবিন তেল তিনশ সত্তর টাকায় বিক্রি করলাম")["total_paisa"] == 37000
    assert p("গতকাল দশ কেজি চিনি কিনলাম একশ দশ টাকা কেজি")["unit_price_paisa"] == 11000
    assert p("সাড়ে তিনশো টাকার চাল বিক্রি")["total_paisa"] == 35000
    assert p("দেড়শো টাকার চাল বিক্রি")["total_paisa"] == 15000
    assert p("আড়াইশো টাকার চাল বিক্রি")["total_paisa"] == 25000
    assert p("২০০ ৫ কেজি চাল বিক্রি")["quantity"] == 5  # digits never merge
    # আলি = আলী: long/short vowel is a spelling choice.
    r = p("হাসান আলিকে দুই কেজি চিনি বাকিতে দিলাম", customers=[("h", "হাসান আলী")])
    assert r["customer"]["id"] == "h"
    # A closing "দিল" heard as "দিন" is still the payment; "২ দিন পরে" is not.
    r = p("পাঁচ কেজি চাল আটাত্তর টাকা কেজি দরে বিক্রি করলাম দুইশ টাকা দিন")
    assert r["paid_paisa"] == 20000
    assert p("৫০০ টাকা দিন পরে দিবে বলেছে")["paid_paisa"] is None


def test_bangla_speech_finds_english_and_banglish_names():
    """Whatever script the shop saved a name in, Bangla speech finds it, and never picks a wrong record."""
    pairs = [("রুপচাঁদা", "Rupchanda"), ("টেস্ট রাইস", "Test Rice"), ("টেস্ট অয়েল", "Test Oil"),
             ("সানিয়া", "Sania"), ("মিতু", "Mitu"), ("শিফু", "Shifu"), ("তীর আটা", "Teer Atta"),
             ("প্রাণ চানাচুর", "Pran Chanachur"), ("ডিটারজেন্ট", "Detergent"), ("জিঞ্জার", "Ginger"),
             ("সিটি গ্রুপ", "City Group"), ("এসিআই", "ACI"), ("সেভেন আপ", "7 Up"), ("কোলগেট", "Colgate"),
             ("মুন তাহা", "Muntaha"), ("ডিম", "Egg"), ("টেস্ট কাস্টমার এক", "Test Customer 1")]
    names = [(n, n) for _, n in pairs] + [("Hasan", "Hasan"), ("Rahman Traders", "Rahman Traders")]
    for spoken, saved in pairs:
        r = p(f"{spoken} বিক্রি", customers=[], products=names)
        assert (r["product"] or {}).get("name") == saved, spoken
    # Same consonants (হাসান / Hossain): never a silent pick of the wrong one; asked when close.
    for spoken in ("হাসান", "হোসেন"):
        r = p(f"{spoken} বিক্রি", customers=[], products=names + [("Hossain", "Hossain")])
        assert r["product"] is None or r["product"]["name"] == {"হাসান": "Hasan", "হোসেন": "Hossain"}[spoken]
    assert p("রহিম বিক্রি", customers=[], products=names)["product"] is None


def test_only_money_handed_over_is_flagged_for_stock_price():
    # "নিল" = the customer took it: a sale. Only the ৳200 handed over was said, so the app prices from stock.
    r = p("জুনায়েদ দুই কেজি চাল নিল দুইশ টাকা দিল", customers=[], products=[("c", "চাল")])
    assert (r["kind"], r["paid_paisa"], r["total_from_paid"]) == ("sale", 20000, True)
    r = p("মুন তাহা দুই কেজি চাল নিল দুইশ টাকা দিল", customers=[], products=[("c", "চাল")])
    assert r["spoken_party_name"] == "মুন তাহা"  # name heard as two words
    r = p("মুন তাহা দুই কেজি চাল নিল", customers=[("m", "মুনতাহা")], products=[("c", "চাল")])
    assert r["customer"]["id"] == "m"  # and still finds the saved customer
    assert p("দুই কেজি চাল ২০০ টাকায় বিক্রি", products=[("c", "চাল")]).get("total_from_paid") is None


def test_money_handed_over_is_not_a_line_price_in_a_bill():
    r = p("মুন্তাহা এক লিটার টেস্ট অয়েল ও এক কেজি চাল কিনল দুশো টাকা দিল", customers=[],
          products=[("o", "Test Oil"), ("c", "চাল")])
    assert [(i["product"]["id"], i["unit_price_paisa"]) for i in r["items"]] == [("o", None), ("c", None)]
    assert (r["kind"], r["paid_paisa"], r["spoken_party_name"]) == ("sale", 20000, "মুন্তাহা")
    # A count with no unit ("একটি ক্যাটফোট") is still a line of the bill, in pieces.
    r = p("যুক্তা একটি ক্যাটফোট ও এক কেজি চাল কিনল দুইশ টাকা দিল", customers=[],
          products=[("cf", "cat food"), ("c", "চাল")])
    assert [(i["product"]["id"], i["quantity"], i["unit"]) for i in r["items"]] == [("cf", 1, "piece"), ("c", 1, "kg")]


def test_bill_lines_without_a_joining_word_and_near_misses():
    products = [("cf", "cat food"), ("c", "চাল"), ("d", "Dove Shampoo")]
    # No "ও/আর" between the products: each "<qty> <unit>" starts a line.
    r = p("চুক্তা এক পিস ক্যাটফুট নিল এক কেজি চাল নিল দুইশ টাকা দিল", customers=[], products=products)
    assert [(i["product"]["id"], i["unit"]) for i in r["items"]] == [("cf", "piece"), ("c", "kg")]
    assert r["paid_paisa"] == 20000
    r = p("রহিম দুই কেজি চাল তিন পিস ডাব শ্যাম্পু আর একটা ক্যাট ফুড নিল পাঁচশো টাকা দিল", customers=[], products=products)
    assert [(i["product"]["id"], i["quantity"]) for i in r["items"]] == [("c", 2), ("d", 3), ("cf", 1)]
    # Heard slightly wrong ("ক্যাটফোর্ড"): offered, so no duplicate product is created.
    r = p("যুক্ত একটি ক্যাটফোর্ড ও এক কেজি চাল নিল দুইশ টাকা দিল", customers=[], products=products)
    assert [c["id"] for c in r["items"][0]["product_candidates"]] == ["cf"]
    # "২ দিন পরে" is not a product line.
    assert p("২ কেজি চাল বিক্রি ২ দিন পরে টাকা দিবে", products=products)["items"] == []


def test_dal_is_dal_and_mug_dal_is_mug_dal():
    both = [("d", "ডাল"), ("m", "Mug Dal")]
    assert p("এক কেজি ডাল বিক্রি", products=both)["product"]["id"] == "d"
    assert p("এক কেজি মুগ ডাল বিক্রি", products=both)["product"]["id"] == "m"  # the fuller name wins
    # Only "Mug Dal" in stock: "ডাল" is offered as a choice but marked partial, so the app adds ডাল instead.
    r = p("এক কেজি ডাল বিক্রি", products=[("m", "Mug Dal")])
    assert r["product"] is None and r["spoken_product_name"] == "ডাল"
    assert [(c["id"], c["score"] < 0.7) for c in r["product_candidates"]] == [("m", True)]


def test_banglish_word_finds_a_bangla_product():
    products = [("p1", "চিনি"), ("p2", "চাল"), ("p3", "তেল")]
    assert parse("karim ke 2 kg chini 240 taka", [], products)["product"]["id"] == "p1"
    assert parse("1 kg tel bikri 180 taka", [], products)["product"]["id"] == "p3"


def test_due_paid_off_is_a_payment_not_new_due():
    customers = [("c1", "হাসান আলী")]
    for text in ("হাসান আলী ৫০০ টাকা বাকি দিল", "hasan ali 500 taka baki dilo"):
        r = parse(text, customers, [])
        assert (r["kind"], r["customer"]["id"], r["paid_paisa"]) == ("customer_payment", "c1", 50000)
    # The shop giving on credit is still a credit sale.
    r = parse("রহিমকে ২ কেজি চিনি বাকি দিলাম ২৪০ টাকা", [("c2", "রহিম")], [("p1", "চিনি")])
    assert (r["kind"], r["paid_paisa"], r["due_paisa"]) == ("sale", 0, 24000)


def test_payment_from_unknown_customer_keeps_the_name():
    r = parse("জামাল ৫০০ টাকা জমা দিল", [("c2", "রহিম")], [])
    assert (r["kind"], r["customer"], r["spoken_party_name"]) == ("customer_payment", None, "জামাল")


def test_broken_or_non_audio_file_is_rejected_not_unavailable(client, merchant):
    # Real ffmpeg decode, no Whisper needed: a bad file is the client's (422), not a service outage (503).
    r = client.post(f"{API}/voice/transcriptions", files={"audio": ("a.txt", b"hello not audio", "text/plain")},
                    headers=merchant)
    assert r.status_code == 422 and r.json()["error"]["id"] == "ERR-VOICE-017"
