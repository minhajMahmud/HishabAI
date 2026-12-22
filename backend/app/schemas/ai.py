from datetime import date, datetime

from pydantic import BaseModel

from app.schemas.business import TransactionIn


class VoiceParseIn(BaseModel):
    text: str


class MatchOut(BaseModel):
    id: str | None
    name: str
    matched: bool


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


class InvoiceOut(BaseModel):
    id: str
    status: str
    supplier_name: str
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
    document_type: str = "UNKNOWN"  # see ai_services/ocr/classify.py; only PURCHASE_INVOICE posts as a purchase
    document_type_candidates: list[str] = []
    reader: str | None = None  # tesseract | pdf-text | pdf+tesseract | vision/<model>
    image_width: int | None = None  # pixel size of the uploaded photo, for drawing region boxes
    image_height: int | None = None
    # field -> {line, text, page, box [x, y, w, h] | null, confidence}; "lines" is a list, one per item row;
    # "uncertain" lists unresolved readings with their options. Boxes come from the OCR engine, never invented.
    regions: dict = {}
    voice: dict | None = None  # the merchant's spoken explanation compared with this document (conflicts listed)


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


