import os
from datetime import UTC, datetime, timedelta

import pytest

from ai_services.ocr import tesseract
from app.tests.conftest import API, fake_ocr, uid
from app.tests.test_bookkeeping import make_customer, make_product, make_supplier, sale

PNG = b"\x89PNG\r\n\x1a\n" + b"\x00" * 64


def test_voice_text_produces_draft_but_saves_nothing(client, merchant):
    c = make_customer(client, merchant, name="Rahim")
    p = make_product(client, merchant, name="Chal")
    r = client.post(f"{API}/voice/parse", json={"text": "Rahim ke 2 kg chal 150 taka kore dilam. 100 taka dise."},
                    headers=merchant).json()
    assert r["status"] == "requires_confirmation" and r["validation"]["is_valid"]
    data = r["extracted_data"]
    assert data["customer"]["id"] == c["id"] and data["product"]["id"] == p["id"]
    assert (data["quantity"], data["total_paisa"], data["paid_paisa"], data["due_paisa"]) == (2, 30000, 10000, 20000)
    assert client.get(f"{API}/transactions", headers=merchant).json() == []


def test_voice_incomplete_or_unknown_needs_clarification(client, merchant):
    r = client.post(f"{API}/voice/parse", json={"text": "৩ কেজি আলু বিক্রি করলাম"}, headers=merchant).json()
    assert r["status"] == "requires_clarification"
    assert {"ERR-VOICE-005", "ERR-VOICE-007"} <= set(r["validation"]["error_ids"])
    assert client.post(f"{API}/voice/parse", json={"text": "  "}, headers=merchant).json()["error"]["id"] == "ERR-VOICE-001"


def test_voice_audio_reports_unavailable_model_explicitly(client, merchant, monkeypatch):
    from app.services import voice
    from ai_services.transcription.whisper import TranscriptionUnavailable

    def broken(*_args, **_kw):
        raise TranscriptionUnavailable("no model")

    monkeypatch.setattr(voice, "transcribe", broken)
    r = client.post(f"{API}/voice/transcriptions", files={"audio": ("a.wav", b"RIFF0000WAVE", "audio/wav")},
                    headers=merchant)
    assert r.status_code == 503 and r.json()["error"]["id"] == "ERR-VOICE-003"
    empty = client.post(f"{API}/voice/transcriptions", files={"audio": ("a.wav", b"", "audio/wav")}, headers=merchant)
    assert empty.json()["error"]["id"] == "ERR-VOICE-001"


def test_invoice_upload_validation(client, merchant):
    r = client.post(f"{API}/invoices", files={"image": ("x.png", b"GIF89a....", "image/png")}, headers=merchant)
    assert r.status_code == 415 and r.json()["error"]["id"] == "ERR-OCR-002"
    r = client.post(f"{API}/invoices", files={"image": ("x.pdf", b"%PDF-1.4 broken", "application/pdf")},
                    headers=merchant)
    assert r.status_code == 422 and r.json()["error"]["id"] == "ERR-OCR-004"
    big = PNG + b"\x00" * (10 * 1024 * 1024)
    r = client.post(f"{API}/invoices", files={"image": ("x.png", big, "image/png")}, headers=merchant)
    assert r.status_code == 413 and r.json()["error"]["id"] == "ERR-OCR-003"


def test_invoice_ocr_requires_confirmation_before_purchase(client, merchant, monkeypatch):
    s = make_supplier(client, merchant)
    p = make_product(client, merchant, name="Sugar", stock=0)
    lines = ["Dhaka Traders", "Invoice No: INV-778", "Date: 28/11/2026", "Sugar 10 95 950", "Total 950"]
    from app.services import invoices
    monkeypatch.setattr(invoices, "ocr_image", fake_ocr(lines, 0.91))
    r = client.post(f"{API}/invoices", files={"image": ("inv.png", PNG, "image/png")}, headers=merchant)
    assert r.status_code == 201, r.text
    inv = r.json()
    assert (inv["status"], inv["invoice_number"], inv["invoice_date"], inv["verified"]) == (
        "EXTRACTED", "INV-778", "2026-11-28", False)
    assert inv["lines"] == [{"product_name": "Sugar", "quantity": 10, "unit_price_paisa": 9500, "total_paisa": 95000,
                             "unit": None, "total_source": "written", "matched_product_id": p["id"],
                             "candidates": [], "expected_total_paisa": None}]
    # Extraction alone changes no stock.
    assert client.get(f"{API}/products/{p['id']}", headers=merchant).json()["stock"] == 0
    confirm = {"invoice_number": "INV-778", "invoice_date": "2026-11-28", "transaction": {
        "id": uid(), "supplier_id": s["id"], "paid_paisa": 0,
        "items": [{"product_id": p["id"], "quantity": 10, "unit_price_paisa": 9000}]}}  # merchant-corrected price
    done = client.post(f"{API}/invoices/{inv['id']}/confirm", json=confirm, headers=merchant)
    assert done.status_code == 201 and done.json()["source"] == "ocr"
    assert client.get(f"{API}/products/{p['id']}", headers=merchant).json()["stock"] == 10
    assert client.get(f"{API}/suppliers/{s['id']}", headers=merchant).json()["outstanding_paisa"] == 90000
    assert client.get(f"{API}/invoices/{inv['id']}", headers=merchant).json()["verified"] is True
    assert client.post(f"{API}/invoices/{inv['id']}/reject", headers=merchant).status_code == 409


