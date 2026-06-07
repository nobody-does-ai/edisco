# Agent Notes

## Repository Shape

This directory is a Perl-heavy workbench for mail, SMS, raw message, and
thread processing. The intended direction is to import directly into
Postgres while still leaving archive copies under `arc/`.
Most entry points are scripts under `bin/`; shared code lives mostly in
`../lib` from this directory.

The raw layer is not just staging. Keep enough provenance in raw tables to
identify the original source class (`sms`, `mms`, `eml`, `cal`, etc.) and to
support a timeline view of communications. Archive filenames under `arc/`
should also carry the source class immediately after the date when new naming
patterns are added. Raw records are retained for provenance because this is
intended as a discovery system, not only a normalized message store.
`Msg::RawStore` keeps raw text tables unique by md5 index and installs
`BEFORE INSERT` triggers that ignore any md5 collision by returning `NULL`.
Collision handling belongs in those database triggers, not in import-loop
branching. Repeated imports should therefore be harmless.

`PgDb` is shared by sibling app directories through the shared `../lib` tree,
so it must not hardcode this app's database name. This app's import entry
points opt in with `use PgDb dbname => 'msg_dev';` before loading
`Msg::RawStore`. Production updates are changed by hand. Do not use `PGDATA`
for database naming; in the Postgres ecosystem it points at the server data
directory, not the client database name.

Many scripts assume the working directory is this `msg-to-pg` directory and
that the sibling `../lib` tree is in `PERL5LIB` or discoverable through
`lib::dot`. If a script cannot find local modules such as `Nobody::Util`,
`MsgDir`, `Msg::Builder`, or `Msg::RawStore`, check the Perl library path
before changing the script.

Code style is mixed:

- Newer scripts use `use v5.36`.
- Older scripts use `common::sense`, `Nobody::Util`, and ad hoc local helper
  exports such as `path`, `find`, `uniq`, `serdate`, and `eex`.
- Prefer matching the surrounding script style for small edits. For new
  scripts, `use v5.36` is fine unless the script is clearly extending an
  older pattern.

## Safety Notes

Read a script before running it. Several scripts have hardcoded accounts,
paths, ports, or destinations.

Scripts that talk to external services or credentials:

- `bin/gmail-to-maildir`, `bin/gmail-to-postgres`, and
  `bin/gmail-imap-hack` read Gmail config from `pass`, connect to Gmail IMAP,
  and write local mail/raw stores.
- `bin/gmail-smtp` is a raw SMTP/AnyEvent experiment that connects to Gmail
  SMTP and can send a test message.
- `bin/smsbu-db` reads `pass sms-import`.

Scripts that mutate local data:

- `bin/raw-to-pg` writes through `Msg::RawStore` into the configured raw
  tables/database.
- `bin/smsbu-db` writes `sms/*.jsonl`, `sms/inc`, and raw XML-line store
  records.
- `bin/mail-clean` writes a cleaned maildir, currently hardcoded as
  `./mail/dir`.
- `bin/mail-copy` and `bin/mail-2box` write destination maildirs.
- `bin/maildir-munge` rewrites message content, renames files, and unlinks
  old names.
- `bin/mail-thread-pdf` writes a `.tex` file next to the requested PDF and
  runs a TeX engine.

Network/socket scripts:

- `bin/socks-logger` binds local port `1080` and proxies/logs SOCKS5 traffic.
- `bin/socks-tester` connects to `localhost:1080`.

Relatively safe inspection/display scripts:

- `bin/fd-curses` is display-only for inherited readable file descriptors.
- `bin/fd-test` is an interactive harness for `fd-curses`; it forks a writer
  child and reads `arc/raw.jsonl`.
- `bin/mail-head`, `bin/mail-stats`, `bin/mail-thread`,
  `bin/mail-thread-tex`, `bin/raw-inflate`, and `bin/html-to-text` are mostly
  read/transform/display tools, though `html-to-text` writes a temp file.

## `bin/` Survey

- `activate`: experimental shell activator/debugger. It ties std handles,
  changes `PATH`/`PERL5LIB`, then execs bash. Do not treat it as a normal
  virtualenv-style activation script without reading it first.
- `fd-curses`: Curses UI for inherited readable file descriptors. It snapshots
  descriptors before opening `/dev/tty`, displays one descriptor per row, uses
  `Curses::UI::AnyEvent` plus `AE::io` watchers, and exits on `q`/`Q`.
