-- =====================================================================
--  database_setup.sql      MoMo SMS Transaction Database (ERD version 2)
--  Database name: momo_sms        Needs: MySQL 8.0.16 or newer
-- =====================================================================
--
--  WHAT THIS FILE DOES
--  It builds the whole database from nothing, in four parts:
--     Part A  creates the tables (STEP 1 to STEP 11)
--     Part B  creates one ready-made "view" (a saved question you can ask the database)
--     Part C  fills the tables with sample data (DATA 1 to DATA 11)
--     Part D  prints how many rows each table has, so you can check it worked
--
--  HOW TO READ IT
--  Every line starting with two dashes (--) is a note for humans. MySQL ignores it.
--  Every statement ends with a semicolon (;), exactly like in Oracle.
--
--  WORDS YOU WILL SEE
--     PRIMARY KEY   the column that gives every row its own unique ID
--     FOREIGN KEY   a column that holds the ID of a row in ANOTHER table (a link)
--     NOT NULL      this column must always have a value
--     NULL          this column may be empty
--     DEFAULT       the value used when you do not give one
--     UNIQUE        no two rows may have the same value here
--     CHECK         a rule the value must obey (for example: amount above 0)
--     KEY / INDEX   a shortcut that makes searching on that column faster
--     COMMENT       a short description saved inside the database next to the column
--     AUTO_INCREMENT  MySQL numbers the rows for you: 1, 2, 3... (like an Oracle sequence)
--
--  WHY THE ORDER OF THE TABLES MATTERS
--  A table with a FOREIGN KEY points at another table, and that table must already exist.
--  So we create the "parent" tables first and the "child" tables that point at them after.
--     STEP 1 to 4   Messages, Users, Transaction_Categories, Tags   (point at nothing)
--     STEP 5 to 6   Wallets, Fee_Tiers                              (point at step 1 to 4)
--     STEP 7        Transactions                                    (the main table)
--     STEP 8 to 11  Senders, Receivers, Transaction_Tags, System_Logs (point at Transactions)
--
--  HOW TO RUN IT
--     MySQL Workbench:  File > Open SQL Script > choose this file > click the lightning bolt.
--     Command Prompt:   see DATABASE_GUIDE.md, section 2.
--
--  WARNING: the first command below deletes any old database called momo_sms and rebuilds it.
--  That is what lets you run this file again and again while you practise.
--
--  AI ATTRIBUTION: this file was drafted with Claude (Anthropic) from our ERD v2 document,
--  then run and checked by the team. It is recorded in our AI Usage Log.
-- =====================================================================

DROP DATABASE IF EXISTS momo_sms;      -- delete the old copy if there is one
CREATE DATABASE momo_sms;              -- make a new empty database (MySQL 8 already uses utf8mb4,
                                       -- which can store accents and Kinyarwanda text)
USE momo_sms;                          -- "from now on, work inside momo_sms"
                                       -- (a MySQL database is what Oracle calls a schema.
                                       --  The password belongs to your MySQL user, not the database.)


-- =====================================================================
--  PART A. CREATE THE TABLES
-- =====================================================================

-- ---------------------------------------------------------------------
--  STEP 1 of 11: Messages
--  Stores: every SMS exactly as it arrived.
--  Points at: nothing, so it is created first.
-- ---------------------------------------------------------------------
CREATE TABLE Messages (
    message_id        INT UNSIGNED    NOT NULL AUTO_INCREMENT COMMENT 'ID number of the message (MySQL fills it in)',
    source_file       VARCHAR(255)    NOT NULL COMMENT 'Which XML file the SMS came from',
    xml_epoch_ms      BIGINT UNSIGNED NOT NULL COMMENT 'The time written in the XML file, as one big number (milliseconds)',
    sender_address    VARCHAR(50)     NOT NULL COMMENT 'Who sent the SMS (here always M-Money)',
    raw_body          TEXT            NOT NULL COMMENT 'The full SMS text, never changed',
    sms_datetime      DATETIME        NOT NULL COMMENT 'When the SMS arrived, as a normal date and time',
    imported_at       DATETIME        NOT NULL DEFAULT CURRENT_TIMESTAMP COMMENT 'When we loaded it into the database',
    processing_status ENUM('PENDING','PARSED','FAILED','IGNORED') NOT NULL DEFAULT 'PENDING'
                      COMMENT 'PENDING = not read yet, PARSED = read OK, FAILED = could not read, IGNORED = not a money SMS (code or advert)',
    PRIMARY KEY (message_id),                                              -- message_id is the unique ID
    UNIQUE KEY uq_messages_source (source_file, xml_epoch_ms, sender_address), -- the same SMS cannot be loaded twice
    KEY idx_messages_sms_datetime (sms_datetime),                          -- faster searching by date
    KEY idx_messages_status (processing_status),                           -- faster searching by status
    CONSTRAINT chk_messages_epoch CHECK (xml_epoch_ms > 0)                 -- the time number must be positive
) COMMENT='Every SMS from the XML file, untouched';

-- ---------------------------------------------------------------------
--  STEP 2 of 11: Users
--  Stores: every person, shop or agent who sends or receives money.
--  Points at: nothing.
-- ---------------------------------------------------------------------
CREATE TABLE Users (
    user_id      INT UNSIGNED NOT NULL AUTO_INCREMENT COMMENT 'ID number of the user',
    full_name    VARCHAR(150) NULL COMMENT 'Name exactly as written in the SMS',
    phone_number VARCHAR(20)  NULL COMMENT 'Phone number as written in the SMS (often hidden with stars, so it is not unique)',
    account_code VARCHAR(30)  NULL COMMENT 'Shop, agent or account code',
    user_type    ENUM('ACCOUNT_OWNER','INDIVIDUAL','MERCHANT','AGENT') NOT NULL DEFAULT 'INDIVIDUAL'
                 COMMENT 'ACCOUNT_OWNER = the person whose phone made the backup, MERCHANT = shop or company',
    created_at   DATETIME     NOT NULL DEFAULT CURRENT_TIMESTAMP COMMENT 'When this row was added',
    PRIMARY KEY (user_id),
    KEY idx_users_phone (phone_number),
    KEY idx_users_name (full_name),
    KEY idx_users_type (user_type),
    CONSTRAINT chk_users_identified CHECK (full_name IS NOT NULL OR phone_number IS NOT NULL OR account_code IS NOT NULL)
        -- a user must have at least a name, a phone number or a code
) COMMENT='People, shops and agents in the transactions';

