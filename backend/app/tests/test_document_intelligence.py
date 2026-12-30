"""Document type, image quality and rotation, source regions, vision fallback and voice-about-a-document rules."""
import shutil
import subprocess

import numpy as np
import pytest

from ai_services.ocr import image as image_ocr
from ai_services.ocr.classify import classify
from ai_services.ocr.tesseract import extract_fields
from app.tests.conftest import API, fake_ocr, uid
from app.tests.test_bookkeeping import make_product, make_supplier
from app.tests.test_invoice_rules import make_pdf

PNG = b"\x89PNG\r\n\x1a\n" + b"\x00" * 64
needs_tools = pytest.mark.skipif(not all(shutil.which(t) for t in ("tesseract", "pdftoppm", "ffmpeg", "ffprobe")),
                                 reason="tesseract, poppler and ffmpeg are needed")


@pytest.mark.parametrize("lines, kind", [
    (["Rahman Traders", "Invoice No: 12", "Rice 10 70 700"], "PURCHASE_INVOICE"),
    (["রহমান ট্রেডার্স", "চালান নং ১২", "চাল ১০ ৭০ ৭০০"], "PURCHASE_INVOICE"),  # চালান = invoice here
    (["Rahman Traders", "QUOTATION", "Rice 10 70 700"], "QUOTATION"),
    (["Rahman Traders", "Quotation / Bill No 7"], "QUOTATION"),
    (["Rahman Traders", "Purchase Order", "PO No: 55"], "PURCHASE_ORDER"),
    (["Rahman Traders", "Delivery Challan No 4", "Rice 10 bag"], "DELIVERY_CHALLAN"),
    (["Money Receipt", "Received with thanks from Karim Tk 500"], "PAYMENT_RECEIPT"),
    (["bKash", "Send Money", "TrxID 9A7B6C", "Amount Tk 500"], "MOBILE_FINANCIAL_STATEMENT"),
    (["Rahman Traders", "Invoice 12", "Pay by bKash 01712345678"], "PURCHASE_INVOICE"),  # wallet word only
    (["DESCO Electricity Bill", "Amount 1200"], "EXPENSE_RECEIPT"),
    (["Statement of Account", "Opening Balance 5000"], "BANK_STATEMENT"),
    (["Karim Store", "Invoice No 9", "Rice 1 70 70"], "SALES_INVOICE"),  # the shop's own name in the header
    (["just some words", "1 2 3"], "UNKNOWN"),
])
def test_document_types(lines, kind):
    assert classify(lines, shop_name="Karim Store")["type"] == kind


def test_conflicting_kinds_are_unknown_with_both_candidates():
    result = classify(["Quotation", "Purchase Order No 5"])
    assert result["type"] == "UNKNOWN" and set(result["candidates"]) == {"QUOTATION", "PURCHASE_ORDER"}


def test_unsure_digits_keep_every_reading_and_no_value():
    f = extract_fields(["Rahman Traders", "Rice 10 70 700", "Total [1500|15000]"])
    assert f["total_paisa"] is None and "uncertain_value" in f["warnings"]
    assert f["uncertain"] == [{"line": 2, "options": ["1500", "15000"]}]


def test_quality_measures():
    rng = np.random.default_rng(1)
    sharp = (rng.random((900, 900)) > 0.5).astype(np.uint8) * 255
    assert image_ocr.quality(sharp)["issues"] == []
    assert "too_dark" in image_ocr.quality((sharp * 0.15).astype(np.uint8))["issues"]
    assert "blank" in image_ocr.quality(np.full((900, 900), 255, np.uint8))["issues"]
    blurred = np.full((900, 900), 120, np.uint8)
    blurred[:, 450:] = 160  # one soft edge, nothing readable
    assert "blurry" in image_ocr.quality(blurred)["issues"]
    assert "too_small" in image_ocr.quality(sharp[:200, :200])["issues"]


