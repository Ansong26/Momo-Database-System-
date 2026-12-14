# Database Guide

How to build and test the momo_sms database on your own computer. You need MySQL 8.0.16 or newer.

## 1. MySQL Workbench

1. Open your local connection (localhost, port 3306, user root).
2. File > Open SQL Script > `database/database_setup.sql`.
3. Click the lightning bolt to run the whole file.
4. The last result tab shows the row count of each table: Messages 21, Users 12, Wallets 5, Transaction_Categories 8, Fee_Tiers 16, Tags 6, Transactions 19, Transaction_Senders 19, Transaction_Receivers 19, Transaction_Tags 7, System_Logs 22.
5. Click the refresh arrows in the Schemas panel to see the 11 tables and the view under momo_sms.
6. Open `database/crud_tests.sql` and click the lightning bolt. Each SELECT opens a numbered result tab, Result #1 to #13.

## 2. Command line

1. Log in:
   ```
   mysql -u root -p
   ```
2. At the `mysql>` prompt, run the setup file using the full path with forward slashes:
   ```
   source C:/path/to/momo-sms-database/database/database_setup.sql
   ```
3. Then run the tests:
   ```
   source C:/path/to/momo-sms-database/database/crud_tests.sql
   ```

## 3. The constraint tests

Section 6 at the bottom of `crud_tests.sql` has eight statements, 6a to 6h. Each one breaks one rule, so MySQL must refuse it. They are commented out because the script would stop at the first error.

To run one:
1. Remove the `--` from the start of its statement line only.
2. Put the cursor on that line and press Ctrl+Enter.
3. Check the error in the Output panel, then put the `--` back.

| Test | Rule | Expected error |
|---|---|---|
| 6a | CHECK: amount of zero | 3819 chk_transactions_amount |
| 6b | UNIQUE: same TxId twice | 1062 uq_transactions_external |
| 6c | FOREIGN KEY: category that does not exist | 1452 |
| 6d | RESTRICT: delete a category in use | 1451 |
| 6e | CHECK: negative wallet balance | 3819 chk_wallets_balance |
| 6f | CHECK: fee band minimum above maximum | 3819 chk_fee_tiers_range |
| 6g | UNIQUE: same SMS imported twice | 1062 uq_messages_source |
| 6h | ENUM: misspelt status | 1265 Data truncated for column 'status' |

## 4. Running the scripts again

`database_setup.sql` starts with `DROP DATABASE IF EXISTS momo_sms`, so running it again rebuilds everything from nothing. `crud_tests.sql` removes its own test data at the end, so it can also be run again and gives the same results.
