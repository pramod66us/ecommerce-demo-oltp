-- ============================================================
-- Amazon OLTP — CORE Schema Tables (Reference & Master Data)
-- ============================================================

-- Auto-update trigger function (shared across all schemas)
CREATE OR REPLACE FUNCTION update_updated_at()
RETURNS TRIGGER AS $$
BEGIN
    NEW.updated_at = NOW();
    RETURN NEW;
END;
$$ LANGUAGE plpgsql;

-- ------------------------------------------------------------
-- core.country
-- ------------------------------------------------------------
CREATE TABLE core.country (
    country_id      SERIAL PRIMARY KEY,
    country_code    CHAR(2)       NOT NULL UNIQUE,
    country_name    VARCHAR(100)  NOT NULL,
    currency_code   CHAR(3)       NOT NULL,
    is_active       BOOLEAN       NOT NULL DEFAULT TRUE,
    created_at      TIMESTAMPTZ   NOT NULL DEFAULT NOW(),
    updated_at      TIMESTAMPTZ   NOT NULL DEFAULT NOW()
);
CREATE TRIGGER trg_country_updated_at BEFORE UPDATE ON core.country
    FOR EACH ROW EXECUTE FUNCTION update_updated_at();

-- ------------------------------------------------------------
-- core.region
-- ------------------------------------------------------------
CREATE TABLE core.region (
    region_id       SERIAL PRIMARY KEY,
    country_id      INT           NOT NULL REFERENCES core.country(country_id),
    region_code     VARCHAR(10)   NOT NULL,
    region_name     VARCHAR(100)  NOT NULL,
    is_active       BOOLEAN       NOT NULL DEFAULT TRUE,
    created_at      TIMESTAMPTZ   NOT NULL DEFAULT NOW(),
    updated_at      TIMESTAMPTZ   NOT NULL DEFAULT NOW()
);
CREATE INDEX idx_region_country ON core.region(country_id);
CREATE TRIGGER trg_region_updated_at BEFORE UPDATE ON core.region
    FOR EACH ROW EXECUTE FUNCTION update_updated_at();

-- ------------------------------------------------------------
-- core.city
-- ------------------------------------------------------------
CREATE TABLE core.city (
    city_id         SERIAL PRIMARY KEY,
    region_id       INT           NOT NULL REFERENCES core.region(region_id),
    city_name       VARCHAR(100)  NOT NULL,
    postal_code     VARCHAR(20),
    is_active       BOOLEAN       NOT NULL DEFAULT TRUE,
    created_at      TIMESTAMPTZ   NOT NULL DEFAULT NOW(),
    updated_at      TIMESTAMPTZ   NOT NULL DEFAULT NOW()
);
CREATE INDEX idx_city_region ON core.city(region_id);
CREATE TRIGGER trg_city_updated_at BEFORE UPDATE ON core.city
    FOR EACH ROW EXECUTE FUNCTION update_updated_at();

-- ------------------------------------------------------------
-- core.category
-- ------------------------------------------------------------
CREATE TABLE core.category (
    category_id     SERIAL PRIMARY KEY,
    parent_id       INT           REFERENCES core.category(category_id),
    category_name   VARCHAR(150)  NOT NULL,
    category_slug   VARCHAR(150)  NOT NULL UNIQUE,
    level           SMALLINT      NOT NULL DEFAULT 1,
    is_active       BOOLEAN       NOT NULL DEFAULT TRUE,
    created_at      TIMESTAMPTZ   NOT NULL DEFAULT NOW(),
    updated_at      TIMESTAMPTZ   NOT NULL DEFAULT NOW()
);
CREATE INDEX idx_category_parent ON core.category(parent_id);
CREATE TRIGGER trg_category_updated_at BEFORE UPDATE ON core.category
    FOR EACH ROW EXECUTE FUNCTION update_updated_at();

-- ------------------------------------------------------------
-- core.fulfillment_center
-- ------------------------------------------------------------
CREATE TABLE core.fulfillment_center (
    fc_id           SERIAL PRIMARY KEY,
    fc_code         VARCHAR(10)   NOT NULL UNIQUE,
    fc_name         VARCHAR(150)  NOT NULL,
    fc_type         VARCHAR(50)   NOT NULL CHECK (fc_type IN ('sortation','fulfillment','delivery_station','returns','fresh')),
    city_id         INT           NOT NULL REFERENCES core.city(city_id),
    country_id      INT           NOT NULL REFERENCES core.country(country_id),
    address_line1   VARCHAR(255),
    total_sqft      INT,
    is_active       BOOLEAN       NOT NULL DEFAULT TRUE,
    created_at      TIMESTAMPTZ   NOT NULL DEFAULT NOW(),
    updated_at      TIMESTAMPTZ   NOT NULL DEFAULT NOW()
);
CREATE INDEX idx_fc_country ON core.fulfillment_center(country_id);
CREATE TRIGGER trg_fc_updated_at BEFORE UPDATE ON core.fulfillment_center
    FOR EACH ROW EXECUTE FUNCTION update_updated_at();

