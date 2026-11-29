# AI-Powered Invoice Processing System (n8n + Gemini + PostgreSQL)

## 1. Architecture Overview

This system automates end-to-end invoice ingestion, extraction, validation, duplicate detection, database persistence, and human-in-the-loop review using three modular n8n workflows:

1. **`01 - AI Invoice Processing`** (`workflows/01-invoice-processing.json`)
   - **Endpoint:** `POST http://localhost:5678/webhook/process-invoice`
   - **Flow:** Webhook Trigger → Split & Validate PDF Binaries → Extract from File (Native PDF) → Digital vs. Scanned OCR Router → Gemini AI Extraction → Validation & Math Checks → Duplicate Detection → PostgreSQL Storage → Structured Webhook JSON Response.
2. **`02 - Invoice Human Approval`** (`workflows/02-invoice-human-approval.json`)
   - **Pending List:** `GET http://localhost:5678/webhook/invoices/pending`
   - **Review Action:** `POST http://localhost:5678/webhook/invoices/review`
3. **`03 - Invoice Error Handler`** (`workflows/03-invoice-error-handler.json`)
   - **Trigger:** n8n `Error Trigger` node that logs unhandled execution failures into `invoice_processing_logs`.

---

## 2. Node-by-Node Configuration (`01 - AI Invoice Processing`)

| # | Node Name | Type | Purpose & Key Settings |
|---|---|---|---|
| 1 | **Webhook Trigger** | `n8n-nodes-base.webhook` | `POST /webhook/process-invoice`, `responseMode: responseNode`. Accepts single or multiple `multipart/form-data` PDFs. |
| 2 | **Split & Validate PDF Binaries** | `n8n-nodes-base.code` | Iterates through all uploaded binary keys, verifies `%PDF-` magic bytes and minimum file size (`>= 100` bytes), normalizes binary key to `data`, and pre-computes `pdf_base64`. |
| 3 | **IF Valid PDF** | `n8n-nodes-base.if` | Routes invalid/corrupted files to `Log Invalid PDF` without crashing the batch. |
| 4 | **Extract from File** | `n8n-nodes-base.extractFromFile` | Native n8n PDF text extractor (`operation: pdf`). Configured with `onError: continueErrorOutput` so unreadable/corrupt PDF structures fall through safely. |
| 5 | **IF Digital Text Present** | `n8n-nodes-base.if` | Checks if extracted text length `>= 50` characters. If `< 50` (scanned/image-based PDF), routes to Gemini multimodal PDF OCR. |
| 6 | **Build Gemini Request** | `n8n-nodes-base.code` | Constructs the Gemini `generateContent` payload with `temperature: 0`, `responseMimeType: "application/json"`, and strict `responseSchema`. Uses extracted text for digital PDFs or `inlineData` (`application/pdf`) for scanned PDFs. |
| 7 | **Gemini AI Extraction** | `n8n-nodes-base.httpRequest` | Calls `gemini-2.5-flash` using `$env.GEMINI_API_KEY` in header `x-goog-api-key`. Configured with `retryOnFail: true` (`maxTries: 3`, `waitBetweenTries: 2000`, `timeout: 60000`) and `onError: continueErrorOutput`. |
| 8 | **Validate Invoice & Math** | `n8n-nodes-base.code` | Safely parses JSON, validates mandatory fields, dates (`YYYY-MM-DD`, `due_date >= invoice_date`), `subtotal + tax - discount = total` (`±0.02`), line-item math, currency format, and `extraction_confidence >= 0.75`. Sets `APPROVED` or `NEEDS_REVIEW`. |
| 9 | **Check Duplicate Invoice** | `n8n-nodes-base.postgres` | Queries `invoices` for matching `(vendor_name_normalized, invoice_number)` where `validation_status <> 'REJECTED'`. |
| 10 | **IF Duplicate Found** | `n8n-nodes-base.if` | Prevents duplicate insertion; logs `DUPLICATE` in `invoice_processing_logs` and returns `DUPLICATE_DETECTED`. |
| 11 | **Insert Invoice** | `n8n-nodes-base.postgres` | Inserts into `invoices` with `ON CONFLICT DO NOTHING` as a database-level safety guard. |
| 12 | **Insert Line Items & Audit Log** | `n8n-nodes-base.postgres` | Inserts all line items into `invoice_line_items` and records the processing audit event in `invoice_processing_logs`. |
| 13 | **Aggregate Batch Response & Respond** | `n8n-nodes-base.code` + `respondToWebhook` | Returns a consolidated JSON summary for all files uploaded in the request. |

---

## 3. PostgreSQL Schema

