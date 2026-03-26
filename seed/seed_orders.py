"""Seed orders schema: customers, addresses, payment methods, prime, orders, items, status history, payments, returns, CS cases, wishlists, subscribe & save."""
import random
from datetime import date, timedelta
from faker import Faker
from db import get_conn, bulk_insert
from tqdm import tqdm

fake = Faker()
Faker.seed(200)
random.seed(200)

def seed_orders():
    conn = get_conn()
    cur = conn.cursor()

    # References
    cur.execute("SELECT country_id, country_code FROM core.country")
    country_map = {r[1]: r[0] for r in cur.fetchall()}
    cur.execute("SELECT city_id FROM core.city")
    city_ids = [r[0] for r in cur.fetchall()]
    cur.execute("SELECT address_type_id FROM core.address_type LIMIT 2")
    addr_type_ids = [r[0] for r in cur.fetchall()]
    cur.execute("SELECT payment_method_ref_id, method_code FROM core.payment_method_ref")
    pm_refs = cur.fetchall()
    pm_ref_ids = [r[0] for r in pm_refs]
    cur.execute("SELECT product_id FROM catalog.product ORDER BY random() LIMIT 5000")
    product_ids = [r[0] for r in cur.fetchall()]
    cur.execute("SELECT seller_id FROM seller.seller ORDER BY random() LIMIT 500")
    seller_ids = [r[0] for r in cur.fetchall()]
    cur.execute("SELECT listing_id, seller_id, product_id FROM seller.seller_listing ORDER BY random() LIMIT 5000")
    listings = cur.fetchall()
    listing_map = {(r[1], r[2]): r[0] for r in listings}
    country_ids = [country_map["US"], country_map["IN"]]

    print("  [orders] customers (10,000)...")
    customer_rows = []
    for _ in tqdm(range(10000)):
        cid = random.choice(country_ids)
        customer_rows.append((
            fake.unique.email(),
            fake.first_name(),
            fake.last_name(),
            fake.phone_number()[:29],
            fake.date_of_birth(minimum_age=18, maximum_age=70),
            random.choice(["male","female","other","prefer_not_to_say"]),
            cid,
            random.choices(["active","suspended","closed","pending_verification"],[0.92,0.03,0.02,0.03])[0],
            random.random() > 0.1,
            fake.date_time_between("-4y","now"),
            fake.date_time_between("-30d","now"),
        ))
    bulk_insert(conn,"orders.customer",
        ["email","first_name","last_name","phone","date_of_birth","gender","country_id",
         "account_status","email_verified","registered_at","last_login_at"], customer_rows)

    cur.execute("SELECT customer_id, country_id FROM orders.customer")
    customers = cur.fetchall()
    customer_ids = [r[0] for r in customers]
    customer_country = {r[0]: r[1] for r in customers}

    print("  [orders] customer addresses (25,000)...")
    addr_rows = []
    for _ in tqdm(range(25000)):
        cid = random.choice(customer_ids)
        ccountry = customer_country[cid]
        addr_rows.append((
            cid,
            random.choice(addr_type_ids),
            fake.name(),
            fake.phone_number()[:29],
            fake.street_address()[:254],
            fake.secondary_address()[:254] if random.random()>0.5 else None,
            random.choice(city_ids),
            fake.city()[:99],
            fake.state()[:99],
            fake.postcode()[:19],
            ccountry,
            random.random() > 0.7,
        ))
    bulk_insert(conn,"orders.customer_address",
        ["customer_id","address_type_id","full_name","phone","address_line1","address_line2",
         "city_id","city_name","state_name","postal_code","country_id","is_default"], addr_rows)

    cur.execute("SELECT address_id, customer_id FROM orders.customer_address")
    addresses = cur.fetchall()
    addr_map = {}
    for aid, cid in addresses:
        addr_map.setdefault(cid, []).append(aid)

    print("  [orders] customer payment methods (15,000)...")
    cpm_rows = []
    for _ in tqdm(range(15000)):
        cid = random.choice(customer_ids)
        pmr = random.choice(pm_ref_ids)
        cpm_rows.append((cid, pmr, f"****{random.randint(1000,9999)}", random.random()>0.6,
                          fake.future_date() if random.random()>0.4 else None))
    bulk_insert(conn,"orders.customer_payment_method",
        ["customer_id","payment_method_ref_id","display_label","is_default","expires_at"], cpm_rows)

    cur.execute("SELECT cpm_id, customer_id FROM orders.customer_payment_method")
    cpms = cur.fetchall()
    cpm_map = {}
    for cpm_id, cid in cpms:
        cpm_map.setdefault(cid, []).append(cpm_id)

    print("  [orders] prime memberships (6,000)...")
    prime_rows = []
    prime_types = ["monthly","annual","student","family","trial"]
    prime_weights = [0.2, 0.6, 0.1, 0.07, 0.03]
    prime_prices = {"monthly":2.99,"annual":14.99,"student":7.49,"family":17.99,"trial":0}
    for _ in tqdm(range(6000)):
        cid = random.choice(customer_ids)
        ptype = random.choices(prime_types, prime_weights)[0]
        start = fake.date_between("-3y","today")
        end   = start + timedelta(days=365 if ptype=="annual" else 30)
        status= random.choices(["active","expired","cancelled","paused"],[0.55,0.25,0.15,0.05])[0]
        cur_code = "USD" if customer_country[cid]==country_map["US"] else "INR"
        amt = prime_prices[ptype] * (83 if cur_code=="INR" else 1)
        prime_rows.append((cid, ptype, start, end, True, cur_code, round(amt,2), status))
    bulk_insert(conn,"orders.prime_membership",
        ["customer_id","membership_type","start_date","end_date","auto_renew","currency_code","amount_paid","status"], prime_rows)

    cur.execute("SELECT customer_id FROM orders.prime_membership WHERE status='active'")
    prime_customer_ids = set(r[0] for r in cur.fetchall())

    print("  [orders] orders (50,000)...")
    order_rows = []
    order_statuses = ["pending","confirmed","partially_shipped","shipped","delivered","cancelled","returned","refunded"]
    order_status_weights = [0.02,0.05,0.05,0.1,0.65,0.06,0.04,0.03]
    channels = ["web","mobile_app","alexa","api","store"]
    channel_weights = [0.45,0.40,0.05,0.05,0.05]
    for i in tqdm(range(50000)):
        cid = random.choice(customer_ids)
        caddrs = addr_map.get(cid, [])
        if not caddrs:
            continue
        ship_addr = random.choice(caddrs)
        bill_addr = random.choice(caddrs)
        ccountry = customer_country[cid]
        cur_code = "USD" if ccountry==country_map["US"] else "INR"
        is_prime = cid in prime_customer_ids
        status = random.choices(order_statuses, order_status_weights)[0]
        subtotal = round(random.uniform(10, 2000), 2)
        shipping = 0 if is_prime else round(random.uniform(0,25),2)
        tax = round(subtotal * 0.08, 2)
        discount = round(subtotal * random.uniform(0,0.2), 2)
        total = round(subtotal + shipping + tax - discount, 2)
        ordered_at = fake.date_time_between("-2y","now")
        promised_del = (ordered_at + timedelta(days=random.randint(1,7))).date()
        order_number = f"{random.randint(100,999)}-{random.randint(1000000,9999999)}-{random.randint(1000000,9999999)}"
        order_rows.append((
            order_number, cid, ship_addr, bill_addr, ccountry, cur_code, status,
            random.choices(channels, channel_weights)[0],
            is_prime, random.random()<0.05,
            subtotal, shipping, tax, discount, total,
            ordered_at, promised_del,
        ))
    bulk_insert(conn,"orders.order",
        ["order_number","customer_id","shipping_address_id","billing_address_id","country_id",
         "currency_code","order_status","order_channel","is_prime_order","is_gift",
         "subtotal_amount","shipping_amount","tax_amount","discount_amount","total_amount",
         "ordered_at","promised_delivery_date"], order_rows)

    cur.execute("SELECT order_id, customer_id, country_id, total_amount, order_status, ordered_at FROM orders.order")
    orders = cur.fetchall()
    order_ids = [r[0] for r in orders]
    order_meta = {r[0]: r for r in orders}

    print("  [orders] order items (150,000)...")
    oitem_rows = []
    for oid in tqdm(random.sample(order_ids, min(len(order_ids), 50000))):
        meta = order_meta[oid]
        cid = meta[1]
        n_items = random.randint(1,5)
        for _ in range(n_items):
            sid = random.choice(seller_ids)
            pid = random.choice(product_ids)
            lid = listing_map.get((sid, pid))
            qty = random.randint(1,3)
            uprice = round(random.uniform(5,500),2)
            tax = round(uprice*qty*0.08,2)
            disc = round(uprice*qty*random.uniform(0,0.15),2)
            ltotal = round(uprice*qty + tax - disc, 2)
            fch = random.choices(["FBA","FBM"],[0.7,0.3])[0]
            istatus = random.choices(
                ["pending","confirmed","shipped","delivered","cancelled","returned","refunded"],
                [0.02,0.05,0.1,0.65,0.06,0.07,0.05])[0]
            oitem_rows.append((oid, pid, sid, lid, qty, uprice,
                                "USD" if meta[2]==country_map.get("US") else "INR",
                                tax, disc, ltotal, fch, istatus, False))
    bulk_insert(conn,"orders.order_item",
        ["order_id","product_id","seller_id","listing_id","quantity","unit_price",
         "currency_code","tax_amount","discount_amount","line_total",
         "fulfillment_channel","item_status","is_gift_wrapped"], oitem_rows)

    cur.execute("SELECT order_item_id, order_id FROM orders.order_item")
    oitems = cur.fetchall()
    oitem_map = {}
    for oid_item, oid in oitems:
        oitem_map.setdefault(oid, []).append(oid_item)

    print("  [orders] order status history (200,000)...")
    osh_rows = []
    status_flow = ["pending","confirmed","shipped","delivered"]
    for oid in tqdm(random.sample(order_ids, min(len(order_ids), 45000))):
        meta = order_meta[oid]
        base_ts = meta[5]
        for i, st in enumerate(status_flow):
            ts = fake.date_time_between(base_ts, base_ts + timedelta(days=10))
            osh_rows.append((oid, None, st, None, "system", ts))
            if len(osh_rows) >= 200000:
                break
        if len(osh_rows) >= 200000:
            break
    bulk_insert(conn,"orders.order_status_history",
        ["order_id","order_item_id","status","notes","changed_by","changed_at"], osh_rows)

    print("  [orders] payments (50,000)...")
    payment_rows = []
    for oid in tqdm(random.sample(order_ids, min(len(order_ids), 50000))):
        meta = order_meta[oid]
        cid = meta[1]
        cpms = cpm_map.get(cid, [None])
        cpm_id = random.choice(cpms)
        pstatus = random.choices(
            ["pending","authorized","captured","failed","refunded","partially_refunded","chargeback"],
            [0.02,0.05,0.85,0.03,0.02,0.02,0.01])[0]
        init_ts = meta[5]
        comp_ts = fake.date_time_between(init_ts, init_ts + timedelta(minutes=30))
        payment_rows.append((
            oid, cid, cpm_id, random.choice(pm_ref_ids),
            "USD" if meta[2]==country_map.get("US") else "INR",
            meta[3], pstatus,
            f"GTW-{fake.uuid4()[:16]}",
            init_ts, comp_ts,
        ))
    bulk_insert(conn,"orders.payment",
        ["order_id","customer_id","cpm_id","payment_method_ref_id","currency_code",
         "amount","payment_status","gateway_txn_id","payment_initiated_at","payment_completed_at"], payment_rows)

    cur.execute("SELECT payment_id, order_id FROM orders.payment LIMIT 50000")
    payment_list = cur.fetchall()
    payment_map = {r[1]: r[0] for r in payment_list}

    print("  [orders] return requests (10,000)...")
    return_reasons = ["not_as_described","defective","wrong_item","changed_mind","arrived_late","damaged","better_price_found"]
    ret_rows = []
    ret_order_ids = random.sample(order_ids, min(len(order_ids), 8000))
    for oid in tqdm(ret_order_ids):
        meta = order_meta[oid]
        cid = meta[1]
        ts = fake.date_time_between(meta[5], meta[5]+timedelta(days=30))
        rstatus = random.choices(
            ["requested","approved","rejected","in_transit","received","refund_initiated","closed"],
            [0.05,0.1,0.05,0.1,0.15,0.15,0.4])[0]
        ret_rows.append((
            oid, cid, random.choice(return_reasons),
            random.choice(["drop_off","pickup","store","mail"]),
            rstatus, ts,
            fake.date_time_between(ts, ts+timedelta(days=2)) if rstatus not in ["requested","rejected"] else None,
            fake.date_time_between(ts, ts+timedelta(days=10)) if rstatus in ["received","refund_initiated","closed"] else None,
        ))
    bulk_insert(conn,"orders.return_request",
        ["order_id","customer_id","return_reason","return_method","return_status",
         "requested_at","approved_at","received_at"], ret_rows)

    cur.execute("SELECT return_id, order_id FROM orders.return_request")
    returns = cur.fetchall()
    return_map = {r[1]: r[0] for r in returns}

    print("  [orders] return items (12,000)...")
    retitem_rows = []
    for ret_id, oid in tqdm(random.sample(returns, min(len(returns), 8000))):
        items = oitem_map.get(oid, [])
        if not items: continue
        for oi_id in random.sample(items, min(len(items), random.randint(1,3))):
            retitem_rows.append((
                ret_id, oi_id,
                random.randint(1,2),
                random.choice(["unopened","opened","damaged","missing_parts","defective"]),
                random.choice(["resellable","refurbish","destroy","vendor_return"]),
                "USD", round(random.uniform(5,200),2)
            ))
    bulk_insert(conn,"orders.return_item",
        ["return_id","order_item_id","quantity_returned","item_condition","disposition","currency_code","refund_amount"], retitem_rows)

    print("  [orders] refunds (10,000)...")
    refund_rows = []
    for ret_id, oid in tqdm(random.sample(returns, min(len(returns), 8000))):
        meta = order_meta[oid]
        cid = meta[1]
        rstatus = random.choices(["pending","processing","completed","failed"],[0.05,0.1,0.8,0.05])[0]
        ts = fake.date_time_between("-1y","now")
        refund_rows.append((
            ret_id, oid, cid,
            "USD" if meta[2]==country_map.get("US") else "INR",
            round(random.uniform(5,500),2),
            random.choice(["original_payment","amazon_pay_balance","gift_card","bank_transfer"]),
            rstatus, ts,
            fake.date_time_between(ts, ts+timedelta(days=5)) if rstatus=="completed" else None
        ))
    bulk_insert(conn,"orders.refund",
        ["return_id","order_id","customer_id","currency_code","refund_amount","refund_type","refund_status","initiated_at","completed_at"], refund_rows)

    print("  [orders] CS cases (8,000)...")
    case_types = ["delivery_issue","return_request","payment_dispute","account_issue","product_complaint","a_to_z_claim","other"]
    case_weights = [0.3,0.25,0.1,0.1,0.1,0.05,0.1]
    case_rows = []
    for _ in tqdm(range(8000)):
        cid = random.choice(customer_ids)
        oid = random.choice(order_ids) if random.random()>0.2 else None
        ctype = random.choices(case_types, case_weights)[0]
        priority = random.choices(["low","medium","high","urgent"],[0.3,0.4,0.2,0.1])[0]
        status = random.choices(["open","in_progress","pending_customer","resolved","closed","escalated"],
                                [0.1,0.15,0.1,0.25,0.35,0.05])[0]
        opened = fake.date_time_between("-2y","now")
        resolved = fake.date_time_between(opened, opened+timedelta(days=7)) if status in ["resolved","closed"] else None
        case_rows.append((
            cid, oid, ctype,
            f"Issue with order #{oid}" if oid else f"Account issue - {ctype}",
            priority, status,
            f"agent_{random.randint(1,200)}",
            opened, resolved,
            opened + timedelta(hours=random.randint(4,48))
        ))
    bulk_insert(conn,"orders.customer_service_case",
        ["customer_id","order_id","case_type","subject","priority","status",
         "assigned_to","opened_at","resolved_at","sla_due_at"], case_rows)

    cur.execute("SELECT case_id FROM orders.customer_service_case")
    case_ids = [r[0] for r in cur.fetchall()]

    print("  [orders] CS interactions (20,000)...")
    int_rows = []
    for _ in tqdm(range(20000)):
        case_id = random.choice(case_ids)
        int_rows.append((
            case_id,
            random.choice(["message","call","email","action","note","escalation"]),
            random.choice(["inbound","outbound","internal"]),
            random.choice(["customer","agent","system","bot"]),
            fake.paragraph(nb_sentences=2),
        ))
    bulk_insert(conn,"orders.cs_case_interaction",
        ["case_id","interaction_type","direction","author_type","body"], int_rows)

    print("  [orders] wishlists (5,000)...")
    wl_rows = [(random.choice(customer_ids), fake.catch_phrase()[:199], random.random()>0.8)
               for _ in range(5000)]
    bulk_insert(conn,"orders.wishlist",["customer_id","wishlist_name","is_public"], wl_rows)

    cur.execute("SELECT wishlist_id FROM orders.wishlist")
    wishlist_ids = [r[0] for r in cur.fetchall()]

    print("  [orders] wishlist items (20,000)...")
    wi_rows = [(random.choice(wishlist_ids), random.choice(product_ids),
                random.choice(["low","medium","high"]), random.randint(1,3))
               for _ in range(20000)]
    bulk_insert(conn,"orders.wishlist_item",["wishlist_id","product_id","priority","desired_quantity"], wi_rows)

    print("  [orders] subscribe & save (4,000)...")
    ss_rows = []
    for _ in tqdm(range(4000)):
        cid = random.choice(customer_ids)
        pid = random.choice(product_ids)
        sid = random.choice(seller_ids)
        freq = random.choice([1,2,3,6])
        qty  = random.randint(1,4)
        uprice = round(random.uniform(5,100),2)
        disc = round(random.uniform(5,15),2)
        status = random.choices(["active","paused","cancelled"],[0.7,0.1,0.2])[0]
        ndd = fake.future_date()
        ss_rows.append((cid, pid, sid, freq, qty, "USD", uprice, disc, status, ndd, None))
    bulk_insert(conn,"orders.subscribe_save",
        ["customer_id","product_id","seller_id","frequency_months","quantity","currency_code",
         "unit_price","discount_pct","status","next_delivery_date","last_order_id"], ss_rows)

    print("  [orders] product reviews (50,000)...")
    review_rows = []
    review_dates = [fake.date_between("-3y","today") for _ in range(50000)]
    for i in tqdm(range(50000)):
        pid = random.choice(product_ids)
        cid = random.choice(customer_ids)
        rating = random.choices([1,2,3,4,5],[0.05,0.07,0.1,0.28,0.5])[0]
        helpful = random.randint(0,200)
        total   = helpful + random.randint(0,50)
        review_rows.append((
            pid, cid, rating,
            fake.sentence(nb_words=6)[:254],
            fake.paragraph(nb_sentences=3),
            random.random()>0.4,
            helpful, total, False,
            review_dates[i]
        ))
    bulk_insert(conn,"catalog.product_review",
        ["product_id","customer_id","rating","review_title","review_body",
         "is_verified_purchase","helpful_votes","total_votes","is_deleted","review_date"], review_rows)

    cur.execute("SELECT review_id FROM catalog.product_review ORDER BY random() LIMIT 20000")
    review_ids = [r[0] for r in cur.fetchall()]

    print("  [orders] review votes (80,000)...")
    vote_rows = [(random.choice(review_ids), random.choice(customer_ids),
                  random.choices(["helpful","not_helpful"],[0.8,0.2])[0])
                 for _ in range(80000)]
    bulk_insert(conn,"catalog.review_vote",["review_id","customer_id","vote_type"], vote_rows)

    print("  [orders] product questions (15,000)...")
    q_rows = [(random.choice(product_ids), random.choice(customer_ids),
               fake.sentence(nb_words=10)[:], random.random()>0.4, random.randint(0,100))
              for _ in range(15000)]
    bulk_insert(conn,"catalog.product_question",
        ["product_id","customer_id","question_text","is_answered","helpful_votes"], q_rows)

    cur.execute("SELECT question_id, is_answered FROM catalog.product_question")
    questions = cur.fetchall()
    answered_ids = [r[0] for r in questions if r[1]]

    print("  [orders] product answers (15,000)...")
    ans_rows = []
    for qid in random.sample(answered_ids, min(len(answered_ids), 10000)):
        ans_rows.append((
            qid, random.choice(customer_ids),
            random.choices(["customer","seller","amazon"],[0.6,0.3,0.1])[0],
            fake.paragraph(nb_sentences=2),
            random.randint(0,50)
        ))
    bulk_insert(conn,"catalog.product_answer",
        ["question_id","customer_id","answered_by_type","answer_text","helpful_votes"], ans_rows)

    conn.close()
    print("  [orders] DONE")

if __name__ == "__main__":
    seed_orders()
