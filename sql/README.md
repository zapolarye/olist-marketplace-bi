# SQL layer

Run 01_schema.sql, 02_load.psql and 03_marts.sql in a dedicated PostgreSQL database, then 04_quality.sql. The DuckDB snapshot uses the same schema, marts and validation queries. Do not join the two facts without aggregating to the required grain.
