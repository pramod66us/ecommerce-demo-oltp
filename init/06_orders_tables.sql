-- ============================================================
-- Amazon OLTP — ORDERS Schema Tables (Customers, Orders, Payments)
-- ============================================================

-- ------------------------------------------------------------
-- orders.customer
-- ------------------------------------------------------------
CREATE TABLE orders.customer (
    customer_id             SERIAL PRIMARY KEY,
    email                   VARCHAR(255)   NOT NULL UNIQUE,
    first_name              VARCHAR(100)   NOT NULL,
    last_name               VARCHAR(100)   NOT NULL,
    phone                   VARCHAR(30),
    date_of_birth           DATE,
    gender                  VARCHAR(10)    CHECK (gender IN ('male','female','other','prefer_not_to_say')),
    country_id              INT            NOT NULL REFERENCES core.country(country_id),
    account_status          VARCHAR(20)    NOT NULL DEFAULT 'active' CHECK (account_status IN ('active','suspended','closed','pending_verification')),
    email_verified          BOOLEAN        NOT NULL DEFAULT FALSE,
    registered_at           TIMESTAMPTZ    NOT NULL DEFAULT NOW(),
    last_login_at           TIMESTAMPTZ,
    is_active               BOOLEAN        NOT NULL DEFAULT TRUE,
    created_at              TIMESTAMPTZ    NOT NULL DEFAULT NOW(),
    updated_at              TIMESTAMPTZ    NOT NULL DEFAULT NOW()
);
CREATE INDEX idx_customer_country ON orders.customer(country_id);
CREATE INDEX idx_customer_email ON orders.customer(email);
CREATE TRIGGER trg_customer_updated_at BEFORE UPDATE ON orders.customer
    FOR EACH ROW EXECUTE FUNCTION update_updated_at();

-- ------------------------------------------------------------
-- orders.customer_address
-- ------------------------------------------------------------
CREATE TABLE orders.customer_address (
    address_id              SERIAL PRIMARY KEY,
    customer_id             INT            NOT NULL REFERENCES orders.customer(customer_id),
    address_type_id         INT            NOT NULL REFERENCES core.address_type(address_type_id),
    full_name               VARCHAR(200)   NOT NULL,
    phone                   VARCHAR(30),
    address_line1           VARCHAR(255)   NOT NULL,
    address_line2           VARCHAR(255),
    city_id                 INT            REFERENCES core.city(city_id),
    city_name               VARCHAR(100),
    state_name              VARCHAR(100),
    postal_code             VARCHAR(20),
    country_id              INT            NOT NULL REFERENCES core.country(country_id),
    is_default              BOOLEAN        NOT NULL DEFAULT FALSE,
    is_active               BOOLEAN        NOT NULL DEFAULT TRUE,
    created_at              TIMESTAMPTZ    NOT NULL DEFAULT NOW(),
    updated_at              TIMESTAMPTZ    NOT NULL DEFAULT NOW()
);
CREATE INDEX idx_caddr_customer ON orders.customer_address(customer_id);
CREATE TRIGGER trg_caddr_updated_at BEFORE UPDATE ON orders.customer_address
    FOR EACH ROW EXECUTE FUNCTION update_updated_at();

-- ------------------------------------------------------------
-- orders.customer_payment_method
-- ------------------------------------------------------------
CREATE TABLE orders.customer_payment_method (
    cpm_id                  SERIAL PRIMARY KEY,
    customer_id             INT            NOT NULL REFERENCES orders.customer(customer_id),
    payment_method_ref_id   INT            NOT NULL REFERENCES core.payment_method_ref(payment_method_ref_id),
    display_label           VARCHAR(100),  -- last 4 digits, UPI ID mask, etc.
    is_default              BOOLEAN        NOT NULL DEFAULT FALSE,
    expires_at              DATE,
    is_active               BOOLEAN        NOT NULL DEFAULT TRUE,
    created_at              TIMESTAMPTZ    NOT NULL DEFAULT NOW(),
    updated_at              TIMESTAMPTZ    NOT NULL DEFAULT NOW()
);
CREATE INDEX idx_cpm_customer ON orders.customer_payment_method(customer_id);
CREATE TRIGGER trg_cpm_updated_at BEFORE UPDATE ON orders.customer_payment_method
    FOR EACH ROW EXECUTE FUNCTION update_updated_at();