-- ---------------------------------------------------------------------
--  STEP 3 of 11: Transaction_Categories
--  Stores: the kinds of transaction (Transfer, Cash Out, Cash In...).
--  Points at: nothing.
--  It is a table, not a fixed list, so we can add new kinds later without changing the design.
-- ---------------------------------------------------------------------
CREATE TABLE Transaction_Categories (
    category_id   INT UNSIGNED NOT NULL AUTO_INCREMENT COMMENT 'ID number of the category',
    category_name VARCHAR(60)  NOT NULL COMMENT 'Name of the kind, for example Transfer',
    ussd_prefix   VARCHAR(20)  NULL COMMENT 'The phone code the SMS starts with, if there is one',
    description   VARCHAR(255) NULL COMMENT 'What this kind means, in plain words',
    PRIMARY KEY (category_id),
    UNIQUE KEY uq_categories_name (category_name)                          -- no two categories with the same name
) COMMENT='The kinds of transaction';

-- ---------------------------------------------------------------------
--  STEP 4 of 11: Tags
--  Stores: optional labels such as "electricity". They add detail on top of the category.
--  Points at: nothing.
-- ---------------------------------------------------------------------
CREATE TABLE Tags (
    tag_id   INT UNSIGNED NOT NULL AUTO_INCREMENT COMMENT 'ID number of the tag',
    tag_name VARCHAR(50)  NOT NULL COMMENT 'The label, short and lowercase',
    PRIMARY KEY (tag_id),
    UNIQUE KEY uq_tags_name (tag_name)
) COMMENT='Optional labels for transactions';

-- ---------------------------------------------------------------------
--  STEP 5 of 11: Wallets
--  Stores: the accounts that hold money. One user can have several.
--  Points at: Users (STEP 2).
-- ---------------------------------------------------------------------
CREATE TABLE Wallets (
    wallet_id          INT UNSIGNED  NOT NULL AUTO_INCREMENT COMMENT 'ID number of the wallet',
    user_id            INT UNSIGNED  NOT NULL COMMENT 'Link to Users: who owns this wallet',
    wallet_type        ENUM('MAIN','SAVINGS','MERCHANT') NOT NULL DEFAULT 'MAIN' COMMENT 'What kind of wallet it is',
    currency           CHAR(3)       NOT NULL DEFAULT 'RWF' COMMENT 'Currency code, three letters',
    current_balance    DECIMAL(15,2) NOT NULL DEFAULT 0.00 COMMENT 'Last balance seen in an SMS (0.00 for other people means unknown)',
    balance_updated_at DATETIME      NULL COMMENT 'When that balance was seen',
    created_at         DATETIME      NOT NULL DEFAULT CURRENT_TIMESTAMP COMMENT 'When this row was added',
    PRIMARY KEY (wallet_id),
    UNIQUE KEY uq_wallets_user_type (user_id, wallet_type),                -- a user has at most one wallet of each type
    CONSTRAINT fk_wallets_user FOREIGN KEY (user_id) REFERENCES Users (user_id)
        ON DELETE RESTRICT ON UPDATE CASCADE,                              -- you cannot delete a user who still has wallets
    CONSTRAINT chk_wallets_balance CHECK (current_balance >= 0),           -- a balance cannot be negative
    CONSTRAINT chk_wallets_currency CHECK (currency REGEXP '^[A-Z]{3}$')   -- exactly three capital letters
) COMMENT='Accounts that hold money';

-- ---------------------------------------------------------------------
--  STEP 6 of 11: Fee_Tiers
--  Stores: the fee price list. Example: sending 1,001 to 10,000 RWF costs 100.
--  Points at: Transaction_Categories (STEP 3).
-- ---------------------------------------------------------------------
CREATE TABLE Fee_Tiers (
    fee_tier_id    INT UNSIGNED  NOT NULL AUTO_INCREMENT COMMENT 'ID number of the fee band',
    category_id    INT UNSIGNED  NOT NULL COMMENT 'Link to Transaction_Categories: which kind this fee is for',
    min_amount     DECIMAL(15,2) NOT NULL COMMENT 'Smallest amount in this band',
    max_amount     DECIMAL(15,2) NOT NULL COMMENT 'Largest amount in this band',
    fee_amount     DECIMAL(15,2) NOT NULL DEFAULT 0.00 COMMENT 'The fee charged in this band',
    effective_from DATE          NOT NULL COMMENT 'First day this fee applies',
    effective_to   DATE          NULL COMMENT 'Last day this fee applies (empty = still applies)',
    PRIMARY KEY (fee_tier_id),
    UNIQUE KEY uq_fee_tiers_band (category_id, min_amount, effective_from),
    KEY idx_fee_tiers_lookup (category_id, min_amount, max_amount),        -- faster "which band is this amount in?"
    CONSTRAINT fk_fee_tiers_category FOREIGN KEY (category_id) REFERENCES Transaction_Categories (category_id)
        ON DELETE RESTRICT ON UPDATE CASCADE,
    CONSTRAINT chk_fee_tiers_range CHECK (min_amount >= 0 AND min_amount <= max_amount),   -- smallest cannot be above largest
    CONSTRAINT chk_fee_tiers_fee CHECK (fee_amount >= 0),                                   -- a fee cannot be negative
    CONSTRAINT chk_fee_tiers_dates CHECK (effective_to IS NULL OR effective_to >= effective_from) -- end date not before start date
) COMMENT='Fee price list (fixed fee per amount range)';

