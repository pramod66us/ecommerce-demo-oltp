-- ============================================================
-- Amazon OLTP — SELLER Schema Tables (Seller & Vendor Mgmt)
-- ============================================================

-- ------------------------------------------------------------
-- seller.seller
-- ------------------------------------------------------------
CREATE TABLE seller.seller (
    seller_id               SERIAL PRIMARY KEY,
    seller_name             VARCHAR(200)   NOT NULL,
    seller_display_name     VARCHAR(200),
    email                   VARCHAR(255)   NOT NULL UNIQUE,
    phone                   VARCHAR(30),
    country_id              INT            NOT NULL REFERENCES core.country(country_id),
    seller_type             VARCHAR(20)    NOT NULL CHECK (seller_type IN ('individual','professional')),
    account_status          VARCHAR(20)    NOT NULL DEFAULT 'active' CHECK (account_status IN ('active','suspended','deactivated','under_review')),
    registered_at           TIMESTAMPTZ    NOT NULL DEFAULT NOW(),
    is_brand_registered     BOOLEAN        NOT NULL DEFAULT FALSE,
    is_fba_enabled          BOOLEAN        NOT NULL DEFAULT TRUE,
    is_active               BOOLEAN        NOT NULL DEFAULT TRUE,
    created_at              TIMESTAMPTZ    NOT NULL DEFAULT NOW(),
    updated_at              TIMESTAMPTZ    NOT NULL DEFAULT NOW()
);
CREATE INDEX idx_seller_country ON seller.seller(country_id);
CREATE TRIGGER trg_seller_updated_at BEFORE UPDATE ON seller.seller
    FOR EACH ROW EXECUTE FUNCTION update_updated_at();

-- ------------------------------------------------------------
-- seller.seller_performance
-- ------------------------------------------------------------
CREATE TABLE seller.seller_performance (
    perf_id                 SERIAL PRIMARY KEY,
    seller_id               INT            NOT NULL REFERENCES seller.seller(seller_id),
    period_month            DATE           NOT NULL,  -- first day of month
    order_defect_rate       NUMERIC(6,4),
    late_shipment_rate      NUMERIC(6,4),
    pre_cancel_rate         NUMERIC(6,4),
    valid_tracking_rate     NUMERIC(6,4),
    on_time_delivery_rate   NUMERIC(6,4),
    customer_response_time_hrs NUMERIC(6,2),
    total_orders            INT            NOT NULL DEFAULT 0,
    negative_feedback_count INT            NOT NULL DEFAULT 0,
    a_to_z_claims           INT            NOT NULL DEFAULT 0,
    account_health_score    SMALLINT       CHECK (account_health_score BETWEEN 0 AND 1000),
    created_at              TIMESTAMPTZ    NOT NULL DEFAULT NOW(),
    updated_at              TIMESTAMPTZ    NOT NULL DEFAULT NOW()
);
CREATE INDEX idx_sellerperf_seller ON seller.seller_performance(seller_id);
CREATE INDEX idx_sellerperf_month ON seller.seller_performance(period_month);
CREATE TRIGGER trg_sellerperf_updated_at BEFORE UPDATE ON seller.seller_performance
    FOR EACH ROW EXECUTE FUNCTION update_updated_at();

-- ------------------------------------------------------------
-- seller.seller_fee
-- ------------------------------------------------------------
CREATE TABLE seller.seller_fee (
    fee_id                  SERIAL PRIMARY KEY,
    seller_id               INT            NOT NULL REFERENCES seller.seller(seller_id),
    period_month            DATE           NOT NULL,
    fee_type                VARCHAR(50)    NOT NULL CHECK (fee_type IN ('referral','fba_fulfillment','fba_storage','monthly_subscription','closing','refund_admin','other')),
    order_id                INT,           -- FK after orders schema
    product_id              INT            REFERENCES catalog.product(product_id),
    currency_code           CHAR(3)        NOT NULL DEFAULT 'USD',
    amount                  NUMERIC(15,2)  NOT NULL,
    created_at              TIMESTAMPTZ    NOT NULL DEFAULT NOW(),
    updated_at              TIMESTAMPTZ    NOT NULL DEFAULT NOW()
);
CREATE INDEX idx_fee_seller ON seller.seller_fee(seller_id);
CREATE INDEX idx_fee_period ON seller.seller_fee(period_month);
CREATE TRIGGER trg_fee_updated_at BEFORE UPDATE ON seller.seller_fee
    FOR EACH ROW EXECUTE FUNCTION update_updated_at();