-- ------------------------------------------------------------
-- core.carrier
-- ------------------------------------------------------------
CREATE TABLE core.carrier (
    carrier_id      SERIAL PRIMARY KEY,
    carrier_code    VARCHAR(20)   NOT NULL UNIQUE,
    carrier_name    VARCHAR(100)  NOT NULL,
    carrier_type    VARCHAR(30)   NOT NULL CHECK (carrier_type IN ('amazon','third_party','postal')),
    country_id      INT           REFERENCES core.country(country_id),
    is_active       BOOLEAN       NOT NULL DEFAULT TRUE,
    created_at      TIMESTAMPTZ   NOT NULL DEFAULT NOW(),
    updated_at      TIMESTAMPTZ   NOT NULL DEFAULT NOW()
);
CREATE TRIGGER trg_carrier_updated_at BEFORE UPDATE ON core.carrier
    FOR EACH ROW EXECUTE FUNCTION update_updated_at();

-- ------------------------------------------------------------
-- core.currency
-- ------------------------------------------------------------
CREATE TABLE core.currency (
    currency_id     SERIAL PRIMARY KEY,
    currency_code   CHAR(3)       NOT NULL UNIQUE,
    currency_name   VARCHAR(50)   NOT NULL,
    symbol          VARCHAR(5)    NOT NULL,
    usd_rate        NUMERIC(12,6) NOT NULL DEFAULT 1.0,
    is_active       BOOLEAN       NOT NULL DEFAULT TRUE,
    created_at      TIMESTAMPTZ   NOT NULL DEFAULT NOW(),
    updated_at      TIMESTAMPTZ   NOT NULL DEFAULT NOW()
);
CREATE TRIGGER trg_currency_updated_at BEFORE UPDATE ON core.currency
    FOR EACH ROW EXECUTE FUNCTION update_updated_at();

-- ------------------------------------------------------------
-- core.payment_method_ref
-- ------------------------------------------------------------
CREATE TABLE core.payment_method_ref (
    payment_method_ref_id   SERIAL PRIMARY KEY,
    method_code             VARCHAR(30)  NOT NULL UNIQUE,
    method_name             VARCHAR(100) NOT NULL,
    country_id              INT          REFERENCES core.country(country_id),
    is_active               BOOLEAN      NOT NULL DEFAULT TRUE,
    created_at              TIMESTAMPTZ  NOT NULL DEFAULT NOW(),
    updated_at              TIMESTAMPTZ  NOT NULL DEFAULT NOW()
);
CREATE TRIGGER trg_pmref_updated_at BEFORE UPDATE ON core.payment_method_ref
    FOR EACH ROW EXECUTE FUNCTION update_updated_at();

-- ------------------------------------------------------------
-- core.address_type
-- ------------------------------------------------------------
CREATE TABLE core.address_type (
    address_type_id SERIAL PRIMARY KEY,
    type_code       VARCHAR(20)  NOT NULL UNIQUE,
    type_name       VARCHAR(50)  NOT NULL,
    created_at      TIMESTAMPTZ  NOT NULL DEFAULT NOW(),
    updated_at      TIMESTAMPTZ  NOT NULL DEFAULT NOW()
);
CREATE TRIGGER trg_addrtype_updated_at BEFORE UPDATE ON core.address_type
    FOR EACH ROW EXECUTE FUNCTION update_updated_at();

-- ------------------------------------------------------------
-- core.warehouse_zone
-- ------------------------------------------------------------
CREATE TABLE core.warehouse_zone (
    zone_id         SERIAL PRIMARY KEY,
    fc_id           INT          NOT NULL REFERENCES core.fulfillment_center(fc_id),
    zone_code       VARCHAR(10)  NOT NULL,
    zone_name       VARCHAR(100) NOT NULL,
    zone_type       VARCHAR(30)  CHECK (zone_type IN ('receiving','storage','picking','packing','shipping','returns')),
    created_at      TIMESTAMPTZ  NOT NULL DEFAULT NOW(),
    updated_at      TIMESTAMPTZ  NOT NULL DEFAULT NOW()
);
CREATE INDEX idx_zone_fc ON core.warehouse_zone(fc_id);
CREATE TRIGGER trg_zone_updated_at BEFORE UPDATE ON core.warehouse_zone
    FOR EACH ROW EXECUTE FUNCTION update_updated_at();

-- ------------------------------------------------------------
-- core.storage_bin
-- ------------------------------------------------------------
CREATE TABLE core.storage_bin (
    bin_id          SERIAL PRIMARY KEY,
    zone_id         INT          NOT NULL REFERENCES core.warehouse_zone(zone_id),
    bin_code        VARCHAR(20)  NOT NULL,
    bin_type        VARCHAR(20)  CHECK (bin_type IN ('pallet','shelf','floor','cage','refrigerated')),
    capacity_units  INT          NOT NULL DEFAULT 100,
    is_active       BOOLEAN      NOT NULL DEFAULT TRUE,
    created_at      TIMESTAMPTZ  NOT NULL DEFAULT NOW(),
    updated_at      TIMESTAMPTZ  NOT NULL DEFAULT NOW()
);
CREATE INDEX idx_bin_zone ON core.storage_bin(zone_id);
CREATE TRIGGER trg_bin_updated_at BEFORE UPDATE ON core.storage_bin
    FOR EACH ROW EXECUTE FUNCTION update_updated_at();
