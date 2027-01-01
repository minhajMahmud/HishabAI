from datetime import date, datetime

from pydantic import BaseModel

from app.schemas.business import TransactionIn


class VoiceParseIn(BaseModel):
    text: str


class MatchOut(BaseModel):
    id: str | None
    name: str
    matched: bool
    partial: bool = False  # shares only a word with what was said ("ডাল" ~ "Mug Dal"): never auto-picked
    inactive: bool = False  # product turned off in stock: a sale is refused, a purchase turns it back on


class VoiceItemOut(BaseModel):
    """One product line when several were said in one entry."""
    product: MatchOut | None
    product_candidates: list[MatchOut] = []
    spoken_product_name: str | None = None
    quantity: float
    unit: str | None
    unit_price_paisa: int | None
    total_paisa: int | None


class VoiceExtraction(BaseModel):
    kind: str | None
    customer: MatchOut | None
    product: MatchOut | None
    quantity: float | None
    unit: str | None
    unit_price_paisa: int | None
    total_paisa: int | None
    paid_paisa: int | None
    due_paisa: int | None
    payment_method: str | None = None  # CASH | BANK | MOBILE_BANKING, only when spoken
    occurred_on: date | None = None  # only when a day was spoken (Asia/Dhaka)
    # Several records fit the spoken name: the merchant must pick one (nothing is chosen for them).
    customer_candidates: list[MatchOut] = []
    product_candidates: list[MatchOut] = []
    # Said, but no customer has this name: the app offers to add it. Nothing is created by the server.
    spoken_customer_name: str | None = None  # a supplier on purchases
    spoken_product_name: str | None = None
    # unit_price_paisa was worked out from a spoken amount that may instead be the price of one unit.
    price_from_total: bool = False
    total_from_paid: bool = False  # only the money handed over was said (price comes from stock)
    items: list[VoiceItemOut] = []  # two or more products in one entry; empty for one


class VoiceValidation(BaseModel):
    is_valid: bool
    requires_clarification: bool
    missing_fields: list[str]
    warnings: list[str]
    error_ids: list[str]


class VoiceDraftOut(BaseModel):
    """Never a saved transaction: the client must confirm it through POST /transactions."""

    status: str  # requires_confirmation | requires_clarification
    processing_id: str
    transcription: str
    transcription_confidence: float | None
    extraction_confidence: float
    extracted_data: VoiceExtraction
    validation: VoiceValidation


class InvoiceLineOut(BaseModel):
    product_name: str
    quantity: float
    unit_price_paisa: int
    total_paisa: int
    unit: str | None = None  # as written on the paper (ডজন, kg); the app converts it with the product's units
    total_source: str | None = None  # written | calculated (quantity x price); None on records read before 0.2
    matched_product_id: str | None = None  # set only when one catalogue product clearly fits
    candidates: list[dict] = []  # several products could fit: the merchant picks
    expected_total_paisa: int | None = None  # set when quantity x price differs from the written amount


class InvoiceOut(BaseModel):
    id: str
    status: str
    supplier_name: str  # whoever issued the paper (the header); on the shop's own memo that is the shop itself
    invoice_number: str
    invoice_date: date | None
    total_paisa: int | None
    lines: list[InvoiceLineOut]
    confidence: float | None
    verified: bool
    transaction_id: str | None
    # Never 0 when unknown: null means the document did not say.
    subtotal_paisa: int | None = None
    paid_paisa: int | None = None
    due_paisa: int | None = None
    warnings: list[str] = []  # arithmetic, AI-sourced or duplicate findings the merchant must look at
    duplicate_of: str | None = None  # an earlier invoice record with the same file or invoice number
    document_type: str = "UNKNOWN"  # see ai_services/ocr/classify.py; PURCHASE_INVOICE posts as a purchase,
    # SALES_INVOICE (the shop's own memo) as a sale
    document_type_candidates: list[str] = []
    reader: str | None = None  # tesseract | pdf-text | pdf+tesseract | vision/<model>
    image_width: int | None = None  # pixel size of the uploaded photo, for drawing region boxes
    image_height: int | None = None
    # field -> {line, text, page, box [x, y, w, h] | null, confidence}; "lines" is a list, one per item row;
    # "uncertain" lists unresolved readings with their options. Boxes come from the OCR engine, never invented.
    regions: dict = {}
    voice: dict | None = None  # the merchant's spoken explanation compared with this document (conflicts listed)
    customer_name: str | None = None  # the buyer line (ক্রেতা / Customer); "" when the memo names no buyer
    customer_phone: str | None = None  # 01XXXXXXXXX from the buyer line; a header phone is the issuer's
    # Further memo fields, null when not printed.
    previous_due_paisa: int | None = None  # an older balance carried onto the memo, never this memo's due
    discount_paisa: int | None = None
    tax_paisa: int | None = None
    charges_paisa: int | None = None
    payment_method: str | None = None  # CASH | MOBILE_BANKING | BANK | CARD; null when none or several
    payment_reference: str | None = None
    invoice_time: str | None = None
    notes: str | None = None
    currency: str | None = None  # BDT unless another currency is printed; null when several
    field_confidence: dict | None = None  # field -> OCR confidence of the line it came from (null: no score)
    review_fields: list[str] | None = None  # fields read with low confidence
    suggested_transaction: str | None = None  # PURCHASE | SALE | EXPENSE | PAYMENT | RETURN | STOCK_IN


class InvoiceConfirmIn(BaseModel):
    invoice_number: str
    invoice_date: date
    transaction: TransactionIn
    # The merchant's own statement of what the paper is, when it differs from (or settles) the detected type.
    document_type: str | None = None


class InsightOut(BaseModel):
    id: str
    category: str
    title: str
    description: str
    period: str
    recommendation: str
    explanation: str
    priority: str
    generated_at: datetime
    supporting_metric: str | None
    is_estimate: bool


class ForecastOut(BaseModel):
    days: int
    expected_collections_paisa: int
    expected_cash_sales_paisa: int
    upcoming_supplier_payments_paisa: int
    expected_requirement_paisa: int
    available_cash_paisa: int
    available_cash_known: bool
    shortfall_paisa: int
    confidence: float
    is_estimate: bool
    method: str


class NotificationOut(BaseModel):
    id: str
    type: str
    target_id: str
    target_name: str
    amount_paisa: int | None
    created_at: datetime
    read_at: datetime | None


class SyncOperationIn(BaseModel):
    op_id: str
    type: str
    payload: dict
    created_at: datetime | None = None


class SyncBatchIn(BaseModel):
    operations: list[SyncOperationIn]


class SyncResultOut(BaseModel):
    op_id: str
    status: str  # SYNCED | DUPLICATE | FAILED
    error_id: str | None = None
    message: str | None = None
    retryable: bool = False


class SyncStatusOut(BaseModel):
    applied: int
    failed: int
    last_applied_at: datetime | None