-- ------------------------------------------------------------
-- orders.prime_membership
-- ------------------------------------------------------------
CREATE TABLE orders.prime_membership (
    membership_id           SERIAL PRIMARY KEY,
    customer_id             INT            NOT NULL REFERENCES orders.customer(customer_id),
    membership_type         VARCHAR(30)    NOT NULL CHECK (membership_type IN ('monthly','annual','student','family','trial')),
    start_date              DATE           NOT NULL,
    end_date                DATE,
    auto_renew              BOOLEAN        NOT NULL DEFAULT TRUE,
    currency_code           CHAR(3)        NOT NULL DEFAULT 'USD',
    amount_paid             NUMERIC(15,2)  NOT NULL,
    status                  VARCHAR(20)    NOT NULL DEFAULT 'active' CHECK (status IN ('active','expired','cancelled','paused')),
    created_at              TIMESTAMPTZ    NOT NULL DEFAULT NOW(),
    updated_at              TIMESTAMPTZ    NOT NULL DEFAULT NOW()
);
CREATE INDEX idx_prime_customer ON orders.prime_membership(customer_id);
CREATE TRIGGER trg_prime_updated_at BEFORE UPDATE ON orders.prime_membership
    FOR EACH ROW EXECUTE FUNCTION update_updated_at();

-- ------------------------------------------------------------
-- orders.order
-- ------------------------------------------------------------
CREATE TABLE orders.order (
    order_id                SERIAL PRIMARY KEY,
    order_number            VARCHAR(30)    NOT NULL UNIQUE,  -- e.g. 114-1234567-8901234
    customer_id             INT            NOT NULL REFERENCES orders.customer(customer_id),
    shipping_address_id     INT            NOT NULL REFERENCES orders.customer_address(address_id),
    billing_address_id      INT            REFERENCES orders.customer_address(address_id),
    country_id              INT            NOT NULL REFERENCES core.country(country_id),
    currency_code           CHAR(3)        NOT NULL DEFAULT 'USD',
    order_status            VARCHAR(30)    NOT NULL DEFAULT 'pending' CHECK (order_status IN ('pending','confirmed','partially_shipped','shipped','delivered','cancelled','returned','refunded')),
    order_channel           VARCHAR(20)    NOT NULL DEFAULT 'web' CHECK (order_channel IN ('web','mobile_app','alexa','api','store')),
    is_prime_order          BOOLEAN        NOT NULL DEFAULT FALSE,
    is_gift                 BOOLEAN        NOT NULL DEFAULT FALSE,
    subtotal_amount         NUMERIC(15,2)  NOT NULL DEFAULT 0,
    shipping_amount         NUMERIC(15,2)  NOT NULL DEFAULT 0,
    tax_amount              NUMERIC(15,2)  NOT NULL DEFAULT 0,
    discount_amount         NUMERIC(15,2)  NOT NULL DEFAULT 0,
    total_amount            NUMERIC(15,2)  NOT NULL DEFAULT 0,
    ordered_at              TIMESTAMPTZ    NOT NULL DEFAULT NOW(),
    promised_delivery_date  DATE,
    is_active               BOOLEAN        NOT NULL DEFAULT TRUE,
    created_at              TIMESTAMPTZ    NOT NULL DEFAULT NOW(),
    updated_at              TIMESTAMPTZ    NOT NULL DEFAULT NOW()
);
CREATE INDEX idx_order_customer ON orders.order(customer_id);
CREATE INDEX idx_order_status ON orders.order(order_status);
CREATE INDEX idx_order_ordered_at ON orders.order(ordered_at);
CREATE INDEX idx_order_country ON orders.order(country_id);
CREATE TRIGGER trg_order_updated_at BEFORE UPDATE ON orders.order
    FOR EACH ROW EXECUTE FUNCTION update_updated_at();