Initialized automatically by [`init-db/01-schema.sql`](file:///c:/Users/SYED%20JAVITH/Desktop/workspace/n8n/init-db/01-schema.sql):

- **`invoices`**: Stores header fields, monetary totals, `extraction_confidence`, `validation_status` (`APPROVED`, `NEEDS_REVIEW`, `REJECTED`, `FAILED`), `validation_warnings` (`JSONB`), `source_filename`, `raw_extracted_json` (`JSONB`), and human review metadata (`reviewed_by`, `reviewed_at`, `review_notes`). Enforces uniqueness via partial index `idx_invoices_unique_vendor_number` on `(vendor_name_normalized, invoice_number) WHERE validation_status <> 'REJECTED'`.
- **`invoice_line_items`**: Child table linked via `invoice_id REFERENCES invoices(id) ON DELETE CASCADE`.
- **`invoice_processing_logs`**: Full audit trail of every stage (`UPLOAD`, `PDF_EXTRACT`, `AI_EXTRACT`, `VALIDATION`, `DUPLICATE_CHECK`, `DB_INSERT`, `HUMAN_REVIEW`, `SYSTEM_ERROR`).

---

## 4. AI Extraction Prompt

```text
You are a strict financial document extraction engine. Extract structured invoice data from the provided invoice.
Rules:
1. Return ONLY valid JSON matching the schema.
2. NEVER invent, guess, or fabricate missing information. Return null for any unavailable field.
3. Dates must be formatted as YYYY-MM-DD when present.
4. Currency should be a 3-letter ISO 4217 code (e.g., USD, EUR, INR, GBP) if identifiable.
5. Preserve all line items accurately with numeric quantity, unit_price, tax, and total.
6. Set extraction_confidence between 0.0 and 1.0 based on clarity and completeness.
7. Add any ambiguities, unreadable fields, or missing critical data to the warnings array.
```

---

## 5. Sample Extracted Invoice JSON

```json
{
  "invoice_number": "INV-2026-0042",
  "vendor": {
    "name": "Acme Cloud Services Inc.",
    "address": "100 Market Street, Suite 400, San Francisco, CA 94105"
  },
  "customer": {
    "name": "Syed Tech Solutions",
    "address": "42 Residency Road, Bengaluru, KA 560025"
  },
  "invoice_date": "2026-11-15",
  "due_date": "2026-12-15",
  "currency": "USD",
  "subtotal": 1200.00,
  "tax_amount": 216.00,
  "tax_percentage": 18.0,
  "discount": 50.00,
  "total_amount": 1366.00,
  "payment_terms": "Net 30",
  "line_items": [
    {
      "description": "Managed Kubernetes Cluster - Monthly",
      "quantity": 2,
      "unit_price": 450.00,
      "tax": 162.00,
      "total": 900.00
    },
    {
      "description": "Dedicated Support Retainer",
      "quantity": 1,
      "unit_price": 300.00,
      "tax": 54.00,
      "total": 300.00
    }
  ],
  "extraction_confidence": 0.98,
  "warnings": []
}
```

---

## 6. Error-Handling Strategy

1. **Invalid / Corrupted Uploads:** Checked via `%PDF-` magic bytes before PDF parsing; invalid files are logged to `invoice_processing_logs` (`stage='UPLOAD'`, `status='ERROR'`) without halting valid files in the same batch.
2. **PDF Extraction Failure / Scanned PDFs:** `Extract from File` uses `Continue (using error output)`. If text is empty (`< 50` chars) or fails, the workflow automatically routes the raw PDF binary to Gemini's multimodal PDF OCR.
3. **Gemini API Failures & Rate Limits:** `Gemini AI Extraction` retries up to 3 times (`2000ms` delay) on transient HTTP 429/5xx errors. Permanent failures route to `Log AI Failure`.
4. **Malformed JSON:** Wrapped in `try/catch` inside `Validate Invoice & Math`; malformed outputs are routed to `Log Malformed JSON` (`stage='VALIDATION'`, `status='ERROR'`) and never inserted into `invoices`.
5. **Duplicate Prevention:** Checked both at the workflow level (`Check Duplicate Invoice`) and enforced at the PostgreSQL level via `ON CONFLICT DO NOTHING` and partial unique index.
6. **Unhandled Exceptions:** Caught globally by `03 - Invoice Error Handler` (`Error Trigger` → `invoice_processing_logs`).

---

## 7. Testing Instructions

Run the automated test script after importing and activating the workflows and setting `GEMINI_API_KEY` in `.env`:

```powershell
cd C:\Users\SYED JAVITH\Desktop\workspace\n8n
.\scripts\test-invoices.ps1
```

### Manual `curl` Examples

- **Valid / Scanned / Math-Mismatch PDF:**
  ```powershell
  curl.exe -X POST http://localhost:5678/webhook/process-invoice -F "file=@tests/valid_invoice.pdf"
  ```
- **Multiple PDFs in one request:**
  ```powershell
  curl.exe -X POST http://localhost:5678/webhook/process-invoice -F "file0=@tests/valid_invoice.pdf" -F "file1=@tests/invalid_math_invoice.pdf"
  ```
- **List `NEEDS_REVIEW` invoices:**
  ```powershell
  curl.exe http://localhost:5678/webhook/invoices/pending
  ```
- **Approve or Reject an invoice:**
  ```powershell
  curl.exe -X POST http://localhost:5678/webhook/invoices/review `
    -H "Content-Type: application/json" `
    -d '{"invoice_id":"<UUID>","action":"APPROVE","reviewer":"admin","notes":"Verified manually"}'
  ```