-- ---------------------------------------------------------------------
--  STEP 7 of 11: Transactions   (the main table)
--  Stores: one row for every money movement.
--  Points at: Messages (STEP 1), Transaction_Categories (STEP 3), Fee_Tiers (STEP 6).
-- ---------------------------------------------------------------------
CREATE TABLE Transactions (
    transaction_id       INT UNSIGNED  NOT NULL AUTO_INCREMENT COMMENT 'ID number of the transaction',
    message_id           INT UNSIGNED  NOT NULL COMMENT 'Link to Messages: the SMS this came from',
    category_id          INT UNSIGNED  NOT NULL COMMENT 'Link to Transaction_Categories: what kind of transaction',
    fee_tier_id          INT UNSIGNED  NULL COMMENT 'Link to Fee_Tiers: the matching fee band (empty if none matches)',
    external_tx_id       VARCHAR(50)   NULL COMMENT 'The transaction number printed in the SMS (TxId)',
    amount               DECIMAL(15,2) NOT NULL COMMENT 'How much money moved',
    fee                  DECIMAL(15,2) NOT NULL DEFAULT 0.00 COMMENT 'The fee printed in the SMS',
    currency             CHAR(3)       NOT NULL DEFAULT 'RWF' COMMENT 'Currency code, three letters',
    transaction_datetime DATETIME      NOT NULL COMMENT 'Date and time of the transaction, as written in the SMS',
    status               ENUM('COMPLETED','FAILED','PENDING') NOT NULL DEFAULT 'COMPLETED' COMMENT 'Did it work?',
    PRIMARY KEY (transaction_id),
    UNIQUE KEY uq_transactions_message (message_id),                       -- one SMS makes at most one transaction
    UNIQUE KEY uq_transactions_external (external_tx_id),                  -- the same TxId cannot appear twice
    KEY idx_transactions_datetime (transaction_datetime),                  -- faster searching by date
    KEY idx_transactions_category_date (category_id, transaction_datetime),-- faster "all transfers in May"
    KEY idx_transactions_status (status),
    KEY idx_transactions_fee_tier (fee_tier_id),
    CONSTRAINT fk_transactions_message FOREIGN KEY (message_id) REFERENCES Messages (message_id)
        ON DELETE RESTRICT ON UPDATE CASCADE,                              -- you cannot delete an SMS that has a transaction
    CONSTRAINT fk_transactions_category FOREIGN KEY (category_id) REFERENCES Transaction_Categories (category_id)
        ON DELETE RESTRICT ON UPDATE CASCADE,                              -- you cannot delete a category that is in use
    CONSTRAINT fk_transactions_fee_tier FOREIGN KEY (fee_tier_id) REFERENCES Fee_Tiers (fee_tier_id)
        ON DELETE SET NULL ON UPDATE CASCADE,                              -- deleting a fee band keeps the transaction
    CONSTRAINT chk_transactions_amount CHECK (amount > 0),                 -- the amount must be more than zero
    CONSTRAINT chk_transactions_fee CHECK (fee >= 0),                      -- the fee cannot be negative
    CONSTRAINT chk_transactions_currency CHECK (currency REGEXP '^[A-Z]{3}$')
) COMMENT='One row per money movement';

-- ---------------------------------------------------------------------
--  STEP 8 of 11: Transaction_Senders
--  Stores: who sent the money. Exactly one sender per transaction.
--  Points at: Transactions (STEP 7), Users (STEP 2), Wallets (STEP 5).
-- ---------------------------------------------------------------------
CREATE TABLE Transaction_Senders (
    transaction_sender_id INT UNSIGNED  NOT NULL AUTO_INCREMENT COMMENT 'ID number of this row',
    transaction_id        INT UNSIGNED  NOT NULL COMMENT 'Link to Transactions',
    user_id               INT UNSIGNED  NOT NULL COMMENT 'Link to Users: who sent the money',
    wallet_id             INT UNSIGNED  NULL COMMENT 'Link to Wallets: which wallet it left from (empty if unknown)',
    balance_after         DECIMAL(15,2) NULL COMMENT 'Sender balance after sending (only known for the account owner)',
    PRIMARY KEY (transaction_sender_id),
    UNIQUE KEY uq_senders_transaction (transaction_id),                    -- only one sender per transaction
    KEY idx_senders_user (user_id),
    KEY idx_senders_wallet (wallet_id),
    CONSTRAINT fk_senders_transaction FOREIGN KEY (transaction_id) REFERENCES Transactions (transaction_id)
        ON DELETE CASCADE ON UPDATE CASCADE,                               -- deleting a transaction deletes this row too
    CONSTRAINT fk_senders_user FOREIGN KEY (user_id) REFERENCES Users (user_id)
        ON DELETE RESTRICT ON UPDATE CASCADE,
    CONSTRAINT fk_senders_wallet FOREIGN KEY (wallet_id) REFERENCES Wallets (wallet_id)
        ON DELETE RESTRICT ON UPDATE CASCADE,
    CONSTRAINT chk_senders_balance CHECK (balance_after IS NULL OR balance_after >= 0)
) COMMENT='The sending side of each transaction';