-- ------------------------------------------------------------
-- orders.order_item
-- ------------------------------------------------------------
CREATE TABLE orders.order_item (
    order_item_id           SERIAL PRIMARY KEY,
    order_id                INT            NOT NULL REFERENCES orders.order(order_id),
    product_id              INT            NOT NULL REFERENCES catalog.product(product_id),
    seller_id               INT            NOT NULL REFERENCES seller.seller(seller_id),
    listing_id              INT            REFERENCES seller.seller_listing(listing_id),
    quantity                INT            NOT NULL DEFAULT 1,
    unit_price              NUMERIC(15,2)  NOT NULL,
    currency_code           CHAR(3)        NOT NULL DEFAULT 'USD',
    tax_amount              NUMERIC(15,2)  NOT NULL DEFAULT 0,
    discount_amount         NUMERIC(15,2)  NOT NULL DEFAULT 0,
    line_total              NUMERIC(15,2)  NOT NULL,
    fulfillment_channel     VARCHAR(10)    NOT NULL CHECK (fulfillment_channel IN ('FBA','FBM')),
    item_status             VARCHAR(30)    NOT NULL DEFAULT 'pending' CHECK (item_status IN ('pending','confirmed','shipped','delivered','cancelled','returned','refunded')),
    is_gift_wrapped         BOOLEAN        NOT NULL DEFAULT FALSE,
    created_at              TIMESTAMPTZ    NOT NULL DEFAULT NOW(),
    updated_at              TIMESTAMPTZ    NOT NULL DEFAULT NOW()
);
CREATE INDEX idx_oitem_order ON orders.order_item(order_id);
CREATE INDEX idx_oitem_product ON orders.order_item(product_id);
CREATE INDEX idx_oitem_seller ON orders.order_item(seller_id);
CREATE TRIGGER trg_oitem_updated_at BEFORE UPDATE ON orders.order_item
    FOR EACH ROW EXECUTE FUNCTION update_updated_at();

-- ------------------------------------------------------------
-- orders.order_status_history
-- ------------------------------------------------------------
CREATE TABLE orders.order_status_history (
    status_history_id       SERIAL PRIMARY KEY,
    order_id                INT            NOT NULL REFERENCES orders.order(order_id),
    order_item_id           INT            REFERENCES orders.order_item(order_item_id),
    status                  VARCHAR(30)    NOT NULL,
    notes                   TEXT,
    changed_by              VARCHAR(50)    NOT NULL DEFAULT 'system',
    changed_at              TIMESTAMPTZ    NOT NULL DEFAULT NOW(),
    created_at              TIMESTAMPTZ    NOT NULL DEFAULT NOW(),
    updated_at              TIMESTAMPTZ    NOT NULL DEFAULT NOW()
);
CREATE INDEX idx_osh_order ON orders.order_status_history(order_id);
CREATE INDEX idx_osh_changed_at ON orders.order_status_history(changed_at);
CREATE TRIGGER trg_osh_updated_at BEFORE UPDATE ON orders.order_status_history
    FOR EACH ROW EXECUTE FUNCTION update_updated_at();

