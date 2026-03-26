-- ============================================================
-- Amazon OLTP — FULFILLMENT Schema Tables (Inventory, FC & Logistics)
-- ============================================================

-- ------------------------------------------------------------
-- fulfillment.inventory
-- ------------------------------------------------------------
CREATE TABLE fulfillment.inventory (
    inventory_id            SERIAL PRIMARY KEY,
    product_id              INT            NOT NULL REFERENCES catalog.product(product_id),
    fc_id                   INT            NOT NULL REFERENCES core.fulfillment_center(fc_id),
    bin_id                  INT            REFERENCES core.storage_bin(bin_id),
    quantity_on_hand        INT            NOT NULL DEFAULT 0,
    quantity_reserved       INT            NOT NULL DEFAULT 0,
    quantity_inbound        INT            NOT NULL DEFAULT 0,
    quantity_available      INT            GENERATED ALWAYS AS (quantity_on_hand - quantity_reserved) STORED,
    reorder_point           INT            NOT NULL DEFAULT 10,
    reorder_quantity        INT            NOT NULL DEFAULT 50,
    last_counted_at         TIMESTAMPTZ,
    is_active               BOOLEAN        NOT NULL DEFAULT TRUE,
    created_at              TIMESTAMPTZ    NOT NULL DEFAULT NOW(),
    updated_at              TIMESTAMPTZ    NOT NULL DEFAULT NOW(),
    UNIQUE (product_id, fc_id)
);
CREATE INDEX idx_inv_product ON fulfillment.inventory(product_id);
CREATE INDEX idx_inv_fc ON fulfillment.inventory(fc_id);
CREATE TRIGGER trg_inv_updated_at BEFORE UPDATE ON fulfillment.inventory
    FOR EACH ROW EXECUTE FUNCTION update_updated_at();

-- ------------------------------------------------------------
-- fulfillment.inventory_transaction
-- ------------------------------------------------------------
CREATE TABLE fulfillment.inventory_transaction (
    txn_id                  BIGSERIAL PRIMARY KEY,
    inventory_id            INT            NOT NULL REFERENCES fulfillment.inventory(inventory_id),
    product_id              INT            NOT NULL REFERENCES catalog.product(product_id),
    fc_id                   INT            NOT NULL REFERENCES core.fulfillment_center(fc_id),
    txn_type                VARCHAR(30)    NOT NULL CHECK (txn_type IN ('receive','pick','return_stock','transfer_out','transfer_in','adjustment','damage','dispose')),
    quantity_delta          INT            NOT NULL,
    reference_id            INT,           -- order_id or shipment_id depending on txn_type
    reference_type          VARCHAR(30),
    notes                   TEXT,
    created_at              TIMESTAMPTZ    NOT NULL DEFAULT NOW(),
    updated_at              TIMESTAMPTZ    NOT NULL DEFAULT NOW()
);
CREATE INDEX idx_invtxn_inventory ON fulfillment.inventory_transaction(inventory_id);
CREATE INDEX idx_invtxn_product ON fulfillment.inventory_transaction(product_id);
CREATE INDEX idx_invtxn_fc ON fulfillment.inventory_transaction(fc_id);
CREATE INDEX idx_invtxn_created ON fulfillment.inventory_transaction(created_at);
CREATE TRIGGER trg_invtxn_updated_at BEFORE UPDATE ON fulfillment.inventory_transaction
    FOR EACH ROW EXECUTE FUNCTION update_updated_at();

-- ------------------------------------------------------------
-- fulfillment.inbound_shipment
-- ------------------------------------------------------------
CREATE TABLE fulfillment.inbound_shipment (
    inbound_shipment_id     SERIAL PRIMARY KEY,
    seller_id               INT            REFERENCES seller.seller(seller_id),
    vendor_id               INT            REFERENCES seller.vendor(vendor_id),
    fc_id                   INT            NOT NULL REFERENCES core.fulfillment_center(fc_id),
    shipment_ref            VARCHAR(50)    NOT NULL UNIQUE,
    shipment_type           VARCHAR(20)    NOT NULL CHECK (shipment_type IN ('seller_fba','vendor_po','transfer')),
    carrier_id              INT            REFERENCES core.carrier(carrier_id),
    tracking_number         VARCHAR(100),
    status                  VARCHAR(20)    NOT NULL DEFAULT 'planned' CHECK (status IN ('planned','shipped','in_transit','receiving','received','closed','cancelled')),
    shipped_at              TIMESTAMPTZ,
    expected_at             DATE,
    received_at             TIMESTAMPTZ,
    total_units_expected    INT            NOT NULL DEFAULT 0,
    total_units_received    INT            NOT NULL DEFAULT 0,
    created_at              TIMESTAMPTZ    NOT NULL DEFAULT NOW(),
    updated_at              TIMESTAMPTZ    NOT NULL DEFAULT NOW()
);
CREATE INDEX idx_inbound_fc ON fulfillment.inbound_shipment(fc_id);
CREATE INDEX idx_inbound_seller ON fulfillment.inbound_shipment(seller_id);
CREATE TRIGGER trg_inbound_updated_at BEFORE UPDATE ON fulfillment.inbound_shipment
    FOR EACH ROW EXECUTE FUNCTION update_updated_at();

