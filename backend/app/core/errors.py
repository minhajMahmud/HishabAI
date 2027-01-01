"""Uniform error responses: {"error": {"id", "message", "details"?}}. IDs follow the SRS error matrix;
ERR-API-* and ERR-PHONE-* IDs cover cases the SRS does not define."""
import logging

from fastapi import FastAPI, Request
from fastapi.exceptions import RequestValidationError
from fastapi.responses import JSONResponse
from starlette.exceptions import HTTPException as StarletteHTTPException

log = logging.getLogger("hishabai")

MESSAGES = {
    "ERR-AUTH-001": "Please enter your name.",
    "ERR-AUTH-002": "Please enter a valid name.",
    "ERR-AUTH-003": "Please enter your mobile number.",
    "ERR-AUTH-004": "Please enter a valid 11-digit Bangladesh mobile number.",
    "ERR-AUTH-005": "This mobile number is already registered.",
    "ERR-AUTH-006": "Please enter a valid email address.",
    "ERR-AUTH-007": "This email address is already registered.",
    "ERR-AUTH-008": "Please enter your password.",
    "ERR-AUTH-009": "Password must contain at least 8 characters.",
    "ERR-AUTH-010": "Password must be 8-128 characters and contain uppercase, lowercase, number and special characters.",
    "ERR-AUTH-012": "Incorrect mobile/email or password.",
    "ERR-AUTH-014": "No account is associated with this mobile number or email.",
    "ERR-AUTH-015": "The password reset request is invalid or has expired.",
    "ERR-SHOP-001": "Please enter your shop name.",
    "ERR-SHOP-002": "Please enter a valid shop name.",
    "ERR-SHOP-003": "Shop name cannot exceed 100 characters.",
    "ERR-SHOP-004": "Please enter the owner's name.",
    "ERR-SHOP-005": "Please enter a valid mobile number.",
    "ERR-SHOP-006": "Please enter a valid email address.",
    "ERR-SHOP-007": "Please enter the shop address.",
    "ERR-SHOP-008": "Shop address cannot exceed 255 characters.",
    "ERR-SHOP-009": "Please select a business type.",
    "ERR-SHOP-012": "Please enter a valid opening time.",
    "ERR-SHOP-013": "Please enter a valid closing time.",
    "ERR-SHOP-014": "Closing time must be later than opening time.",
    "ERR-SHOP-015": "Shop description cannot exceed 500 characters.",
    "ERR-SHOP-404": "No shop profile exists for this account.",
    "ERR-SHOP-409": "This account already has a shop.",
    "ERR-SHOP-403": "This shop is suspended. Please contact HishabAI support.",
    "ERR-MEMBER-001": "This mobile number belongs to an account that cannot be added as a worker.",
    "ERR-MEMBER-002": "This worker already works in a shop.",
    "ERR-MEMBER-003": "Please enter the worker's name.",
    "ERR-MEMBER-005": "Unknown worker permission.",
    "ERR-MEMBER-006": "This worker has not accepted the invitation yet.",
    "ERR-MEMBER-007": "This worker has recorded entries in your shop. Turn their access off instead of removing them.",
    "ERR-MEMBER-404": "This worker is not part of your shop.",
    "ERR-INVITE-001": "The invitation code is invalid or has expired. Ask the shop owner for a new code.",
    "ERR-ADMIN-001": "Administrator accounts cannot be changed here.",
    "ERR-ADMIN-002": "Please enter a reason.",
    "ERR-ADMIN-404": "The account or shop could not be found.",
    "ERR-CUST-001": "Please enter the customer name.",
    "ERR-CUST-002": "Please enter a valid customer name.",
    "ERR-CUST-003": "Please enter a valid mobile number.",
    "ERR-CUST-004": "This mobile number is already associated with another customer.",
    "ERR-CUST-005": "Customer address cannot exceed 500 characters.",
    "ERR-CUST-007": "Due amount cannot be negative.",
    "ERR-CUST-008": "Please enter a customer name or mobile number.",
    "ERR-CUST-010": "The selected customer does not exist.",
    "ERR-CUST-011": "This customer cannot be deactivated while an outstanding due exists.",
    "ERR-BOOK-001": "The books are closed for this date. Ask the owner to reopen them, or use a later date.",
    "ERR-BOOK-002": "The books can only be closed up to yesterday.",
    "ERR-SUP-001": "Please enter the supplier name.",
    "ERR-SUP-002": "Please enter a valid supplier name.",
    "ERR-SUP-003": "Please enter a valid mobile number.",
    "ERR-SUP-004": "Please enter a valid email address.",
    "ERR-SUP-005": "Supplier address cannot exceed 500 characters.",
    "ERR-SUP-006": "A supplier with this information already exists.",
    "ERR-SUP-007": "The selected supplier does not exist.",
    "ERR-INV-001": "Please enter the product name.",
    "ERR-INV-002": "Please enter a valid product name.",
    "ERR-INV-003": "A product with this name already exists.",
    "ERR-INV-004": "Please select or enter a product category.",
    "ERR-INV-005": "Please select a product unit.",
    "ERR-INV-007": "Purchase price cannot be negative.",
    "ERR-INV-009": "Selling price must be greater than 0.",
    "ERR-INV-011": "Minimum stock level cannot be negative.",
    "ERR-INV-013": "Please enter a valid adjustment quantity.",
    "ERR-INV-014": "Please provide a reason for the stock adjustment.",
    "ERR-INV-015": "Stock quantity cannot become negative.",
    "ERR-INV-016": "The selected product does not exist.",
    "ERR-INV-018": "Each unit needs its own name and a size greater than 0.",
    "ERR-INV-019": "There is not enough loose stock to make these packs.",
    "ERR-INV-017": "The product photo must be a JPG, PNG or WEBP image of at most 300 KB.",
    "ERR-TRANS-001": "Please select a transaction type.",
    "ERR-TRANS-002": "Please select a product.",
    "ERR-TRANS-003": "The selected product does not exist.",
    "ERR-TRANS-004": "Please select a customer.",
    "ERR-TRANS-005": "The selected customer does not exist.",
    "ERR-TRANS-008": "Quantity must be greater than 0.",
    "ERR-TRANS-009": "Please enter a valid unit price.",
    "ERR-TRANS-010": "Please enter a valid transaction amount.",
    "ERR-TRANS-011": "Please enter a valid paid amount.",
    "ERR-TRANS-012": "Paid amount cannot exceed the total transaction amount.",
    "ERR-TRANS-014": "Please enter a valid transaction date.",
    "ERR-TRANS-015": "Please complete all required transaction information.",
    "ERR-TRANS-017": "The selected transaction could not be found.",
    "ERR-TRANS-018": "This transaction cannot be modified or cancelled.",
    "ERR-TRANS-019": "Insufficient stock is available for this sale.",
    "ERR-TRANS-020": "This transaction has already been recorded.",
    "ERR-TRANS-021": "The return quantity is more than what is left to return on the original transaction.",
    "ERR-TRANS-023": "This unit is sold only in whole numbers.",
    "ERR-TRANS-024": "This product is turned off for sale. Turn it on in stock, or buy it from a supplier.",
    "ERR-TRANS-022": "This transaction has returns. Cancel the returns first.",
    "ERR-PAY-001": "Please select a customer.",
    "ERR-PAY-002": "Please select a supplier.",
    "ERR-PAY-005": "Payment amount must be greater than 0.",
    "ERR-PAY-006": "Payment cannot exceed the customer's outstanding due.",
    "ERR-PAY-007": "Payment cannot exceed the supplier's outstanding balance.",
    "ERR-PAY-008": "Please enter a valid payment date.",
    "ERR-PAY-009": "Please select a payment method.",
    "ERR-PAY-010": "Please enter a valid adjustment amount.",
    "ERR-PAY-011": "Please provide a reason for the due adjustment.",
    "ERR-PAY-013": "This payment has already been recorded.",
    "ERR-REPORT-001": "Please select a start date.",
    "ERR-REPORT-002": "Please select an end date.",
    "ERR-REPORT-003": "The end date must be on or after the start date.",
    "ERR-FIN-004": "There is not enough data to estimate cash flow.",
    "ERR-VOICE-001": "No audio was received. Please try again.",
    "ERR-VOICE-002": "The speech was unclear. Please say it again.",
    "ERR-VOICE-003": "Voice processing is unavailable. Enter the transaction manually.",
    "ERR-VOICE-004": "The transaction draft could not be prepared. Please try again.",
    "ERR-VOICE-012": "The recording is too short. Please say it again.",
    "ERR-VOICE-013": "No speech was heard. Please speak closer to the microphone.",
    "ERR-VOICE-014": "The recording is too long. Please say one transaction at a time.",
    "ERR-VOICE-017": "This file is not playable audio. Record again or choose a working audio file.",
    "ERR-OCR-001": "Please select an invoice image or PDF.",
    "ERR-OCR-002": "Choose a JPG, JPEG, PNG or WEBP image, or a PDF.",
    "ERR-OCR-003": "The file must not exceed 10 MB.",
    "ERR-OCR-004": "The invoice could not be read. Enter the details manually.",
    "ERR-OCR-005": "Invoice processing is unavailable.",
    "ERR-OCR-012": "Invoice rejected; no data was saved.",
    "ERR-OCR-013": "This invoice number from this supplier is already recorded.",
    "ERR-OCR-014": "The PDF is password-protected. Upload an unlocked copy.",
    "ERR-OCR-015": "The PDF has too many pages. Upload at most 10 pages.",
    "ERR-OCR-016": "This document is not a purchase invoice. Choose what it is before saving.",
    "ERR-OCR-017": "The photo is blurry. Hold the phone still and take it again.",
    "ERR-OCR-018": "The photo is too small. Take it closer, filling the screen with the paper.",
    "ERR-OCR-019": "The photo is too dark or faded. Take it again in better light.",
    "ERR-AI-002": "There is not enough data for insights.",
    "ERR-AI-003": "The insights service is unavailable.",
    "ERR-NOTIF-404": "The notification could not be found.",
    "ERR-NOTIF-005": "This customer has no due to remind about.",
    "ERR-PAYREQ-001": "This payment method is not available for this shop.",
    "ERR-PAYREQ-002": "This transaction ID was already submitted to this shop.",
    "ERR-PAYREQ-003": "Enter a valid Bangladesh mobile number (01XXXXXXXXX).",
    "ERR-PAYREQ-004": "This payment request was already handled.",
    "ERR-PAYREQ-005": "Enter the transaction ID from your bKash or Nagad message.",
    "ERR-PAYREQ-006": "The payment date is not valid.",
    "ERR-PAYREQ-007": "This shop cannot accept payments right now.",
    "ERR-PAYREQ-008": "Write why the payment is rejected.",
    "ERR-SYNC-004": "The stored transaction data is invalid and cannot be synchronized.",
    "ERR-SYNC-006": "The server rejected the transaction because the data is invalid.",
    "ERR-SEC-001": "Your session has expired. Please log in again.",
    "ERR-SEC-002": "You are not authorized to perform this action.",
    "ERR-SEC-004": "You cannot access this record.",
    "ERR-BAK-001": "Google Drive backup is not set up on this server.",
    "ERR-BAK-002": "Connect a Google account first.",
    "ERR-BAK-003": "Google sign-in failed or was revoked. Connect the Google account again.",
    "ERR-BAK-004": "Set a backup password of at least 8 characters first.",
    "ERR-BAK-005": "The backup password is wrong.",
    "ERR-BAK-006": "This backup file is damaged or does not belong to this account.",
    "ERR-BAK-007": "This backup was made by a newer HishabAI. Update the server first.",
    "ERR-BAK-008": "This backup is incomplete: a part of it is missing from Google Drive.",
    "ERR-BAK-009": "Another shop's backup can only be restored into a shop with no records yet.",
    "ERR-BAK-010": "Google Drive is full.",
    "ERR-BAK-012": "Google Drive could not be reached. Try again later.",
    "ERR-BAK-013": "Some records in the backup differ from records already here. Nothing was changed.",
    "ERR-BAK-014": "The restored stock or balances did not match the backup. Nothing was changed.",
    "ERR-SEC-005": "The data could not be saved. Please try again.",
    "ERR-PHONE-001": "Verify your mobile number to see your shop records.",
    "ERR-PHONE-002": "The verification code is invalid or has expired.",
    "ERR-API-404": "The requested resource was not found.",
    "ERR-API-413": "The request is too large.",
    "ERR-API-422": "The request data is invalid.",
    "ERR-API-429": "Too many attempts. Please wait and try again.",
}


