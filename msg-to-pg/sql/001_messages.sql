-- Shared message storage for email, SMS, and other source types.
-- Run with the other table definitions via schema.sql, or apply in numeric order.
-- This is initial DDL, not a migration of any previously created tables.
CREATE TABLE messages (
    source TEXT NOT NULL CHECK (length(source) > 0),
    user_name TEXT NOT NULL CHECK (length(user_name) > 0),
    external_id TEXT NOT NULL CHECK (length(external_id) > 0),
    kind TEXT NOT NULL CHECK (length(kind) > 0),
    content_type TEXT,
    thread_id TEXT,
    message_id TEXT,
    body_text TEXT,
    metadata JSONB NOT NULL DEFAULT '{}'::jsonb
        CHECK (jsonb_typeof(metadata) = 'object'),
    raw_content BYTEA,
    raw_sha256 TEXT,
    first_seen_at TIMESTAMPTZ NOT NULL DEFAULT now(),
    last_seen_at TIMESTAMPTZ NOT NULL DEFAULT now(),
    downloaded_at TIMESTAMPTZ,
    PRIMARY KEY (source, user_name, external_id),
    CHECK (
        (raw_content IS NULL AND raw_sha256 IS NULL AND downloaded_at IS NULL)
        OR
        (raw_content IS NOT NULL AND raw_sha256 IS NOT NULL
         AND raw_sha256 ~ '^[0-9a-f]{64}$' AND downloaded_at IS NOT NULL)
    )
);

CREATE INDEX messages_message_id_idx ON messages (message_id)
    WHERE message_id IS NOT NULL;
CREATE INDEX messages_kind_idx ON messages (kind);
CREATE INDEX messages_thread_idx ON messages (source, user_name, thread_id)
    WHERE thread_id IS NOT NULL;

COMMENT ON COLUMN messages.source IS
    'Import source namespace, such as gmail or an SMS backup provider; not the message kind.';
COMMENT ON COLUMN messages.user_name IS
    'Stable account/owner identifier within the source; corresponds to importer $user.';
COMMENT ON COLUMN messages.external_id IS
    'Stable source-native ID within (source,user_name). Text, not necessarily numeric.';
COMMENT ON COLUMN messages.kind IS
    'Message kind, e.g. email, sms, mms. Not restricted to a fixed list.';
COMMENT ON COLUMN messages.message_id IS
    'Optional email Message-ID header value; NOT a unique key and not required for SMS.';
COMMENT ON COLUMN messages.body_text IS
    'Optional decoded text for reading/search. The email importer does not populate it yet.';
COMMENT ON COLUMN messages.raw_content IS
    'Original source bytes, not mbox-escaped. NULL denotes not yet archived.';
COMMENT ON COLUMN messages.content_type IS
    'Media type of raw_content, e.g. message/rfc822, application/json, or text/plain.';
COMMENT ON COLUMN messages.metadata IS
    'Source-specific attributes. Email importer stores imap_internaldate and imap_labels.';
