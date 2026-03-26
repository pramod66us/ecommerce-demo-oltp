"""Main seeder orchestrator — runs all seed scripts in dependency order."""
import time
import sys
import os

def run_step(name, fn):
    print(f"\n{'='*60}")
    print(f"  SEEDING: {name}")
    print(f"{'='*60}")
    start = time.time()
    fn()
    elapsed = time.time() - start
    print(f"  ✓ {name} completed in {elapsed:.1f}s")

def main():
    print("\n" + "="*60)
    print("  Amazon OLTP — Data Seeder")
    print("  PostgreSQL 16 | US + India | ~500K+ rows")
    print("="*60)

    from seed_core        import seed_core
    from seed_catalog     import seed_catalog
    from seed_sellers     import seed_sellers
    from seed_orders      import seed_orders
    from seed_fulfillment import seed_fulfillment

    total_start = time.time()

    run_step("Core (countries, regions, cities, categories, FCs, carriers)", seed_core)
    run_step("Catalog (brands, products, variants, images, pricing, deals)", seed_catalog)
    run_step("Sellers (sellers, listings, vendors, POs, disbursements)", seed_sellers)
    run_step("Orders (customers, orders, payments, returns, CS cases)", seed_orders)
    run_step("Fulfillment (inventory, shipments, tracking, routes)", seed_fulfillment)

    total_elapsed = time.time() - total_start
    print(f"\n{'='*60}")
    print(f"  ✅ ALL SEEDING COMPLETE in {total_elapsed:.1f}s")
    print(f"{'='*60}")

    # Run summary
    print("\n  Running summary report...\n")
    import psycopg2
    conn = psycopg2.connect(
        host=os.getenv("POSTGRES_HOST","localhost"),
        port=int(os.getenv("POSTGRES_PORT",5432)),
        user=os.getenv("POSTGRES_USER","amazon_user"),
        password=os.getenv("POSTGRES_PASSWORD","amazon_pass"),
        dbname=os.getenv("POSTGRES_DB","amazon_oltp"),
    )
    with open("/app/summary/summary.sql") as f:
        sql = f.read()
    cur = conn.cursor()
    # Execute each statement
    for stmt in sql.split("--EXEC"):
        stmt = stmt.strip()
        if stmt and not stmt.startswith("--"):
            try:
                cur.execute(stmt)
                if cur.description:
                    cols = [d[0] for d in cur.description]
                    rows = cur.fetchall()
                    col_widths = [max(len(str(c)), max((len(str(r[i])) for r in rows), default=0)) for i,c in enumerate(cols)]
                    header = " | ".join(str(c).ljust(col_widths[i]) for i,c in enumerate(cols))
                    print("  " + header)
                    print("  " + "-"*len(header))
                    for row in rows[:20]:
                        print("  " + " | ".join(str(row[i]).ljust(col_widths[i]) for i in range(len(cols))))
                    print()
            except Exception as e:
                print(f"  [summary] {e}")
    conn.close()
    print("  🎉 Amazon OLTP database is ready!")
    print("  Connect: psql -h localhost -p 5432 -U amazon_user -d amazon_oltp")

if __name__ == "__main__":
    main()
