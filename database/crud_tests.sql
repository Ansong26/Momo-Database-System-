-- =====================================================================
--  crud_tests.sql      MoMo SMS Transaction Database (ERD version 2)
--  Database name: momo_sms        Needs: MySQL 8.0.16 or newer
-- =====================================================================
--
--  WHAT THIS FILE DOES
--  Run database_setup.sql first. This file then tests the database:
--     Section 1  CREATE: adds one test transfer (TEST-0001) inside a transaction
--     Section 2  READ: reads it back and runs the sample queries
--     Section 3  UPDATE: changes its status and a user's phone number
--     Section 4  DELETE: deletes it and shows what CASCADE and SET NULL did
--     Section 5  CLEAN UP: puts the database back the way it was
--     Section 6  CONSTRAINT TESTS: eight statements that each break one rule
--
--  Workbench shows every SELECT as a numbered result tab (Result #1 to #13).
--  The numbers in the comments below match the figures in our report.
--  The file cleans up after itself, so it can be run again and again.
-- =====================================================================

USE momo_sms;

-- =====================================================================
--  SECTION 1. CREATE
--  One test transfer: 1,000 RWF from the account owner (Claudine Mukamana, user 1)
--  to Patrick Niyonsenga (user 3), fee 20 RWF.
--  START TRANSACTION ... COMMIT means either all of it is saved or none of it.
-- =====================================================================
START TRANSACTION;

-- (a) Result #1: can the wallet pay amount + fee? (1,000 + 20 = 1,020)
SELECT wallet_id, current_balance, current_balance >= 1020 AS can_afford
FROM Wallets WHERE user_id = 1 AND wallet_type = 'MAIN';

-- (b) The raw SMS
INSERT INTO Messages (source_file, xml_epoch_ms, sender_address, raw_body, sms_datetime, processing_status)
VALUES ('crud_test.xml', 1735000000000, 'M-Money',
        '*165*S*1000 RWF transferred to Patrick Niyonsenga (250791666666) from 36521838 at 2024-12-24 01:46:40 . Fee was: 20 RWF. New balance: 1381 RWF.',
        '2024-12-24 01:46:40', 'PARSED');
SET @msg = LAST_INSERT_ID();

-- (c) The transaction (category 1 = Transfer, fee tier 1 = Transfer 1 to 1,000 RWF)
INSERT INTO Transactions (message_id, category_id, fee_tier_id, external_tx_id, amount, fee, currency, transaction_datetime, status)
VALUES (@msg, 1, 1, 'TEST-0001', 1000.00, 20.00, 'RWF', '2024-12-24 01:46:40', 'PENDING');
SET @tx = LAST_INSERT_ID();

-- (d) Sender (account owner, user 1, main wallet 1) and receiver (Patrick Niyonsenga, user 3)
INSERT INTO Transaction_Senders (transaction_id, user_id, wallet_id, balance_after)
VALUES (@tx, 1, 1, 1381.00);
INSERT INTO Transaction_Receivers (transaction_id, user_id, wallet_id, balance_after)
VALUES (@tx, 3, 4, NULL);

-- (e) A tag (tag 5 = family) and a log entry
INSERT INTO Transaction_Tags (transaction_id, tag_id) VALUES (@tx, 5);
INSERT INTO System_Logs (message_id, transaction_id, log_level, event_type, log_message)
VALUES (@msg, @tx, 'INFO', 'PARSE_OK', 'CRUD test: parsed as Transfer');

-- (f) The owner's wallet gets the new balance: 2,401.00 - 1,000.00 - 20.00 = 1,381.00
UPDATE Wallets SET current_balance = 1381.00, balance_updated_at = '2024-12-24 01:46:40' WHERE wallet_id = 1;

COMMIT;

-- =====================================================================
--  SECTION 2. READ
-- =====================================================================

-- Result #2: the new transaction, read back through the view
SELECT * FROM vw_transaction_details WHERE external_tx_id = 'TEST-0001';

-- Result #3: number of transactions, money moved and fees per category
SELECT c.category_name, COUNT(*) AS transactions, SUM(t.amount) AS total_amount, SUM(t.fee) AS total_fees
FROM Transactions t
JOIN Transaction_Categories c ON c.category_id = t.category_id
GROUP BY c.category_name
ORDER BY total_amount DESC;

-- Result #4: who the account owner paid (failed transactions left out)
SELECT u.full_name AS receiver, COUNT(*) AS payments, SUM(t.amount) AS total_sent
FROM Transaction_Senders s
JOIN Transactions t ON t.transaction_id = s.transaction_id
JOIN Transaction_Receivers r ON r.transaction_id = t.transaction_id
JOIN Users u ON u.user_id = r.user_id
WHERE s.user_id = 1 AND t.status <> 'FAILED'
GROUP BY u.full_name
ORDER BY total_sent DESC;

-- Result #5: does the fee in each SMS match its fee band?
SELECT t.transaction_id, t.amount, t.fee AS fee_in_sms, f.fee_amount AS fee_in_band,
       IF(t.fee = f.fee_amount, 'match', 'MISMATCH') AS check_result
FROM Transactions t
JOIN Fee_Tiers f ON f.fee_tier_id = t.fee_tier_id
ORDER BY t.transaction_id;

-- Result #6: tagged transactions (reads the many-to-many link through Transaction_Tags)
SELECT t.transaction_id, t.amount, GROUP_CONCAT(g.tag_name ORDER BY g.tag_name) AS tags
FROM Transactions t
JOIN Transaction_Tags tt ON tt.transaction_id = t.transaction_id
JOIN Tags g ON g.tag_id = tt.tag_id
GROUP BY t.transaction_id, t.amount
ORDER BY t.transaction_id;

-- Result #7: problems found while processing (everything that is not INFO)
SELECT l.log_level, l.event_type, l.message_id, l.transaction_id, l.log_message
FROM System_Logs l
WHERE l.log_level <> 'INFO'
ORDER BY l.log_id;

-- Result #8: transaction 14 as one nested JSON object, the shape an API would send
SELECT JSON_PRETTY(
  JSON_OBJECT(
    'transaction_id', t.transaction_id,
    'external_tx_id', t.external_tx_id,
    'amount', t.amount,
    'fee', t.fee,
    'currency', t.currency,
    'status', t.status,
    'transaction_datetime', DATE_FORMAT(t.transaction_datetime, '%Y-%m-%dT%H:%i:%sZ'),
    'category', JSON_OBJECT(
      'category_id', c.category_id,
      'category_name', c.category_name,
      'ussd_prefix', c.ussd_prefix
    ),
    'fee_tier', JSON_OBJECT(
      'fee_tier_id', f.fee_tier_id,
      'min_amount', f.min_amount,
      'max_amount', f.max_amount,
      'fee_amount', f.fee_amount
    ),
    'sender', JSON_OBJECT(
      'user_id', su.user_id,
      'full_name', su.full_name,
      'balance_after', s.balance_after
    ),
    'receivers', (SELECT JSON_ARRAYAGG(JSON_OBJECT('user_id', ru.user_id, 'full_name', ru.full_name))
                  FROM Transaction_Receivers r JOIN Users ru ON ru.user_id = r.user_id
                  WHERE r.transaction_id = t.transaction_id),
    'tags', (SELECT JSON_ARRAYAGG(g.tag_name)
             FROM Transaction_Tags tt JOIN Tags g ON g.tag_id = tt.tag_id
             WHERE tt.transaction_id = t.transaction_id)
  )
) AS transaction_json
FROM Transactions t
JOIN Transaction_Categories c ON c.category_id = t.category_id
LEFT JOIN Fee_Tiers f ON f.fee_tier_id = t.fee_tier_id
JOIN Transaction_Senders s ON s.transaction_id = t.transaction_id
JOIN Users su ON su.user_id = s.user_id
WHERE t.transaction_id = 14;

-- =====================================================================
--  SECTION 3. UPDATE
-- =====================================================================

-- The confirmation SMS says the transfer went through: PENDING becomes COMPLETED
UPDATE Transactions SET status = 'COMPLETED' WHERE external_tx_id = 'TEST-0001';

-- Result #9
SELECT transaction_id, external_tx_id, status FROM Transactions WHERE external_tx_id = 'TEST-0001';

-- Fill in Patrick Niyonsenga's phone number only if it is empty (COALESCE keeps the old value)
UPDATE Users SET phone_number = COALESCE(phone_number, '250791666666') WHERE full_name = 'Patrick Niyonsenga';

-- Result #10
SELECT user_id, full_name, phone_number FROM Users WHERE full_name = 'Patrick Niyonsenga';

-- =====================================================================
--  SECTION 4. DELETE
--  Count the linked rows, delete the transaction, count again.
-- =====================================================================

-- Result #11
SELECT 'before delete' AS step,
       (SELECT COUNT(*) FROM Transaction_Senders   WHERE transaction_id = @tx) AS senders,
       (SELECT COUNT(*) FROM Transaction_Receivers WHERE transaction_id = @tx) AS receivers,
       (SELECT COUNT(*) FROM Transaction_Tags      WHERE transaction_id = @tx) AS tags,
       (SELECT COUNT(*) FROM Messages              WHERE message_id = @msg)    AS message_rows;

DELETE FROM Transactions WHERE transaction_id = @tx;

-- Result #12: CASCADE removed the sender, receiver and tag rows; the SMS is still there
SELECT 'after delete' AS step,
       (SELECT COUNT(*) FROM Transaction_Senders   WHERE transaction_id = @tx) AS senders,
       (SELECT COUNT(*) FROM Transaction_Receivers WHERE transaction_id = @tx) AS receivers,
       (SELECT COUNT(*) FROM Transaction_Tags      WHERE transaction_id = @tx) AS tags,
       (SELECT COUNT(*) FROM Messages              WHERE message_id = @msg)    AS message_rows;

-- Result #13: SET NULL kept the log entry, with transaction_id now empty
SELECT log_id, message_id, transaction_id, event_type FROM System_Logs WHERE message_id = @msg;

-- =====================================================================
--  SECTION 5. CLEAN UP
--  Remove the test SMS and its log entry and put the balance back, so the file can run again.
-- =====================================================================
DELETE FROM System_Logs WHERE message_id = @msg;
DELETE FROM Messages WHERE message_id = @msg;
UPDATE Wallets SET current_balance = 2401.00, balance_updated_at = '2024-11-23 13:23:44' WHERE wallet_id = 1;

-- =====================================================================
--  SECTION 6. CONSTRAINT TESTS
--  Each statement breaks exactly one rule, so MySQL must refuse it.
--  They are commented out because the script would stop at the first error.
--  To run one: remove the -- from its statement line only, put the cursor on it, press Ctrl+Enter.
-- =====================================================================

-- 6a CHECK: an amount of zero. Expected: Error 3819 chk_transactions_amount
-- INSERT INTO Transactions (message_id, category_id, amount, transaction_datetime) VALUES ((SELECT message_id FROM Messages WHERE processing_status = 'FAILED' LIMIT 1), 1, 0, '2024-01-01 00:00:00');

-- 6b UNIQUE: the same transaction ID twice. Expected: Error 1062 uq_transactions_external
-- INSERT INTO Transactions (message_id, category_id, external_tx_id, amount, transaction_datetime) VALUES ((SELECT message_id FROM Messages WHERE processing_status = 'FAILED' LIMIT 1), 1, '73214484437', 100, '2024-01-01 00:00:00');

-- 6c FOREIGN KEY: a category that does not exist. Expected: Error 1452
-- INSERT INTO Transactions (message_id, category_id, amount, transaction_datetime) VALUES ((SELECT message_id FROM Messages WHERE processing_status = 'FAILED' LIMIT 1), 99, 100, '2024-01-01 00:00:00');

-- 6d RESTRICT: delete a category that is in use. Expected: Error 1451
-- DELETE FROM Transaction_Categories WHERE category_id = 1;

-- 6e CHECK: a wallet with a negative balance. Expected: Error 3819 chk_wallets_balance
-- UPDATE Wallets SET current_balance = -5 WHERE wallet_id = 1;

-- 6f CHECK: a fee band whose minimum is above its maximum. Expected: Error 3819 chk_fee_tiers_range
-- INSERT INTO Fee_Tiers (category_id, min_amount, max_amount, fee_amount, effective_from) VALUES (1, 500, 100, 10, '2024-01-01');

-- 6g UNIQUE: import the same SMS twice. Expected: Error 1062 uq_messages_source
-- INSERT INTO Messages (source_file, xml_epoch_ms, sender_address, raw_body, sms_datetime) VALUES ('modified_sms_v2.xml', 1715351458724, 'M-Money', 'duplicate', '2024-05-10 16:30:58');

-- 6h ENUM: an invalid status. Expected: Error 1265 Data truncated for column 'status'
-- UPDATE Transactions SET status = 'COMPLTED' WHERE transaction_id = 1;