-- ------------------------------------------------------------
-- seller.seller_listing  (Buy Box eligible listings)
-- ------------------------------------------------------------
CREATE TABLE seller.seller_listing (
    listing_id              SERIAL PRIMARY KEY,
    seller_id               INT            NOT NULL REFERENCES seller.seller(seller_id),
    product_id              INT            NOT NULL REFERENCES catalog.product(product_id),
    sku                     VARCHAR(100)   NOT NULL,
    condition               VARCHAR(20)    NOT NULL CHECK (condition IN ('new','used_like_new','used_good','used_acceptable','collectible')),
    fulfillment_channel     VARCHAR(10)    NOT NULL CHECK (fulfillment_channel IN ('FBA','FBM')),
    listed_price            NUMERIC(15,2)  NOT NULL,
    currency_code           CHAR(3)        NOT NULL DEFAULT 'USD',
    quantity_available      INT            NOT NULL DEFAULT 0,
    has_buy_box             BOOLEAN        NOT NULL DEFAULT FALSE,
    buy_box_won_at          TIMESTAMPTZ,
    is_active               BOOLEAN        NOT NULL DEFAULT TRUE,
    created_at              TIMESTAMPTZ    NOT NULL DEFAULT NOW(),
    updated_at              TIMESTAMPTZ    NOT NULL DEFAULT NOW()
);
CREATE INDEX idx_listing_seller ON seller.seller_listing(seller_id);
CREATE INDEX idx_listing_product ON seller.seller_listing(product_id);
CREATE INDEX idx_listing_buybox ON seller.seller_listing(has_buy_box);
CREATE TRIGGER trg_listing_updated_at BEFORE UPDATE ON seller.seller_listing
    FOR EACH ROW EXECUTE FUNCTION update_updated_at();

-- ------------------------------------------------------------
-- seller.seller_disbursement
-- ------------------------------------------------------------
CREATE TABLE seller.seller_disbursement (
    disbursement_id         SERIAL PRIMARY KEY,
    seller_id               INT            NOT NULL REFERENCES seller.seller(seller_id),
    disbursement_date       DATE           NOT NULL,
    currency_code           CHAR(3)        NOT NULL DEFAULT 'USD',
    gross_sales             NUMERIC(15,2)  NOT NULL DEFAULT 0,
    total_fees              NUMERIC(15,2)  NOT NULL DEFAULT 0,
    refunds_issued          NUMERIC(15,2)  NOT NULL DEFAULT 0,
    net_disbursement        NUMERIC(15,2)  NOT NULL DEFAULT 0,
    bank_transfer_ref       VARCHAR(100),
    status                  VARCHAR(20)    NOT NULL DEFAULT 'completed' CHECK (status IN ('pending','completed','failed','on_hold')),
    created_at              TIMESTAMPTZ    NOT NULL DEFAULT NOW(),
    updated_at              TIMESTAMPTZ    NOT NULL DEFAULT NOW()
);
CREATE INDEX idx_disb_seller ON seller.seller_disbursement(seller_id);
CREATE TRIGGER trg_disb_updated_at BEFORE UPDATE ON seller.seller_disbursement
    FOR EACH ROW EXECUTE FUNCTION update_updated_at();

-- ------------------------------------------------------------
-- seller.vendor
-- ------------------------------------------------------------
CREATE TABLE seller.vendor (
    vendor_id               SERIAL PRIMARY KEY,
    vendor_name             VARCHAR(200)   NOT NULL,
    vendor_code             VARCHAR(30)    NOT NULL UNIQUE,
    email                   VARCHAR(255)   NOT NULL,
    country_id              INT            NOT NULL REFERENCES core.country(country_id),
    vendor_type             VARCHAR(30)    NOT NULL CHECK (vendor_type IN ('manufacturer','distributor','wholesaler')),
    payment_terms_days      SMALLINT       NOT NULL DEFAULT 30,
    is_active               BOOLEAN        NOT NULL DEFAULT TRUE,
    created_at              TIMESTAMPTZ    NOT NULL DEFAULT NOW(),
    updated_at              TIMESTAMPTZ    NOT NULL DEFAULT NOW()
);
CREATE INDEX idx_vendor_country ON seller.vendor(country_id);
CREATE TRIGGER trg_vendor_updated_at BEFORE UPDATE ON seller.vendor
    FOR EACH ROW EXECUTE FUNCTION update_updated_at();