-- ------------------------------------------------------------
-- orders.payment
-- ------------------------------------------------------------
CREATE TABLE orders.payment (
    payment_id              SERIAL PRIMARY KEY,
    order_id                INT            NOT NULL REFERENCES orders.order(order_id),
    customer_id             INT            NOT NULL REFERENCES orders.customer(customer_id),
    cpm_id                  INT            REFERENCES orders.customer_payment_method(cpm_id),
    payment_method_ref_id   INT            REFERENCES core.payment_method_ref(payment_method_ref_id),
    currency_code           CHAR(3)        NOT NULL DEFAULT 'USD',
    amount                  NUMERIC(15,2)  NOT NULL,
    payment_status          VARCHAR(20)    NOT NULL DEFAULT 'pending' CHECK (payment_status IN ('pending','authorized','captured','failed','refunded','partially_refunded','chargeback')),
    gateway_txn_id          VARCHAR(100),
    payment_initiated_at    TIMESTAMPTZ    NOT NULL DEFAULT NOW(),
    payment_completed_at    TIMESTAMPTZ,
    created_at              TIMESTAMPTZ    NOT NULL DEFAULT NOW(),
    updated_at              TIMESTAMPTZ    NOT NULL DEFAULT NOW()
);
CREATE INDEX idx_payment_order ON orders.payment(order_id);
CREATE INDEX idx_payment_customer ON orders.payment(customer_id);
CREATE INDEX idx_payment_status ON orders.payment(payment_status);
CREATE TRIGGER trg_payment_updated_at BEFORE UPDATE ON orders.payment
    FOR EACH ROW EXECUTE FUNCTION update_updated_at();

-- ------------------------------------------------------------
-- orders.payment_refund
-- ------------------------------------------------------------
CREATE TABLE orders.payment_refund (
    refund_payment_id       SERIAL PRIMARY KEY,
    payment_id              INT            NOT NULL REFERENCES orders.payment(payment_id),
    order_id                INT            NOT NULL REFERENCES orders.order(order_id),
    currency_code           CHAR(3)        NOT NULL DEFAULT 'USD',
    refund_amount           NUMERIC(15,2)  NOT NULL,
    refund_reason           VARCHAR(100),
    refund_status           VARCHAR(20)    NOT NULL DEFAULT 'initiated' CHECK (refund_status IN ('initiated','processing','completed','failed')),
    refund_initiated_at     TIMESTAMPTZ    NOT NULL DEFAULT NOW(),
    refund_completed_at     TIMESTAMPTZ,
    created_at              TIMESTAMPTZ    NOT NULL DEFAULT NOW(),
    updated_at              TIMESTAMPTZ    NOT NULL DEFAULT NOW()
);
CREATE INDEX idx_prefund_payment ON orders.payment_refund(payment_id);
CREATE INDEX idx_prefund_order ON orders.payment_refund(order_id);
CREATE TRIGGER trg_prefund_updated_at BEFORE UPDATE ON orders.payment_refund
    FOR EACH ROW EXECUTE FUNCTION update_updated_at();

-- ------------------------------------------------------------
-- orders.gift_option
-- ------------------------------------------------------------
CREATE TABLE orders.gift_option (
    gift_option_id          SERIAL PRIMARY KEY,
    order_id                INT            NOT NULL REFERENCES orders.order(order_id),
    order_item_id           INT            REFERENCES orders.order_item(order_item_id),
    gift_message            TEXT,
    gift_wrap_style         VARCHAR(50),
    currency_code           CHAR(3)        NOT NULL DEFAULT 'USD',
    gift_wrap_cost          NUMERIC(15,2)  NOT NULL DEFAULT 0,
    created_at              TIMESTAMPTZ    NOT NULL DEFAULT NOW(),
    updated_at              TIMESTAMPTZ    NOT NULL DEFAULT NOW()
);
CREATE INDEX idx_gift_order ON orders.gift_option(order_id);
CREATE TRIGGER trg_gift_updated_at BEFORE UPDATE ON orders.gift_option
    FOR EACH ROW EXECUTE FUNCTION update_updated_at();