class AppError(Exception):
    def __init__(self, error_id: str, status: int = 400, details: object | None = None):
        super().__init__(error_id)
        self.error_id = error_id
        self.status = status
        self.details = details


def error_body(error_id: str, details: object | None = None) -> dict:
    body = {"id": error_id, "message": MESSAGES.get(error_id, error_id)}
    if details is not None:
        body["details"] = details
    return {"error": body}


def install_error_handlers(app: FastAPI) -> None:
    @app.exception_handler(AppError)
    async def _app_error(_: Request, exc: AppError) -> JSONResponse:
        return JSONResponse(error_body(exc.error_id, exc.details), status_code=exc.status)

    @app.exception_handler(RequestValidationError)
    async def _validation(_: Request, exc: RequestValidationError) -> JSONResponse:
        details = [{"field": ".".join(str(p) for p in e["loc"][1:]), "problem": e["msg"]} for e in exc.errors()]
        return JSONResponse(error_body("ERR-API-422", details), status_code=422)

    @app.exception_handler(StarletteHTTPException)
    async def _http(_: Request, exc: StarletteHTTPException) -> JSONResponse:
        error_id = {404: "ERR-API-404", 405: "ERR-API-404", 413: "ERR-API-413"}.get(exc.status_code, "ERR-API-422")
        return JSONResponse(error_body(error_id), status_code=exc.status_code)

    @app.exception_handler(Exception)
    async def _unexpected(_: Request, exc: Exception) -> JSONResponse:
        # Never leak internals to the client; the stack trace stays in the server log.
        log.exception("Unhandled error", exc_info=exc)
        return JSONResponse(error_body("ERR-SEC-005"), status_code=500)