def test_unrotate_box_round_trip():
    original = np.zeros((40, 100), np.uint8)
    original[5:15, 60:90] = 1  # box x=60 y=5 w=30 h=10
    for turns in range(4):
        turned = np.rot90(original, turns)
        ys, xs = np.nonzero(turned)
        box = [int(xs.min()), int(ys.min()), int(np.ptp(xs)) + 1, int(np.ptp(ys)) + 1]
        assert image_ocr.unrotate_box(box, turns, turned.shape[1], turned.shape[0]) == [60, 5, 30, 10]


@needs_tools
def test_real_photo_pipeline_fixes_rotation_and_reports_original_boxes(tmp_path):
    pdf = tmp_path / "inv.pdf"
    pdf.write_bytes(make_pdf([["Rahman Traders", "Invoice No: INV-1024", "Rice 10 70 700", "Total 700"]]))
    subprocess.run(["pdftoppm", "-r", "150", "-png", "-singlefile", str(pdf), str(tmp_path / "page")], check=True)
    upright = image_ocr.decode_gray(str(tmp_path / "page.png"))
    turned = np.rot90(upright, 1)  # photo taken sideways
    sideways = tmp_path / "sideways.pgm"
    sideways.write_bytes(f"P5\n{turned.shape[1]} {turned.shape[0]}\n255\n".encode() + turned.tobytes())
    read = image_ocr.ocr_image(str(sideways))
    assert read["preprocessing"]["rotation"] == 90 and (read["width"], read["height"]) == turned.shape[::-1]
    fields = extract_fields(read["lines"])
    assert fields["invoice_number"] == "INV-1024" and fields["total_paisa"] == 70000
    x, y, w, h = read["boxes"][fields["sources"]["total_paisa"]]["box"]
    assert 0 <= x and x + w <= turned.shape[1] and 0 <= y and y + h <= turned.shape[0]
    assert h > w  # the text line runs vertically in the sideways original


def _upload(client, headers, ocr, monkeypatch):
    from app.services import invoices
    monkeypatch.setattr(invoices, "ocr_image", ocr)
    return client.post(f"{API}/invoices", files={"image": ("i.png", PNG, "image/png")}, headers=headers)


def test_regions_point_at_the_line_each_value_came_from(client, merchant, monkeypatch):
    lines = ["Rahman Traders", "Invoice No: INV-9", "Rice 10 70 700", "Total 700"]
    inv = _upload(client, merchant, fake_ocr(lines, 0.9), monkeypatch).json()
    assert inv["document_type"] == "PURCHASE_INVOICE" and inv["reader"] == "tesseract"
    assert (inv["image_width"], inv["image_height"]) == (1000, 1400)
    regions = inv["regions"]
    assert regions["total_paisa"]["text"] == "Total 700" and regions["total_paisa"]["box"] == [10, 60, 300, 18]
    assert regions["invoice_number"]["line"] == 1 and [r["line"] for r in regions["lines"]] == [2]


def test_unreadable_blurry_photo_says_retake(client, merchant, monkeypatch):
    blurry = fake_ocr([], 0.0)
    read = blurry()
    read["preprocessing"]["quality"]["issues"] = ["blurry"]
    r = _upload(client, merchant, lambda *_a, **_k: read, monkeypatch)
    assert r.status_code == 422 and r.json()["error"]["id"] == "ERR-OCR-017"


def test_vision_model_reads_when_tesseract_cannot_and_everything_needs_review(client, merchant, monkeypatch):
    from app.services import invoices
    monkeypatch.setattr(invoices, "transcribe_image", lambda *_a, **_k: ([
        "Karim Traders", "Invoice No 77", "চাল ১০ ৭০ ৭০০", "Total [700|760]"], []))
    inv = _upload(client, merchant, fake_ocr(["~~", "#"], 0.2), monkeypatch).json()
    assert inv["reader"].startswith("vision/") and "read_by_vision_ai" in inv["warnings"]
    assert inv["invoice_number"] == "77" and inv["total_paisa"] is None  # undecided total stays empty
    assert inv["regions"]["uncertain"][0]["options"] == ["700", "760"]
    assert inv["regions"]["invoice_number"]["box"] is None  # no invented geometry