-- ---------------------------------------------------------------------
--  STEP 9 of 11: Transaction_Receivers
--  Stores: who received the money. One or more receivers per transaction.
--  Points at: Transactions (STEP 7), Users (STEP 2), Wallets (STEP 5).
-- ---------------------------------------------------------------------
CREATE TABLE Transaction_Receivers (
    transaction_receiver_id INT UNSIGNED  NOT NULL AUTO_INCREMENT COMMENT 'ID number of this row',
    transaction_id          INT UNSIGNED  NOT NULL COMMENT 'Link to Transactions',
    user_id                 INT UNSIGNED  NOT NULL COMMENT 'Link to Users: who received the money',
    wallet_id               INT UNSIGNED  NULL COMMENT 'Link to Wallets: which wallet it arrived in (empty if unknown)',
    balance_after           DECIMAL(15,2) NULL COMMENT 'Receiver balance after receiving (only known for the account owner)',
    PRIMARY KEY (transaction_receiver_id),
    UNIQUE KEY uq_receivers_pair (transaction_id, user_id),                -- the same person cannot receive the same transaction twice
    KEY idx_receivers_user (user_id),
    KEY idx_receivers_wallet (wallet_id),
    CONSTRAINT fk_receivers_transaction FOREIGN KEY (transaction_id) REFERENCES Transactions (transaction_id)
        ON DELETE CASCADE ON UPDATE CASCADE,
    CONSTRAINT fk_receivers_user FOREIGN KEY (user_id) REFERENCES Users (user_id)
        ON DELETE RESTRICT ON UPDATE CASCADE,
    CONSTRAINT fk_receivers_wallet FOREIGN KEY (wallet_id) REFERENCES Wallets (wallet_id)
        ON DELETE RESTRICT ON UPDATE CASCADE,
    CONSTRAINT chk_receivers_balance CHECK (balance_after IS NULL OR balance_after >= 0)
) COMMENT='The receiving side of each transaction (a linking table)';

-- ---------------------------------------------------------------------
--  STEP 10 of 11: Transaction_Tags
--  Stores: which tags are on which transaction.
--  Points at: Transactions (STEP 7) and Tags (STEP 4).
--  This is the "linking table" (junction table). A transaction can have many tags, and a tag
--  can be on many transactions. One cell cannot hold a list, so this table stores one row
--  for every pair: (transaction 7, tag "electricity").
-- ---------------------------------------------------------------------
CREATE TABLE Transaction_Tags (
    transaction_id INT UNSIGNED NOT NULL COMMENT 'Link to Transactions',
    tag_id         INT UNSIGNED NOT NULL COMMENT 'Link to Tags',
    assigned_at    DATETIME     NOT NULL DEFAULT CURRENT_TIMESTAMP COMMENT 'When the tag was added',
    PRIMARY KEY (transaction_id, tag_id),                                  -- the pair is the ID, so no tag is added twice
    KEY idx_transaction_tags_tag (tag_id),
    CONSTRAINT fk_tt_transaction FOREIGN KEY (transaction_id) REFERENCES Transactions (transaction_id)
        ON DELETE CASCADE ON UPDATE CASCADE,
    CONSTRAINT fk_tt_tag FOREIGN KEY (tag_id) REFERENCES Tags (tag_id)
        ON DELETE CASCADE ON UPDATE CASCADE
) COMMENT='Linking table: which tags are on which transactions';

-- ---------------------------------------------------------------------
--  STEP 11 of 11: System_Logs
--  Stores: a diary of what happened while the XML was processed.
--  Points at: Messages (STEP 1) and Transactions (STEP 7).
-- ---------------------------------------------------------------------
CREATE TABLE System_Logs (
    log_id         BIGINT UNSIGNED NOT NULL AUTO_INCREMENT COMMENT 'ID number of the log entry (BIGINT because logs grow fastest)',
    message_id     INT UNSIGNED    NULL COMMENT 'Link to Messages (empty for whole-file events)',
    transaction_id INT UNSIGNED    NULL COMMENT 'Link to Transactions (empty if no transaction was made)',
    source_file    VARCHAR(255)    NULL COMMENT 'XML file name, for whole-file events',
    log_level      ENUM('INFO','WARNING','ERROR') NOT NULL DEFAULT 'INFO' COMMENT 'How serious: INFO is normal, ERROR is a problem',
    event_type     VARCHAR(50)     NOT NULL COMMENT 'Short code for what happened, for example PARSE_OK',
    log_message    TEXT            NULL COMMENT 'Details in words',
    processed_at   DATETIME        NOT NULL DEFAULT CURRENT_TIMESTAMP COMMENT 'When it happened',
    PRIMARY KEY (log_id),
    KEY idx_logs_message (message_id),
    KEY idx_logs_transaction (transaction_id),
    KEY idx_logs_level_time (log_level, processed_at),                     -- faster "show me all errors this week"
    KEY idx_logs_event (event_type),
    CONSTRAINT fk_logs_message FOREIGN KEY (message_id) REFERENCES Messages (message_id)
        ON DELETE SET NULL ON UPDATE CASCADE,                              -- deleting the SMS keeps the log, link becomes empty
    CONSTRAINT fk_logs_transaction FOREIGN KEY (transaction_id) REFERENCES Transactions (transaction_id)
        ON DELETE SET NULL ON UPDATE CASCADE
    -- Note: no CHECK on message_id / transaction_id here, because MySQL does not allow a CHECK
    -- on a column whose foreign key uses SET NULL.
) COMMENT='Diary of what happened while processing';


-- =====================================================================
--  PART B. ONE READY-MADE VIEW
--  A view is a saved question. This one joins six tables so that each transaction shows up as
--  one flat row with its category, sender and receiver already filled in.
--  Use it like a table:  SELECT * FROM vw_transaction_details;
-- =====================================================================
CREATE VIEW vw_transaction_details AS
SELECT  t.transaction_id,
        t.external_tx_id,
        t.transaction_datetime,
        c.category_name,
        t.amount,
        t.fee,
        t.currency,
        t.status,
        su.full_name  AS sender_name,
        ru.full_name  AS receiver_name,
        s.balance_after AS sender_balance_after,
        r.balance_after AS receiver_balance_after,
        t.message_id
FROM Transactions t
JOIN Transaction_Categories c ON c.category_id = t.category_id
JOIN Transaction_Senders    s ON s.transaction_id = t.transaction_id
JOIN Users                 su ON su.user_id = s.user_id
JOIN Transaction_Receivers  r ON r.transaction_id = t.transaction_id
JOIN Users                 ru ON ru.user_id = r.user_id;

