-- PostgreSQL Schema for AI-Powered Invoice Processing System

CREATE EXTENSION IF NOT EXISTS pgcrypto;

-- 1. Main Invoices Table
CREATE TABLE IF NOT EXISTS invoices (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    invoice_number VARCHAR(128) NOT NULL,
    vendor_name VARCHAR(255) NOT NULL,
    vendor_name_normalized VARCHAR(255) GENERATED ALWAYS AS (LOWER(TRIM(vendor_name))) STORED,
    vendor_address TEXT,
    customer_name VARCHAR(255),
    customer_address TEXT,
    invoice_date DATE,
    due_date DATE,
    currency VARCHAR(10),
    subtotal NUMERIC(14, 2),
    tax_amount NUMERIC(14, 2),
    tax_percentage NUMERIC(6, 2),
    discount NUMERIC(14, 2) DEFAULT 0,
    total_amount NUMERIC(14, 2) NOT NULL,
    payment_terms VARCHAR(255),
    extraction_confidence NUMERIC(4, 3),
    validation_status VARCHAR(32) NOT NULL CHECK (validation_status IN ('APPROVED', 'NEEDS_REVIEW', 'REJECTED', 'FAILED')),
    validation_warnings JSONB NOT NULL DEFAULT '[]'::jsonb,
    source_filename VARCHAR(255) NOT NULL,
    raw_extracted_json JSONB NOT NULL,
    reviewed_by VARCHAR(128),
    reviewed_at TIMESTAMPTZ,
    review_notes TEXT,
    processed_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

-- Prevent duplicate non-rejected invoices for the same vendor
CREATE UNIQUE INDEX IF NOT EXISTS idx_invoices_unique_vendor_number
    ON invoices (vendor_name_normalized, invoice_number)
    WHERE validation_status <> 'REJECTED';

CREATE INDEX IF NOT EXISTS idx_invoices_validation_status ON invoices (validation_status);
CREATE INDEX IF NOT EXISTS idx_invoices_processed_at ON invoices (processed_at DESC);

-- 2. Invoice Line Items Table
CREATE TABLE IF NOT EXISTS invoice_line_items (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    invoice_id UUID NOT NULL REFERENCES invoices(id) ON DELETE CASCADE,
    line_index INTEGER NOT NULL,
    description TEXT,
    quantity NUMERIC(14, 4),
    unit_price NUMERIC(14, 4),
    tax NUMERIC(14, 2),
    line_total NUMERIC(14, 2),
    created_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

CREATE INDEX IF NOT EXISTS idx_line_items_invoice_id ON invoice_line_items (invoice_id);

-- 3. Processing & Audit Logs Table
CREATE TABLE IF NOT EXISTS invoice_processing_logs (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    invoice_id UUID REFERENCES invoices(id) ON DELETE SET NULL,
    source_filename VARCHAR(255),
    stage VARCHAR(64) NOT NULL CHECK (
        stage IN (
            'UPLOAD',
            'PDF_EXTRACT',
            'AI_EXTRACT',
            'VALIDATION',
            'DUPLICATE_CHECK',
            'DB_INSERT',
            'HUMAN_REVIEW',
            'SYSTEM_ERROR'
        )
    ),
    status VARCHAR(32) NOT NULL CHECK (status IN ('SUCCESS', 'WARNING', 'DUPLICATE', 'ERROR')),
    message TEXT NOT NULL,
    error_details JSONB DEFAULT '{}'::jsonb,
    created_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

CREATE INDEX IF NOT EXISTS idx_logs_invoice_id ON invoice_processing_logs (invoice_id);
CREATE INDEX IF NOT EXISTS idx_logs_created_at ON invoice_processing_logs (created_at DESC);
CREATE INDEX IF NOT EXISTS idx_logs_status ON invoice_processing_logs (status);

-- Trigger to automatically update updated_at on invoices
CREATE OR REPLACE FUNCTION update_updated_at_column()
RETURNS TRIGGER AS $$
BEGIN
    NEW.updated_at = NOW();
    RETURN NEW;
END;
$$ LANGUAGE plpgsql;

DROP TRIGGER IF EXISTS trg_invoices_updated_at ON invoices;
CREATE TRIGGER trg_invoices_updated_at
    BEFORE UPDATE ON invoices
    FOR EACH ROW
    EXECUTE FUNCTION update_updated_at_column();
