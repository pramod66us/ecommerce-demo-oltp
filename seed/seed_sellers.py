"""Seed seller schema: sellers, performance, fees, listings, disbursements, vendors, POs, invoices."""
import random
from datetime import date, timedelta
from faker import Faker
from db import get_conn, bulk_insert
from tqdm import tqdm

fake = Faker()
Faker.seed(100)
random.seed(100)

def random_date_between(start_date, end_date):
    delta = end_date - start_date
    return start_date + timedelta(days=random.randint(0, delta.days))

def seed_sellers():
    conn = get_conn()
    cur = conn.cursor()

    cur.execute("SELECT country_id, country_code FROM core.country")
    country_map = {r[1]: r[0] for r in cur.fetchall()}
    cur.execute("SELECT product_id FROM catalog.product ORDER BY random() LIMIT 8000")
    product_ids = [r[0] for r in cur.fetchall()]
    cur.execute("SELECT fc_id FROM core.fulfillment_center")
    fc_ids = [r[0] for r in cur.fetchall()]

    print("  [seller] sellers (2,000)...")
    seller_rows = []
    for i in tqdm(range(2000)):
        cid = random.choice([country_map["US"], country_map["IN"]])
        seller_rows.append((
            fake.company()[:199],
            (fake.company() + " Store")[:199],
            fake.unique.email(),
            fake.phone_number()[:29],
            cid,
            random.choice(["individual","professional"]),
            random.choices(["active","suspended","deactivated","under_review"],[0.88,0.05,0.04,0.03])[0],
            fake.date_time_between("-4y","now"),
            random.random() > 0.6,
            random.random() > 0.2,
        ))
    bulk_insert(conn,"seller.seller",
        ["seller_name","seller_display_name","email","phone","country_id",
         "seller_type","account_status","registered_at","is_brand_registered","is_fba_enabled"], seller_rows)

    cur.execute("SELECT seller_id FROM seller.seller")
    seller_ids = [r[0] for r in cur.fetchall()]

    print("  [seller] seller performance (10,000)...")
    perf_rows = []
    for sid in tqdm(random.sample(seller_ids, min(len(seller_ids), 1000))):
        for m in range(10):
            period = date(2024,1,1) + timedelta(days=30*m)
            perf_rows.append((
                sid, period,
                round(random.uniform(0, 0.05), 4),
                round(random.uniform(0, 0.04), 4),
                round(random.uniform(0, 0.025), 4),
                round(random.uniform(0.95, 1.0), 4),
                round(random.uniform(0.85, 1.0), 4),
                round(random.uniform(1, 24), 2),
                random.randint(50, 5000),
                random.randint(0, 20),
                random.randint(0, 5),
                random.randint(600, 1000),
            ))
    bulk_insert(conn,"seller.seller_performance",
        ["seller_id","period_month","order_defect_rate","late_shipment_rate","pre_cancel_rate",
         "valid_tracking_rate","on_time_delivery_rate","customer_response_time_hrs",
         "total_orders","negative_feedback_count","a_to_z_claims","account_health_score"], perf_rows)

    print("  [seller] seller listings (20,000)...")
    listing_rows = []
    conditions = ["new","used_like_new","used_good","used_acceptable"]
    cond_weights = [0.75, 0.12, 0.08, 0.05]
    for i in tqdm(range(20000)):
        sid = random.choice(seller_ids)
        pid = random.choice(product_ids)
        chan = random.choices(["FBA","FBM"],[0.65,0.35])[0]
        price = round(random.uniform(5,2000),2)
        has_bb = random.random() > 0.7
        listing_rows.append((
            sid, pid,
            f"LSKU-{sid:06d}-{i:05d}",
            random.choices(conditions, cond_weights)[0],
            chan,
            price, "USD" if random.random()>0.35 else "INR",
            random.randint(0,500),
            has_bb,
            fake.date_time_between("-1y","now") if has_bb else None,
        ))
    bulk_insert(conn,"seller.seller_listing",
        ["seller_id","product_id","sku","condition","fulfillment_channel","listed_price",
         "currency_code","quantity_available","has_buy_box","buy_box_won_at"], listing_rows)

    cur.execute("SELECT listing_id, seller_id FROM seller.seller_listing LIMIT 20000")
    listings = cur.fetchall()

    print("  [seller] seller fees (10,000)...")
    fee_types = ["referral","fba_fulfillment","fba_storage","monthly_subscription","closing","refund_admin"]
    fee_type_weights = [0.45, 0.25, 0.15, 0.08, 0.04, 0.03]
    fee_rows = []
    for _ in tqdm(range(10000)):
        sid = random.choice(seller_ids)
        pid = random.choice(product_ids)
        period = date(2023,1,1) + timedelta(days=random.randint(0,730))
        period = period.replace(day=1)
        ftype = random.choices(fee_types, fee_type_weights)[0]
        fee_rows.append((
            sid, period, ftype, None, pid,
            random.choice(["USD","INR"]),
            round(random.uniform(0.5, 200), 2)
        ))
    bulk_insert(conn,"seller.seller_fee",
        ["seller_id","period_month","fee_type","order_id","product_id","currency_code","amount"], fee_rows)

    print("  [seller] seller disbursements (8,000)...")
    disb_rows = []
    for _ in tqdm(range(8000)):
        sid = random.choice(seller_ids)
        gross = round(random.uniform(100, 50000), 2)
        fees  = round(gross * random.uniform(0.1, 0.35), 2)
        refunds = round(gross * random.uniform(0, 0.08), 2)
        net = round(gross - fees - refunds, 2)
        disb_rows.append((
            sid,
            fake.date_between("-2y","today"),
            random.choice(["USD","INR"]),
            gross, fees, refunds, net,
            f"TXN{fake.unique.random_number(digits=10)}",
            random.choices(["completed","pending","failed","on_hold"],[0.9,0.05,0.03,0.02])[0],
        ))
    bulk_insert(conn,"seller.seller_disbursement",
        ["seller_id","disbursement_date","currency_code","gross_sales","total_fees",
         "refunds_issued","net_disbursement","bank_transfer_ref","status"], disb_rows)

    print("  [seller] vendors (200)...")
    vendor_rows = []
    for i in tqdm(range(200)):
        cid = random.choice([country_map["US"], country_map["IN"]])
        vendor_rows.append((
            fake.company()[:199],
            f"VND-{i:05d}",
            fake.unique.company_email(),
            cid,
            random.choice(["manufacturer","distributor","wholesaler"]),
            random.choice([15,30,45,60]),
        ))
    bulk_insert(conn,"seller.vendor",
        ["vendor_name","vendor_code","email","country_id","vendor_type","payment_terms_days"], vendor_rows)

    cur.execute("SELECT vendor_id FROM seller.vendor")
    vendor_ids = [r[0] for r in cur.fetchall()]

    print("  [seller] vendor POs (3,000)...")
    po_rows = []
    po_statuses = ["draft","submitted","confirmed","partially_received","received","cancelled"]
    po_weights   = [0.05, 0.1, 0.15, 0.1, 0.55, 0.05]
    for i in tqdm(range(3000)):
        vid = random.choice(vendor_ids)
        fc  = random.choice(fc_ids)
        po_date = fake.date_between("-2y","today")
        exp_date = po_date + timedelta(days=random.randint(7,45))
        status  = random.choices(po_statuses, po_weights)[0]
        po_rows.append((
            vid, fc,
            f"PO-{2023+i//1500}-{i:06d}",
            po_date, exp_date,
            random.choice(["USD","INR"]),
            round(random.uniform(1000, 500000), 2),
            status,
        ))
    bulk_insert(conn,"seller.vendor_purchase_order",
        ["vendor_id","fc_id","po_number","po_date","expected_delivery_date","currency_code","total_amount","status"], po_rows)

    cur.execute("SELECT po_id FROM seller.vendor_purchase_order")
    po_ids = [r[0] for r in cur.fetchall()]

    print("  [seller] vendor PO line items (15,000)...")
    poline_rows = []
    for _ in tqdm(range(15000)):
        po_id = random.choice(po_ids)
        pid   = random.choice(product_ids)
        qty   = random.randint(10, 500)
        cost  = round(random.uniform(2, 500), 2)
        recd  = random.randint(0, qty)
        poline_rows.append((po_id, pid, qty, recd, cost, random.choice(["USD","INR"])))
    bulk_insert(conn,"seller.vendor_po_line_item",
        ["po_id","product_id","quantity_ordered","quantity_received","unit_cost","currency_code"], poline_rows)

    print("  [seller] vendor invoices (3,000)...")
    inv_rows = []
    inv_statuses = ["pending","approved","paid","disputed","overdue"]
    inv_weights   = [0.1, 0.15, 0.6, 0.08, 0.07]
    for i in tqdm(range(3000)):
        po_id  = random.choice(po_ids)
        cur.execute("SELECT vendor_id FROM seller.vendor_purchase_order WHERE po_id=%s", (po_id,))
        r = cur.fetchone()
        if not r: continue
        vid = r[0]
        inv_date = fake.date_between("-2y","today")
        due_date = inv_date + timedelta(days=30)
        amount   = round(random.uniform(500, 200000), 2)
        paid     = round(amount * random.uniform(0, 1), 2)
        inv_rows.append((
            po_id, vid,
            f"INV-{vid:05d}-{i:05d}",
            inv_date, due_date,
            random.choice(["USD","INR"]),
            amount, paid,
            random.choices(inv_statuses, inv_weights)[0],
        ))
    bulk_insert(conn,"seller.vendor_invoice",
        ["po_id","vendor_id","invoice_number","invoice_date","due_date","currency_code","invoice_amount","paid_amount","status"], inv_rows)

    conn.close()
    print("  [seller] DONE")

if __name__ == "__main__":
    seed_sellers()
