-- Keep this file alongside the three numbered table-definition files.
-- Run once against an existing database: psql -d mail_archive -f schema.sql
-- Fails and rolls back if any target table already exists; does not migrate it.
\set ON_ERROR_STOP on
BEGIN;
\ir 001_messages.sql
\ir 002_mailboxes.sql
\ir 003_mailbox_uids.sql
COMMIT;
