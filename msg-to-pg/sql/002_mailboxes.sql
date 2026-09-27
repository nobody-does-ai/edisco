-- IMAP-specific state, kept separate from the shared messages table.
-- SMS records require no mailboxes row.
CREATE TABLE mailboxes (
    source TEXT NOT NULL CHECK (length(source) > 0),
    user_name TEXT NOT NULL CHECK (length(user_name) > 0),
    mailbox TEXT NOT NULL CHECK (length(mailbox) > 0),
    uidvalidity BIGINT NOT NULL CHECK (uidvalidity BETWEEN 1 AND 4294967295),
    indexed_at TIMESTAMPTZ NOT NULL DEFAULT now(),
    PRIMARY KEY (source, user_name, mailbox),
    UNIQUE (source, user_name, mailbox, uidvalidity)
);
