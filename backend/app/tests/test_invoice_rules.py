"""Invoice OCR safety rules: no invented values, arithmetic checked, duplicates flagged/blocked, PDFs read locally."""
import shutil

import pytest

from ai_services.ocr import pdf as pdf_ocr
from ai_services.ocr import tesseract
from ai_services.ocr.tesseract import extract_fields, extract_fields_with_llm
from app.tests.conftest import API, fake_ocr, uid
from app.tests.test_bookkeeping import make_product, make_supplier

PNG = b"\x89PNG\r\n\x1a\n" + b"\x00" * 64
needs_poppler = pytest.mark.skipif(shutil.which("pdftotext") is None, reason="poppler-utils not installed")


@pytest.fixture(autouse=True)
def no_live_llm(monkeypatch):
    monkeypatch.setenv("OLLAMA_ENABLED", "false")  # tests that want an LLM answer patch chat_json directly


def make_pdf(pages: list[list[str]]) -> bytes:
    """Smallest valid PDF with selectable Helvetica text, one list of lines per page."""
    objects = ["<< /Type /Catalog /Pages 2 0 R >>", "", "<< /Type /Font /Subtype /Type1 /BaseFont /Helvetica >>"]
    kids = []
    for lines in pages:
        text = " T* ".join(f"({line}) Tj" for line in lines)
        stream = f"BT /F1 12 Tf 14 TL 50 750 Td {text} ET".encode()
        objects.append(f"<< /Length {len(stream)} >>\nstream\n{stream.decode()}\nendstream")
        objects.append(f"<< /Type /Page /Parent 2 0 R /MediaBox [0 0 612 792] /Contents {len(objects)} 0 R "
                       "/Resources << /Font << /F1 3 0 R >> >> >>")
        kids.append(f"{len(objects)} 0 R")
    objects[1] = f"<< /Type /Pages /Kids [{' '.join(kids)}] /Count {len(kids)} >>"
    out, offsets = bytearray(b"%PDF-1.4\n"), []
    for i, body in enumerate(objects, 1):
        offsets.append(len(out))
        out += f"{i} 0 obj\n{body}\nendobj\n".encode()
    xref = len(out)
    out += f"xref\n0 {len(objects) + 1}\n0000000000 65535 f \n".encode()
    out += "".join(f"{o:010d} 00000 n \n" for o in offsets).encode()
    out += f"trailer\n<< /Size {len(objects) + 1} /Root 1 0 R >>\nstartxref\n{xref}\n%%EOF\n".encode()
    return bytes(out)


@pytest.mark.parametrize("noise", ["Phone 01712 345678", "Mobile: 01712-345678", "Paid 200", "Due 500",
                                   "Change 50", "Tel 01812 000111"])
def test_contact_and_payment_lines_are_never_items(noise):
    f = extract_fields(["Rahman Traders", noise, "Rice 10 70 700", "Total 700"])
    assert [line["product_name"] for line in f["lines"]] == ["Rice"]


def test_grand_total_beats_a_later_subtotal():
    f = extract_fields(["Shop", "Grand Total 735", "Rice 10 70 700", "Sub Total 700"])
    assert (f["total_paisa"], f["subtotal_paisa"]) == (73500, 70000)
    assert "lines_total_mismatch" not in f["warnings"]  # lines are checked against the subtotal


def test_only_a_subtotal_is_not_a_total():
    f = extract_fields(["Shop", "Rice 10 70 700", "Subtotal 700"])
    assert f["total_paisa"] is None and "only_subtotal_found" in f["warnings"]


def test_arithmetic_is_reported_not_fixed():
    f = extract_fields(["Shop", "Rice 10 70 700", "Oil 5 180 900", "Total 1200"])
    assert f["total_paisa"] == 120000 and "lines_total_mismatch" in f["warnings"]
    bad_line = extract_fields(["Shop", "Rice 10 70 750", "Total 750"])
    # Kept as written, the worked-out amount beside it: the merchant decides.
    assert [(i["total_paisa"], i["expected_total_paisa"]) for i in bad_line["lines"]] == [(75000, 70000)]
    assert "line_arithmetic_mismatch" in bad_line["warnings"]


def test_paid_and_due_stay_unknown_unless_printed():
    none = extract_fields(["Shop", "Rice 10 70 700", "Total 700"])
    assert (none["paid_paisa"], none["due_paisa"]) == (None, None)
    some = extract_fields(["Shop", "Rice 10 70 700", "Total 700", "Paid 200", "Due 400"])
    assert (some["paid_paisa"], some["due_paisa"]) == (20000, 40000) and "due_mismatch" in some["warnings"]
    over = extract_fields(["Shop", "Total 700", "Paid 900"])
    assert "paid_exceeds_total" in over["warnings"]


def test_invoice_number_needs_a_digit_and_bangla_digits_work():
    assert extract_fields(["Shop", "Bill To: Karim Store", "Total 5"])["invoice_number"] == ""
    f = extract_fields(["রহমান ট্রেডার্স", "চালান নং: ১০২৪", "চাল ১০ ৭০ ৭০০", "সর্বমোট ১,৭০০.০০"])
    assert (f["invoice_number"], f["total_paisa"], f["lines"][0]["total_paisa"]) == ("1024", 170000, 70000)


