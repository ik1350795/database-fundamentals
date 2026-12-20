# Library management database

This MySQL project models catalog records, reservations, loans, fines and digital access across a fictional network of 18 institutions and 72 branches.

- [Database design](Database-design.md) maps the 18 tables to library operations and explains checkout, returns and indexing.
- [MySQL script](library_lab.sql) creates the InnoDB schema, loads synthetic records and runs example queries.

## Run the demonstration

Use a fresh MySQL 8.0 instance with permission to create databases. The script creates or reuses `library_lab_demo` and writes sample data to it. Open the SQL file in MySQL Workbench and execute the full script, or start the MySQL client in this directory and run

```sql
SOURCE library_lab.sql
```

On a fresh import, the first count query should show 24 titles, 120 physical copies and 20,000 loans. The next query lists open loans for member 10001 in due-date order.

## Compare the query plans

Find the row for alias `l` in each `EXPLAIN` result. Compare the chosen key, access type and estimated rows. The second query excludes `idx_loan_member_return_due` so you can see how MySQL handles the same request without that index. These estimates describe the sample data. They do not measure production throughput.
