import os
import psycopg2
from psycopg2.extras import execute_values

def get_conn():
    return psycopg2.connect(
        host=os.getenv("POSTGRES_HOST", "localhost"),
        port=int(os.getenv("POSTGRES_PORT", 5432)),
        user=os.getenv("POSTGRES_USER", "amazon_user"),
        password=os.getenv("POSTGRES_PASSWORD", "amazon_pass"),
        dbname=os.getenv("POSTGRES_DB", "amazon_oltp"),
    )

def bulk_insert(conn, table, columns, rows, page_size=500):
    if not rows:
        return
    sql = f"INSERT INTO {table} ({', '.join(columns)}) VALUES %s"
    with conn.cursor() as cur:
        execute_values(cur, sql, rows, page_size=page_size)
    conn.commit()