-- ------------------------------------------------------------
-- orders.return_request
-- ------------------------------------------------------------
CREATE TABLE orders.return_request (
    return_id               SERIAL PRIMARY KEY,
    order_id                INT            NOT NULL REFERENCES orders.order(order_id),
    customer_id             INT            NOT NULL REFERENCES orders.customer(customer_id),
    return_reason           VARCHAR(100)   NOT NULL,
    return_method           VARCHAR(30)    NOT NULL CHECK (return_method IN ('drop_off','pickup','store','mail')),
    return_status           VARCHAR(30)    NOT NULL DEFAULT 'requested' CHECK (return_status IN ('requested','approved','rejected','in_transit','received','refund_initiated','closed')),
    requested_at            TIMESTAMPTZ    NOT NULL DEFAULT NOW(),
    approved_at             TIMESTAMPTZ,
    received_at             TIMESTAMPTZ,
    is_active               BOOLEAN        NOT NULL DEFAULT TRUE,
    created_at              TIMESTAMPTZ    NOT NULL DEFAULT NOW(),
    updated_at              TIMESTAMPTZ    NOT NULL DEFAULT NOW()
);
CREATE INDEX idx_return_order ON orders.return_request(order_id);
CREATE INDEX idx_return_customer ON orders.return_request(customer_id);
CREATE TRIGGER trg_return_updated_at BEFORE UPDATE ON orders.return_request
    FOR EACH ROW EXECUTE FUNCTION update_updated_at();

-- ------------------------------------------------------------
-- orders.return_item
-- ------------------------------------------------------------
CREATE TABLE orders.return_item (
    return_item_id          SERIAL PRIMARY KEY,
    return_id               INT            NOT NULL REFERENCES orders.return_request(return_id),
    order_item_id           INT            NOT NULL REFERENCES orders.order_item(order_item_id),
    quantity_returned       INT            NOT NULL DEFAULT 1,
    item_condition          VARCHAR(30)    CHECK (item_condition IN ('unopened','opened','damaged','missing_parts','defective')),
    disposition             VARCHAR(30)    CHECK (disposition IN ('resellable','refurbish','destroy','vendor_return')),
    currency_code           CHAR(3)        NOT NULL DEFAULT 'USD',
    refund_amount           NUMERIC(15,2),
    created_at              TIMESTAMPTZ    NOT NULL DEFAULT NOW(),
    updated_at              TIMESTAMPTZ    NOT NULL DEFAULT NOW()
);
CREATE INDEX idx_retitem_return ON orders.return_item(return_id);
CREATE TRIGGER trg_retitem_updated_at BEFORE UPDATE ON orders.return_item
    FOR EACH ROW EXECUTE FUNCTION update_updated_at();

-- ------------------------------------------------------------
-- orders.refund
-- ------------------------------------------------------------
CREATE TABLE orders.refund (
    refund_id               SERIAL PRIMARY KEY,
    return_id               INT            REFERENCES orders.return_request(return_id),
    order_id                INT            NOT NULL REFERENCES orders.order(order_id),
    customer_id             INT            NOT NULL REFERENCES orders.customer(customer_id),
    currency_code           CHAR(3)        NOT NULL DEFAULT 'USD',
    refund_amount           NUMERIC(15,2)  NOT NULL,
    refund_type             VARCHAR(30)    NOT NULL CHECK (refund_type IN ('original_payment','amazon_pay_balance','gift_card','bank_transfer')),
    refund_status           VARCHAR(20)    NOT NULL DEFAULT 'pending' CHECK (refund_status IN ('pending','processing','completed','failed')),
    initiated_at            TIMESTAMPTZ    NOT NULL DEFAULT NOW(),
    completed_at            TIMESTAMPTZ,
    created_at              TIMESTAMPTZ    NOT NULL DEFAULT NOW(),
    updated_at              TIMESTAMPTZ    NOT NULL DEFAULT NOW()
);
CREATE INDEX idx_refund_order ON orders.refund(order_id);
CREATE INDEX idx_refund_customer ON orders.refund(customer_id);
CREATE TRIGGER trg_refund_updated_at BEFORE UPDATE ON orders.refund
    FOR EACH ROW EXECUTE FUNCTION update_updated_at();

