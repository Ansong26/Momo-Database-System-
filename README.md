# MoMo SMS Database

A MySQL 8 database that turns MTN MoMo Rwanda SMS messages into structured, searchable transactions.

Every MoMo payment ends with an SMS. The amount, fee, balance, people and date are all in there, but buried in a sentence. We designed a database that stores each SMS untouched, pulls the transaction out of it, and keeps the rules that real money needs: no zero amounts, no negative balances, no duplicate transactions.

**Group C** · Enterprise Web Development · Facilitator: Chris Bergue

## What's inside

- **11 tables** and **1 view** (`vw_transaction_details`)
- **Sample data** from 21 real messages in `modified_sms_v2.xml`
- **CRUD tests**, **8 constraint tests** and **5 sample queries**
- **JSON modelling**: how the tables become nested API responses

## Project structure

```
Momo-Database-System-/
├── README.md
├── database/
│   ├── database_setup.sql     builds the database, the view and the sample data
│   └── crud_tests.sql         CRUD tests, sample queries, JSON query, constraint tests
├── json/
│   └── momo_sms_json.json     SQL-to-JSON mapping, schemas, examples, full transactions
├── docs/
│   ├── erd.png                ERD (version 2)
│   ├── design_rationale.md    why we designed it this way
│   └── MoMo_SMS_Database_Design_Document.pdf
└── screenshots/               test results from MySQL Workbench
```

## Requirements

- **MySQL 8.0.16 or newer.** Older versions ignore CHECK constraints. We used MySQL Community Server 8.0.46.
- **MySQL Workbench**, or the `mysql` command line.

## How to run it

### 1. Build the database

**In MySQL Workbench:** File > Open SQL Script > `database/database_setup.sql`, then click the lightning bolt.

**From the command line:**
```
mysql -u root -p
source C:/path/to/Momo-Database-System-/database/database_setup.sql
```

The first line drops any old `momo_sms` database, so you can run it as many times as you like.

The last result shows the row count of each table:

| Table | Rows |
|---|---|
| Messages | 21 |
| Users | 12 |
| Transaction_Categories | 8 |
| Tags | 6 |
| Wallets | 5 |
| Fee_Tiers | 16 |
| Transactions | 19 |
| Transaction_Senders | 19 |
| Transaction_Receivers | 19 |
| Transaction_Tags | 7 |
| System_Logs | 22 |

### 2. Run the tests

Open `database/crud_tests.sql` and click the lightning bolt. It creates a test transaction, reads it back, updates it and deletes it, then cleans up after itself so it can be run again.

### 3. Run the constraint tests

The 8 tests at the bottom of `crud_tests.sql` are commented out, because each one is meant to fail. To run one:

1. Remove the `--` from its statement line only (leave the description line commented).
2. Put your cursor on that line and press **Ctrl+Enter**.
3. MySQL should reject it with the error below.

| Test | Rule | Expected error |
|---|---|---|
| 6a | Amount of zero | 3819 CHECK violated |
| 6b | Same TxId twice | 1062 Duplicate entry |
| 6c | Category that doesn't exist | 1452 Foreign key fails |
| 6d | Delete a category in use | 1451 Foreign key fails |
| 6e | Negative wallet balance | 3819 CHECK violated |
| 6f | Fee band minimum above maximum | 3819 CHECK violated |
| 6g | Same SMS imported twice | 1062 Duplicate entry |
| 6h | Invalid status | 1265 Data truncated |

## The database

| Table | What it stores |
|---|---|
| Messages | Every SMS from the XML, text kept unchanged |
| Users | People, shops and agents |
| Transaction_Categories | Transfer, Cash Out, Cash In, Bill Payment and more |
| Tags | Labels such as electricity or family |
| Wallets | Accounts that hold money; a user can have several |
| Fee_Tiers | MoMo's fee bands per category and amount range |
| Transactions | One row per money movement (the main table) |
| Transaction_Senders | Who sent each transaction |
| Transaction_Receivers | Who received it (junction table) |
| Transaction_Tags | Which tags are on which transaction (junction table) |
| System_Logs | What happened while each SMS was processed |

Tables are created parents first, so every foreign key points at a table that already exists.

**Rules the database enforces:**
- **Foreign keys** with RESTRICT, CASCADE and SET NULL, chosen per relationship
- **CHECK constraints**: amounts above 0, no negative fees or balances, valid fee bands, three-letter currency codes
- **UNIQUE keys**: no duplicate SMS, no duplicate TxId, one sender per transaction
- **ENUM** values for statuses and types
- **Indexes** on the columns we search most: dates, status, category, user and wallet

## Sample data

The 21 messages are real SMS from `modified_sms_v2.xml`, picked so every kind of SMS and every fee band appears at least once. 19 are money transactions. The other two are a one-time password and a reversal notice we couldn't read, which are kept in Messages and logged.

## JSON

`json/momo_sms_json.json` shows how a transaction would be sent by an API: a mapping from each table to its place in the JSON, a schema and example for each entity, and two complete nested transactions (a Cash Power bill payment and a 50,000 RWF Cash Out).

## Team

| Member | Main work |
|---|---|
| Leslie Mugiraneza | SQL scripts (setup, fixes after testing, fee bands) and the design document |
| Thierry Muhire | JSON examples and SQL-to-JSON mapping |
| Bright Angel Kalungi | CRUD tests and constraint tests |
| Ansong Fortunate | CRUD tests, constraint tests and the repository |
| Deborah Russell-Abia | ERD and rationale upload, proofreading, fresh install test |

The ERD, the extra entities, the fee rules and the design rationale were done by the whole team together.

## Participation and attendance

Our full task tracker and meeting log: [BSE Team Task Sheet - EWD - Group C (formative 1)](https://docs.google.com/spreadsheets/d/1nDGDecunhRfqhohpSyzEIAqr3HFUIrYXDoVHd8jbyyk/edit?usp=sharing)

We met three times a week, on Mondays, Wednesdays and Thursdays.

| Date | Agenda | Facilitator | Attendance |
|---|---|---|---|
| Mon 30/11/2026 | Kick-off: brief, rubric and the XML file | Leslie Mugiraneza | All 5 |
| Wed 02/12/2026 | ERD design (in person) | Thierry Muhire | All 5 |
| Thu 03/12/2026 | Fee rules and ERD review | Bright Angel Kalungi | All 5 |
| Mon 07/12/2026 | Progress check: setup script and JSON | Ansong Fortunate | All 5 |
| Wed 09/12/2026 | Testing in MySQL Workbench | Deborah Russell-Abia | All 5 |
| Thu 10/12/2026 | Rationale and report plan | Thierry Muhire | All 5 |
| Mon 14/12/2026 | Final review before submission | Bright Angel Kalungi | All 5 |

## AI use

The SQL file headers note that AI helped draft them. Our full AI Usage Log is in section 12 of the design document.