-- ------------------------------------------------------------
-- seller.vendor_purchase_order
-- ------------------------------------------------------------
CREATE TABLE seller.vendor_purchase_order (
    po_id                   SERIAL PRIMARY KEY,
    vendor_id               INT            NOT NULL REFERENCES seller.vendor(vendor_id),
    fc_id                   INT            NOT NULL REFERENCES core.fulfillment_center(fc_id),
    po_number               VARCHAR(50)    NOT NULL UNIQUE,
    po_date                 DATE           NOT NULL,
    expected_delivery_date  DATE,
    currency_code           CHAR(3)        NOT NULL DEFAULT 'USD',
    total_amount            NUMERIC(15,2)  NOT NULL DEFAULT 0,
    status                  VARCHAR(20)    NOT NULL DEFAULT 'draft' CHECK (status IN ('draft','submitted','confirmed','partially_received','received','cancelled')),
    created_at              TIMESTAMPTZ    NOT NULL DEFAULT NOW(),
    updated_at              TIMESTAMPTZ    NOT NULL DEFAULT NOW()
);
CREATE INDEX idx_po_vendor ON seller.vendor_purchase_order(vendor_id);
CREATE INDEX idx_po_fc ON seller.vendor_purchase_order(fc_id);
CREATE TRIGGER trg_po_updated_at BEFORE UPDATE ON seller.vendor_purchase_order
    FOR EACH ROW EXECUTE FUNCTION update_updated_at();

-- ------------------------------------------------------------
-- seller.vendor_po_line_item
-- ------------------------------------------------------------
CREATE TABLE seller.vendor_po_line_item (
    po_line_id              SERIAL PRIMARY KEY,
    po_id                   INT            NOT NULL REFERENCES seller.vendor_purchase_order(po_id),
    product_id              INT            NOT NULL REFERENCES catalog.product(product_id),
    quantity_ordered        INT            NOT NULL,
    quantity_received       INT            NOT NULL DEFAULT 0,
    unit_cost               NUMERIC(15,2)  NOT NULL,
    currency_code           CHAR(3)        NOT NULL DEFAULT 'USD',
    line_total              NUMERIC(15,2)  GENERATED ALWAYS AS (quantity_ordered * unit_cost) STORED,
    created_at              TIMESTAMPTZ    NOT NULL DEFAULT NOW(),
    updated_at              TIMESTAMPTZ    NOT NULL DEFAULT NOW()
);
CREATE INDEX idx_poline_po ON seller.vendor_po_line_item(po_id);
CREATE INDEX idx_poline_product ON seller.vendor_po_line_item(product_id);
CREATE TRIGGER trg_poline_updated_at BEFORE UPDATE ON seller.vendor_po_line_item
    FOR EACH ROW EXECUTE FUNCTION update_updated_at();

-- ------------------------------------------------------------
-- seller.vendor_invoice
-- ------------------------------------------------------------
CREATE TABLE seller.vendor_invoice (
    invoice_id              SERIAL PRIMARY KEY,
    po_id                   INT            NOT NULL REFERENCES seller.vendor_purchase_order(po_id),
    vendor_id               INT            NOT NULL REFERENCES seller.vendor(vendor_id),
    invoice_number          VARCHAR(100)   NOT NULL,
    invoice_date            DATE           NOT NULL,
    due_date                DATE,
    currency_code           CHAR(3)        NOT NULL DEFAULT 'USD',
    invoice_amount          NUMERIC(15,2)  NOT NULL,
    paid_amount             NUMERIC(15,2)  NOT NULL DEFAULT 0,
    status                  VARCHAR(20)    NOT NULL DEFAULT 'pending' CHECK (status IN ('pending','approved','paid','disputed','overdue')),
    created_at              TIMESTAMPTZ    NOT NULL DEFAULT NOW(),
    updated_at              TIMESTAMPTZ    NOT NULL DEFAULT NOW()
);
CREATE INDEX idx_invoice_po ON seller.vendor_invoice(po_id);
CREATE INDEX idx_invoice_vendor ON seller.vendor_invoice(vendor_id);
CREATE TRIGGER trg_invoice_updated_at BEFORE UPDATE ON seller.vendor_invoice
    FOR EACH ROW EXECUTE FUNCTION update_updated_at();
