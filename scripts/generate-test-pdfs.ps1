# Generates synthetic test PDFs for valid, invalid-math, corrupted, and scanned-image invoice tests
$ErrorActionPreference = "Stop"
$testsDir = Join-Path (Split-Path $PSScriptRoot -Parent) "tests"
New-Item -ItemType Directory -Force -Path $testsDir | Out-Null

function New-SimpleTextPdf {
    param(
        [string]$OutputPath,
        [string[]]$Lines
    )
    $sb = New-Object System.Text.StringBuilder
    [void]$sb.Append("BT`n/F1 11 Tf`n50 750 Td`n14 TL`n")
    foreach ($line in $Lines) {
        $escaped = $line.Replace("\", "\\").Replace("(", "\(").Replace(")", "\)")
        [void]$sb.Append("($escaped) Tj T*`n")
    }
    [void]$sb.Append("ET")
    $streamContent = $sb.ToString()
    $streamBytes = [System.Text.Encoding]::ASCII.GetBytes($streamContent)

    $objects = @(
        "1 0 obj`n<< /Type /Catalog /Pages 2 0 R >>`nendobj`n",
        "2 0 obj`n<< /Type /Pages /Kids [3 0 R] /Count 1 >>`nendobj`n",
        "3 0 obj`n<< /Type /Page /Parent 2 0 R /MediaBox [0 0 612 792] /Contents 4 0 R /Resources << /Font << /F1 5 0 R >> >> >>`nendobj`n",
        "4 0 obj`n<< /Length $($streamBytes.Length) >>`nstream`n$streamContent`nendstream`nendobj`n",
        "5 0 obj`n<< /Type /Font /Subtype /Type1 /BaseFont /Helvetica >>`nendobj`n"
    )

    $pdf = New-Object System.Text.StringBuilder
    [void]$pdf.Append("%PDF-1.4`n")
    $offsets = @()
    foreach ($obj in $objects) {
        $offsets += [System.Text.Encoding]::ASCII.GetByteCount($pdf.ToString())
        [void]$pdf.Append($obj)
    }
    $xrefOffset = [System.Text.Encoding]::ASCII.GetByteCount($pdf.ToString())
    [void]$pdf.Append("xref`n0 $($objects.Count + 1)`n0000000000 65535 f `n")
    foreach ($off in $offsets) {
        [void]$pdf.Append(("{0:D10} 00000 n `n" -f $off))
    }
    [void]$pdf.Append("trailer`n<< /Size $($objects.Count + 1) /Root 1 0 R >>`nstartxref`n$xrefOffset`n%%EOF`n")

    [System.IO.File]::WriteAllText($OutputPath, $pdf.ToString(), [System.Text.Encoding]::ASCII)
}

# 1. Valid Digital Invoice PDF
New-SimpleTextPdf -OutputPath (Join-Path $testsDir "valid_invoice.pdf") -Lines @(
    "INVOICE",
    "Invoice Number: INV-2026-1001",
    "Vendor: Acme Cloud Services Inc.",
    "Vendor Address: 100 Market Street, San Francisco, CA 94105",
    "Bill To: Syed Tech Solutions",
    "Customer Address: 42 Residency Road, Bengaluru 560025",
    "Invoice Date: 2026-11-15",
    "Due Date: 2026-12-15",
    "Payment Terms: Net 30",
    "Currency: USD",
    "------------------------------------------------------------",
    "Line Items:",
    "1. Managed Kubernetes Cluster | Qty: 2 | Unit Price: 450.00 | Tax: 0.00 | Total: 900.00",
    "2. Dedicated Support Retainer | Qty: 1 | Unit Price: 300.00 | Tax: 0.00 | Total: 300.00",
    "------------------------------------------------------------",
    "Subtotal: 1200.00",
    "Tax (18%): 216.00",
    "Discount: 50.00",
    "Total Amount: 1366.00"
)

# 2. Invalid Math Invoice PDF (triggers NEEDS_REVIEW)
New-SimpleTextPdf -OutputPath (Join-Path $testsDir "invalid_math_invoice.pdf") -Lines @(
    "INVOICE",
    "Invoice Number: INV-2026-1002",
    "Vendor: Beta Logistics Ltd.",
    "Vendor Address: 55 Harbor Way, Austin, TX 78701",
    "Bill To: Syed Tech Solutions",
    "Invoice Date: 2026-11-20",
    "Due Date: 2026-12-20",
    "Currency: USD",
    "1. Freight Delivery | Qty: 3 | Unit Price: 100.00 | Total: 300.00",
    "Subtotal: 300.00",
    "Tax (10%): 30.00",
    "Discount: 0.00",
    "Total Amount: 999.00"
)

# 3. Corrupted / Non-PDF File
[System.IO.File]::WriteAllText((Join-Path $testsDir "corrupted_file.pdf"), "NOT A REAL PDF FILE - CORRUPTED DATA", [System.Text.Encoding]::ASCII)

# 4. Scanned Image-Only PDF (no extractable text stream; forces Gemini Multimodal OCR branch)
$imgPdfPath = Join-Path $testsDir "scanned_invoice.pdf"
$drawStream = "q`n1 0 0 1 0 0 cm`n0.1 0.1 0.1 rg`n50 700 200 20 re f`nQ"
$imgObjects = @(
    "1 0 obj`n<< /Type /Catalog /Pages 2 0 R >>`nendobj`n",
    "2 0 obj`n<< /Type /Pages /Kids [3 0 R] /Count 1 >>`nendobj`n",
    "3 0 obj`n<< /Type /Page /Parent 2 0 R /MediaBox [0 0 612 792] /Contents 4 0 R >>`nendobj`n",
    "4 0 obj`n<< /Length $($drawStream.Length) >>`nstream`n$drawStream`nendstream`nendobj`n"
)
$imgPdf = New-Object System.Text.StringBuilder
[void]$imgPdf.Append("%PDF-1.4`n")
$imgOffsets = @()
foreach ($obj in $imgObjects) {
    $imgOffsets += [System.Text.Encoding]::ASCII.GetByteCount($imgPdf.ToString())
    [void]$imgPdf.Append($obj)
}
$imgXref = [System.Text.Encoding]::ASCII.GetByteCount($imgPdf.ToString())
[void]$imgPdf.Append("xref`n0 $($imgObjects.Count + 1)`n0000000000 65535 f `n")
foreach ($off in $imgOffsets) {
    [void]$imgPdf.Append(("{0:D10} 00000 n `n" -f $off))
}
[void]$imgPdf.Append("trailer`n<< /Size $($imgObjects.Count + 1) /Root 1 0 R >>`nstartxref`n$imgXref`n%%EOF`n")
[System.IO.File]::WriteAllText($imgPdfPath, $imgPdf.ToString(), [System.Text.Encoding]::ASCII)

Write-Host "Generated test files in $testsDir" -ForegroundColor Green
