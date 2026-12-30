"""Cash memo rules: adjustments, previous balances, payments, currencies, several memos, field confidence."""
import pytest

from ai_services.ocr.tesseract import extract_fields
from app.tests.conftest import API, fake_ocr
from app.tests.test_invoice_rules import _upload

MEMO = ["Rahman Traders", "Invoice No: INV-77", "Date 12/03/2026 10:30 am", "Rice 10 70 700", "Oil 2 150 300",
        "Sub Total 1000", "Discount 50", "Delivery 100", "Grand Total 1050", "Paid 1050 Cash", "Note: deliver Friday"]


def test_subtotal_minus_discount_plus_charges_is_the_grand_total():
    f = extract_fields(MEMO)
    assert (f["subtotal_paisa"], f["discount_paisa"], f["charges_paisa"], f["total_paisa"]) == (100000, 5000, 10000,
                                                                                                105000)
    assert "grand_total_mismatch" not in f["warnings"] and "lines_total_mismatch" not in f["warnings"]
    assert [line["product_name"] for line in f["lines"]] == ["Rice", "Oil"]  # delivery is not an item
    assert (f["payment_method"], f["invoice_time"], f["notes"], f["currency"]) == ("CASH", "10:30 am",
                                                                                   "deliver Friday", "BDT")


def test_wrong_grand_total_is_reported_not_fixed():
    f = extract_fields([line.replace("Grand Total 1050", "Grand Total 1150") for line in MEMO])
    assert "grand_total_mismatch" in f["warnings"] and f["total_paisa"] == 115000


def test_a_rate_is_not_an_amount_and_names_are_not_tax():
    f = extract_fields(["Rahman Traders", "Rice 10 70 700", "VAT 15%", "Total 805", "করিম 5 20 100"])
    assert f["tax_paisa"] is None and "rate_not_amount" in f["warnings"]
    assert "করিম" in [line["product_name"] for line in f["lines"]]


def test_previous_due_is_kept_apart_from_this_memo():
    f = extract_fields(["Rahman Traders", "Rice 10 70 700", "Total 700", "Previous Due 500", "Paid 600", "Due 600"])
    assert (f["total_paisa"], f["previous_due_paisa"], f["due_paisa"]) == (70000, 50000, 60000)
    assert {"previous_balance_on_memo", "due_includes_previous_balance"} <= set(f["warnings"])
    assert "due_mismatch" not in f["warnings"] and "paid_exceeds_total" not in f["warnings"]
    assert len(f["lines"]) == 1


@pytest.mark.parametrize("lines,warning", [
    (["Shop", "Rice 1 50 50", "Total 50", "Paid 20 cash 30 bKash TrxID 8XY12"], "mixed_payment_methods"),
    (["Shop", "Rice 1 50 50", "Total $50"], "foreign_currency"),
    (["Shop", "Invoice No: A-1", "Grand Total 50", "Invoice No: A-2", "Grand Total 80"], "multiple_documents"),
])
def test_cases_that_need_the_merchant(lines, warning):
    assert warning in extract_fields(lines)["warnings"]


def test_reference_and_single_wallet_method():
    f = extract_fields(["Shop", "Rice 1 50 50", "Total 50", "Paid 50 bKash TrxID 9AB12CD"])
    assert (f["payment_method"], f["payment_reference"]) == ("MOBILE_BANKING", "9AB12CD")


def test_zero_and_negative_quantities_are_never_items():
    assert extract_fields(["Shop", "Rice 0 50", "Oil -2 50", "Total 0"])["lines"] == []


def test_api_returns_details_confidence_and_flags_a_reused_payment_reference(client, merchant, monkeypatch):
    from app.services import invoices
    lines = ["Rahman Traders", "Invoice No: INV-5", "Rice 10 70 700", "Total 700", "Paid 700 bKash TrxID 7QW1"]
    boxes = [{"box": [10, 20 * i, 300, 18], "confidence": 0.4 if i == 2 else 0.95} for i in range(len(lines))]
    monkeypatch.setattr(invoices, "ocr_image", fake_ocr(lines, 0.9, boxes))
    first = _upload(client, merchant).json()
    assert first["payment_reference"] == "7QW1" and first["suggested_transaction"] == "PURCHASE"
    assert first["field_confidence"]["total_paisa"] == 0.95 and first["review_fields"] == ["lines.0"]
    assert "low_confidence_field" in first["warnings"]

    other = lines[:1] + ["Invoice No: INV-6", "Sugar 2 100 200", "Total 200", "Paid 200 bKash TrxID 7QW1"]
    monkeypatch.setattr(invoices, "ocr_image", fake_ocr(other, 0.9))
    second = client.post(f"{API}/invoices", files={"image": ("b.png", b"\x89PNG\r\n\x1a\nother", "image/png")},
                         headers=merchant).json()
    assert "duplicate_payment_reference" in second["warnings"]


@pytest.mark.parametrize("line", ["Rice 2 x 60 = 120", "Rice 2x60=120", "চাল ২ x ৬০ = ১২০", "Rice 2 60 120"])
def test_handwritten_qty_times_price_equals_total_is_read(line):
    f = extract_fields(["Invoice 1", line, "Total 120"])
    assert [(i["quantity"], i["unit_price_paisa"], i["total_paisa"]) for i in f["lines"]] == [(2.0, 6000, 12000)]


def test_wrong_line_arithmetic_is_shown_not_guessed():
    f = extract_fields(["Invoice 1", "Rice 2 x 60 = 130", "Total 130"])
    assert [(i["total_paisa"], i["expected_total_paisa"]) for i in f["lines"]] == [(13000, 12000)]
    assert "line_arithmetic_mismatch" in f["warnings"]


def test_bangla_subtotal_and_paid_with_a_bracketed_method_are_read():
    f = extract_fields(["মেমো নং: 1045", "চাল 10 70 700", "তেল 5 180 900", "চিনি 3 130 390", "সাব টোটাল 1990",
                        "ছাড় 40", "ডেলিভারি 50", "সর্বমোট 2000", "জমা (নগদ) 1500", "বাকি 500"])
    assert (f["subtotal_paisa"], f["discount_paisa"], f["charges_paisa"], f["total_paisa"], f["paid_paisa"],
            f["due_paisa"]) == (199000, 4000, 5000, 200000, 150000, 50000)
    assert len(f["lines"]) == 3 and "grand_total_mismatch" not in f["warnings"]


def test_cash_memo_title_is_not_a_cash_payment():
    f = extract_fields(["Cash Memo", "Memo No: 3", "Rice 1 100 100", "Total 100", "Paid (bKash) 100",
                        "bKash TrxID: BK8X42QZ"])
    assert (f["payment_method"], f["payment_reference"], f["paid_paisa"]) == ("MOBILE_BANKING", "BK8X42QZ", 10000)
    assert "mixed_payment_methods" not in f["warnings"]
    assert extract_fields(["Cash Memo", "Total 100", "Paid 100 cash"])["payment_method"] == "CASH"