- `fd-test`: interactive harness for `fd-curses`. It hardcodes 10 pipes,
  reads `arc/raw.jsonl`, emits one truncated line per second to a random pipe,
  and execs `bin/fd-curses`.
- `gmail-to-maildir`: main Gmail IMAP-to-maildir importer. It loads JSON
  config from `pass`, searches configured target terms, saves raw messages
  through `Msg::RawStore`, builds `Msg` objects, updates `MsgDir` indexes, and
  promotes staged messages.
- `gmail-imap-hack`: older/noisier IMAP debugging variant with hardcoded
  pass entry, lots of `eex`, and `email.raw.jsonl` side effects.
- `gmail-to-postgres`: imports Gmail messages matching configured pass
  `targets` into Postgres raw/cooked tables, skipping messages already present
  in the database.
- `gmail-smtp`: raw SMTP-over-SSL AnyEvent experiment using Gmail credentials.
- `html-to-text`: reads HTML from stdin, writes it to `$ENV{TMP}/temp.html`,
  then runs `links -dump`.
- `mail-2box`: older maildir-copy attempt. It currently has an early
  `exit(0)` in `source_inc_index` and references legacy `Msg`/`MsgDir`
  module names; inspect before relying on it.
- `mail-clean`: MIME cleaner from a source maildir to a plain-text maildir.
  It extracts text, saves binary attachments content-addressed under `inc/`,
  handles nested `message/rfc822`, and is configured by editing `%opt`.
- `mail-copy`: copies messages and referenced `X-Attachment` files from one
  maildir into another `MsgDir`, preserving/indexing known messages.
- `mail-head`: recursive header/body grep for mail files. Flags select common
  headers; defaults to `From`, `To`, and `Subject`.
- `mail-name`: exploratory mail file recognizer/MD5 probe using
  `File::MMagic`; it does not look finished.
- `mail-stats`: prints headers from files under `mail/???/`.
- `mail-thread`: renders one or more message directories with
  `MsgThread::format_thread`.
- `mail-thread-tex`: renders TeX with `MsgThread::format_tex_thread`.
- `mail-thread-pdf`: intended to render TeX then compile to PDF. At this
  snapshot it does not compile because it lacks the imports/features needed
  for `say`, `path`, and `format_tex_thread`.
- `maildir-munge`: maildir filename/from-line normalizer. It finds md5-named
  `.eml` files, derives date/from metadata, writes updated content, renames
  files, and deletes old names.
- `raw-inflate`: inflates a raw deflate payload and prints bytes to stdout.
- `raw-to-pg`: imports default raw inputs (`arc/raw.jsonl`, `mail.jsonl`,
  `sms/*.xmll`, and `sms/{sms,calls}-*.xml`) into raw storage tables.
- `smsbu-db`: converts SMS Backup & Restore XML into normalized JSONL and
  raw XML-line records. It filters numbers through `pass sms-import`, writes
  `sms/*.jsonl`, and extracts MMS attachments into `sms/inc`.
- `socks-logger`: AnyEvent SOCKS5 CONNECT proxy/logging experiment on port
  `1080`.
- `socks-tester`: tiny AnyEvent client for poking `socks-logger`.

## Editing Guidance

- Preserve user data files and generated mail stores unless explicitly asked
  to regenerate or clean them.
- Treat Postgres as the primary destination for new import work, but keep
  durable archive copies under `arc/` so raw inputs remain inspectable and
  replayable.
- Keep `../lib/PgDb.pm` generic. App-specific entry points should pass their
  database choice through `PgDb->import`, usually via `use PgDb dbname =>
  'msg_dev';` before importing modules that call `PgDb->dbh`.
- Preserve provenance fields in raw-table schemas and import code. At
  minimum, new raw records should make the source class obvious (`sms`,
  `mms`, `eml`, `cal`, etc.) and keep enough original payload/context to
  replay or audit the normalized result.
- When introducing new archive filenames, prefer a timeline-friendly pattern
  that puts the source class immediately after the date.
- Do not run Gmail, SMTP, Postgres, or mutating maildir scripts as a casual
  verification step. Prefer `perl -c` for syntax checks, but remember that
  `BEGIN` blocks still run under `perl -c`.
- Some scripts rely on hardcoded paths or credentials. If adding options,
  keep defaults compatible with the existing workflow.
- For data writes, prefer the existing temp-file-then-`move` pattern used in
  scripts such as `smsbu-db` and `mail-clean`.
- `Nobody::Util` exports many helpers and also imports `common::sense`; avoid
  adding duplicate plumbing unless a script intentionally avoids that helper.