def test_ai_values_not_printed_in_the_document_are_dropped(monkeypatch):
    lines = ["Rahman Traders", "Rice ten kg seventy", "Total seven hundred"]
    monkeypatch.setattr(tesseract, "chat_json", lambda *_a, **_k: {
        "supplier_name": "Invented Supplier", "invoice_number": "INV-999", "total_taka": 700,
        "lines": [{"product_name": "Rice", "quantity": 10, "unit_price_taka": 70, "total_taka": 700}]})
    f = extract_fields_with_llm(lines)
    assert f["total_paisa"] is None and f["lines"] == [] and f["invoice_number"] == ""
    assert "ai_value_not_in_document" in f["warnings"]


def test_ai_values_that_are_printed_are_kept_and_marked(monkeypatch):
    lines = ["Rahman Traders", "Rice: qty 10 @ 70", "Amount payable 700"]
    monkeypatch.setattr(tesseract, "chat_json", lambda *_a, **_k: {
        "total_taka": 700, "lines": [{"product_name": "Rice", "quantity": 10, "unit_price_taka": 70}]})
    f = extract_fields_with_llm(lines)
    assert f["total_paisa"] == 70000 and f["lines"][0]["total_paisa"] == 70000
    assert "lines_from_ai" in f["warnings"] and "ai_value_not_in_document" not in f["warnings"]


def test_legacy_bangla_font_text_is_not_trusted():
    assert pdf_ocr.trustworthy_text("Rahman Traders Rice 10 70 700 Total 700")
    assert not pdf_ocr.trustworthy_text("†gvU 700 UvKv ‡µZv weµqÑ ¯^vMZg ÿwZ ˆZwi")  # SutonnyMJ mojibake
    assert not pdf_ocr.trustworthy_text("   ")


def _upload(client, headers, data=PNG, name="inv.png", kind="image/png"):
    return client.post(f"{API}/invoices", files={"image": (name, data, kind)}, headers=headers)


def test_same_file_is_flagged_and_same_supplier_invoice_cannot_be_booked_twice(client, merchant, monkeypatch):
    s = make_supplier(client, merchant)
    p = make_product(client, merchant, name="Sugar", stock=0)
    from app.services import invoices
    monkeypatch.setattr(invoices, "ocr_image", fake_ocr(
        ["Dhaka Traders", "Invoice No: INV-778", "Sugar 10 95 950", "Total 950"], 0.9))
    first = _upload(client, merchant).json()
    assert first["warnings"] == [] and first["duplicate_of"] is None
    confirm = {"invoice_number": "INV-778", "invoice_date": "2026-11-28", "transaction": {
        "id": uid(), "supplier_id": s["id"], "paid_paisa": 0,
        "items": [{"product_id": p["id"], "quantity": 10, "unit_price_paisa": 9500}]}}
    assert client.post(f"{API}/invoices/{first['id']}/confirm", json=confirm, headers=merchant).status_code == 201

    second = _upload(client, merchant).json()
    assert {"duplicate_file", "duplicate_invoice_number"} <= set(second["warnings"])
    assert second["duplicate_of"] == first["id"]
    again = {**confirm, "invoice_number": "inv 778", "transaction": {**confirm["transaction"], "id": uid()}}
    r = client.post(f"{API}/invoices/{second['id']}/confirm", json=again, headers=merchant)
    assert r.status_code == 409 and r.json()["error"]["id"] == "ERR-OCR-013"
    assert client.get(f"{API}/products/{p['id']}", headers=merchant).json()["stock"] == 10  # not 20

    other = make_supplier(client, merchant, name="Chittagong Traders")
    third = {**again, "transaction": {**again["transaction"], "supplier_id": other["id"]}}
    assert client.post(f"{API}/invoices/{second['id']}/confirm", json=third, headers=merchant).status_code == 201


@needs_poppler
def test_native_pdf_text_is_used_without_ocr(client, merchant, monkeypatch):
    from app.services import invoices

    def no_ocr(*_a, **_k):
        raise AssertionError("a text PDF must not be OCR'd")

    monkeypatch.setattr(pdf_ocr, "ocr_image", no_ocr)
    monkeypatch.setattr(invoices, "ocr_image", no_ocr)
    data = make_pdf([["Rahman Traders", "Invoice No: INV-1024", "Rice 10 70 700", "Oil 5 180 900", "Total 1600"]])
    r = _upload(client, merchant, data, "inv.pdf", "application/pdf")
    assert r.status_code == 201, r.text
    inv = r.json()
    assert (inv["status"], inv["invoice_number"], inv["total_paisa"], inv["confidence"]) == (
        "EXTRACTED", "INV-1024", 160000, 1.0)
    assert [line["product_name"] for line in inv["lines"]] == ["Rice", "Oil"]


@needs_poppler
def test_scanned_pdf_pages_go_to_ocr_and_page_limit_applies(client, merchant, monkeypatch, tmp_path):
    calls = []
    monkeypatch.setattr(pdf_ocr, "ocr_image", lambda path, *a, **k: calls.append(path) or fake_ocr(["Total 50"], 0.8)())
    blank = make_pdf([[""], ["Rahman Traders Invoice No: INV-7 Rice 1 50 50 Total 50"]])
    path = tmp_path / "mixed.pdf"
    path.write_bytes(blank)
    _lines, confidence, pages, _boxes = pdf_ocr.read_pdf_lines(str(path))
    assert [p["source"] for p in pages] == ["ocr", "text"] and len(calls) == 1 and confidence == 0.9

    too_many = make_pdf([["page"]] * 11)
    r = _upload(client, merchant, too_many, "big.pdf", "application/pdf")
    assert r.status_code == 422 and r.json()["error"]["id"] == "ERR-OCR-015"