-- ------------------------------------------------------------
-- fulfillment.inbound_shipment_item
-- ------------------------------------------------------------
CREATE TABLE fulfillment.inbound_shipment_item (
    inbound_item_id         SERIAL PRIMARY KEY,
    inbound_shipment_id     INT            NOT NULL REFERENCES fulfillment.inbound_shipment(inbound_shipment_id),
    product_id              INT            NOT NULL REFERENCES catalog.product(product_id),
    quantity_expected       INT            NOT NULL,
    quantity_received       INT            NOT NULL DEFAULT 0,
    quantity_damaged        INT            NOT NULL DEFAULT 0,
    created_at              TIMESTAMPTZ    NOT NULL DEFAULT NOW(),
    updated_at              TIMESTAMPTZ    NOT NULL DEFAULT NOW()
);
CREATE INDEX idx_inbounditem_shipment ON fulfillment.inbound_shipment_item(inbound_shipment_id);
CREATE INDEX idx_inbounditem_product ON fulfillment.inbound_shipment_item(product_id);
CREATE TRIGGER trg_inbounditem_updated_at BEFORE UPDATE ON fulfillment.inbound_shipment_item
    FOR EACH ROW EXECUTE FUNCTION update_updated_at();

-- ------------------------------------------------------------
-- fulfillment.fc_transfer
-- ------------------------------------------------------------
CREATE TABLE fulfillment.fc_transfer (
    transfer_id             SERIAL PRIMARY KEY,
    from_fc_id              INT            NOT NULL REFERENCES core.fulfillment_center(fc_id),
    to_fc_id                INT            NOT NULL REFERENCES core.fulfillment_center(fc_id),
    transfer_ref            VARCHAR(50)    NOT NULL UNIQUE,
    status                  VARCHAR(20)    NOT NULL DEFAULT 'planned' CHECK (status IN ('planned','in_transit','received','cancelled')),
    initiated_at            TIMESTAMPTZ    NOT NULL DEFAULT NOW(),
    completed_at            TIMESTAMPTZ,
    carrier_id              INT            REFERENCES core.carrier(carrier_id),
    tracking_number         VARCHAR(100),
    created_at              TIMESTAMPTZ    NOT NULL DEFAULT NOW(),
    updated_at              TIMESTAMPTZ    NOT NULL DEFAULT NOW()
);
CREATE INDEX idx_transfer_from ON fulfillment.fc_transfer(from_fc_id);
CREATE INDEX idx_transfer_to ON fulfillment.fc_transfer(to_fc_id);
CREATE TRIGGER trg_transfer_updated_at BEFORE UPDATE ON fulfillment.fc_transfer
    FOR EACH ROW EXECUTE FUNCTION update_updated_at();

-- ------------------------------------------------------------
-- fulfillment.shipment (outbound)
-- ------------------------------------------------------------
CREATE TABLE fulfillment.shipment (
    shipment_id             SERIAL PRIMARY KEY,
    order_id                INT            NOT NULL REFERENCES orders.order(order_id),
    fc_id                   INT            NOT NULL REFERENCES core.fulfillment_center(fc_id),
    carrier_id              INT            NOT NULL REFERENCES core.carrier(carrier_id),
    tracking_number         VARCHAR(100)   UNIQUE,
    shipment_type           VARCHAR(20)    NOT NULL DEFAULT 'standard' CHECK (shipment_type IN ('standard','expedited','same_day','next_day','prime_now','fresh')),
    status                  VARCHAR(30)    NOT NULL DEFAULT 'pending' CHECK (status IN ('pending','packed','picked_up','in_transit','out_for_delivery','delivered','failed','returned')),
    is_prime_shipment       BOOLEAN        NOT NULL DEFAULT FALSE,
    packed_at               TIMESTAMPTZ,
    shipped_at              TIMESTAMPTZ,
    estimated_delivery_date DATE,
    actual_delivery_date    DATE,
    created_at              TIMESTAMPTZ    NOT NULL DEFAULT NOW(),
    updated_at              TIMESTAMPTZ    NOT NULL DEFAULT NOW()
);
CREATE INDEX idx_shipment_order ON fulfillment.shipment(order_id);
CREATE INDEX idx_shipment_fc ON fulfillment.shipment(fc_id);
CREATE INDEX idx_shipment_carrier ON fulfillment.shipment(carrier_id);
CREATE INDEX idx_shipment_status ON fulfillment.shipment(status);
CREATE TRIGGER trg_shipment_updated_at BEFORE UPDATE ON fulfillment.shipment
    FOR EACH ROW EXECUTE FUNCTION update_updated_at();

