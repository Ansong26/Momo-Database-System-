# MoMo SMS Database (momo_sms)

A MySQL 8 database that stores MTN MoMo Rwanda SMS messages and the transactions read from them. It has 11 tables and 1 view, and it is tested with create, read, update and delete tests, sample queries and eight constraint tests.

## Team

| Member | Main work |
|---|---|
| Leslie Mugiraneza | SQL scripts, fixes and fee bands, technical report |
| Angel | CRUD tests and constraint tests |
| Fortunate | CRUD tests and constraint tests |
| Thierry | JSON examples and SQL-to-JSON mapping |
| Deborah Russell | ERD and rationale upload, fresh install test |
| Whole team | ERD design, extra entities, fee rules and design rationale |

## Repository structure

```
momo-sms-database/
├── README.md                     this file
├── DATABASE_GUIDE.md             step-by-step setup and testing
├── .gitignore
├── database/
│   ├── database_setup.sql        builds the tables, view and sample data
│   └── crud_tests.sql            CRUD tests, sample queries, JSON query, constraint tests
├── json/
│   └── momo_sms_json.json        SQL-to-JSON mapping, schemas, examples, nested responses
├── docs/
│   ├── erd.png                   ERD version 2
│   ├── design_rationale.md       why we designed it this way
│   └── MoMo_SMS_Database_Technical_Report.pdf
└── screenshots/
    ├── setup/                    script run, row counts, Schemas panel
    ├── crud/                     create, read, update and delete results
    ├── queries/                  sample query results
    ├── constraint_tests/         the eight constraint tests
    └── json/                     JSON query and output
```

## Database

| Table | What it stores |
|---|---|
| Messages | Every SMS from the XML, text kept unchanged |
| Users | People, shops and agents |
| Transaction_Categories | Kinds of transaction (Transfer, Cash Out, Bill Payment and others) |
| Tags | Optional labels such as electricity or family |
| Wallets | Accounts that hold money |
| Fee_Tiers | Fee bands per category and amount range |
| Transactions | One row per money movement (main table) |
| Transaction_Senders | Who sent each transaction |
| Transaction_Receivers | Who received each transaction |
| Transaction_Tags | Junction table between Transactions and Tags |
| System_Logs | What happened while processing each SMS |
| vw_transaction_details (view) | Each transaction as one row with category, sender and receiver |

Rules include foreign keys (RESTRICT, CASCADE, SET NULL), CHECK constraints (amount above 0, no negative balances or fees, valid fee bands), UNIQUE keys (no duplicate SMS or TxId) and ENUM status values.

## Quick start

You need MySQL 8.0.16 or newer.

1. In MySQL Workbench, open `database/database_setup.sql` and click the lightning bolt.
2. The last result shows the row count of each table: Messages 21, Users 12, Wallets 5, Transaction_Categories 8, Fee_Tiers 16, Tags 6, Transactions 19, Transaction_Senders 19, Transaction_Receivers 19, Transaction_Tags 7, System_Logs 22.
3. Open `database/crud_tests.sql` and click the lightning bolt. Each SELECT opens a numbered result tab (Result #1 to #13).

Full steps, including the command line and the constraint tests, are in [DATABASE_GUIDE.md](DATABASE_GUIDE.md).

## Documentation

- [docs/erd.png](docs/erd.png): the ERD
- [docs/design_rationale.md](docs/design_rationale.md): our design rationale
- `docs/MoMo_SMS_Database_Technical_Report.pdf`: the full technical report