def test_invoice_reject_saves_nothing(client, merchant, monkeypatch):
    from app.services import invoices
    monkeypatch.setattr(invoices, "ocr_image", fake_ocr(["Shop", "Invoice 12", "Rice 1 50"], 0.5))
    inv = client.post(f"{API}/invoices", files={"image": ("i.png", PNG, "image/png")}, headers=merchant).json()
    assert client.post(f"{API}/invoices/{inv['id']}/reject", headers=merchant).json()["status"] == "REJECTED"
    assert client.get(f"{API}/transactions", headers=merchant).json() == []


def test_insights_need_data_then_use_real_records(client, merchant):
    r = client.get(f"{API}/insights", headers=merchant)
    assert r.status_code == 422 and r.json()["error"]["id"] == "ERR-AI-002"
    assert client.get(f"{API}/finance/cash-flow-forecast", headers=merchant).json()["error"]["id"] == "ERR-FIN-004"
    c = make_customer(client, merchant)
    p = make_product(client, merchant, stock=3, minimum=2)
    sale(client, merchant, p["id"], 2, 6000, 2000, c["id"])
    items = client.get(f"{API}/insights", params={"lang": "en"}, headers=merchant).json()
    by_id = {i["id"]: i for i in items}
    assert "low_stock" in by_id and "Rice" in by_id["low_stock"]["description"]
    assert "customer_dues" in by_id and by_id["customer_dues"]["is_estimate"] is False
    bn = client.get(f"{API}/insights", headers=merchant).json()
    assert any("মজুদ" in i["title"] for i in bn)


def test_notifications_from_records(client, merchant):
    c = make_customer(client, merchant, due=5000)
    p = make_product(client, merchant, stock=1, minimum=2)
    rows = client.get(f"{API}/notifications", headers=merchant).json()
    assert {(n["type"], n["target_id"]) for n in rows} == {("customer_due", c["id"]), ("low_stock", p["id"])}
    assert len(client.get(f"{API}/notifications", headers=merchant).json()) == 2  # no duplicates on refresh
    read = client.post(f"{API}/notifications/{rows[0]['id']}/read", headers=merchant).json()
    assert read["read_at"] is not None


def test_sync_snapshot_stores_notifications(client, merchant):
    c = make_customer(client, merchant, due=5000)
    client.get(f"{API}/sync/snapshot", headers=merchant)
    client.get(f"{API}/sync/snapshot", headers=merchant)  # no duplicates on the next sync
    rows = client.get(f"{API}/notifications", params={"refresh": False}, headers=merchant).json()
    assert [(n["type"], n["target_id"]) for n in rows] == [("customer_due", c["id"])]


def test_resolved_notifications_are_removed(client, merchant):
    p = make_product(client, merchant, stock=1, minimum=2)
    assert [n["type"] for n in client.get(f"{API}/notifications", headers=merchant).json()] == ["low_stock"]
    r = client.post(f"{API}/products/stock-adjustments", json={"product_id": p["id"], "quantity_change": 5,
                                                     "reason": "restock"}, headers=merchant)
    assert r.status_code == 201
    assert client.get(f"{API}/notifications", headers=merchant).json() == []


def test_ocr_field_extraction_rules():
    fields = tesseract.extract_fields(["মেসার্স করিম স্টোর", "চালান নং: ৪৫৬", "তারিখ: ০১-১১-২০২৬",
                                       "চিনি ১০ ৯৫ ৯৫০", "ডাল 5 120", "মোট ১৫৫০"])
    assert fields["supplier_name"] == "মেসার্স করিম স্টোর"
    assert fields["invoice_number"] == "456" and fields["invoice_date"] == "2026-11-01"
    assert [(l["product_name"], l["quantity"], l["unit_price_paisa"]) for l in fields["lines"]] == [
        ("চিনি", 10, 9500), ("ডাল", 5, 12000)]
    assert fields["total_paisa"] == 155000