-- =====================================================================
--  PART C. SAMPLE DATA
--  INSERT INTO <table> (<columns>) VALUES (<one row>), (<next row>)...;  adds rows to a table.
--  The data is added in the same parent-first order as the tables were created.
--  The messages, users, amounts, fees and balances are REAL messages from modified_sms_v2.xml,
--  picked so that every kind of SMS and every fee band appears at least once.
--  The categories, fee bands and tags come from our ERD v2 document.
--  NOTE: the English names in the original XML were replaced with invented Rwandan names, both in the
--  Users table and inside the SMS text. Every other detail is unchanged. Any match with a real person is a coincidence.
-- =====================================================================

-- DATA 1 of 11: Messages. 21 real SMS. 19 are money transactions; 2 are not (a one-time password and a reversal notice we could not read).
INSERT INTO Messages (message_id, source_file, xml_epoch_ms, sender_address, raw_body, sms_datetime, processing_status) VALUES
(1, 'modified_sms_v2.xml', 1715351458724, 'M-Money', 'You have received 2000 RWF from Diane Uwimana (*********013) on your mobile money account at 2024-05-10 16:30:51. Message from sender: . Your new balance:2000 RWF. Financial Transaction Id: 76662021700.', '2024-05-10 16:30:58', 'PARSED'),
(2, 'modified_sms_v2.xml', 1715351506754, 'M-Money', 'TxId: 73214484437. Your payment of 1,000 RWF to Diane Uwimana 12845 has been completed at 2024-05-10 16:31:39. Your new balance: 1,000 RWF. Fee was 0 RWF.Kanda*182*16# wiyandikishe muri poromosiyo ya BivaMoMotima, ugire amahirwe yo gutsindira ibihembo bishimishije.', '2024-05-10 16:31:46', 'PARSED'),
(3, 'modified_sms_v2.xml', 1715369560245, 'M-Money', 'TxId: 51732411227. Your payment of 600 RWF to Patrick Niyonsenga 95464 has been completed at 2024-05-10 21:32:32. Your new balance: 400 RWF. Fee was 0 RWF.Kanda*182*16# wiyandikishe muri poromosiyo ya BivaMoMotima, ugire amahirwe yo gutsindira ibihembo bishimishije.', '2024-05-10 21:32:40', 'PARSED'),
(4, 'modified_sms_v2.xml', 1715445936412, 'M-Money', '*113*R*A bank deposit of 40000 RWF has been added to your mobile money account at 2024-05-11 18:43:49. Your NEW BALANCE :40400 RWF. Cash Deposit::CASH::::0::250795963036.Thank you for using MTN MobileMoney.*EN#', '2024-05-11 18:45:36', 'PARSED'),
(5, 'modified_sms_v2.xml', 1715452495316, 'M-Money', '*165*S*10000 RWF transferred to Patrick Niyonsenga (250791666666) from 36521838 at 2024-05-11 20:34:47 . Fee was: 100 RWF. New balance: 28300 RWF. Kugura ama inite cg interineti kuri MoMo, Kanda *182*2*1# .*EN#', '2024-05-11 20:34:55', 'PARSED'),
(6, 'modified_sms_v2.xml', 1715478460264, 'M-Money', '*165*S*1000 RWF transferred to Patrick Niyonsenga (250790777777) from 36521838 at 2024-05-12 03:47:33 . Fee was: 20 RWF. New balance: 27280 RWF. Kugura ama inite cg interineti kuri MoMo, Kanda *182*2*1# .*EN#', '2024-05-12 03:47:40', 'PARSED'),
(7, 'modified_sms_v2.xml', 1715506895734, 'M-Money', '*162*TxId:13913173274*S*Your payment of 2000 RWF to Airtime with token  has been completed at 2024-05-12 11:41:28. Fee was 0 RWF. Your new balance: 25280 RWF . Message: - -. *EN#', '2024-05-12 11:41:35', 'PARSED'),
(8, 'modified_sms_v2.xml', 1715513672603, 'M-Money', 'TxId: 82113964658. Your payment of 3,500 RWF to Emmanuel Kamanzi 43810 has been completed at 2024-05-12 13:34:25. Your new balance: 10,880 RWF. Fee was 0 RWF.Kanda*182*16# wiyandikishe muri poromosiyo ya BivaMoMotima, ugire amahirwe yo gutsindira ibihembo bishimishije.', '2024-05-12 13:34:32', 'PARSED'),
(9, 'modified_sms_v2.xml', 1715670636886, 'M-Money', '*113*R*A bank deposit of 5000 RWF has been added to your mobile money account at 2024-05-14 09:10:29. Your NEW BALANCE :5980 RWF. Cash Deposit::CASH::::0::250795963036.Thank you for using MTN MobileMoney.*EN#', '2024-05-14 09:10:36', 'PARSED'),
(10, 'modified_sms_v2.xml', 1715713115618, 'M-Money', 'You have received 25000 RWF from Patrick Niyonsenga (*********013) on your mobile money account at 2024-05-14 20:57:36. Message from sender: . Your new balance:29060 RWF. Financial Transaction Id: 43668074924.', '2024-05-14 20:58:35', 'PARSED'),
(11, 'modified_sms_v2.xml', 1715713269609, 'M-Money', '*164*S*Y''ello,A transaction of 25000 RWF by DIRECT PAYMENT LTD  on your MOMO account was successfully completed at 2024-05-14 21:01:00. Message from debit receiver: . Your new balance:4060 RWF. Fee was 0 RWF. Financial Transaction Id: 13947831685. External Transaction Id: 47842929.*EN#', '2024-05-14 21:01:09', 'PARSED'),
(12, 'modified_sms_v2.xml', 1716076156818, 'M-Money', 'You have received 1400 RWF from Josiane Mutesi (*********704) on your mobile money account at 2024-05-19 01:49:09. Message from sender: . Your new balance:4590 RWF. Financial Transaction Id: 45738348638.', '2024-05-19 01:49:16', 'PARSED'),
(13, 'modified_sms_v2.xml', 1716682234219, 'M-Money', 'You Claudine Mukamana (*********036) have via agent: Agent Solange (250790777777), withdrawn 20000 RWF from your mobile money account: 36521838 at 2024-05-26 02:10:27 and you can now collect your money in cash. Your new balance: 6400 RWF. Fee paid: 350 RWF. Message from agent: 1. Financial Transaction Id: 14098463509.', '2024-05-26 02:10:34', 'PARSED'),
(14, 'modified_sms_v2.xml', 1716722251279, 'M-Money', '<#> Dear Customer, your MTN MoMo application one-time password is :2476.MTN MoMo does not recommend that you share or expose your one-time password with anyone. Be Vigilant. RdbS6eMOXvx N/RywfrtIZL>.', '2024-05-26 13:17:31', 'IGNORED'),
(15, 'modified_sms_v2.xml', 1716723067339, 'M-Money', '*162*TxId:14103506143*S*Your payment of 4000 RWF to MTN Cash Power with token 72962-79980-44699-06073 has been completed at 2024-05-26 13:31:00. Fee was 0 RWF. Your new balance: 800 RWF . Message: - -. *EN#', '2024-05-26 13:31:07', 'PARSED'),
(16, 'modified_sms_v2.xml', 1716727881103, 'M-Money', '*165*S*25000 RWF transferred to Patrick Niyonsenga (250789888888) from 36521838 at 2024-05-26 14:51:13 . Fee was: 250 RWF. New balance: 550 RWF. Kugura ama inite cg interineti kuri MoMo, Kanda *182*2*1# .*EN#', '2024-05-26 14:51:21', 'PARSED'),
(17, 'modified_sms_v2.xml', 1717603661059, 'M-Money', '*165*S*200000 RWF transferred to Diane Uwimana (250791666666) from 36521838 at 2024-06-05 18:07:34 . Fee was: 1500 RWF. New balance: 4330 RWF. Kugura ama inite cg interineti kuri MoMo, Kanda *182*2*1# .*EN#', '2024-06-05 18:07:41', 'PARSED'),
(18, 'modified_sms_v2.xml', 1718079981570, 'M-Money', '*162*TxId:14324965479*S*Your payment of 2000 RWF to Bundles and Packs with token  has been completed at 2024-06-11 06:26:11. Fee was 0 RWF. Your new balance: 350 RWF . Message: - -. *EN#', '2024-06-11 06:26:21', 'PARSED'),
(19, 'modified_sms_v2.xml', 1721503452398, 'M-Money', 'A reversal has been initiated for your transaction to Mediatrice UWAYISENGA (250788658286) with 3000 RWF.', '2024-07-20 21:24:12', 'FAILED'),
(20, 'modified_sms_v2.xml', 1726926549905, 'M-Money', '*143*R*Y''ello, the transaction with amount 14200 RWF for ESICIA LTD with message: 1734874172692585358074144 failed at 2024-09-21 15:49:01 .Please Contact MobileMoney HelpLine for Assistance.Thank you for using MTN MobileMoney.*EN#', '2024-09-21 15:49:09', 'PARSED'),
(21, 'modified_sms_v2.xml', 1732361032157, 'M-Money', 'You Claudine Mukamana (*********036) have via agent: Agent Solange (250788999999), withdrawn 50000 RWF from your mobile money account: 36521838 at 2024-11-23 13:23:44 and you can now collect your money in cash. Your new balance: 2401 RWF. Fee paid: 1100 RWF. Message from agent: 1. Financial Transaction Id: 17006777609.', '2024-11-23 13:23:52', 'PARSED');

