"""Reproduce the CSV snapshot to start in DataLens without a hosted DB.

This runs the same table DDL and analytic views as PostgreSQL in DuckDB.
The next stage is a PostgreSQL deployment with psql and secure read-only access.
"""
from pathlib import Path
import argparse, csv
import duckdb

ROOT=Path(__file__).resolve().parent
MAPPING={
    'customers':'olist_customers_dataset.csv',
    'products':'olist_products_dataset.csv',
    'sellers':'olist_sellers_dataset.csv',
    'category_translation':'product_category_name_translation.csv',
    'orders':'olist_orders_dataset.csv',
    'order_items':'olist_order_items_dataset.csv',
    'payments':'olist_order_payments_dataset.csv',
    'reviews':'olist_order_reviews_dataset.csv'
}
def main():
    p=argparse.ArgumentParser()
    p.add_argument('--source',type=Path,default=ROOT/'data'/'raw')
    p.add_argument('--output',type=Path,default=ROOT/'outputs')
    a=p.parse_args();a.output.mkdir(parents=True,exist_ok=True)
    con=duckdb.connect(':memory:')
    con.execute((ROOT/'sql'/'01_schema.sql').read_text())
    for table,name in MAPPING.items():
        path=(a.source/name).resolve()
        if not path.is_file(): raise FileNotFoundError(path)
        # Use the explicitly typed target table. The file path is parameter-bound.
        con.execute(f"INSERT INTO raw.{table} SELECT * FROM read_csv(?, header=true, all_varchar=true, nullstr='')",[str(path)])
        print(table,con.execute(f'SELECT COUNT(*) FROM raw.{table}').fetchone()[0])
    con.execute((ROOT/'sql'/'03_marts.sql').read_text())
    result=con.execute((ROOT/'sql'/'04_quality.sql').read_text()).fetchall()
    with (a.output/'quality_checks.csv').open('w',newline='',encoding='utf-8') as f:
        w=csv.writer(f);w.writerow(['check_name','failures']);w.writerows(result)
    if any(n != 0 for _,n in result): raise RuntimeError(f'Quality controls failed: {result}')
    queries={
        'order_fact':"SELECT * FROM mart.order_fact WHERE order_date>=DATE '2017-01-01' AND order_date<DATE '2018-09-01' ORDER BY order_date,order_id",
        'item_fact':"SELECT * FROM mart.item_fact WHERE order_date>=DATE '2017-01-01' AND order_date<DATE '2018-09-01' ORDER BY order_date,order_id,order_item_id",
        'monthly_kpis':'SELECT * FROM mart.monthly_kpis ORDER BY order_month',
        'category_kpis':'SELECT * FROM mart.category_kpis ORDER BY gmv_brl DESC,category'}
    for name,q in queries.items():
        df=con.execute(q).df()
        df.to_csv(a.output/f'{name}.csv',index=False,date_format='%Y-%m-%d')
        print(name,len(df))
    print('All SQL quality checks passed.')
if __name__=='__main__':main()
