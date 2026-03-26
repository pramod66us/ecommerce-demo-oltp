"""Seed core schema: countries, regions, cities, categories, FCs, carriers, currencies, payment methods, address types, zones, bins."""
import random
from db import get_conn, bulk_insert
from tqdm import tqdm

US_STATES = [
    ("CA","California"),("TX","Texas"),("FL","Florida"),("NY","New York"),("IL","Illinois"),
    ("PA","Pennsylvania"),("OH","Ohio"),("GA","Georgia"),("NC","North Carolina"),("MI","Michigan"),
    ("NJ","New Jersey"),("VA","Virginia"),("WA","Washington"),("AZ","Arizona"),("MA","Massachusetts"),
]
IN_STATES = [
    ("MH","Maharashtra"),("DL","Delhi"),("KA","Karnataka"),("TN","Tamil Nadu"),("GJ","Gujarat"),
    ("RJ","Rajasthan"),("UP","Uttar Pradesh"),("WB","West Bengal"),("AP","Andhra Pradesh"),("TS","Telangana"),
]

US_CITIES = [
    ("New York","10001"),("Los Angeles","90001"),("Chicago","60601"),("Houston","77001"),("Phoenix","85001"),
    ("Philadelphia","19101"),("San Antonio","78201"),("San Diego","92101"),("Dallas","75201"),("San Jose","95101"),
    ("Austin","78701"),("Jacksonville","32099"),("Seattle","98101"),("Denver","80201"),("Nashville","37201"),
    ("Baltimore","21201"),("Boston","02101"),("Portland","97201"),("Las Vegas","89101"),("Atlanta","30301"),
]
IN_CITIES = [
    ("Mumbai","400001"),("Delhi","110001"),("Bengaluru","560001"),("Chennai","600001"),("Kolkata","700001"),
    ("Hyderabad","500001"),("Pune","411001"),("Ahmedabad","380001"),("Jaipur","302001"),("Surat","395001"),
    ("Lucknow","226001"),("Kanpur","208001"),("Nagpur","440001"),("Indore","452001"),("Thane","400601"),
]

CATEGORIES = [
    (None,"Electronics","electronics",1),
    (None,"Books","books",1),
    (None,"Clothing & Apparel","clothing-apparel",1),
    (None,"Home & Kitchen","home-kitchen",1),
    (None,"Sports & Outdoors","sports-outdoors",1),
    (None,"Beauty & Personal Care","beauty-personal-care",1),
    (None,"Toys & Games","toys-games",1),
    (None,"Grocery & Gourmet","grocery-gourmet",1),
    (None,"Automotive","automotive",1),
    (None,"Health & Household","health-household",1),
]
SUBCATEGORIES = {
    "electronics":  ["Smartphones","Laptops","Tablets","Cameras","Headphones","Smart TVs","Smart Speakers","Wearables","Gaming Consoles","Accessories"],
    "books":        ["Fiction","Non-Fiction","Science & Tech","Business","Children","Comics","Self-Help","History","Biographies","Education"],
    "clothing-apparel":["Men's Clothing","Women's Clothing","Kids' Clothing","Shoes","Bags","Jewellery","Watches","Sunglasses","Innerwear","Winter Wear"],
    "home-kitchen": ["Cookware","Furniture","Bedding","Bath","Lighting","Storage","Garden","Cleaning","Small Appliances","Decor"],
    "sports-outdoors":["Fitness Equipment","Cycling","Outdoor Gear","Team Sports","Racquet Sports","Water Sports","Winter Sports","Yoga","Running","Camping"],
    "beauty-personal-care":["Skincare","Haircare","Makeup","Fragrances","Men's Grooming","Bath & Body","Oral Care","Baby Care","Sun Care","Tools"],
    "toys-games":   ["Action Figures","Board Games","Dolls","Educational","Building Sets","Outdoor Toys","Electronic Toys","Arts & Crafts","Puzzles","Video Games"],
    "grocery-gourmet":["Snacks","Beverages","Dairy","Bakery","Condiments","Organic","International","Pet Food","Spices","Fresh Produce"],
    "automotive":   ["Car Electronics","Car Parts","Oils & Fluids","Tools","Tires","Interior","Exterior","Motorcycle","Truck","RV & Marine"],
    "health-household":["Vitamins","First Aid","Medical Devices","Personal Care","Cleaning Supplies","Pest Control","Paper Products","Water Filters","Air Quality","Baby"],
}

