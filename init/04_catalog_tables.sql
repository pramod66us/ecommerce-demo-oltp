-- ============================================================
-- Amazon OLTP — CATALOG Schema Tables (Products & Listings)
-- ============================================================

-- ------------------------------------------------------------
-- catalog.brand
-- ------------------------------------------------------------
CREATE TABLE catalog.brand (
    brand_id        SERIAL PRIMARY KEY,
    brand_name      VARCHAR(200)  NOT NULL,
    brand_slug      VARCHAR(200)  NOT NULL UNIQUE,
    country_id      INT           REFERENCES core.country(country_id),
    is_registered   BOOLEAN       NOT NULL DEFAULT FALSE,
    is_active       BOOLEAN       NOT NULL DEFAULT TRUE,
    created_at      TIMESTAMPTZ   NOT NULL DEFAULT NOW(),
    updated_at      TIMESTAMPTZ   NOT NULL DEFAULT NOW()
);
CREATE TRIGGER trg_brand_updated_at BEFORE UPDATE ON catalog.brand
    FOR EACH ROW EXECUTE FUNCTION update_updated_at();

-- ------------------------------------------------------------
-- catalog.product
-- ------------------------------------------------------------
CREATE TABLE catalog.product (
    product_id          SERIAL PRIMARY KEY,
    asin                CHAR(10)       NOT NULL UNIQUE,
    parent_asin         CHAR(10),
    product_title       VARCHAR(500)   NOT NULL,
    brand_id            INT            REFERENCES catalog.brand(brand_id),
    category_id         INT            NOT NULL REFERENCES core.category(category_id),
    product_type        VARCHAR(30)    NOT NULL CHECK (product_type IN ('simple','variant_parent','variant_child','bundle')),
    model_number        VARCHAR(100),
    item_weight_grams   INT,
    length_cm           NUMERIC(8,2),
    width_cm            NUMERIC(8,2),
    height_cm           NUMERIC(8,2),
    is_hazmat           BOOLEAN        NOT NULL DEFAULT FALSE,
    is_adult            BOOLEAN        NOT NULL DEFAULT FALSE,
    is_active           BOOLEAN        NOT NULL DEFAULT TRUE,
    created_at          TIMESTAMPTZ    NOT NULL DEFAULT NOW(),
    updated_at          TIMESTAMPTZ    NOT NULL DEFAULT NOW()
);
CREATE INDEX idx_product_asin ON catalog.product(asin);
CREATE INDEX idx_product_brand ON catalog.product(brand_id);
CREATE INDEX idx_product_category ON catalog.product(category_id);
CREATE INDEX idx_product_parent_asin ON catalog.product(parent_asin);
CREATE TRIGGER trg_product_updated_at BEFORE UPDATE ON catalog.product
    FOR EACH ROW EXECUTE FUNCTION update_updated_at();

-- ------------------------------------------------------------
-- catalog.product_variant
-- ------------------------------------------------------------
CREATE TABLE catalog.product_variant (
    variant_id          SERIAL PRIMARY KEY,
    product_id          INT            NOT NULL REFERENCES catalog.product(product_id),
    sku                 VARCHAR(100)   NOT NULL UNIQUE,
    variant_name        VARCHAR(200),
    color               VARCHAR(50),
    size                VARCHAR(50),
    style               VARCHAR(50),
    barcode_upc         VARCHAR(20),
    barcode_ean         VARCHAR(20),
    is_active           BOOLEAN        NOT NULL DEFAULT TRUE,
    created_at          TIMESTAMPTZ    NOT NULL DEFAULT NOW(),
    updated_at          TIMESTAMPTZ    NOT NULL DEFAULT NOW()
);
CREATE INDEX idx_variant_product ON catalog.product_variant(product_id);
CREATE INDEX idx_variant_sku ON catalog.product_variant(sku);
CREATE TRIGGER trg_variant_updated_at BEFORE UPDATE ON catalog.product_variant
    FOR EACH ROW EXECUTE FUNCTION update_updated_at();

-- ------------------------------------------------------------
-- catalog.product_image
-- ------------------------------------------------------------
CREATE TABLE catalog.product_image (
    image_id            SERIAL PRIMARY KEY,
    product_id          INT            NOT NULL REFERENCES catalog.product(product_id),
    image_url           VARCHAR(500)   NOT NULL,
    image_type          VARCHAR(20)    NOT NULL CHECK (image_type IN ('main','pt01','pt02','pt03','lifestyle','infographic')),
    sort_order          SMALLINT       NOT NULL DEFAULT 1,
    is_active           BOOLEAN        NOT NULL DEFAULT TRUE,
    created_at          TIMESTAMPTZ    NOT NULL DEFAULT NOW(),
    updated_at          TIMESTAMPTZ    NOT NULL DEFAULT NOW()
);
CREATE INDEX idx_image_product ON catalog.product_image(product_id);
CREATE TRIGGER trg_image_updated_at BEFORE UPDATE ON catalog.product_image
    FOR EACH ROW EXECUTE FUNCTION update_updated_at();

