# Design Rationale: momo\_sms

We started from the MoMo XML export. Reading through the messages, we pulled out the main things every SMS talks about: a transaction, the people on each side, the kind of transaction, and what happened when the message was processed. These became our core entities: Transactions, Users, Transaction\_Categories and System\_Logs.

The XML only gave us the general idea, though. Three of us, Angel, Thierry and Leslie, use MoMo in Rwanda every day, and we noticed that a lot of what we see in the app is not stored clearly in the SMS. So we built more than the XML shows, which is why the design has several smaller entities around the main ones.

Messages keeps every SMS exactly as it arrived, so we can always go back to the original text. Wallets exists because one person can have more than one account, such as a main and a savings wallet. Fee\_Tiers holds MoMo's fee bands, because all of us have sent money and then wondered where the extra 100 RWF went. Tags lets us label spending, such as electricity or family, on top of the category.

Senders and receivers have their own tables instead of being columns in Transactions. One transaction can have more than one receiver, and one person can receive many transactions, so Transaction\_Receivers resolves that many-to-many relationship. Transaction\_Tags does the same for transactions and tags.

We used DECIMAL for money, since nobody wants a rounding error on their balance, ENUM for fixed lists such as status, and CHECK constraints so impossible values, like a zero amount or a negative balance, are rejected. Sadly, the database will not let our balances go negative either. Foreign keys stop us deleting data that is still in use, and System\_Logs records any message we could not read instead of losing it.

The full ERD (version 2\) is in `docs/erd.png`, and the full design document is in `docs/`.