-- DATA 2 of 11: Users. The account owner is first. "Bank Deposit" is a stand-in sender, because a deposit SMS does not say who paid.
INSERT INTO Users (user_id, full_name, phone_number, account_code, user_type) VALUES
(1, 'Claudine Mukamana', '*********036', '36521838', 'ACCOUNT_OWNER'),
(2, 'Diane Uwimana', '*********013', '12845', 'INDIVIDUAL'),
(3, 'Patrick Niyonsenga', '250791666666', '95464', 'INDIVIDUAL'),
(4, 'Bank Deposit', NULL, 'CASH-DEPOSIT', 'MERCHANT'),
(5, 'Airtime', NULL, NULL, 'MERCHANT'),
(6, 'Emmanuel Kamanzi', NULL, '43810', 'INDIVIDUAL'),
(7, 'DIRECT PAYMENT LTD', NULL, NULL, 'MERCHANT'),
(8, 'Josiane Mutesi', '*********704', NULL, 'INDIVIDUAL'),
(9, 'Agent Solange', '250790777777', NULL, 'AGENT'),
(10, 'MTN Cash Power', NULL, NULL, 'MERCHANT'),
(11, 'Bundles and Packs', NULL, NULL, 'MERCHANT'),
(12, 'ESICIA LTD', NULL, NULL, 'MERCHANT');

-- DATA 3 of 11: Transaction_Categories (the 8 kinds from our ERD document)
INSERT INTO Transaction_Categories (category_id, category_name, ussd_prefix, description) VALUES
(1, 'Transfer', '*165*', 'Money sent to another person with the transfer menu'),
(2, 'Cash Out', NULL, 'Cash withdrawn from an agent'),
(3, 'Cash In', '*113*', 'Cash or bank deposit added to the account'),
(4, 'Airtime Purchase', '*162*', 'Airtime and data bundles bought with MoMo'),
(5, 'Merchant Payment', '*164*', 'Payment to a shop, company or a person with a payment code'),
(6, 'Bill Payment', '*162*', 'Electricity (Cash Power), water and other bills'),
(7, 'Internal Transfer', NULL, 'Move between two wallets of the same user'),
(8, 'Other', NULL, 'Anything the parser cannot place yet');

-- DATA 4 of 11: Tags (sample labels; the team should agree a final short list)
INSERT INTO Tags (tag_id, tag_name) VALUES
(1, 'electricity'),
(2, 'bills'),
(3, 'airtime'),
(4, 'data_bundle'),
(5, 'family'),
(6, 'cash_withdrawal');

