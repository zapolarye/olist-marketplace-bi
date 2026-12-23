-- PostgreSQL 15+; run on a new, dedicated olist database.
CREATE SCHEMA IF NOT EXISTS raw;
CREATE SCHEMA IF NOT EXISTS mart;
CREATE TABLE IF NOT EXISTS raw.customers (
 customer_id TEXT PRIMARY KEY, customer_unique_id TEXT NOT NULL,
 customer_zip_code_prefix TEXT, customer_city TEXT, customer_state TEXT
);
CREATE TABLE IF NOT EXISTS raw.orders (
 order_id TEXT PRIMARY KEY, customer_id TEXT NOT NULL REFERENCES raw.customers(customer_id),
 order_status TEXT NOT NULL, order_purchase_timestamp TIMESTAMP NOT NULL,
 order_approved_at TIMESTAMP, order_delivered_carrier_date TIMESTAMP,
 order_delivered_customer_date TIMESTAMP, order_estimated_delivery_date TIMESTAMP
);
CREATE TABLE IF NOT EXISTS raw.products (
 product_id TEXT PRIMARY KEY, product_category_name TEXT,
 product_name_lenght INTEGER, product_description_lenght INTEGER, product_photos_qty INTEGER,
 product_weight_g INTEGER, product_length_cm INTEGER, product_height_cm INTEGER, product_width_cm INTEGER
);
CREATE TABLE IF NOT EXISTS raw.sellers (
 seller_id TEXT PRIMARY KEY, seller_zip_code_prefix TEXT, seller_city TEXT, seller_state TEXT
);
CREATE TABLE IF NOT EXISTS raw.category_translation (
 product_category_name TEXT PRIMARY KEY, product_category_name_english TEXT
);
CREATE TABLE IF NOT EXISTS raw.order_items (
 order_id TEXT NOT NULL REFERENCES raw.orders(order_id), order_item_id INTEGER NOT NULL,
 product_id TEXT NOT NULL REFERENCES raw.products(product_id), seller_id TEXT NOT NULL REFERENCES raw.sellers(seller_id),
 shipping_limit_date TIMESTAMP, price NUMERIC(18,2) NOT NULL, freight_value NUMERIC(18,2) NOT NULL,
 PRIMARY KEY(order_id,order_item_id)
);
CREATE TABLE IF NOT EXISTS raw.payments (
 order_id TEXT NOT NULL REFERENCES raw.orders(order_id), payment_sequential INTEGER NOT NULL,
 payment_type TEXT, payment_installments INTEGER, payment_value NUMERIC(18,2),
 PRIMARY KEY(order_id,payment_sequential)
);
-- Review IDs and order IDs can repeat. Preserve rows; select a deterministic latest review in mart.
CREATE TABLE IF NOT EXISTS raw.reviews (
 review_id TEXT, order_id TEXT REFERENCES raw.orders(order_id),
 review_score INTEGER, review_comment_title TEXT, review_comment_message TEXT,
 review_creation_date TIMESTAMP, review_answer_timestamp TIMESTAMP
);