-- ------------------------------------------------------------
-- catalog.product_attribute
-- ------------------------------------------------------------
CREATE TABLE catalog.product_attribute (
    attribute_id        SERIAL PRIMARY KEY,
    product_id          INT            NOT NULL REFERENCES catalog.product(product_id),
    attribute_name      VARCHAR(100)   NOT NULL,
    attribute_value     TEXT           NOT NULL,
    created_at          TIMESTAMPTZ    NOT NULL DEFAULT NOW(),
    updated_at          TIMESTAMPTZ    NOT NULL DEFAULT NOW()
);
CREATE INDEX idx_attr_product ON catalog.product_attribute(product_id);
CREATE TRIGGER trg_attr_updated_at BEFORE UPDATE ON catalog.product_attribute
    FOR EACH ROW EXECUTE FUNCTION update_updated_at();

-- ------------------------------------------------------------
-- catalog.product_pricing
-- ------------------------------------------------------------
CREATE TABLE catalog.product_pricing (
    pricing_id          SERIAL PRIMARY KEY,
    product_id          INT            NOT NULL REFERENCES catalog.product(product_id),
    seller_id           INT,           -- NULL = Amazon 1P price
    currency_code       CHAR(3)        NOT NULL DEFAULT 'USD',
    list_price          NUMERIC(15,2)  NOT NULL,
    sale_price          NUMERIC(15,2),
    cost_price          NUMERIC(15,2),
    effective_from      TIMESTAMPTZ    NOT NULL DEFAULT NOW(),
    effective_to        TIMESTAMPTZ,
    is_current          BOOLEAN        NOT NULL DEFAULT TRUE,
    created_at          TIMESTAMPTZ    NOT NULL DEFAULT NOW(),
    updated_at          TIMESTAMPTZ    NOT NULL DEFAULT NOW()
);
CREATE INDEX idx_pricing_product ON catalog.product_pricing(product_id);
CREATE INDEX idx_pricing_seller ON catalog.product_pricing(seller_id);
CREATE INDEX idx_pricing_current ON catalog.product_pricing(is_current);
CREATE TRIGGER trg_pricing_updated_at BEFORE UPDATE ON catalog.product_pricing
    FOR EACH ROW EXECUTE FUNCTION update_updated_at();

-- ------------------------------------------------------------
-- catalog.product_review
-- ------------------------------------------------------------
CREATE TABLE catalog.product_review (
    review_id           SERIAL PRIMARY KEY,
    product_id          INT            NOT NULL REFERENCES catalog.product(product_id),
    customer_id         INT,           -- FK added after orders schema
    rating              SMALLINT       NOT NULL CHECK (rating BETWEEN 1 AND 5),
    review_title        VARCHAR(255),
    review_body         TEXT,
    is_verified_purchase BOOLEAN       NOT NULL DEFAULT FALSE,
    helpful_votes       INT            NOT NULL DEFAULT 0,
    total_votes         INT            NOT NULL DEFAULT 0,
    is_deleted          BOOLEAN        NOT NULL DEFAULT FALSE,
    review_date         DATE           NOT NULL DEFAULT CURRENT_DATE,
    created_at          TIMESTAMPTZ    NOT NULL DEFAULT NOW(),
    updated_at          TIMESTAMPTZ    NOT NULL DEFAULT NOW()
);
CREATE INDEX idx_review_product ON catalog.product_review(product_id);
CREATE INDEX idx_review_customer ON catalog.product_review(customer_id);
CREATE INDEX idx_review_rating ON catalog.product_review(rating);
CREATE TRIGGER trg_review_updated_at BEFORE UPDATE ON catalog.product_review
    FOR EACH ROW EXECUTE FUNCTION update_updated_at();

-- ------------------------------------------------------------
-- catalog.review_vote
-- ------------------------------------------------------------
CREATE TABLE catalog.review_vote (
    vote_id             SERIAL PRIMARY KEY,
    review_id           INT            NOT NULL REFERENCES catalog.product_review(review_id),
    customer_id         INT,
    vote_type           VARCHAR(10)    NOT NULL CHECK (vote_type IN ('helpful','not_helpful')),
    created_at          TIMESTAMPTZ    NOT NULL DEFAULT NOW(),
    updated_at          TIMESTAMPTZ    NOT NULL DEFAULT NOW()
);
CREATE INDEX idx_vote_review ON catalog.review_vote(review_id);
CREATE TRIGGER trg_vote_updated_at BEFORE UPDATE ON catalog.review_vote
    FOR EACH ROW EXECUTE FUNCTION update_updated_at();