-- DATA 5 of 11: Wallets. The owner balance is the last balance seen in the sample. 0.00 for other people means unknown.
INSERT INTO Wallets (wallet_id, user_id, wallet_type, currency, current_balance, balance_updated_at) VALUES
(1, 1, 'MAIN', 'RWF', 2401.00, '2024-11-23 13:23:44'),
(2, 1, 'SAVINGS', 'RWF', 0.00, NULL),
(3, 2, 'MAIN', 'RWF', 0.00, NULL),
(4, 3, 'MAIN', 'RWF', 0.00, NULL),
(5, 7, 'MERCHANT', 'RWF', 0.00, NULL);

-- DATA 6 of 11: Fee_Tiers. Transfer and Cash Out bands come from our ERD document and match the real SMS.
-- Tier 16 covers Cash Out withdrawals above 20,000 RWF (e.g. 50,000 RWF withdrawal with 1,100 RWF fee).
-- The start date 2024-01-01 is our assumption: the XML does not say when these fees began.
INSERT INTO Fee_Tiers (fee_tier_id, category_id, min_amount, max_amount, fee_amount, effective_from, effective_to) VALUES
(1, 1, 1.00, 1000.00, 20.00, '2024-01-01', NULL),
(2, 1, 1001.00, 10000.00, 100.00, '2024-01-01', NULL),
(3, 1, 10001.00, 150000.00, 250.00, '2024-01-01', NULL),
(4, 1, 150001.00, 2000000.00, 1500.00, '2024-01-01', NULL),
(5, 2, 1.00, 300.00, 50.00, '2024-01-01', NULL),
(6, 2, 301.00, 1000.00, 100.00, '2024-01-01', NULL),
(7, 2, 1001.00, 3000.00, 200.00, '2024-01-01', NULL),
(8, 2, 3001.00, 5000.00, 250.00, '2024-01-01', NULL),
(9, 2, 5001.00, 10000.00, 275.00, '2024-01-01', NULL),
(10, 2, 10001.00, 20000.00, 350.00, '2024-01-01', NULL),
(11, 3, 1.00, 10000000.00, 0.00, '2024-01-01', NULL),
(12, 4, 1.00, 10000000.00, 0.00, '2024-01-01', NULL),
(13, 5, 1.00, 10000000.00, 0.00, '2024-01-01', NULL),
(14, 6, 1.00, 10000000.00, 0.00, '2024-01-01', NULL),
(15, 7, 1.00, 10000000.00, 0.00, '2024-01-01', NULL),
(16, 2, 20001.00, 1000000.00, 1100.00, '2024-01-01', NULL);

-- DATA 7 of 11: Transactions. fee_tier_id is empty (NULL) when no fee band matches, for example money received.
INSERT INTO Transactions (transaction_id, message_id, category_id, fee_tier_id, external_tx_id, amount, fee, currency, transaction_datetime, status) VALUES
(1, 1, 1, NULL, '76662021700', 2000.00, 0.00, 'RWF', '2024-05-10 16:30:51', 'COMPLETED'),
(2, 2, 5, 13, '73214484437', 1000.00, 0.00, 'RWF', '2024-05-10 16:31:39', 'COMPLETED'),
(3, 3, 5, 13, '51732411227', 600.00, 0.00, 'RWF', '2024-05-10 21:32:32', 'COMPLETED'),
(4, 4, 3, 11, NULL, 40000.00, 0.00, 'RWF', '2024-05-11 18:43:49', 'COMPLETED'),
(5, 5, 1, 2, NULL, 10000.00, 100.00, 'RWF', '2024-05-11 20:34:47', 'COMPLETED'),
(6, 6, 1, 1, NULL, 1000.00, 20.00, 'RWF', '2024-05-12 03:47:33', 'COMPLETED'),
(7, 7, 4, 12, '13913173274', 2000.00, 0.00, 'RWF', '2024-05-12 11:41:28', 'COMPLETED'),
(8, 8, 5, 13, '82113964658', 3500.00, 0.00, 'RWF', '2024-05-12 13:34:25', 'COMPLETED'),
(9, 9, 3, 11, NULL, 5000.00, 0.00, 'RWF', '2024-05-14 09:10:29', 'COMPLETED'),
(10, 10, 1, NULL, '43668074924', 25000.00, 0.00, 'RWF', '2024-05-14 20:57:36', 'COMPLETED'),
(11, 11, 5, 13, '13947831685', 25000.00, 0.00, 'RWF', '2024-05-14 21:01:00', 'COMPLETED'),
(12, 12, 1, NULL, '45738348638', 1400.00, 0.00, 'RWF', '2024-05-19 01:49:09', 'COMPLETED'),
(13, 13, 2, 10, '14098463509', 20000.00, 350.00, 'RWF', '2024-05-26 02:10:27', 'COMPLETED'),
(14, 15, 6, 14, '14103506143', 4000.00, 0.00, 'RWF', '2024-05-26 13:31:00', 'COMPLETED'),
(15, 16, 1, 3, NULL, 25000.00, 250.00, 'RWF', '2024-05-26 14:51:13', 'COMPLETED'),
(16, 17, 1, 4, NULL, 200000.00, 1500.00, 'RWF', '2024-06-05 18:07:34', 'COMPLETED'),
(17, 18, 4, 12, '14324965479', 2000.00, 0.00, 'RWF', '2024-06-11 06:26:11', 'COMPLETED'),
(18, 20, 5, NULL, NULL, 14200.00, 0.00, 'RWF', '2024-09-21 15:49:01', 'FAILED'),
(19, 21, 2, 16, '17006777609', 50000.00, 1100.00, 'RWF', '2024-11-23 13:23:44', 'COMPLETED');

