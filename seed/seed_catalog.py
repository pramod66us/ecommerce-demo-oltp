"""Seed catalog schema: brands, products, variants, images, attributes, pricing, reviews, questions, deals."""
import random
import string
from faker import Faker
from db import get_conn, bulk_insert
from tqdm import tqdm

fake = Faker()
Faker.seed(42)
random.seed(42)

BRAND_NAMES = [
    "Samsung","Apple","Sony","LG","Philips","Bosch","Nike","Adidas","Puma","Reebok",
    "L'Oreal","Nivea","Dove","Colgate","Pantene","Gillette","HUL","Dabur","Marico","Emami",
    "Prestige","Hawkins","TTK","Bajaj","Crompton","Havells","Usha","Orient","Anchor","Wipro",
    "Levi's","Wrangler","Arrow","Peter England","Van Heusen","UCB","Benetton","Zara","H&M","Gap",
    "Kindle","Fire","Echo","Ring","Blink","Eero","Halo","Anker","Belkin","JBL",
    "HP","Dell","Lenovo","Asus","Acer","MSI","Razer","Corsair","Logitech","SteelSeries",
    "Bose","Sennheiser","Audio-Technica","Beats","Jabra","Plantronics","Skullcandy","Harman","Pioneer","Yamaha",
    "Instant Pot","Cuisinart","KitchenAid","Ninja","Vitamix","Breville","OXO","Lodge","Le Creuset","Pyrex",
    "Tide","Ariel","Surf Excel","Rin","Vim","Colin","Harpic","Lizol","Dettol","Lifebuoy",
    "Johnson & Johnson","Abbott","Pfizer","GlaxoSmithKline","Sun Pharma","Cipla","Dr. Reddy's","Himalaya","Patanjali","VLCC",
    "Tata","Reliance","Flipkart","Myntra","Nykaa","BigBasket","Swiggy","Zomato","Ola","Uber",
    "Whirlpool","GE","Frigidaire","Haier","Panasonic","Toshiba","Sharp","Hitachi","Mitsubishi","Daikin",
    "3M","Scotch","Post-it","Sharpie","Bic","Parker","Pilot","Reynolds","Camlin","Faber-Castell",
    "Fisher-Price","LEGO","Mattel","Hasbro","Barbie","Hot Wheels","Nerf","Play-Doh","Crayola","VTech",
]

PRODUCT_TEMPLATES = [
    ("Smartphones", "electronics", ["64GB","128GB","256GB","512GB"], ["Black","White","Blue","Red","Green","Gold"]),
    ("Laptops", "electronics", ["8GB RAM","16GB RAM","32GB RAM"], ["Silver","Space Gray","Black"]),
    ("Headphones", "electronics", ["Wired","Wireless","True Wireless"], ["Black","White","Navy","Rose Gold"]),
    ("Smart TVs", "electronics", ['32"','43"','55"','65"','75"'], ["Black"]),
    ("Cookware", "home-kitchen", ["Non-stick","Stainless Steel","Cast Iron"], ["Black","Silver","Red"]),
    ("Running Shoes", "sports-outdoors", ["US 7","US 8","US 9","US 10","US 11","US 12"], ["Black/White","Blue/Orange","Gray/Green","Red/Black"]),
    ("Men's T-Shirts", "clothing-apparel", ["XS","S","M","L","XL","XXL"], ["White","Black","Navy","Gray","Green","Red"]),
    ("Women's Dresses", "clothing-apparel", ["XS","S","M","L","XL"], ["Blue","Red","Green","Black","Floral"]),
    ("Fiction Books", "books", ["Hardcover","Paperback","Kindle Edition"], ["N/A"]),
    ("Vitamins", "health-household", ["30ct","60ct","90ct","120ct"], ["N/A"]),
    ("Skincare Serum", "beauty-personal-care", ["30ml","50ml","100ml"], ["N/A"]),
    ("Yoga Mat", "sports-outdoors", ['3mm','5mm','8mm'], ["Purple","Blue","Green","Gray","Black"]),
    ("Bluetooth Speaker", "electronics", ["Mini","Medium","Large"], ["Black","Blue","Red","Teal"]),
    ("Coffee Maker", "home-kitchen", ["4-Cup","8-Cup","12-Cup"], ["Black","Silver","Red"]),
    ("Board Games", "toys-games", ["Standard","Deluxe"], ["N/A"]),
    ("Protein Powder", "grocery-gourmet", ["1lb","2lb","5lb"], ["Chocolate","Vanilla","Strawberry","Unflavored"]),
    ("Car Phone Mount", "automotive", ["Dashboard","Windshield","Air Vent"], ["Black","Gray"]),
    ("Baby Diapers", "health-household", ["Size 1","Size 2","Size 3","Size 4","Size 5"], ["N/A"]),
    ("Tablet", "electronics", ["32GB","64GB","128GB"], ["Black","Silver","Blue"]),
    ("Gaming Console", "electronics", ["Standard","Bundle"], ["Black","White"]),
]