-- ------------------------------------------------------------
-- orders.customer_service_case
-- ------------------------------------------------------------
CREATE TABLE orders.customer_service_case (
    case_id                 SERIAL PRIMARY KEY,
    customer_id             INT            NOT NULL REFERENCES orders.customer(customer_id),
    order_id                INT            REFERENCES orders.order(order_id),
    case_type               VARCHAR(50)    NOT NULL CHECK (case_type IN ('delivery_issue','return_request','payment_dispute','account_issue','product_complaint','a_to_z_claim','other')),
    subject                 VARCHAR(300)   NOT NULL,
    priority                VARCHAR(10)    NOT NULL DEFAULT 'medium' CHECK (priority IN ('low','medium','high','urgent')),
    status                  VARCHAR(20)    NOT NULL DEFAULT 'open' CHECK (status IN ('open','in_progress','pending_customer','resolved','closed','escalated')),
    assigned_to             VARCHAR(100),
    opened_at               TIMESTAMPTZ    NOT NULL DEFAULT NOW(),
    resolved_at             TIMESTAMPTZ,
    sla_due_at              TIMESTAMPTZ,
    created_at              TIMESTAMPTZ    NOT NULL DEFAULT NOW(),
    updated_at              TIMESTAMPTZ    NOT NULL DEFAULT NOW()
);
CREATE INDEX idx_case_customer ON orders.customer_service_case(customer_id);
CREATE INDEX idx_case_order ON orders.customer_service_case(order_id);
CREATE INDEX idx_case_status ON orders.customer_service_case(status);
CREATE TRIGGER trg_case_updated_at BEFORE UPDATE ON orders.customer_service_case
    FOR EACH ROW EXECUTE FUNCTION update_updated_at();

-- ------------------------------------------------------------
-- orders.cs_case_interaction
-- ------------------------------------------------------------
CREATE TABLE orders.cs_case_interaction (
    interaction_id          SERIAL PRIMARY KEY,
    case_id                 INT            NOT NULL REFERENCES orders.customer_service_case(case_id),
    interaction_type        VARCHAR(20)    NOT NULL CHECK (interaction_type IN ('message','call','email','action','note','escalation')),
    direction               VARCHAR(10)    CHECK (direction IN ('inbound','outbound','internal')),
    author_type             VARCHAR(20)    NOT NULL CHECK (author_type IN ('customer','agent','system','bot')),
    body                    TEXT,
    created_at              TIMESTAMPTZ    NOT NULL DEFAULT NOW(),
    updated_at              TIMESTAMPTZ    NOT NULL DEFAULT NOW()
);
CREATE INDEX idx_interact_case ON orders.cs_case_interaction(case_id);
CREATE TRIGGER trg_interact_updated_at BEFORE UPDATE ON orders.cs_case_interaction
    FOR EACH ROW EXECUTE FUNCTION update_updated_at();

-- ------------------------------------------------------------
-- orders.wishlist
-- ------------------------------------------------------------
CREATE TABLE orders.wishlist (
    wishlist_id             SERIAL PRIMARY KEY,
    customer_id             INT            NOT NULL REFERENCES orders.customer(customer_id),
    wishlist_name           VARCHAR(200)   NOT NULL DEFAULT 'My Wishlist',
    is_public               BOOLEAN        NOT NULL DEFAULT FALSE,
    is_active               BOOLEAN        NOT NULL DEFAULT TRUE,
    created_at              TIMESTAMPTZ    NOT NULL DEFAULT NOW(),
    updated_at              TIMESTAMPTZ    NOT NULL DEFAULT NOW()
);
CREATE INDEX idx_wishlist_customer ON orders.wishlist(customer_id);
CREATE TRIGGER trg_wishlist_updated_at BEFORE UPDATE ON orders.wishlist
    FOR EACH ROW EXECUTE FUNCTION update_updated_at();