@pytest.mark.models
@pytest.mark.skipif(os.environ.get("RUN_MODEL_TESTS") != "1", reason="set RUN_MODEL_TESTS=1 to run real models")
def test_real_tesseract_reads_bangla_english_invoice():
    from pathlib import Path

    image = Path(__file__).parent / "fixtures" / "invoice_bn_en.png"  # rendered, not a real scan
    lines, confidence = tesseract.read_lines(str(image))
    fields = tesseract.extract_fields(lines)
    assert (fields["supplier_name"], fields["invoice_number"], fields["invoice_date"]) == (
        "Dhaka Traders", "INV-42", "2026-11-28")
    assert [(l["product_name"], l["quantity"]) for l in fields["lines"]] == [("Sugar", 10), ("চিনি", 5)]
    assert fields["total_paisa"] == 140000 and confidence > 0.8


def test_voice_supports_customer_payment_supplier_payment_and_stock_adjust(client, merchant):
    c = make_customer(client, merchant, name="Karim")
    s = make_supplier(client, merchant, name="Dhaka Traders")
    p = make_product(client, merchant, name="Chal")

    r1 = client.post(f"{API}/voice/parse", json={"text": "Karim 500 taka joma dise"}, headers=merchant).json()
    assert r1["status"] == "requires_confirmation"
    assert r1["extracted_data"]["kind"] == "customer_payment"
    assert r1["extracted_data"]["customer"]["id"] == c["id"]
    assert r1["extracted_data"]["paid_paisa"] == 50000

    r2 = client.post(f"{API}/voice/parse", json={"text": "Dhaka Traders ke 1000 taka porishodh korlam"}, headers=merchant).json()
    assert r2["status"] == "requires_confirmation"
    assert r2["extracted_data"]["kind"] == "supplier_payment"
    assert r2["extracted_data"]["customer"]["id"] == s["id"]
    assert r2["extracted_data"]["paid_paisa"] == 100000

    r3 = client.post(f"{API}/voice/parse", json={"text": "5 kg Chal nosto hoise"}, headers=merchant).json()
    assert r3["status"] == "requires_confirmation"
    assert r3["extracted_data"]["kind"] == "stock_adjust"
    assert r3["extracted_data"]["product"]["id"] == p["id"]
    assert r3["extracted_data"]["quantity"] == 5

    r4 = client.post(f"{API}/voice/parse", json={"text": "Karim 1 kg Chal kince 60 taka diye"}, headers=merchant).json()
    assert r4["status"] == "requires_confirmation"
    assert r4["extracted_data"]["kind"] == "sale"
    assert r4["extracted_data"]["customer"]["id"] == c["id"]
    assert r4["extracted_data"]["product"]["id"] == p["id"]
    assert (r4["extracted_data"]["quantity"], r4["extracted_data"]["total_paisa"], r4["extracted_data"]["paid_paisa"]) == (1, 6000, 6000)


def test_insights_that_need_history(client, merchant):
    """Sales and expense trends, unsold products and the cash shortfall appear once older records exist."""
    def record(days_ago, **body):
        at = (datetime.now(UTC) - timedelta(days=days_ago)).isoformat()
        r = client.post(f"{API}/transactions", json={"id": uid(), "occurred_at": at, **body}, headers=merchant)
        assert r.status_code == 201, r.text

    def sell(days_ago, product, price):
        record(days_ago, kind="sale", paid_paisa=price,
               items=[{"product_id": product["id"], "quantity": 1, "unit_price_paisa": price}])

    def spend(days_ago, amount):
        record(days_ago, kind="expense", expense_category="Rent", expense_amount_paisa=amount, paid_paisa=amount)

    rice, soap = make_product(client, merchant), make_product(client, merchant, name="Soap")
    sell(1, rice, 6000)
    spend(1, 5000)
    # One day of records: nothing to compare with yet.
    assert client.get(f"{API}/insights", headers=merchant).json()["error"]["id"] == "ERR-AI-002"

    sell(25, soap, 6000)
    sell(10, rice, 12000)
    spend(10, 2000)
    spend(20, 115000)  # opening cash is 100000: almost nothing is left
    items = {i["id"]: i for i in client.get(f"{API}/insights", params={"lang": "en"}, headers=merchant).json()}
    assert items["sales_trend"]["supporting_metric"] == "-50%"
    assert "50.00" in items["expense_trend"]["description"]
    assert items["dead_stock"]["description"] == "Soap"
    assert items["cash_flow"]["is_estimate"] is True
