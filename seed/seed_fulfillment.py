"""Seed fulfillment schema: inventory, transactions, inbound shipments, transfers, shipments, tracking, delivery attempts, partners, routes, stops, AWD."""
import random
from datetime import date, timedelta, datetime
from faker import Faker
from db import get_conn, bulk_insert
from tqdm import tqdm

fake = Faker()
Faker.seed(300)
random.seed(300)

def seed_fulfillment():
    conn = get_conn()
    cur = conn.cursor()

    # References
    cur.execute("SELECT fc_id, fc_code FROM core.fulfillment_center")
    fcs = cur.fetchall()
    fc_ids = [r[0] for r in fcs]

    cur.execute("SELECT carrier_id FROM core.carrier")
    carrier_ids = [r[0] for r in cur.fetchall()]

    cur.execute("SELECT bin_id, zone_id FROM core.storage_bin ORDER BY random() LIMIT 5000")
    bins = cur.fetchall()
    bin_ids = [r[0] for r in bins]

    cur.execute("SELECT product_id FROM catalog.product ORDER BY random() LIMIT 8000")
    product_ids = [r[0] for r in cur.fetchall()]

    cur.execute("SELECT seller_id FROM seller.seller ORDER BY random() LIMIT 500")
    seller_ids = [r[0] for r in cur.fetchall()]

    cur.execute("SELECT vendor_id FROM seller.vendor ORDER BY random() LIMIT 100")
    vendor_ids = [r[0] for r in cur.fetchall()]

    cur.execute("SELECT order_id FROM orders.order ORDER BY random() LIMIT 50000")
    order_ids = [r[0] for r in cur.fetchall()]

    cur.execute("SELECT country_id, country_code FROM core.country")
    country_map = {r[1]: r[0] for r in cur.fetchall()}

    print("  [fulfillment] inventory (50,000)...")
    inv_rows = []
    inv_keys = set()
    for _ in tqdm(range(50000)):
        pid = random.choice(product_ids)
        fcid = random.choice(fc_ids)
        key = (pid, fcid)
        if key in inv_keys:
            continue
        inv_keys.add(key)
        bin_id = random.choice(bin_ids) if random.random()>0.3 else None
        oh = random.randint(0,500)
        reserved = random.randint(0, oh)
        inbound  = random.randint(0,50)
        inv_rows.append((
            pid, fcid, bin_id,
            oh, reserved, inbound,
            random.randint(5,50), random.randint(20,200),
            fake.date_time_between("-30d","now")
        ))
    bulk_insert(conn,"fulfillment.inventory",
        ["product_id","fc_id","bin_id","quantity_on_hand","quantity_reserved",
         "quantity_inbound","reorder_point","reorder_quantity","last_counted_at"], inv_rows)

    cur.execute("SELECT inventory_id, product_id, fc_id FROM fulfillment.inventory")
    inventories = cur.fetchall()
    inventory_ids = [r[0] for r in inventories]
    inv_prod_map = {r[0]: (r[1], r[2]) for r in inventories}

    print("  [fulfillment] inventory transactions (100,000)...")
    txn_types = ["receive","pick","return_stock","transfer_out","transfer_in","adjustment","damage","dispose"]
    txn_weights = [0.2,0.4,0.15,0.08,0.08,0.05,0.03,0.01]
    txn_rows = []
    for _ in tqdm(range(100000)):
        inv_id = random.choice(inventory_ids)
        prod_id, fcid = inv_prod_map[inv_id]
        ttype = random.choices(txn_types, txn_weights)[0]
        delta = random.randint(1,50) if ttype in ["receive","return_stock","transfer_in","adjustment"] else -random.randint(1,20)
        txn_rows.append((inv_id, prod_id, fcid, ttype, delta, None, None, None))
    bulk_insert(conn,"fulfillment.inventory_transaction",
        ["inventory_id","product_id","fc_id","txn_type","quantity_delta","reference_id","reference_type","notes"], txn_rows)

    print("  [fulfillment] inbound shipments (5,000)...")
    inb_statuses = ["planned","shipped","in_transit","receiving","received","closed","cancelled"]
    inb_weights   = [0.05,0.08,0.12,0.05,0.35,0.3,0.05]
    inb_rows = []
    for i in tqdm(range(5000)):
        fcid = random.choice(fc_ids)
        is_seller = random.random()>0.3
        sid = random.choice(seller_ids) if is_seller else None
        vid = random.choice(vendor_ids) if not is_seller else None
        stype = "seller_fba" if is_seller else "vendor_po"
        status = random.choices(inb_statuses, inb_weights)[0]
        shipped_at = fake.date_time_between("-1y","now") if status not in ["planned"] else None
        exp_at = (shipped_at.date() + timedelta(days=random.randint(2,14))) if shipped_at else None
        recv_at = fake.date_time_between(shipped_at, shipped_at+timedelta(days=14)) if status in ["received","closed"] and shipped_at else None
        exp_units = random.randint(50,2000)
        recv_units = random.randint(0, exp_units) if status in ["receiving","received","closed"] else 0
        inb_rows.append((
            sid, vid, fcid,
            f"INBS-{i:07d}", stype,
            random.choice(carrier_ids),
            f"1Z{fake.uuid4()[:10].upper()}",
            status,
            shipped_at, exp_at, recv_at,
            exp_units, recv_units
        ))
    bulk_insert(conn,"fulfillment.inbound_shipment",
        ["seller_id","vendor_id","fc_id","shipment_ref","shipment_type","carrier_id",
         "tracking_number","status","shipped_at","expected_at","received_at",
         "total_units_expected","total_units_received"], inb_rows)

    cur.execute("SELECT inbound_shipment_id FROM fulfillment.inbound_shipment")
    inbound_ids = [r[0] for r in cur.fetchall()]

    print("  [fulfillment] inbound shipment items (20,000)...")
    inbi_rows = []
    for _ in tqdm(range(20000)):
        inb_id = random.choice(inbound_ids)
        pid    = random.choice(product_ids)
        exp    = random.randint(10,500)
        recv   = random.randint(0,exp)
        dmg    = random.randint(0, max(0, recv//10))
        inbi_rows.append((inb_id, pid, exp, recv, dmg))
    bulk_insert(conn,"fulfillment.inbound_shipment_item",
        ["inbound_shipment_id","product_id","quantity_expected","quantity_received","quantity_damaged"], inbi_rows)

    print("  [fulfillment] FC transfers (3,000)...")
    trans_rows = []
    for i in tqdm(range(3000)):
        from_fc, to_fc = random.sample(fc_ids, 2)
        status = random.choices(["planned","in_transit","received","cancelled"],[0.1,0.2,0.6,0.1])[0]
        init_at = fake.date_time_between("-1y","now")
        comp_at = fake.date_time_between(init_at, init_at+timedelta(days=5)) if status=="received" else None
        trans_rows.append((
            from_fc, to_fc,
            f"FCT-{i:07d}",
            status, init_at, comp_at,
            random.choice(carrier_ids),
            f"TRK{fake.uuid4()[:12].upper()}"
        ))
    bulk_insert(conn,"fulfillment.fc_transfer",
        ["from_fc_id","to_fc_id","transfer_ref","status","initiated_at","completed_at","carrier_id","tracking_number"], trans_rows)

    print("  [fulfillment] delivery partners (500)...")
    dp_rows = []
    for _ in tqdm(range(500)):
        cid = random.choice([country_map["US"], country_map["IN"]])
        fcid = random.choice(fc_ids)
        dp_rows.append((
            fake.company()[:199],
            random.choices(["dsp","flex_driver","employee"],[0.4,0.4,0.2])[0],
            cid, fcid,
            random.choice(["van","truck","bike","car","ev_van"]),
            random.random()>0.6,
        ))
    bulk_insert(conn,"fulfillment.delivery_partner",
        ["partner_name","partner_type","country_id","fc_id","vehicle_type","is_ev"], dp_rows)

    cur.execute("SELECT partner_id FROM fulfillment.delivery_partner")
    partner_ids = [r[0] for r in cur.fetchall()]

    print("  [fulfillment] outbound shipments (50,000)...")
    ship_statuses = ["pending","packed","picked_up","in_transit","out_for_delivery","delivered","failed","returned"]
    ship_weights   = [0.02,0.03,0.05,0.1,0.1,0.6,0.05,0.05]
    ship_types     = ["standard","expedited","same_day","next_day","prime_now","fresh"]
    ship_t_weights = [0.5,0.2,0.1,0.1,0.05,0.05]
    ship_rows = []
    sample_order_ids = random.sample(order_ids, min(len(order_ids), 50000))
    for oid in tqdm(sample_order_ids):
        fcid = random.choice(fc_ids)
        cid  = random.choice(carrier_ids)
        stype = random.choices(ship_types, ship_t_weights)[0]
        status = random.choices(ship_statuses, ship_weights)[0]
        is_prime = random.random()>0.5
        packed_at = fake.date_time_between("-1y","now")
        shipped_at = fake.date_time_between(packed_at, packed_at+timedelta(hours=12)) if status not in ["pending","packed"] else None
        est_del = (packed_at + timedelta(days=random.randint(1,7))).date()
        act_del = fake.date_between(est_del-timedelta(days=2), est_del+timedelta(days=3)) if status=="delivered" else None
        tracking = f"1Z{fake.uuid4()[:12].upper()}"
        ship_rows.append((
            oid, fcid, cid, tracking, stype, status, is_prime,
            packed_at, shipped_at, est_del, act_del
        ))
    bulk_insert(conn,"fulfillment.shipment",
        ["order_id","fc_id","carrier_id","tracking_number","shipment_type","status","is_prime_shipment",
         "packed_at","shipped_at","estimated_delivery_date","actual_delivery_date"], ship_rows)

    cur.execute("SELECT shipment_id, status FROM fulfillment.shipment")
    shipments = cur.fetchall()
    shipment_ids = [r[0] for r in shipments]
    delivered_shipment_ids = [r[0] for r in shipments if r[1]=="delivered"]

    print("  [fulfillment] shipment tracking events (200,000)...")
    track_events = [
        ("Package picked up","Picked up from seller/FC"),
        ("In transit","Package in transit"),
        ("Out for delivery","Package out for delivery"),
        ("Delivered","Package delivered"),
        ("Delivery attempted","Delivery attempt made"),
        ("At sortation center","Package processed at sortation center"),
        ("Departed facility","Package departed facility"),
        ("Arrived at destination facility","Package arrived at destination"),
    ]
    track_rows = []
    for _ in tqdm(range(200000)):
        sid = random.choice(shipment_ids)
        ev  = random.choice(track_events)
        ts  = fake.date_time_between("-1y","now")
        track_rows.append((sid, ev[0], ev[1], fake.city()[:99], random.choice(["US","IN"]), ts))
    bulk_insert(conn,"fulfillment.shipment_tracking",
        ["shipment_id","event_type","event_description","location_city","location_country","event_timestamp"], track_rows)

    print("  [fulfillment] delivery attempts (60,000)...")
    attempt_outcomes = ["delivered","not_home","address_issue","refused","rescheduled","returned"]
    attempt_weights   = [0.75,0.1,0.05,0.02,0.05,0.03]
    da_rows = []
    for sid in tqdm(random.sample(shipment_ids, min(len(shipment_ids), 50000))):
        num_attempts = random.choices([1,2,3],[0.8,0.15,0.05])[0]
        for a in range(1, num_attempts+1):
            outcome = "delivered" if a==num_attempts else random.choices(attempt_outcomes[1:], attempt_weights[1:])[0]
            da_rows.append((
                sid, a,
                random.choices(["standard","second","third","otp_required"],[0.7,0.15,0.1,0.05])[0],
                outcome,
                fake.date_time_between("-1y","now"),
                random.choice(partner_ids),
                None
            ))
    bulk_insert(conn,"fulfillment.delivery_attempt",
        ["shipment_id","attempt_number","attempt_type","outcome","attempted_at","driver_id","notes"], da_rows)

    print("  [fulfillment] routes (2,000)...")
    route_rows = []
    for i in tqdm(range(2000)):
        fcid = random.choice(fc_ids)
        pid  = random.choice(partner_ids)
        rdate = fake.date_between("-6m","today")
        planned = random.randint(20,60)
        status = random.choices(["planned","in_progress","completed","incomplete"],[0.05,0.1,0.8,0.05])[0]
        completed = planned if status=="completed" else random.randint(0,planned)
        started = fake.date_time_between(f"{rdate}","now") if status!="planned" else None
        compl_dt = fake.date_time_between(started, started+timedelta(hours=10)) if started and status=="completed" else None
        route_rows.append((fcid, pid, rdate, f"RT-{rdate.strftime('%Y%m%d')}-{i:04d}",
                           planned, completed, status, started, compl_dt))
    bulk_insert(conn,"fulfillment.route",
        ["fc_id","partner_id","route_date","route_code","planned_stops","completed_stops",
         "status","started_at","completed_at"], route_rows)

    cur.execute("SELECT route_id FROM fulfillment.route")
    route_ids = [r[0] for r in cur.fetchall()]

    print("  [fulfillment] route stops (30,000)...")
    stop_rows = []
    for _ in tqdm(range(30000)):
        rid = random.choice(route_ids)
        sid = random.choice(shipment_ids)
        seq = random.randint(1,60)
        status = random.choices(["pending","completed","failed","skipped"],[0.05,0.8,0.1,0.05])[0]
        plan_arr = fake.date_time_between("-6m","now")
        act_arr  = fake.date_time_between(plan_arr, plan_arr+timedelta(hours=1)) if status in ["completed","failed"] else None
        stop_rows.append((rid, sid, seq, fake.street_address()[:299], plan_arr, act_arr, status))
    bulk_insert(conn,"fulfillment.route_stop",
        ["route_id","shipment_id","stop_sequence","address_line","planned_arrival","actual_arrival","status"], stop_rows)

    print("  [fulfillment] AWD storage (3,000)...")
    awd_rows = []
    for _ in tqdm(range(3000)):
        sid = random.choice(seller_ids)
        pid = random.choice(product_ids)
        fcid = random.choice(fc_ids)
        pallets = random.randint(1,50)
        units = pallets * random.randint(20,100)
        fee = round(units * random.uniform(0.05,0.20),2)
        awd_rows.append((sid, pid, fcid, pallets, units, fee, "USD", fake.date_time_between("-1y","now")))
    bulk_insert(conn,"fulfillment.awd_storage",
        ["seller_id","product_id","fc_id","pallet_count","unit_count","monthly_storage_fee","currency_code","received_at"], awd_rows)

    conn.close()
    print("  [fulfillment] DONE")

if __name__ == "__main__":
    seed_fulfillment()