def test_quotation_cannot_be_saved_as_purchase_unless_the_merchant_says_so(client, merchant, monkeypatch):
    s = make_supplier(client, merchant)
    p = make_product(client, merchant, name="Sugar", stock=0)
    inv = _upload(client, merchant, fake_ocr(["Dhaka Traders", "QUOTATION No: Q-5", "Sugar 10 95 950"], 0.9),
                  monkeypatch).json()
    assert inv["document_type"] == "QUOTATION"
    body = {"invoice_number": "Q-5", "invoice_date": "2026-11-28", "transaction": {
        "id": uid(), "supplier_id": s["id"], "paid_paisa": 0,
        "items": [{"product_id": p["id"], "quantity": 10, "unit_price_paisa": 9500}]}}
    r = client.post(f"{API}/invoices/{inv['id']}/confirm", json=body, headers=merchant)
    assert r.status_code == 422 and r.json()["error"]["id"] == "ERR-OCR-016"
    assert client.get(f"{API}/products/{p['id']}", headers=merchant).json()["stock"] == 0
    r = client.post(f"{API}/invoices/{inv['id']}/confirm", json={**body, "document_type": "PURCHASE_INVOICE"},
                    headers=merchant)
    assert r.status_code == 201


def test_voice_about_an_invoice_pays_part_and_flags_disagreements(client, merchant, monkeypatch):
    make_supplier(client, merchant, name="রহিম ট্রেডার্স")
    lines = ["রহিম ট্রেডার্স", "চালান নং ১২", "চাল ১০০ ১২০ ১২০০০", "সর্বমোট ১২০০০"]
    inv = _upload(client, merchant, fake_ocr(lines, 0.9), monkeypatch).json()
    said = client.post(f"{API}/invoices/{inv['id']}/voice", headers=merchant, data={
        "text": "এটা রহিম ট্রেডার্সের বিল। আজকে দুই হাজার টাকা বিকাশে দিয়েছি, বাকি পরে দেব।"}).json()
    voice = said["voice"]
    assert (voice["paid_paisa"], voice["due_paisa"], voice["payment_method"]) == (200000, 1000000, "MOBILE_BANKING")
    assert voice["conflicts"] == [] and voice["supplier"]["name"] == "রহিম ট্রেডার্স"
    assert said["total_paisa"] == 1200000  # the document's amount is untouched

    disagree = client.post(f"{API}/invoices/{inv['id']}/voice", headers=merchant,
                           data={"text": "দশ হাজার টাকার বিল, পাঁচশ টাকা দিলাম"}).json()["voice"]
    assert {"field": "total_paisa", "document": 1200000, "voice": 1000000} in disagree["conflicts"]
    assert disagree["due_paisa"] is None  # no due while the total is disputed


def test_voice_about_an_invoice_from_audio(client, merchant, monkeypatch):
    from app.services import voice
    monkeypatch.setattr(voice, "transcribe", lambda *_a, **_k: {"text": "সব বাকি", "confidence": 0.9,
                                                                 "language": "bn", "duration_s": 1.0})
    inv = _upload(client, merchant, fake_ocr(["Shop", "Invoice 3", "Rice 1 50 50", "Total 50"], 0.9),
                  monkeypatch).json()
    r = client.post(f"{API}/invoices/{inv['id']}/voice", headers=merchant,
                    files={"audio": ("v.webm", b"\x1aE\xdf\xa3fake", "audio/webm")})
    assert r.status_code == 200, r.text
    assert (r.json()["voice"]["paid_paisa"], r.json()["voice"]["due_paisa"]) == (0, 5000)
    empty = client.post(f"{API}/invoices/{inv['id']}/voice", headers=merchant, data={"text": "  "})
    assert empty.json()["error"]["id"] == "ERR-VOICE-001"