-- DATA 8 of 11: Transaction_Senders. balance_after is only known when the account owner is the sender.
INSERT INTO Transaction_Senders (transaction_id, user_id, wallet_id, balance_after) VALUES
(1, 2, 3, NULL),
(2, 1, 1, '1000.00'),
(3, 1, 1, '400.00'),
(4, 4, NULL, NULL),
(5, 1, 1, '28300.00'),
(6, 1, 1, '27280.00'),
(7, 1, 1, '25280.00'),
(8, 1, 1, '10880.00'),
(9, 4, NULL, NULL),
(10, 3, 4, NULL),
(11, 1, 1, '4060.00'),
(12, 8, NULL, NULL),
(13, 1, 1, '6400.00'),
(14, 1, 1, '800.00'),
(15, 1, 1, '550.00'),
(16, 1, 1, '4330.00'),
(17, 1, 1, '350.00'),
(18, 1, 1, NULL),
(19, 1, 1, '2401.00');

-- DATA 9 of 11: Transaction_Receivers. balance_after is only known when the account owner is the receiver.
INSERT INTO Transaction_Receivers (transaction_id, user_id, wallet_id, balance_after) VALUES
(1, 1, 1, '2000.00'),
(2, 2, 3, NULL),
(3, 3, 4, NULL),
(4, 1, 1, '40400.00'),
(5, 3, 4, NULL),
(6, 3, 4, NULL),
(7, 5, NULL, NULL),
(8, 6, NULL, NULL),
(9, 1, 1, '5980.00'),
(10, 1, 1, '29060.00'),
(11, 7, 5, NULL),
(12, 1, 1, '4590.00'),
(13, 9, NULL, NULL),
(14, 10, NULL, NULL),
(15, 3, 4, NULL),
(16, 2, 3, NULL),
(17, 11, NULL, NULL),
(18, 12, NULL, NULL),
(19, 9, NULL, NULL);

-- DATA 10 of 11: Transaction_Tags. Each row links one transaction to one tag.
INSERT INTO Transaction_Tags (transaction_id, tag_id) VALUES
(7, 3),
(13, 6),
(14, 1),
(14, 2),
(17, 4),
(19, 6),
(1, 5);

-- DATA 11 of 11: System_Logs. One entry for the file, then one per message.
INSERT INTO System_Logs (message_id, transaction_id, source_file, log_level, event_type, log_message) VALUES
(NULL, NULL, 'modified_sms_v2.xml', 'INFO', 'XML_LOADED', 'Loaded 21 sample messages from modified_sms_v2.xml'),
(1, 1, NULL, 'INFO', 'PARSE_OK', 'Parsed as Transfer'),
(2, 2, NULL, 'INFO', 'PARSE_OK', 'Parsed as Merchant Payment'),
(3, 3, NULL, 'INFO', 'PARSE_OK', 'Parsed as Merchant Payment'),
(4, 4, NULL, 'INFO', 'PARSE_OK', 'Parsed as Cash In'),
(5, 5, NULL, 'INFO', 'PARSE_OK', 'Parsed as Transfer'),
(6, 6, NULL, 'INFO', 'PARSE_OK', 'Parsed as Transfer'),
(7, 7, NULL, 'INFO', 'PARSE_OK', 'Parsed as Airtime Purchase'),
(8, 8, NULL, 'INFO', 'PARSE_OK', 'Parsed as Merchant Payment'),
(9, 9, NULL, 'INFO', 'PARSE_OK', 'Parsed as Cash In'),
(10, 10, NULL, 'INFO', 'PARSE_OK', 'Parsed as Transfer'),
(11, 11, NULL, 'INFO', 'PARSE_OK', 'Parsed as Merchant Payment'),
(12, 12, NULL, 'INFO', 'PARSE_OK', 'Parsed as Transfer'),
(13, 13, NULL, 'INFO', 'PARSE_OK', 'Parsed as Cash Out'),
(14, NULL, NULL, 'INFO', 'IGNORED_NON_TRANSACTION', 'One-time password message, not stored as a transaction'),
(15, 14, NULL, 'INFO', 'PARSE_OK', 'Parsed as Bill Payment'),
(16, 15, NULL, 'INFO', 'PARSE_OK', 'Parsed as Transfer'),
(17, 16, NULL, 'INFO', 'PARSE_OK', 'Parsed as Transfer'),
(18, 17, NULL, 'INFO', 'PARSE_OK', 'Parsed as Airtime Purchase'),
(19, NULL, NULL, 'ERROR', 'AMOUNT_MISSING', 'Reversal notice has no date in the usual format, left unparsed'),
(20, 18, NULL, 'WARNING', 'TRANSACTION_FAILED_SMS', 'The SMS reports that the transaction failed'),
(21, 19, NULL, 'INFO', 'PARSE_OK', 'Parsed as Cash Out');

-- =====================================================================
--  PART D. CHECK IT WORKED: how many rows are in each table
--  Expected: Messages 21, Users 12, Wallets 5, Transaction_Categories 8, Fee_Tiers 16, Tags 6,
--            Transactions 19, Transaction_Senders 19, Transaction_Receivers 19, Transaction_Tags 7, System_Logs 22
-- =====================================================================
SELECT "Messages" AS table_name, COUNT(*) AS row_count FROM Messages
UNION ALL SELECT "Users", COUNT(*) FROM Users
UNION ALL SELECT "Wallets", COUNT(*) FROM Wallets
UNION ALL SELECT "Transaction_Categories", COUNT(*) FROM Transaction_Categories
UNION ALL SELECT "Fee_Tiers", COUNT(*) FROM Fee_Tiers
UNION ALL SELECT "Tags", COUNT(*) FROM Tags
UNION ALL SELECT "Transactions", COUNT(*) FROM Transactions
UNION ALL SELECT "Transaction_Senders", COUNT(*) FROM Transaction_Senders
UNION ALL SELECT "Transaction_Receivers", COUNT(*) FROM Transaction_Receivers
UNION ALL SELECT "Transaction_Tags", COUNT(*) FROM Transaction_Tags
UNION ALL SELECT "System_Logs", COUNT(*) FROM System_Logs
;