FC_DATA = [
    ("BFI4","Amazon BFI4 Fulfillment Center","fulfillment","Seattle"),
    ("LAX9","Amazon LAX9 Fulfillment Center","fulfillment","Los Angeles"),
    ("JFK8","Amazon JFK8 Fulfillment Center","fulfillment","New York"),
    ("MDW2","Amazon MDW2 Fulfillment Center","fulfillment","Chicago"),
    ("DFW7","Amazon DFW7 Fulfillment Center","fulfillment","Dallas"),
    ("ATL6","Amazon ATL6 Sortation Center","sortation","Atlanta"),
    ("PHX3","Amazon PHX3 Delivery Station","delivery_station","Phoenix"),
    ("BOS5","Amazon BOS5 Returns Center","returns","Boston"),
    ("MUM1","Amazon MUM1 Fulfillment Center","fulfillment","Mumbai"),
    ("DEL2","Amazon DEL2 Fulfillment Center","fulfillment","Delhi"),
    ("BLR3","Amazon BLR3 Fulfillment Center","fulfillment","Bengaluru"),
    ("HYD4","Amazon HYD4 Sortation Center","sortation","Hyderabad"),
    ("CHN5","Amazon CHN5 Delivery Station","delivery_station","Chennai"),
    ("PNQ6","Amazon PNQ6 Fresh Center","fresh","Pune"),
    ("KOL7","Amazon KOL7 Returns Center","returns","Kolkata"),
]

CARRIERS = [
    ("AMZL","Amazon Logistics","amazon"),
    ("AMZL_IN","Amazon Logistics India","amazon"),
    ("UPS","United Parcel Service","third_party"),
    ("FEDEX","FedEx","third_party"),
    ("USPS","US Postal Service","postal"),
    ("DTDC","DTDC Courier","third_party"),
    ("BLUEDART","Blue Dart","third_party"),
    ("DELHIVERY","Delhivery","third_party"),
]

PAYMENT_METHODS = [
    ("CREDIT_CARD","Credit Card",None),
    ("DEBIT_CARD","Debit Card",None),
    ("AMAZON_PAY","Amazon Pay",None),
    ("GIFT_CARD","Gift Card",None),
    ("NET_BANKING","Net Banking","IN"),
    ("UPI","UPI (Unified Payments Interface)","IN"),
    ("COD","Cash on Delivery","IN"),
    ("BNPL","Buy Now Pay Later",None),
]