-- ------------------------------------------------------------
-- fulfillment.shipment_tracking
-- ------------------------------------------------------------
CREATE TABLE fulfillment.shipment_tracking (
    tracking_event_id       BIGSERIAL PRIMARY KEY,
    shipment_id             INT            NOT NULL REFERENCES fulfillment.shipment(shipment_id),
    event_type              VARCHAR(50)    NOT NULL,
    event_description       VARCHAR(300),
    location_city           VARCHAR(100),
    location_country        CHAR(2),
    event_timestamp         TIMESTAMPTZ    NOT NULL,
    created_at              TIMESTAMPTZ    NOT NULL DEFAULT NOW(),
    updated_at              TIMESTAMPTZ    NOT NULL DEFAULT NOW()
);
CREATE INDEX idx_track_shipment ON fulfillment.shipment_tracking(shipment_id);
CREATE INDEX idx_track_timestamp ON fulfillment.shipment_tracking(event_timestamp);
CREATE TRIGGER trg_track_updated_at BEFORE UPDATE ON fulfillment.shipment_tracking
    FOR EACH ROW EXECUTE FUNCTION update_updated_at();

-- ------------------------------------------------------------
-- fulfillment.delivery_attempt
-- ------------------------------------------------------------
CREATE TABLE fulfillment.delivery_attempt (
    attempt_id              SERIAL PRIMARY KEY,
    shipment_id             INT            NOT NULL REFERENCES fulfillment.shipment(shipment_id),
    attempt_number          SMALLINT       NOT NULL DEFAULT 1,
    attempt_type            VARCHAR(20)    NOT NULL CHECK (attempt_type IN ('standard','second','third','otp_required')),
    outcome                 VARCHAR(30)    NOT NULL CHECK (outcome IN ('delivered','not_home','address_issue','refused','rescheduled','returned')),
    attempted_at            TIMESTAMPTZ    NOT NULL DEFAULT NOW(),
    driver_id               INT,
    notes                   TEXT,
    created_at              TIMESTAMPTZ    NOT NULL DEFAULT NOW(),
    updated_at              TIMESTAMPTZ    NOT NULL DEFAULT NOW()
);
CREATE INDEX idx_attempt_shipment ON fulfillment.delivery_attempt(shipment_id);
CREATE TRIGGER trg_attempt_updated_at BEFORE UPDATE ON fulfillment.delivery_attempt
    FOR EACH ROW EXECUTE FUNCTION update_updated_at();

-- ------------------------------------------------------------
-- fulfillment.delivery_partner
-- ------------------------------------------------------------
CREATE TABLE fulfillment.delivery_partner (
    partner_id              SERIAL PRIMARY KEY,
    partner_name            VARCHAR(200)   NOT NULL,
    partner_type            VARCHAR(20)    NOT NULL CHECK (partner_type IN ('dsp','flex_driver','employee')),
    country_id              INT            REFERENCES core.country(country_id),
    fc_id                   INT            REFERENCES core.fulfillment_center(fc_id),
    vehicle_type            VARCHAR(30),
    is_ev                   BOOLEAN        NOT NULL DEFAULT FALSE,
    is_active               BOOLEAN        NOT NULL DEFAULT TRUE,
    created_at              TIMESTAMPTZ    NOT NULL DEFAULT NOW(),
    updated_at              TIMESTAMPTZ    NOT NULL DEFAULT NOW()
);
CREATE INDEX idx_dpartner_country ON fulfillment.delivery_partner(country_id);
CREATE TRIGGER trg_dpartner_updated_at BEFORE UPDATE ON fulfillment.delivery_partner
    FOR EACH ROW EXECUTE FUNCTION update_updated_at();

