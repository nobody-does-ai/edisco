-- Latest observed IMAP membership, not an archive of membership changes.
-- These mappings may be rebuilt without deleting messages.
CREATE TABLE mailbox_uids (
    source TEXT NOT NULL,
    user_name TEXT NOT NULL,
    mailbox TEXT NOT NULL,
    uidvalidity BIGINT NOT NULL,
    uid BIGINT NOT NULL CHECK (uid BETWEEN 1 AND 4294967295),
    external_id TEXT NOT NULL,
    PRIMARY KEY (source, user_name, mailbox, uidvalidity, uid),
    UNIQUE (source, user_name, mailbox, external_id),
    FOREIGN KEY (source, user_name, mailbox, uidvalidity)
        REFERENCES mailboxes (source, user_name, mailbox, uidvalidity),
    FOREIGN KEY (source, user_name, external_id)
        REFERENCES messages (source, user_name, external_id)
);