-- ------------------------------------------------------------
-- orders.wishlist_item
-- ------------------------------------------------------------
CREATE TABLE orders.wishlist_item (
    wishlist_item_id        SERIAL PRIMARY KEY,
    wishlist_id             INT            NOT NULL REFERENCES orders.wishlist(wishlist_id),
    product_id              INT            NOT NULL REFERENCES catalog.product(product_id),
    priority                VARCHAR(10)    CHECK (priority IN ('low','medium','high')),
    desired_quantity        INT            NOT NULL DEFAULT 1,
    added_at                TIMESTAMPTZ    NOT NULL DEFAULT NOW(),
    created_at              TIMESTAMPTZ    NOT NULL DEFAULT NOW(),
    updated_at              TIMESTAMPTZ    NOT NULL DEFAULT NOW()
);
CREATE INDEX idx_witem_wishlist ON orders.wishlist_item(wishlist_id);
CREATE TRIGGER trg_witem_updated_at BEFORE UPDATE ON orders.wishlist_item
    FOR EACH ROW EXECUTE FUNCTION update_updated_at();

-- ------------------------------------------------------------
-- orders.subscribe_save
-- ------------------------------------------------------------
CREATE TABLE orders.subscribe_save (
    subscription_id         SERIAL PRIMARY KEY,
    customer_id             INT            NOT NULL REFERENCES orders.customer(customer_id),
    product_id              INT            NOT NULL REFERENCES catalog.product(product_id),
    seller_id               INT            NOT NULL REFERENCES seller.seller(seller_id),
    frequency_months        SMALLINT       NOT NULL DEFAULT 1,
    quantity                INT            NOT NULL DEFAULT 1,
    currency_code           CHAR(3)        NOT NULL DEFAULT 'USD',
    unit_price              NUMERIC(15,2)  NOT NULL,
    discount_pct            NUMERIC(5,2)   NOT NULL DEFAULT 5.0,
    status                  VARCHAR(20)    NOT NULL DEFAULT 'active' CHECK (status IN ('active','paused','cancelled')),
    next_delivery_date      DATE,
    last_order_id           INT            REFERENCES orders.order(order_id),
    created_at              TIMESTAMPTZ    NOT NULL DEFAULT NOW(),
    updated_at              TIMESTAMPTZ    NOT NULL DEFAULT NOW()
);
CREATE INDEX idx_ss_customer ON orders.subscribe_save(customer_id);
CREATE INDEX idx_ss_product ON orders.subscribe_save(product_id);
CREATE TRIGGER trg_ss_updated_at BEFORE UPDATE ON orders.subscribe_save
    FOR EACH ROW EXECUTE FUNCTION update_updated_at();

-- ------------------------------------------------------------
-- Back-fill FK on seller.seller_fee.order_id
-- ------------------------------------------------------------
ALTER TABLE seller.seller_fee
    ADD CONSTRAINT fk_fee_order FOREIGN KEY (order_id) REFERENCES orders.order(order_id);

-- Back-fill FK on catalog.product_review.customer_id
ALTER TABLE catalog.product_review
    ADD CONSTRAINT fk_review_customer FOREIGN KEY (customer_id) REFERENCES orders.customer(customer_id);

ALTER TABLE catalog.review_vote
    ADD CONSTRAINT fk_vote_customer FOREIGN KEY (customer_id) REFERENCES orders.customer(customer_id);

ALTER TABLE catalog.product_question
    ADD CONSTRAINT fk_question_customer FOREIGN KEY (customer_id) REFERENCES orders.customer(customer_id);

ALTER TABLE catalog.product_answer
    ADD CONSTRAINT fk_answer_customer FOREIGN KEY (customer_id) REFERENCES orders.customer(customer_id);

-- Back-fill FK on catalog.product_pricing.seller_id
ALTER TABLE catalog.product_pricing
    ADD CONSTRAINT fk_pricing_seller FOREIGN KEY (seller_id) REFERENCES seller.seller(seller_id);