def random_asin():
    return "B" + "".join(random.choices(string.ascii_uppercase + string.digits, k=9))

def seed_catalog():
    conn = get_conn()
    cur = conn.cursor()

    # --- Fetch references ---
    cur.execute("SELECT country_id, country_code FROM core.country")
    country_map = {r[1]: r[0] for r in cur.fetchall()}

    cur.execute("SELECT category_id, category_slug FROM core.category")
    cat_map = {r[1]: r[0] for r in cur.fetchall()}
    sub_cats = {slug: cid for slug, cid in cat_map.items() if cat_map.get(slug.split("-")[0]) is not None and slug.count("-") > 0}

    print("  [catalog] brands...")
    brand_rows = []
    for name in BRAND_NAMES:
        slug = name.lower().replace(" ","_").replace("'","").replace("&","and").replace(".","").replace("/","_")[:199]
        cid = random.choice([country_map["US"], country_map["IN"]])
        brand_rows.append((name, slug, cid, random.random() > 0.3))
    bulk_insert(conn,"catalog.brand",["brand_name","brand_slug","country_id","is_registered"], brand_rows)

    cur.execute("SELECT brand_id FROM catalog.brand")
    brand_ids = [r[0] for r in cur.fetchall()]
    all_cat_ids = list(cat_map.values())

    print("  [catalog] products (10,000)...")
    asins_generated = set()
    product_rows = []
    for i in tqdm(range(10000)):
        asin = random_asin()
        while asin in asins_generated:
            asin = random_asin()
        asins_generated.add(asin)
        tmpl = random.choice(PRODUCT_TEMPLATES)
        cat_slug_prefix = tmpl[1]
        # try to find a matching subcategory
        matching = [cid for slug, cid in cat_map.items() if slug.startswith(cat_slug_prefix+"-")]
        category_id = random.choice(matching) if matching else random.choice(all_cat_ids)
        brand_id = random.choice(brand_ids)
        title = f"{fake.company()} {tmpl[0]} {fake.word().title()} {random.randint(100,9999)}"[:499]
        ptype = random.choice(["simple","variant_parent"])
        product_rows.append((
            asin, None, title, brand_id, category_id, ptype,
            f"MDL-{random.randint(1000,9999)}",
            random.randint(50, 5000),
            round(random.uniform(5,100),1),
            round(random.uniform(5,60),1),
            round(random.uniform(1,40),1),
            random.random()<0.05,
            random.random()<0.01,
        ))
    bulk_insert(conn,"catalog.product",
        ["asin","parent_asin","product_title","brand_id","category_id","product_type",
         "model_number","item_weight_grams","length_cm","width_cm","height_cm","is_hazmat","is_adult"],
        product_rows)

    cur.execute("SELECT product_id, product_type FROM catalog.product")
    products = cur.fetchall()
    product_ids = [r[0] for r in products]
    parent_ids = [r[0] for r in products if r[1]=="variant_parent"]
    print(f"  [catalog] got {len(product_ids)} products, {len(parent_ids)} parents")

    print("  [catalog] product variants...")
    variant_rows = []
    for pid in tqdm(random.sample(parent_ids, min(len(parent_ids), 5000))):
        for j in range(random.randint(2,6)):
            tmpl = random.choice(PRODUCT_TEMPLATES)
            color = random.choice(tmpl[3]) if tmpl[3]!=["N/A"] else None
            size = random.choice(tmpl[2])
            sku = f"SKU-{pid:06d}-{j:02d}"
            variant_rows.append((pid, sku, f"{size} / {color}" if color else size, color, size, None))
    bulk_insert(conn,"catalog.product_variant",
        ["product_id","sku","variant_name","color","size","style"], variant_rows)

    print("  [catalog] product images...")
    image_types = ["main","pt01","pt02","pt03","lifestyle","infographic"]
    image_rows = []
    for pid in tqdm(random.sample(product_ids, min(len(product_ids), 8000))):
        num_imgs = random.randint(1, 5)
        for i, itype in enumerate(image_types[:num_imgs]):
            image_rows.append((pid, f"https://images-na.ssl-images-amazon.com/images/I/{fake.uuid4()[:8]}.jpg", itype, i+1))
    bulk_insert(conn,"catalog.product_image",["product_id","image_url","image_type","sort_order"], image_rows)

    print("  [catalog] product attributes...")
    attr_rows = []
    attr_templates = [
        ("Material","Plastic"),("Material","Metal"),("Material","Fabric"),("Material","Wood"),
        ("Connectivity","Bluetooth 5.0"),("Connectivity","Wi-Fi"),("Connectivity","USB-C"),
        ("Battery Life","10 hours"),("Battery Life","20 hours"),("Battery Life","48 hours"),
        ("Warranty","1 year"),("Warranty","2 years"),("Warranty","6 months"),
        ("Country of Origin","USA"),("Country of Origin","China"),("Country of Origin","India"),
        ("Water Resistant","Yes"),("Water Resistant","No"),
        ("Certifications","CE"),("Certifications","FCC"),("Certifications","ISI"),
    ]
    for pid in tqdm(random.sample(product_ids, min(len(product_ids), 7000))):
        for attr in random.sample(attr_templates, random.randint(2, 6)):
            attr_rows.append((pid, attr[0], attr[1]))
    bulk_insert(conn,"catalog.product_attribute",["product_id","attribute_name","attribute_value"], attr_rows)

    print("  [catalog] product pricing...")
    pricing_rows = []
    for pid in tqdm(product_ids):
        base = round(random.uniform(5, 2000), 2)
        sale = round(base * random.uniform(0.7, 0.99), 2) if random.random() > 0.4 else None
        cur_code = random.choice(["USD","INR"])
        pricing_rows.append((pid, None, cur_code, base, sale, round(base * 0.6, 2)))
    bulk_insert(conn,"catalog.product_pricing",
        ["product_id","seller_id","currency_code","list_price","sale_price","cost_price"], pricing_rows)

    print("  [catalog] deal events...")
    deal_events = [
        ("Prime Day US 2023","prime_day","US","2023-07-11","2023-07-12"),
        ("Black Friday 2023","black_friday","US","2023-11-24","2023-11-27"),
        ("Great Indian Festival 2023","great_indian_festival","IN","2023-10-08","2023-10-15"),
        ("Prime Day India 2023","prime_day","IN","2023-07-15","2023-07-16"),
        ("Cyber Monday 2023","cyber_monday","US","2023-11-27","2023-11-27"),
        ("Prime Day US 2024","prime_day","US","2024-07-16","2024-07-17"),
        ("Great Indian Festival 2024","great_indian_festival","IN","2024-10-06","2024-10-12"),
    ]
    for ename, etype, cc, sd, ed in deal_events:
        cid = country_map.get(cc)
        cur.execute("INSERT INTO catalog.deal_event (event_name,event_type,country_id,start_date,end_date) VALUES (%s,%s,%s,%s,%s) ON CONFLICT DO NOTHING",
                    (ename,etype,cid,sd,ed))
    conn.commit()
    cur.execute("SELECT deal_event_id FROM catalog.deal_event")
    deal_event_ids = [r[0] for r in cur.fetchall()]

    print("  [catalog] deals (5,000)...")
    deal_rows = []
    dtypes = ["lightning","7day","coupon","prime_exclusive","best_deal"]
    for _ in tqdm(range(5000)):
        pid = random.choice(product_ids)
        eid = random.choice(deal_event_ids)
        dtype = random.choice(dtypes)
        disc = round(random.uniform(5, 50), 2)
        dprice = round(random.uniform(5, 500), 2)
        start = fake.date_time_between("-2y","now")
        end   = fake.date_time_between(start, "+30d")
        deal_rows.append((eid, pid, dtype, disc, dprice, "USD" if random.random()>0.4 else "INR",
                           random.randint(10,1000), random.randint(0,500), start, end))
    bulk_insert(conn,"catalog.deal",
        ["deal_event_id","product_id","deal_type","discount_pct","deal_price","currency_code",
         "max_quantity","claimed_quantity","start_at","end_at"], deal_rows)

    conn.close()
    print("  [catalog] DONE")

if __name__ == "__main__":
    seed_catalog()
