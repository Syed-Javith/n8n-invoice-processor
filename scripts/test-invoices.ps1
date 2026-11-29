# End-to-end test runner for n8n Invoice Processing Workflows
$ErrorActionPreference = "Stop"
$rootDir = Split-Path $PSScriptRoot -Parent
$testsDir = Join-Path $rootDir "tests"
$baseUrl = "http://localhost:5678/webhook"

Write-Host "=== 1. Generating synthetic test PDFs ===" -ForegroundColor Cyan
& (Join-Path $PSScriptRoot "generate-test-pdfs.ps1")

Write-Host "`n=== 2. Testing Corrupted / Invalid File ===" -ForegroundColor Cyan
$resInvalid = curl.exe -s -X POST "$baseUrl/process-invoice" -F "file=@$testsDir\corrupted_file.pdf"
Write-Host $resInvalid

Write-Host "`n=== 3. Testing Valid Digital Invoice ===" -ForegroundColor Cyan
$resValid = curl.exe -s -X POST "$baseUrl/process-invoice" -F "file=@$testsDir\valid_invoice.pdf"
Write-Host $resValid

Write-Host "`n=== 4. Testing Duplicate Invoice Submission ===" -ForegroundColor Cyan
$resDup = curl.exe -s -X POST "$baseUrl/process-invoice" -F "file=@$testsDir\valid_invoice.pdf"
Write-Host $resDup

Write-Host "`n=== 5. Testing Math-Mismatch Invoice (NEEDS_REVIEW) ===" -ForegroundColor Cyan
$resMath = curl.exe -s -X POST "$baseUrl/process-invoice" -F "file=@$testsDir\invalid_math_invoice.pdf"
Write-Host $resMath

Write-Host "`n=== 6. Testing Scanned / No-Text PDF (OCR Fallback) ===" -ForegroundColor Cyan
$resScan = curl.exe -s -X POST "$baseUrl/process-invoice" -F "file=@$testsDir\scanned_invoice.pdf"
Write-Host $resScan

Write-Host "`n=== 7. Fetching Pending Review Invoices ===" -ForegroundColor Cyan
$resPending = curl.exe -s "$baseUrl/invoices/pending"
Write-Host $resPending

Write-Host "`n=== 8. Checking PostgreSQL Tables ===" -ForegroundColor Cyan
docker exec n8n_postgres psql -U n8n_invoice -d invoices_db -c "SELECT invoice_number, vendor_name, total_amount, validation_status FROM invoices ORDER BY created_at DESC;"
docker exec n8n_postgres psql -U n8n_invoice -d invoices_db -c "SELECT stage, status, message FROM invoice_processing_logs ORDER BY created_at DESC LIMIT 10;"
