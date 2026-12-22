# Changelog

All notable changes to ABAP Cloud Logger are documented here. The format follows
[Keep a Changelog](https://keepachangelog.com/en/1.1.0/) and the project uses
[Semantic Versioning](https://semver.org/). The installed version is available at
runtime as `zif_cloud_logger=>c_version`.

## [Unreleased]

## [2.7.0] - 2026-12-22

A second way to a logger, `create( )`, with short calls per severity, six bug fixes after an
audit of 2.6.0, each confirmed by a test, and one common path for every entry inside the
class. No signature of `zif_cloud_logger`, `get_instance( )` or `load( )` changed.

**Check when upgrading:** a log is now locked for its session from the first save on. A
session that hands its log over to another one has to commit and `free( )` it first.

Verified on S/4HANA 2025 FPS01: ABAP Unit green in ADT (350 tests), ATC variant
`ABAP_CLOUD_READINESS` without findings, and a system check with two sessions: `load( )` is
refused for a log its creator still holds and for a log another session has loaded, `load( )`
reads all entries after it took the lock, and `SY-MSG*` survives a failed `get_instance( )`
and `load( )`. Not run on S/4HANA 2023 FPS03 for this release.

### Added
- `zcl_cloud_logger=>create( config )` returns a logger that belongs to its caller: it is
  not shared, `get_instance( )` does not know it, and nobody else can free or reset it. The
  configuration is one structure (`zif_cloud_log=>configuration`) in which an initial field
  means the default. New settings that `get_instance( )` does not have: `retention_days`
  (counted from the day the log is created, also after a reset), `deletable_before_expiry`
  and `without_lock`.
- New interface `zif_cloud_log`: everything of `zif_cloud_logger` plus the short calls
  `error( )`, `warning( )`, `info( )` and `success( )`. `create( )` returns it,
  `zcl_cloud_logger_fake` implements it, and it can be passed wherever a `zif_cloud_logger`
  is expected. It is released with contract C1, like the other public objects.
- `zcx_cloud_logger_error` has a new textid `invalid_retention` (message 013) for negative
  `retention_days`.

### Changed
- `save_application_log( )` locks the log for the session after its first save, until
  `free( )`, until `reset_appl_log( )` replaces it, or until the session ends. `load( )` in
  another session raises `log_locked` for such a log as long as the logger that created it
  holds it. A session that hands its log over must `free( )` it first, after the commit. If
  another session holds the log already, the next save raises `log_locked` instead of
  overwriting its entries.
- `save_application_log( )` of a logger with `db_save = abap_false` leaves one entry in the
  internal error trail in total, not one per call. After `clear_internal_errors( )` the next
  such save is recorded again.
- `load( )` reads the header, takes the lock and then reads the entries. That is one more
  read of the log header per call.
- Inside `zcl_cloud_logger`: every `log_*` method goes through one private method that writes
  the Application Log item, the internal entry and the emergency mirror; the constructor
  takes the configuration as one structure; the registry of shared instances is a local
  class of its own.
- README: the `expiry_date` example of `get_instance( )` no longer computes the date from
  today; see Fixed. `free( )` belongs after the commit that follows a save.
- README: Application Log objects are created in ADT. It named `SLG0` before, but an object
  created there is refused for ABAP for Cloud Development on S/4HANA 2025. The pull needs the
  authorization for object type `APLO`.

### Fixed
- **Lost update for a log its creator still writes to.** Only `load( )` took the lock. A
  second session could load a log after its first save, add entries and save; the next save
  of the logger that had created the log replaced those entries, without an error.
- **`load( )` could miss the last entries of another session.** The log was read before it
  was locked. What the other session saved in between was not in the history of the loaded
  logger, and its next save removed it from the database.
- **`SY-MSG*` after a failed `get_instance( )` and after `load( )`.** The message the caller
  had in `SY-MSG*` was replaced by one of the Application Log, so `RAISE ... USING MESSAGE`
  in the `CATCH` raised the wrong message. Both put it back now, also when they fail.
- **`config_mismatch` after midnight.** The README showed `expiry_date = today + 30` for
  `get_instance( )`: in a session that runs past midnight the second call for the same key
  raised. The check is unchanged; the documentation says what to pass, and `create( )` with
  `retention_days` needs no date.
- **Errors disappeared in a refused merge.** When the Application Log refused to copy the
  items of the other logger, `merge_logs( )` dropped its entries from the internal log too,
  and `log_contains_error( )` answered no. The entries are merged in memory in any case; the
  refusal is in the internal error trail as before.
- **No-op saves pushed real problems out of the internal error trail.** With
  `db_save = abap_false` every save added an entry, and after `trim_limit` saves nothing
  else was left.
- A logger whose creation failed, for instance because its emergency log could not be
  opened, left its Application Log in memory. It is released.
- CONTRIBUTING: the off-stack stub has `enqueue` and `dequeue`, `zcl_cloud_logger_system`
  belongs to the test run in ADT, and the version is also in `package-lock.json`.

## [2.6.0] - 2026-12-21

Two additions for what a caller usually wants in the log and could not get there before:
the cause behind an exception, and the messages of a RAP `reported` response. Both are
additive: `log_exception_add( )` has a new optional parameter, `zcx_cloud_logger_message`
a new static method. `zif_cloud_logger` has no new method.

Verified on S/4HANA 2025 FPS01: ABAP Unit green in ADT (301 tests), ATC variant
`ABAP_CLOUD_READINESS` without findings, API state of `zif_cloud_logger` and
`zcx_cloud_logger_message` unchanged (C1), and a system check of an exception chain in the
Application Log and in the emergency log. Not run on S/4HANA 2023 FPS03 for this release.

### Added
- `log_exception_add( )` has a new optional parameter `include_previous` (default
  `abap_false`). With `abap_true` the exceptions the exception was raised with as `previous`
  are logged as well, each as an entry of its own with the same severity: the exception
  itself first, the original cause last, at most 20 previous exceptions. The Application
  Log and the internal log get them, and `zcl_cloud_logger_fake` does the same. The
  emergency log is given the exception once: XCO writes its previous exceptions itself.
  Without the parameter nothing changes.
- `zcx_cloud_logger_message=>symsg_from_message( )` turns a RAP behavior message
  (`if_abap_behv_message`, for instance `%msg` of a `reported` row) into a SYMSG structure
  for `log_message_add( )`. T100 key and variables are kept, the RAP severity becomes the
  message type, and a message without message class is carried with its text in message
  `Z_CLOUD_LOGGER 001`. `zif_cloud_logger` has no new method for it.

### Changed
- The flat line and the BAPIRET2 row of an entry are built in `zcl_cloud_logger_conversion`
  (`entry_as_flat`, `entries_as_bapiret2`); the logger and the fake had the same code
  twice. What `get_messages_flat( )` and `get_messages_as_bapiret2( )` return is unchanged.
- `zcl_cloud_logger_conversion=>symsg_from_t100_object( )` reads the T100 key and the
  variables of any object that implements `if_t100_message`, not of exceptions only;
  `symsg_from_exception( )` uses it.

## [2.5.0] - 2026-12-12

Bug fixes after a full audit of 2.4.1, each confirmed by a test and, where only the system
could tell, by a check on the system. `load( )` takes a lock by default and has a new
optional parameter `lock`; `zcx_cloud_logger_error` has a new textid `log_locked`. No other
signature changed.

Verified on S/4HANA 2025 FPS01: ABAP Unit green in ADT (272 tests), ATC variant
`ABAP_CLOUD_READINESS` without findings, and system checks of `SY-MSG*` after every log
call, of the emergency log, and of two sessions writing to one loaded log. Not run on
S/4HANA 2023 FPS03 for this release.

### Added
- `load( )` locks the loaded log for the session (`cl_bali_log_db` enqueue), until
  `free( )`, until `reset_appl_log( )` replaces it, or until the session ends. Another
  session that loads the same log gets the new textid `log_locked` (message 012), with the
  holder in `previous`. New optional parameter `lock` (default `abap_true`);
  `lock = abap_false` loads without the lock.

### Changed
- `load( )` raises `log_locked` for a log that another session has loaded with `load( )`.
  Before, both sessions loaded it; see Fixed.
- Off-stack: the tests need open-abap-bal with `enqueue` and `dequeue` of
  `cl_bali_log_db`, which the persistence adapter now calls.
- README: an `expiry_date` in the past is accepted by the Application Log (S/4HANA 2025
  FPS01) and is not refused by the logger.
- Off-stack: `when_merge_then_items_copied` runs again, because open-abap-bal now implements
  `add_all_items_from_other_log`. No test is skipped off-stack any more.
- The file of the sample Application Log object `Z_CLOUD_LOG_SAMPLE` states its ABAP language
  version, like every other object of the repository. It was written before the repository
  was set to ABAP for Cloud Development, so abapGit showed the object as modified right
  after a pull.
- Tests: the two tests that save a log and load it back through the real Application Log
  moved to their own class `ltc_database_round_trip`; they are the only tests that write
  to the database, and they commit nothing. On S/4HANA 2025 FPS01 no log of theirs was
  left after the ABAP Unit runs (SLG1), so they stay `RISK LEVEL HARMLESS`. Two other
  tests that wrote to the database run against the persistence spy now or were dropped
  as duplicates.
- README: an emergency log has no expiry of its own (31.12.9999 on S/4HANA 2025 FPS01); the
  sentence "until they expire" was wrong.

### Fixed
- A logger attached with `load( )` handed the expiry date of the loaded log to every log
  that `reset_appl_log( )` created afterwards - also a date that had passed. A loaded logger
  has no configured expiry date any more: the new log keeps the date of the loaded one, or
  gets the default retention from today when that is later.
- Emergency log: T100 messages and free text of severity abandon or terminate were handed
  to XCO as they were, although XCO knows error, warning, information and success only;
  exceptions were mapped to error already. All three kinds are mirrored as error now. The
  main log keeps A and X.
- Emergency log: free text was mirrored without the `[context] ` prefix that the main log
  stores, so the log that is read when the main log is lost did not say which document a
  line belonged to.
- `log_message_add( )` and `log_syst_add( )` with a message that has no message class took
  the T100 path, and the entry read `E::000 ...`. As for a BAPIRET2 row since 2.3.0, the
  filled variables are logged as free text, separated by one blank, and a message without
  variables is ignored. `zcl_cloud_logger_fake` behaves the same.
- `log_data_add( )`: when the Application Log rejected the entry, the error entry read
  "Error serializing data to JSON" although the data had been serialized. It carries the
  text of the rejection now; the JSON text is left to real serialization problems.
- `zcx_cloud_logger_message=>new_message( )` dropped a numeric zero: `v1 = 0` left the
  placeholder empty. A placeholder is filled whenever its value has a text.
- An emergency log that could not be opened at creation left the Application Log created
  for the instance in Application Log memory. It is released before the error is raised.
- `stop_timer( )` without label logged `Timer Result:  took ...` with two blanks. Logger
  and fake.
- A log call changed `SY-MSG*` of the caller. `log_message_add( )` and
  `log_bapiret2_structure_add( )` left the logged message there; with an emergency log,
  `log_string_add( )` and `log_exception_add( )` left messages of XCO and of the Application
  Log (`BL 207`, `SXCO 035`). `MESSAGE ... INTO`, a log call and `RAISE EXCEPTION ... USING
  MESSAGE` then raised the wrong message, and `log_syst_add( )` after another log call logged
  the wrong one. Every method that writes an entry puts the message of the caller back
  before it returns or raises (`zif_cloud_logger_system~restore_message`), and so does
  the opening of the emergency log. `zcl_cloud_logger_fake` does the same. Found
  and measured on S/4HANA 2025 FPS01.
- Two sessions that loaded the same log with `load( )` both saved without an error, and
  the later save replaced the entries of the earlier one: the Application Log numbers the
  new items from the loaded state and does not check locks when it saves. Measured on
  S/4HANA 2025 FPS01. `load( )` takes the lock now (see Added).
- `zcx_cloud_logger_message=>new_message_from_symsg( )` turned a lower-case message type
  into severity none: `msgty = 'e'` reached RAP as a message without severity. The type is
  compared in upper case now; a blank or unknown type still gives severity none.
- `load( )` took the severity of each persisted item as it was stored. An item that another
  program wrote with a lower-case, blank or unknown severity was missed by
  `log_contains_*( )` and `get_message_count( )`, and reached RAP as severity none. Loaded
  entries are normalized like every other entry: upper case, and a blank or unknown
  severity is read as information.

### Removed
- `zcl_cloud_logger_save_bg` and the commented-out background save in
  `save_application_log( )`. The class was never called, was not part of the released
  API, and swallowed every error of the save. abapGit shows it as an object to delete in
  systems that pulled an earlier version. Asynchronous saving stays on the roadmap.

## [2.4.1] - 2026-11-23

Four small corrections after a review of 2.4.0. No signature changed. Verified on S/4HANA
2023 FPS03 (ABAP 7.58): ABAP Unit green in ADT (225 tests).

### Fixed
- `load( )`: when the key of the loaded log (object / subobject / external id) was already
  in use, `already_active` was raised but the log that had just been read stayed in
  Application Log memory. It is released now, and the exception carries the handle
  (`log_handle`), like the handle check before it.
- `search_message( )` compared the severity exactly, so `VALUE #( msgty = 'e' )` found
  nothing although every other method takes the severity in lower case. The severity of
  the search is matched in upper or lower case; class, number and variables as before.
  `zcl_cloud_logger_fake` behaves the same.
- `zcl_cloud_logger_view_console`: a log with abandon or terminate entries showed counts
  that did not add up (`1 entries (E:0 W:0 I:0 S:0)`). The header names ` A:<n>` and
  ` X:<n>` when such entries exist; without them it is unchanged.

### Changed
- `free( )` also drops the logger's reference to its persistence adapter, which holds the
  emergency log. A stale reference to a freed logger no longer keeps it alive.

## [2.4.0] - 2026-11-23

Two additions that matter for large logs. Verified on S/4HANA 2023 FPS03 (ABAP 7.58): ABAP
Unit green in ADT (216 tests), benchmark run without an entry in the internal error trail.

### Added
- `get_messages( )`, `get_messages_flat( )`, `get_messages_as_bapiret2( )` and
  `get_messages_rap( )` take an optional `min_severity` (`W` returns W/E/A/X, `E` returns
  E/A/X, `A` or `X` returns A/X), the same rule `log_bapiret2_table_add( )` uses. A caller
  that needs the errors of a large log no longer gets every entry converted, and
  `get_messages_rap( )` creates message objects only for what it returns. Calls without
  the parameter behave as before. `zcl_cloud_logger_fake` filters the same way.

### Changed
- `free( )` and `reset_appl_log( )` release the log from Application Log memory
  (`if_bali_log~release_memory`). Before, they only dropped the reference, and the log
  stayed in memory for the rest of the session: a job that saved and reset per batch kept
  every batch there. Consequence: an `if_bali_log` reference taken from `get_log_handle( )`
  is invalidated by the next `free( )` or `reset_appl_log( )` and refuses further calls.
  `reset_appl_log( abap_true )` deletes the persisted log first and releases afterwards,
  because the Application Log does not delete a released log.

## [2.3.0] - 2026-11-22

Hardening after a full audit of 2.2.0. No signature of the released API changed; the
behaviour changes are listed under *Changed* and *Fixed*.

Verified on S/4HANA 2023 FPS03 (ABAP 7.58): 198 ABAP Unit tests green in ADT, and the
benchmark run (20,000 entries, emergency-log mirror, delete of the saved log) without an
entry in the internal error trail.

### Fixed
- BAPIRET2 rows without a message class lost their text (the entry read `E::000`). Such a
  row is logged as free text with the row's severity; a row without class and without text
  is ignored. A row whose message cannot be resolved keeps the text the BAPI supplied.
- Free text converted for RAP, and mirrored to the emergency log, lost the blank at
  characters 50, 100 and 150 ("...order has" + "been..." became "...order hasbeen..."). The
  text is split so that no message variable ends on a blank.
- A blank or lower-case severity produced entries that `log_contains_*` and
  `get_message_count( )` did not see, and `min_severity = 'e'` filtered nothing. Every
  `log_*` method and the BAPIRET2 filter normalize the severity now: upper case, and a
  blank or unknown value becomes the default of the method (warning; error for exceptions;
  success for a BAPIRET2 row).
- A numeric attribute named in the T100 key of an exception arrived right-aligned in the
  message variable (47 blanks, then `42`). Attributes are formatted like in a string
  template; an attribute that is not elementary yields an empty variable instead of a
  conversion error.
- `load( )` of a log that was saved without entries: `get_all_items( )` is documented to
  raise `cx_bali_not_found` for such a log, which surfaced as `error_in_loading`. It loads
  as an empty logger.
- `log_bapiret2_table_add( )`: one row rejected by the Application Log no longer drops the
  rows behind it. The first rejection is raised after the table was processed.
- `reset_appl_log( abap_true )` deleted the persisted log before the new log existed. The new
  log is created first; if that fails, the old log is untouched.
- After a reset on a later day the registry kept the old default expiry, so spelling out the
  new default was reported as `config_mismatch`.
- `get_instance( )` with a negative `trim_limit` for a key that is in use raised
  `config_mismatch` instead of `invalid_trim_limit`; `load( )` validated `trim_limit` only
  after reading the database.
- A logger without Application Log object never worked on a real system: the Application
  Log refuses the header, which surfaced as `error_in_creation` (or, with the emergency
  log, as `error_in_emergency_log`). Off-stack it passed because the stub skips that check.
  `get_instance( )` without object raises `object_required` now, whatever `db_save` says
  (message 006, text adjusted), and the README no longer promises otherwise.
- Emergency log: exceptions were mirrored without their severity; the external id of a
  logger without `ext_number` was a UUID nobody could read back, generated outside the
  error handling. The handle of the main log is used instead.
- The merged internal error trail is sorted `STABLE`, so entries of the same instant keep
  their order on the kernel.
- The logger's own diagnostic texts (timer, no-op save, JSON failure) were empty in a logon
  language without translation; the text symbols carry their English text as fallback.
- `search_message( )` ignored `msgv1` to `msgv4`: a search for a variable alone matched any
  entry. Filled variables are compared now.
- `zcl_cloud_logger_fake` drifted from the logger: it dropped the T100 key of exceptions,
  showed the raw message parts instead of the T100 text, took BAPIRET2 rows differently,
  logged no timer warnings and raised on data that cannot be serialized.

### Changed
- Entry `date` and `time` are still system date and system time, but read as one moment:
  two separate readings could pair the old date with the new time around midnight. Entries
  read back by `load( )` carry UTC, as before.
- Entry `user_name` is the technical user name. The alias, up to 40 characters, was cut to
  the 12 characters of the field and matched neither the alias nor the user.
- `log_contains_error( )`, `log_contains_warning( )` and `get_message_count( )` read
  counters kept with the entries instead of scanning the log.
- `get_message_count( )` accepts the severity in lower case.
- The emergency log is written through `zif_cloud_logger_persistence`
  (`open_emergency_log`, `mirror_message`, `mirror_exception`), like every other database
  access. `zif_cloud_logger_system~system_time` became `system_moment` (date and time
  together). Both interfaces are internal seams,
  not released API.
- `zcl_cloud_logger_benchmark` prints the internal error trail after the volume run, so a
  refused delete is visible.

### Added
- `zcl_cloud_logger_conversion`: the pure conversions shared by logger and fake (severity,
  free-text split, exception key, text fallback, search). Internal, not released.
- Tests: 198 (93 before). A contract test runs 14 scenarios against the real logger and the
  fake and compares everything a consumer can observe; the emergency log, `load( )` through
  an injected persistence and the Application Log items (context prefix, cut at 200
  characters) are covered for the first time. One test (`when_merge_then_items_copied`)
  needs the real Application Log runtime and is skipped off-stack.
- README: emergency-log cost and life cycle, a RAP recipe (collect, save in the save phase,
  free in `cleanup`), *keep until expiry*, authorizations, the 999,999-item limit, "merge
  once", where the context is persisted. CONTRIBUTING: the list of kernel-only behaviour.

### Not in this release
- Releasing logs from Application Log memory (`release_memory`) waited for the off-stack
  stub; it came with 2.4.0.
- A logger that keeps its entries in memory only, without Application Log object. In unit
  tests `zcl_cloud_logger_fake` does that.

## [2.2.0] - 2026-09-17

### Added
- `zcl_cloud_logger=>load( handle )`: attaches to a persisted Application Log
  and continues writing to it. Persisted items become internal log entries
  (severity, text, T100 key; `item`/`context` initial, date/time UTC), the
  instance is registered under the log's key, `save_application_log( )` updates
  the same log. New textids `error_in_loading` (010, carries `log_handle`) and
  `already_active` (011, raised before the database is touched when the log is
  still held by a live logger of the session).
- `zif_cloud_logger_persistence~load_log( )` and the `loaded_log` structure; the
  production adapter maps `if_bali_item_getter` / `if_bali_message_getter` items.
- `zcl_cloud_logger_benchmark` (F9): timing of add / render / count / save /
  delete for a configurable number of entries, plus an emergency-log probe.

### Fixed
- Emergency log: free text is mirrored as message `Z_CLOUD_LOGGER 001` with its
  severity; XCO's `add_text` has none, so mirrored errors used to show as success.

### Measured
- S/4HANA 2023 FPS03, 20,000 entries: add 0.46 s, render 0.016 s, save 0.058 s,
  delete 0.010 s; emergency-log mirror persisted and visible in SLG1 without a
  commit. Numbers and setup in the README.

### Changed
- Off-stack pipeline: at release time the transpiler did not run its own syntax check
  (`ignoreSyntaxCheck`) and three `load( )` integration tests ran in ADT only. Both were
  lifted on `main` afterwards: the syntax check is on (`ignoreSyntaxCheck: false`) and the
  `load( )` tests run off-stack.

## [2.1.0] - 2026-09-16

### Added
- `zcl_cloud_logger_fake`: in-memory implementation of `zif_cloud_logger` for unit
  tests of consuming code. Fluent methods return the fake, queries work on what was
  logged, `save_calls` / `reset_calls` / `released` are exposed, the
  released-instance contract is mimicked. No Application Log, no database.
- `log_exception_add( )` keeps the T100 key and variables of exceptions that
  implement `if_t100_message`, so `search_message( )`, `get_messages_rap( )` and
  `get_messages_as_bapiret2( )` see the real message instead of free text.
- `zcx_cloud_logger_error=>log_object` names the Application Log object concerned;
  messages 002, 003, 004, 005, 007 and 009 show it as `&1`.
- README: text-length limit of the Application Log, `trim_limit = 0`, high-volume
  guidance, testing with the fake.

### Fixed
- Messages with number `000` were treated as free text by `get_messages_flat( )`,
  `get_messages_rap( )` and the exception-key extraction (`000` is the initial
  value of the NUMC field). The message class alone decides now.
- `get_instance( )` compares the effective expiry date, so spelling out the
  default explicitly is no longer reported as `config_mismatch`.

### Changed
- Emergency-log policy documented: a failure at creation raises (an explicit
  request that cannot be honoured), a failure during `reset_appl_log( )` is only
  trailed so the main log survives.

## [2.0.1] - 2026-09-16

### Fixed
- `free( )` on a stale reference (after a new instance with the same key was
  created) no longer removes the new instance from the registry.
- `merge_logs( )` with the logger itself as input is ignored instead of
  duplicating every entry.
- `log_message_add( )` with an initial severity defaults to warning; such entries
  were invisible to `log_contains_*` and `get_message_count( )`.
- The merged internal error trail is kept chronological, so trimming evicts the
  oldest entries.
- `user_name` in log entries falls back to the technical user name when no alias
  is maintained (typical on-premise).
- `c_default_message_attributes-type` is spelled as a literal; the off-stack
  runtime resolved the previous constant reference to blank, so default-severity
  behaviour differed between the pipeline and the system.

### Removed
- Unused text symbol 001 of `zcl_cloud_logger`.

## [2.0.0] - 2026-09-16

### Breaking
- A logger released with `free( )` is dead. Every writing method
  (`log_*`, `merge_logs`, `save_application_log`, `reset_appl_log`,
  `start_timer`, `stop_timer`) raises `zcx_cloud_logger_error` with textid
  `instance_released` (message 009) instead of silently discarding the call.
  Queries (`get_*`, `log_is_empty`, `search_message`, ...) return empty results.
  Request a new instance with `zcl_cloud_logger=>get_instance( )`.
- `log_message_add`: `symsg` is mandatory. An initial structure is still ignored.
- `log_data_add`, `start_timer`, `stop_timer`, `merge_logs` now declare
  `RAISING zcx_cloud_logger_error` (raised only for `instance_released`;
  serialization and Application Log problems keep going to the log / internal trail).
- RETURNING parameters renamed to `self` (fluent methods) and `result` (queries,
  `get_instance`). Callers are unaffected; classes that implement
  `zif_cloud_logger` themselves (e.g. test doubles) must rename the assignments.
- Removed the unused constants `c_message_type-error_pattern` and
  `c_message_type-warning_pattern`.
- Removed `zcl_cloud_logger_view_alv` (SAP GUI ALV popup, Standard ABAP). The
  library is ABAP for Cloud Development only; an ALV viewer is a few lines on top
  of `zif_cloud_logger_viewer` and `get_messages( )` in your own package.
- `log_syst_add` ignores an empty SY message instead of adding a blank entry.

### Added
- ABAP Doc on every public type, constant and method of `zif_cloud_logger`,
  `zif_cloud_logger_viewer` and the exception classes.
- `merge_logs` and `save_application_log` return the logger for chaining.
- Specific exception textids: `object_required` (006, `db_save = abap_true`
  without an Application Log object), `invalid_trim_limit` (008),
  `instance_released` (009).
- `zif_cloud_logger_system` / `zcl_cloud_logger_system`: single point of access
  to date, time, time stamp, user and the SY message.
- `zif_cloud_logger_persistence` / `zcl_cloud_logger_persistence`: single point
  of access to `cl_bali_log_db`. Both seams are injectable via the constructor.
- Constants `c_version`, `c_default_expiry_days`, `c_free_text_message`.
- `zcl_cloud_logger_view_console`: viewer for the ADT console
  (`if_oo_adt_classrun_out`), usable in ABAP for Cloud Development.
- `zcl_cloud_logger_demo`: runnable F9 demo of the typical flow.

### Fixed
- An unknown or malformed message class no longer dumps in `log_message_add`,
  `get_messages_flat` or `get_messages_rap`; the raw message components are
  rendered instead and the problem is recorded in the internal error trail.
- Constructor validation errors report their real cause instead of
  "Log object could not be created".
- Timer duration is computed with plain date/time arithmetic on the UTC time
  stamps; `cl_abap_tstmp=>subtract` rejected the long stamps with
  `cx_parameter_invalid_*` on S/4HANA 2023, so `stop_timer` logged
  "Error calculating timer duration" instead of the duration.

### Changed
- Test suite rewritten: behaviour-named tests, `msg` on every assertion, no
  `WAIT`, no database access, plus an isolated test class that runs the logger
  against fixed-clock and persistence doubles.
- Off-stack pipeline: full abaplint rule set curated to Clean ABAP (178 rules),
  API snapshot `steampunk-2305-api`, Error-level backstop for non-Cloud `sy`
  fields, Dependabot for the npm toolchain.
- README rewritten for 2.0.0; version history moved to this file; CONTRIBUTING.md
  and issue templates added.

## [1.6.0] - 2026-04-26

### Added
- Internal error trail: `get_internal_errors( )` / `clear_internal_errors( )` expose
  previously swallowed `cx_bali_runtime` exceptions; capped at 100 entries, FIFO.
- Strict multiton validation: `get_instance` raises `config_mismatch` on conflicting
  configuration instead of returning a mismatched instance.
- `save_application_log` records a no-op (`db_save = abap_false`) in the trail.
- `start_timer` double-call detection.
- Sticky context applies to every entry point, not only free text.

### Fixed
- Internal log no longer truncates messages to 50 characters.
- Emergency log dispatcher picks the correct XCO API per source type.
- `create_emergency_log` stopped mutating `ext_number`.
- `free( )` and `reset_appl_log( )` clear timer, context and recreate the emergency log.
- `merge_logs` no longer dumps on an unbound input.
- Constructor raises when `db_save = abap_true` is requested without an object.

### Performance
- Removed the unused secondary key on the internal log; simplified `get_messages_flat`;
  `log_contains_messages` no longer copies the items table.

## [1.5.0] - 2026-01-23
### Added
- Sticky context (`set_context` / `clear_context`) appended to all subsequent entries.

## [1.4.0] - 2026-01-18
### Added
- `display( viewer )` with `zif_cloud_logger_viewer` (Strategy pattern); ALV viewer.

## [1.3.0] - 2026-01-09
### Added
- `start_timer` / `stop_timer`.

## [1.2.0] - 2026-01-07
### Added
- `log_bapiret2_table_add` severity filter (`min_severity`).

## [1.1.0] - 2026-01-04
### Added
- `log_data_add`: any structure or table serialized to JSON via XCO.

## [1.0.0] - 2025-12-20
### Added
- Initial release: messages, strings, exceptions; fluent interface; Application Log (BAL)
  integration; ABAP Cloud / Clean Core compliance.