-- ------------------------------------------------------------
-- fulfillment.route
-- ------------------------------------------------------------
CREATE TABLE fulfillment.route (
    route_id                SERIAL PRIMARY KEY,
    fc_id                   INT            NOT NULL REFERENCES core.fulfillment_center(fc_id),
    partner_id              INT            REFERENCES fulfillment.delivery_partner(partner_id),
    route_date              DATE           NOT NULL,
    route_code              VARCHAR(30)    NOT NULL,
    planned_stops           INT            NOT NULL DEFAULT 0,
    completed_stops         INT            NOT NULL DEFAULT 0,
    status                  VARCHAR(20)    NOT NULL DEFAULT 'planned' CHECK (status IN ('planned','in_progress','completed','incomplete')),
    started_at              TIMESTAMPTZ,
    completed_at            TIMESTAMPTZ,
    created_at              TIMESTAMPTZ    NOT NULL DEFAULT NOW(),
    updated_at              TIMESTAMPTZ    NOT NULL DEFAULT NOW()
);
CREATE INDEX idx_route_fc ON fulfillment.route(fc_id);
CREATE INDEX idx_route_date ON fulfillment.route(route_date);
CREATE TRIGGER trg_route_updated_at BEFORE UPDATE ON fulfillment.route
    FOR EACH ROW EXECUTE FUNCTION update_updated_at();

-- ------------------------------------------------------------
-- fulfillment.route_stop
-- ------------------------------------------------------------
CREATE TABLE fulfillment.route_stop (
    stop_id                 SERIAL PRIMARY KEY,
    route_id                INT            NOT NULL REFERENCES fulfillment.route(route_id),
    shipment_id             INT            NOT NULL REFERENCES fulfillment.shipment(shipment_id),
    stop_sequence           SMALLINT       NOT NULL,
    address_line            VARCHAR(300),
    planned_arrival         TIMESTAMPTZ,
    actual_arrival          TIMESTAMPTZ,
    status                  VARCHAR(20)    NOT NULL DEFAULT 'pending' CHECK (status IN ('pending','completed','failed','skipped')),
    created_at              TIMESTAMPTZ    NOT NULL DEFAULT NOW(),
    updated_at              TIMESTAMPTZ    NOT NULL DEFAULT NOW()
);
CREATE INDEX idx_stop_route ON fulfillment.route_stop(route_id);
CREATE INDEX idx_stop_shipment ON fulfillment.route_stop(shipment_id);
CREATE TRIGGER trg_stop_updated_at BEFORE UPDATE ON fulfillment.route_stop
    FOR EACH ROW EXECUTE FUNCTION update_updated_at();

-- ------------------------------------------------------------
-- fulfillment.awd_storage (Amazon Warehousing & Distribution)
-- ------------------------------------------------------------
CREATE TABLE fulfillment.awd_storage (
    awd_id                  SERIAL PRIMARY KEY,
    seller_id               INT            NOT NULL REFERENCES seller.seller(seller_id),
    product_id              INT            NOT NULL REFERENCES catalog.product(product_id),
    fc_id                   INT            NOT NULL REFERENCES core.fulfillment_center(fc_id),
    pallet_count            INT            NOT NULL DEFAULT 0,
    unit_count              INT            NOT NULL DEFAULT 0,
    monthly_storage_fee     NUMERIC(15,2),
    currency_code           CHAR(3)        NOT NULL DEFAULT 'USD',
    received_at             TIMESTAMPTZ    NOT NULL DEFAULT NOW(),
    is_active               BOOLEAN        NOT NULL DEFAULT TRUE,
    created_at              TIMESTAMPTZ    NOT NULL DEFAULT NOW(),
    updated_at              TIMESTAMPTZ    NOT NULL DEFAULT NOW()
);
CREATE INDEX idx_awd_seller ON fulfillment.awd_storage(seller_id);
CREATE INDEX idx_awd_product ON fulfillment.awd_storage(product_id);
CREATE TRIGGER trg_awd_updated_at BEFORE UPDATE ON fulfillment.awd_storage
    FOR EACH ROW EXECUTE FUNCTION update_updated_at();

-- Back-fill FK: delivery_attempt.driver_id -> delivery_partner.partner_id
ALTER TABLE fulfillment.delivery_attempt
    ADD CONSTRAINT fk_attempt_driver FOREIGN KEY (driver_id) REFERENCES fulfillment.delivery_partner(partner_id);