def seed_core():
    conn = get_conn()
    print("  [core] countries...")
    bulk_insert(conn,"core.country",
        ["country_code","country_name","currency_code"],
        [("US","United States","USD"),("IN","India","INR")])

    cur = conn.cursor()
    cur.execute("SELECT country_id, country_code FROM core.country")
    country_map = {r[1]: r[0] for r in cur.fetchall()}

    print("  [core] currencies...")
    bulk_insert(conn,"core.currency",
        ["currency_code","currency_name","symbol","usd_rate"],
        [("USD","US Dollar","$",1.0),("INR","Indian Rupee","₹",0.012)])

    print("  [core] payment method refs...")
    for code, name, cc in PAYMENT_METHODS:
        cid = country_map.get(cc) if cc else None
        cur.execute(
            "INSERT INTO core.payment_method_ref (method_code,method_name,country_id) VALUES (%s,%s,%s) ON CONFLICT DO NOTHING",
            (code, name, cid))
    conn.commit()

    print("  [core] address types...")
    bulk_insert(conn,"core.address_type",
        ["type_code","type_name"],
        [("home","Home"),("work","Work"),("fc","Fulfillment Center"),("warehouse","Warehouse")])

    print("  [core] regions...")
    region_rows = [(country_map["US"], c, n) for c,n in US_STATES] + \
                  [(country_map["IN"], c, n) for c,n in IN_STATES]
    bulk_insert(conn,"core.region",["country_id","region_code","region_name"], region_rows)

    cur.execute("SELECT region_id, region_code, country_id FROM core.region")
    region_map = {(r[2], r[1]): r[0] for r in cur.fetchall()}

    print("  [core] cities...")
    us_cid = country_map["US"]; in_cid = country_map["IN"]
    us_regions = [r for (cid,_),v in region_map.items() if cid==us_cid for r in [v]]
    in_regions = [r for (cid,_),v in region_map.items() if cid==in_cid for r in [v]]

    city_rows = []
    for i,(name,postal) in enumerate(US_CITIES):
        city_rows.append((us_regions[i % len(us_regions)], name, postal))
    for i,(name,postal) in enumerate(IN_CITIES):
        city_rows.append((in_regions[i % len(in_regions)], name, postal))
    # extra cities for variety
    extra_us = ["San Francisco","Austin","Portland","Denver","Nashville","Miami","Seattle","Las Vegas"]
    for i, name in enumerate(extra_us):
        city_rows.append((us_regions[i % len(us_regions)], name, f"9{i:04d}0"))
    bulk_insert(conn,"core.city",["region_id","city_name","postal_code"], city_rows)

    cur.execute("SELECT city_id, city_name FROM core.city")
    city_name_map = {r[1]: r[0] for r in cur.fetchall()}

    print("  [core] categories...")
    # top-level
    for parent, name, slug, level in CATEGORIES:
        cur.execute("INSERT INTO core.category (parent_id,category_name,category_slug,level) VALUES (%s,%s,%s,%s) ON CONFLICT DO NOTHING", (parent,name,slug,level))
    conn.commit()
    cur.execute("SELECT category_id, category_slug FROM core.category WHERE level=1")
    cat_map = {r[1]: r[0] for r in cur.fetchall()}
    # subcategories
    sub_rows = []
    for slug, subs in SUBCATEGORIES.items():
        pid = cat_map.get(slug)
        if not pid: continue
        for sub in subs:
            sub_slug = slug + "-" + sub.lower().replace(" ","_").replace("&","and").replace("'","")
            sub_rows.append((pid, sub, sub_slug, 2))
    for r in sub_rows:
        cur.execute("INSERT INTO core.category (parent_id,category_name,category_slug,level) VALUES (%s,%s,%s,%s) ON CONFLICT DO NOTHING", r)
    conn.commit()

    print("  [core] carriers...")
    for code, name, ctype in CARRIERS:
        cur.execute("INSERT INTO core.carrier (carrier_code,carrier_name,carrier_type) VALUES (%s,%s,%s) ON CONFLICT DO NOTHING", (code,name,ctype))
    conn.commit()

    print("  [core] fulfillment centers...")
    cur.execute("SELECT city_id, city_name FROM core.city")
    city_id_map = {r[1]: r[0] for r in cur.fetchall()}
    for fc_code, fc_name, fc_type, city_name in FC_DATA:
        city_id = city_id_map.get(city_name)
        if not city_id:
            city_id = list(city_id_map.values())[0]
        cid = us_cid if city_name in [c[0] for c in US_CITIES+[("Seattle",""),("Atlanta",""),("Phoenix",""),("Boston","")]] else in_cid
        cur.execute("""INSERT INTO core.fulfillment_center (fc_code,fc_name,fc_type,city_id,country_id,total_sqft)
                       VALUES (%s,%s,%s,%s,%s,%s) ON CONFLICT DO NOTHING""",
                    (fc_code, fc_name, fc_type, city_id, cid, random.randint(200000, 800000)))
    conn.commit()

    print("  [core] warehouse zones + bins...")
    cur.execute("SELECT fc_id FROM core.fulfillment_center LIMIT 20")
    fc_ids = [r[0] for r in cur.fetchall()]
    zone_types = ['receiving','storage','picking','packing','shipping','returns']
    zone_rows = []
    for fc_id in fc_ids:
        for i, zt in enumerate(zone_types):
            zone_rows.append((fc_id, f"Z{i+1:02d}", f"{zt.title()} Zone", zt))
    bulk_insert(conn,"core.warehouse_zone",["fc_id","zone_code","zone_name","zone_type"], zone_rows)

    cur.execute("SELECT zone_id FROM core.warehouse_zone")
    zone_ids = [r[0] for r in cur.fetchall()]
    bin_types = ['pallet','shelf','floor','cage']
    bin_rows = []
    for zone_id in zone_ids:
        for b in range(1, 6):
            bin_rows.append((zone_id, f"BIN-{zone_id:04d}-{b:02d}", random.choice(bin_types), random.randint(50,200)))
    bulk_insert(conn,"core.storage_bin",["zone_id","bin_code","bin_type","capacity_units"], bin_rows)

    conn.close()
    print("  [core] DONE")

if __name__ == "__main__":
    seed_core()