-- ------------------------------------------------------------
-- catalog.product_question
-- ------------------------------------------------------------
CREATE TABLE catalog.product_question (
    question_id         SERIAL PRIMARY KEY,
    product_id          INT            NOT NULL REFERENCES catalog.product(product_id),
    customer_id         INT,
    question_text       TEXT           NOT NULL,
    is_answered         BOOLEAN        NOT NULL DEFAULT FALSE,
    helpful_votes       INT            NOT NULL DEFAULT 0,
    created_at          TIMESTAMPTZ    NOT NULL DEFAULT NOW(),
    updated_at          TIMESTAMPTZ    NOT NULL DEFAULT NOW()
);
CREATE INDEX idx_question_product ON catalog.product_question(product_id);
CREATE TRIGGER trg_question_updated_at BEFORE UPDATE ON catalog.product_question
    FOR EACH ROW EXECUTE FUNCTION update_updated_at();

-- ------------------------------------------------------------
-- catalog.product_answer
-- ------------------------------------------------------------
CREATE TABLE catalog.product_answer (
    answer_id           SERIAL PRIMARY KEY,
    question_id         INT            NOT NULL REFERENCES catalog.product_question(question_id),
    customer_id         INT,
    answered_by_type    VARCHAR(20)    NOT NULL CHECK (answered_by_type IN ('customer','seller','amazon')),
    answer_text         TEXT           NOT NULL,
    helpful_votes       INT            NOT NULL DEFAULT 0,
    created_at          TIMESTAMPTZ    NOT NULL DEFAULT NOW(),
    updated_at          TIMESTAMPTZ    NOT NULL DEFAULT NOW()
);
CREATE INDEX idx_answer_question ON catalog.product_answer(question_id);
CREATE TRIGGER trg_answer_updated_at BEFORE UPDATE ON catalog.product_answer
    FOR EACH ROW EXECUTE FUNCTION update_updated_at();

-- ------------------------------------------------------------
-- catalog.deal_event
-- ------------------------------------------------------------
CREATE TABLE catalog.deal_event (
    deal_event_id       SERIAL PRIMARY KEY,
    event_name          VARCHAR(150)   NOT NULL,
    event_type          VARCHAR(30)    NOT NULL CHECK (event_type IN ('prime_day','black_friday','great_indian_festival','cyber_monday','lightning','seven_day','custom')),
    country_id          INT            REFERENCES core.country(country_id),
    start_date          DATE           NOT NULL,
    end_date            DATE           NOT NULL,
    is_active           BOOLEAN        NOT NULL DEFAULT TRUE,
    created_at          TIMESTAMPTZ    NOT NULL DEFAULT NOW(),
    updated_at          TIMESTAMPTZ    NOT NULL DEFAULT NOW()
);
CREATE TRIGGER trg_dealevent_updated_at BEFORE UPDATE ON catalog.deal_event
    FOR EACH ROW EXECUTE FUNCTION update_updated_at();

-- ------------------------------------------------------------
-- catalog.deal
-- ------------------------------------------------------------
CREATE TABLE catalog.deal (
    deal_id             SERIAL PRIMARY KEY,
    deal_event_id       INT            REFERENCES catalog.deal_event(deal_event_id),
    product_id          INT            NOT NULL REFERENCES catalog.product(product_id),
    deal_type           VARCHAR(30)    NOT NULL CHECK (deal_type IN ('lightning','7day','coupon','prime_exclusive','best_deal')),
    discount_pct        NUMERIC(5,2),
    deal_price          NUMERIC(15,2),
    currency_code       CHAR(3)        NOT NULL DEFAULT 'USD',
    max_quantity        INT,
    claimed_quantity    INT            NOT NULL DEFAULT 0,
    start_at            TIMESTAMPTZ    NOT NULL,
    end_at              TIMESTAMPTZ    NOT NULL,
    is_active           BOOLEAN        NOT NULL DEFAULT TRUE,
    created_at          TIMESTAMPTZ    NOT NULL DEFAULT NOW(),
    updated_at          TIMESTAMPTZ    NOT NULL DEFAULT NOW()
);
CREATE INDEX idx_deal_product ON catalog.deal(product_id);
CREATE INDEX idx_deal_event ON catalog.deal(deal_event_id);
CREATE TRIGGER trg_deal_updated_at BEFORE UPDATE ON catalog.deal
    FOR EACH ROW EXECUTE FUNCTION update_updated_at();
