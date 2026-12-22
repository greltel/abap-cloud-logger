# ABAP Cloud Logger

[![Version](https://img.shields.io/badge/version-2.7.0-blue)](CHANGELOG.md)
[![Tests](https://github.com/greltel/abap-cloud-logger/actions/workflows/ci.yml/badge.svg)](https://github.com/greltel/abap-cloud-logger/actions/workflows/ci.yml)
[![ABAP Cloud](https://img.shields.io/badge/ABAP-Cloud%20Ready-green)](https://abaplint.app/stats/greltel/abap-cloud-logger/object_classifications)
[![Code Statistics](https://img.shields.io/badge/CodeStatistics-abaplint-blue)](https://abaplint.app/stats/greltel/abap-cloud-logger)
[![License: MIT](https://img.shields.io/badge/License-MIT-yellow.svg)](LICENSE)

A fluent, unit-tested logging library for **ABAP for Cloud Development** (SAP S/4HANA Cloud,
SAP BTP ABAP Environment, S/4HANA on-premise with ABAP Cloud). It wraps the released
Application Log API (`cl_bali_log`) and adds the things you end up writing yourself every
time: chaining, an in-memory copy of the log, conversions to BAPIRET2 and RAP messages,
sticky context, a stopwatch, and a trail of the problems the logger itself swallowed.

```abap
DATA(logger) = zcl_cloud_logger=>create( VALUE #( object         = 'ZMYAPP'
                                                  subobject      = 'IMPORT'
                                                  retention_days = 30 ) ).

logger->info( `Import started` ).
logger->set_context( |Order { order_id }|
  )->log_bapiret2_table_add( bapiret2_t   = bapi_return
                             min_severity = zif_cloud_logger=>c_message_type-warning
  )->log_exception_add( import_error
  )->clear_context(
  )->save_application_log( ).
```

## Contents

1. [Why not `cl_bali_log` directly?](#why-not-cl_bali_log-directly)
2. [Requirements](#requirements)
3. [Installation](#installation)
4. [Quick start](#quick-start)
5. [Usage](#usage)
6. [API overview](#api-overview)
7. [Errors](#errors)
8. [Viewers](#viewers)
9. [Testing code that uses the logger](#testing-code-that-uses-the-logger)
10. [Design](#design)
11. [Development](#development)
12. [Changelog and roadmap](#changelog-and-roadmap)
13. [License and author](#license-and-author)

## Why not `cl_bali_log` directly?

`cl_bali_log` is the right foundation and this library never hides it (`get_log_handle( )`
returns the `if_bali_log` object). What it adds:

| You want to | With `cl_bali_log` alone | With ABAP Cloud Logger |
|---|---|---|
| Share one log across classes of a process | pass the handle around | `get_instance( )` returns the same instance for the same object / subobject / external id |
| Log a line of text with a severity | create a setter, add the item | `error( )`, `warning( )`, `info( )`, `success( )` |
| Log a T100 message, `sy-msg*`, an exception, a BAPIRET2 table, any data as JSON | one setter class each, no filtering | one `log_*` method each, chainable, BAPIRET2 severity filter |
| Read back what was logged | `get_all_items( )` and unpack setters | `get_messages( )`, `get_messages_flat( )`, `get_messages_as_bapiret2( )`, `get_messages_rap( )` |
| Ask "did anything fail?" | loop over items | `log_contains_error( )`, `get_message_count( 'E' )`, `search_message( )` |
| Tag entries with the document being processed | build the text yourself | `set_context( )` / `clear_context( )` |
| Know that a mirror or a delete silently failed | you don't | `get_internal_errors( )` |
| Keep two sessions from overwriting each other's entries | call `enqueue( )` and `dequeue( )` in the right places | done by the logger, `log_locked` for the second one |
| Unit-test the code that logs | mock `if_bali_log` | mock the small `zif_cloud_logger` interface |

## Requirements

* SAP S/4HANA 2023 or higher, SAP S/4HANA Cloud, or SAP BTP ABAP Environment
* ABAP language version *ABAP for Cloud Development* for every object
* Released APIs only: `cl_bali_log`, `cl_bali_log_db`, `cl_abap_context_info`, XCO

## Installation

1. Pull the repository with [abapGit](https://abapgit.org) into a package of your choice
   (ABAP language version *ABAP for Cloud Development*).
2. The Application Log object `Z_CLOUD_LOG_SAMPLE` (sub-object `SETUP`) ships with the
   repository and is used by the tests and the demo. The pull creates a repository object of
   type `APLO`, for which your user needs the authorization (`S_DEVELOP`, object type
   `APLO`). If that object is missing, all tests that create a logger fail in their setup.

   For your own logs create an Application Log object in ADT (*New > Other ABAP Repository
   Object > Application Log Object*), in a package of the same software component as the
   logger. `SLG0` is not enough: on S/4HANA 2025 an object created there had no entry in the
   object directory, and the Application Log refused it with *The use of APLO ... is not
   permitted*.

   Every logger needs an object, also with `db_save = abap_false`: the Application Log
   accepts no log without one. In unit tests, `zcl_cloud_logger_fake` needs none.
3. Run the ABAP Unit tests of the package: `zcl_cloud_logger`,
   `zcl_cloud_logger_conversion`, `zcl_cloud_logger_fake`, `zcl_cloud_logger_system` and
   `zcl_cloud_logger_view_console`.

## Quick start

Run `zcl_cloud_logger_demo` with **F9** in ADT. It logs a small process (context, T100
message, filtered BAPIRET2 table, exception, JSON data, timer) and prints the result on the
console without persisting anything.

## Usage

Every `log_*` method returns the logger, so calls chain. Every writing method raises
`zcx_cloud_logger_error`; wrap the logging block once instead of every call.

### Create a logger

There are two ways to a logger. `create( )` gives you one that is yours: you pass it to the
classes that have to log, and nobody else can free it, reset it or write to it.
`get_instance( )` shares one logger per object / subobject / external id within the session,
for classes that must write to the same log and do not know each other.

```abap
DATA(logger) = zcl_cloud_logger=>create( VALUE #(
    object         = 'ZMYAPP'               " Application Log object, the only required field
    subobject      = 'IMPORT'
    ext_number     = |{ run_id }|
    retention_days = 30 ) ).
```

`create( )` returns `zif_cloud_log`: everything `zif_cloud_logger` offers plus the short
calls `error( )`, `warning( )`, `info( )` and `success( )`. It can be passed wherever a
`zif_cloud_logger` is expected. An initial field of the configuration means the default:

| Field | Meaning | Initial means |
|---|---|---|
| `object`, `subobject`, `ext_number` | header of the Application Log | `object` is required (`object_required`) |
| `retention_days` | days the log is kept, counted from the day it is created, also after a reset | 5 days; negative raises `invalid_retention` |
| `expiry_date` | fixed expiry date; when it is filled, `retention_days` is not used | `retention_days` decides |
| `deletable_before_expiry` | housekeeping may delete the log before it expires | keep until expiry |
| `memory_only` | nothing is persisted, `save_application_log( )` does nothing | saves |
| `without_lock` | the log is not locked against other sessions (see [Save](#save)) | locks |
| `enable_emergency_log` | every entry is mirrored into a second log (see [Emergency log](#emergency-log)) | no mirror |
| `trim_limit` | most entries of the [internal error trail](#internal-error-trail) | 100; negative raises `invalid_trim_limit` |
| `without_trail` | no internal error trail | trail |

### Share a logger by key

```abap
DATA(logger) = zcl_cloud_logger=>get_instance(
    object               = 'ZMYAPP'          " Application Log object (required)
    subobject            = 'IMPORT'
    ext_number           = |{ run_id }|      " part of the instance key
    db_save              = abap_true         " abap_false: save_application_log( ) is a no-op
    expiry_date          = keep_until        " the same date on every call for this key
    enable_emergency_log = abap_false        " abap_true mirrors every entry into a second log (see below)
    trim_limit           = 100 ).            " cap of the internal error trail
```

The same object / subobject / external id always returns the same instance. Supplying a
different `db_save`, `expiry_date`, `trim_limit` or `enable_emergency_log` for an existing
instance raises `config_mismatch`; omitting a parameter means "no preference". A negative
`trim_limit` raises `invalid_trim_limit`, whether or not the key is in use.

Do not compute `expiry_date` from today in every call: in a job that runs past midnight the
date changes, and the next call is a `config_mismatch`. Pass a date you determined once,
pass it only in the call that creates the logger, or use `create( )` with `retention_days`.
Loggers from `create( )` are not known to `get_instance( )`, also with the same key.

### Emergency log

With `enable_emergency_log = abap_true` every entry is also written, immediately and
independently of your commit, into a second Application Log through the XCO BAL API (same
object and subobject; external id = yours, or the handle of the main log when you gave none,
so the two logs can be matched). It is meant for the case where the main log never gets
saved — a dump after logging, a rollback — and it is best effort: a failed mirror goes to the
internal error trail, never to the caller.

What it costs and what it leaves behind:

* **One commit per entry.** XCO writes each entry on a second database connection and commits
  it. 20,000 entries are 20,000 commits; switch it on for the processes that need it, not
  everywhere.
* **Nothing is cleaned up.** `reset_appl_log( )` opens a new emergency log for the fresh main
  log; `reset_appl_log( abap_true )` and `free( )` delete neither the old nor the new one.
  XCO gives them no expiry of their own: on S/4HANA 2025 FPS01 an emergency log carries the
  expiry date 31.12.9999 and may be deleted before it. They stay until someone deletes them.
* **Merged entries are not mirrored.** `merge_logs( )` copies entries that the other logger
  already mirrored itself, if it had an emergency log.

Free text is mirrored as message `Z_CLOUD_LOGGER 001` so the severity survives, with the
`[context] ` prefix it has in the main log. Abandon and terminate entries — text, messages
and exceptions alike — are mirrored as error, because XCO has no higher severity; the main
log keeps A and X. XCO records an exception as five lines (text, class, source position), so
counts in that log differ from `get_message_count( )`.

### Add entries

```abap
logger->error( `Failed` ).                                               " zif_cloud_log only
logger->info( `Import started` )->success( `Order 4711 created` ).

logger->log_string_add( `Free text` ).                                   " default severity W
logger->log_string_add( string = `Failed`  msgty = zif_cloud_logger=>c_message_type-error ).

logger->log_message_add( VALUE #( msgty = 'E' msgid = 'ZMYAPP' msgno = '001' msgv1 = order_id ) ).

MESSAGE e002(zmyapp) WITH order_id INTO DATA(dummy) ##NEEDED.
logger->log_syst_add( ).                                                 " takes sy-msg*

logger->log_exception_add( exception ).                                  " default severity E
logger->log_exception_add( exception = exception  severity = 'W' ).
logger->log_exception_add( exception        = exception
                           include_previous = abap_true ).               " and the exceptions it wraps

logger->log_bapiret2_structure_add( bapiret2 ).
logger->log_bapiret2_table_add( bapiret2_t   = bapiret2_table
                                min_severity = 'E' ).                    " keeps E, A, X

logger->log_data_add( any_structure_or_table ).                          " serialized to JSON via XCO
```

The four short calls belong to `zif_cloud_log`, which `create( )` returns. In a chain they
come first: every other method returns `zif_cloud_logger`, which does not have them.

Initial structures and unbound exceptions are ignored, so chains do not need guards.
A message without message class (`log_message_add`, `log_syst_add`) is no T100 message: its
filled variables are logged as free text, separated by one blank, and without variables it
is ignored.

The `log_*` methods leave a message in `SY-MSG*` as they found it. `MESSAGE ... INTO`, then
logging, then `RAISE EXCEPTION ... USING MESSAGE` raises the message of the first statement,
whatever was logged in between. Fields that held no message before cannot be emptied again.

**Severities** are accepted in upper or lower case and stored in upper case. A blank or
unknown severity becomes the default of the method: warning for text, messages and data,
error for exceptions, success for a BAPIRET2 row (BAPIs leave the type of success rows blank).
`min_severity` compares the same way.

**BAPIRET2 rows.** A row with a message class is logged as T100 message; if the message
cannot be resolved, the text the BAPI put into `message` is kept. A row without message class
is logged as free text when it has a `message`, and ignored when it has none. If the
Application Log rejects a row of a table, the rows behind it are still logged and the first
rejection is raised afterwards.

Exceptions that carry a T100 key (`if_t100_message`) keep their message class, number and
variables in the internal log, so `search_message( )`, `get_messages_rap( )` and
`get_messages_as_bapiret2( )` see the real message rather than free text. Attributes named
in the key are formatted like a string template formats them (an integer is `42`, not a
right-aligned field); an attribute that is not elementary yields an empty variable.

**Exception chains.** An exception you catch often only wraps the one that says what went
wrong. With `include_previous = abap_true` the exceptions it was raised with as `previous`
are logged as well, each as an entry of its own with the same severity: the exception you
pass first, the original cause last, at most 20 previous exceptions. Without the parameter
only the exception itself is logged, as before. If the Application Log rejects one exception
of the chain, the entries written before it stay and the rejection is raised. An emergency
log needs no parameter for this: XCO writes the previous exceptions of every exception it
is given.

**Text length:** the Application Log stores free text (`log_string_add`, `log_data_add`)
up to 200 characters, and the `[context] ` prefix counts. Longer texts are cut in the
persisted log only; `get_messages( )` and `get_messages_flat( )` always return the full text.
A context of 197 characters or more leaves no room for the text in the persisted log.

### Sticky context

```abap
logger->set_context( `Order 4711` ).
logger->log_string_add( `Price checked` ).      " persisted as "[Order 4711] Price checked"
logger->clear_context( ).
```

Every entry of the internal log carries the context, and `get_messages_flat( )` shows it for
all of them. In the persisted Application Log only free text is prefixed: T100 messages,
BAPIRET2 rows and exceptions are stored as they are, so after `load( )` their context is
gone, and the RAP and BAPIRET2 conversions never carry it.

### Timer

```abap
logger->start_timer( ).
" ... work ...
logger->stop_timer( `Pricing` ).                " logs "Timer Result: Pricing took 0.421 seconds."
```

### Read the log

```abap
IF logger->log_contains_error( ).             " E, A or X present
  ...
ENDIF.

DATA(errors)   = logger->get_message_count( zif_cloud_logger=>c_message_type-error ).
DATA(found)    = logger->search_message( VALUE #( msgid = 'ZMYAPP' msgno = '001' ) ).
DATA(for_4711) = logger->search_message( VALUE #( msgid = 'ZMYAPP' msgv1 = '4711' ) ).
DATA(entries)  = logger->get_messages( ).                " full internal log
DATA(lines)    = logger->get_messages_flat( ).           " "[ctx] E001(ZMYAPP) - text"
DATA(bapiret2) = logger->get_messages_as_bapiret2( ).
DATA(problems) = logger->get_messages_as_bapiret2( 'W' ).   " warnings and worse only
```

All four `get_messages*` methods take an optional `min_severity`: `W` returns W/E/A/X, `E`
returns E/A/X, `A` or `X` returns A/X. Without it you get every entry. The log itself is
not changed.

`search_message( )` compares the components you fill — class, number, severity, variables —
and ignores the initial ones. The severity queries and `get_message_count( )` read counters
that are kept with the entries; they do not scan the log.

Each entry carries the technical user name and the system date and system time at which it
was added; the two are read together, so they cannot disagree around midnight. Entries that
`load( )` reads back from the database carry UTC, because that is what the Application Log
stores.

### RAP

```abap
METHOD validate_order.
  ...
  LOOP AT logger->get_messages_rap( ) INTO DATA(message).
    APPEND VALUE #( %tky = order-%tky %msg = message ) TO reported-order.
  ENDLOOP.
ENDMETHOD.
```

T100 messages, and exceptions that carry a T100 key, keep their own message. Free text and
exceptions without T100 key are wrapped in message `Z_CLOUD_LOGGER 001` (four 50-character
placeholders, 200 characters in total; a blank that would end a placeholder opens the next
one instead, so word breaks survive, and a long text may lose up to three characters more
at its end). The messages carry no key: you bind `%tky` and
`%element` yourself.

**Logging RAP messages.** The other direction, the messages an EML statement returns in
`reported`, goes through `zcx_cloud_logger_message=>symsg_from_message( )`:

```abap
MODIFY ENTITIES OF zr_order
  ENTITY order EXECUTE release FROM orders
  FAILED DATA(failed)
  REPORTED DATA(reported).

LOOP AT reported-order INTO DATA(row).
  logger->log_message_add( zcx_cloud_logger_message=>symsg_from_message( row-%msg ) ).
ENDLOOP.
```

The message keeps its T100 key and its variables, and the RAP severity becomes the message
type: error `E`, warning `W`, success `S`, information and none `I`. A message without
message class is logged with its text in message `Z_CLOUD_LOGGER 001`; an unbound `%msg` is
ignored. It is a plain `log_message_add( )`, so `zcl_cloud_logger_fake` takes it as well.

**Where to log, where to save.** The logger is not aware of the LUW: entries survive a
rollback, and an instance lives until `free( )`.

```abap
" Handler (validation, determination, action): collect only
logger->log_string_add( `Price missing` ).

" Saver, save_modified: persist with the business data, the framework commits
TRY.
    logger->save_application_log( ).
  CATCH zcx_cloud_logger_error.
    " the save phase must not fail because of the log
ENDTRY.

" Saver, cleanup: runs after the save and after a rollback - release the instance
logger->free( ).
```

In a managed behavior definition the saver's `cleanup` is only called with
`with additional save and cleanup` (or `with unmanaged save and cleanup`).

A default-connection save is a database change, so it belongs in the save phase, not in a
validation or determination. When the log has to survive a rollback — the request failed and
that is exactly what you want to see — save with `use_2nd_db_connection = abap_true`: the
Application Log then commits on a connection of its own, which is allowed inside the LUW.
One logger per document (`ext_number`) without `free( )` keeps every instance registered,
and its saved log locked, for the rest of the session.

### Save

```abap
logger->save_application_log( ).
COMMIT WORK.
```

The caller owns the commit. Where `COMMIT WORK` is not allowed (RAP), use
`save_application_log( use_2nd_db_connection = abap_true )`, which lets `cl_bali_log_db`
commit on its own connection. With `db_save = abap_false` (or `memory_only`) the call does
nothing, and the internal error trail says so once.

**Lock.** From its first save on the log is locked for the session, until `free( )`, until
`reset_appl_log( )` replaces it, or until the session ends. Without the lock another session
could `load( )` the log and add to it, and the next save of this logger would replace those
entries; the Application Log itself does not check. With it, the other session gets
`log_locked`. What follows from that:

* Call `free( )` when you are done, **after** the commit: `save_application_log( )`,
  `COMMIT WORK`, `free( )`. Before the commit another session would still load the old state.
* A job that hands its log over to another session (a follow-up job, a parallel task) must
  `free( )` it first.
* Many saved loggers that are never freed hold as many locks until the session ends.
* If the lock is refused after the first save, the save stands and the internal error trail
  says so. The next save asks for the lock again and raises `log_locked`, without writing,
  as long as another session holds it. That can happen with `use_2nd_db_connection`, where
  the log is visible to others a moment before it is locked.
* `without_lock = abap_true` in the configuration of `create( )` switches the lock off, for
  callers that make sure of one writer at a time themselves.

Good to know:

* Logs are saved with *keep until expiry*, unless `deletable_before_expiry` is set:
  housekeeping leaves them alone until they expire (default: today + 5 days), so choose a
  far-future expiry date with that in mind. SAP documents the flag as "it is not allowed to delete the log before the expiry
  date"; on S/4HANA 2023 FPS03 `reset_appl_log( abap_true )` nevertheless deleted a saved log
  before its expiry date (checked in SLG1). If your system refuses the delete, the refusal
  is in the internal error trail.
* An `expiry_date` in the past is not refused: on S/4HANA 2025 FPS01 the Application Log
  accepts it when the log is created, when entries are added and when it is saved.
  Housekeeping may delete such a log at its next run.
* One Application Log holds at most 999,999 items; for more, save and reset per batch.
* Authorizations (`S_APPL_LOG` for the log object and subobject): activity 03 to read a log
  back with `load( )`, activity 06 to delete one with `reset_appl_log( abap_true )`.
* Newer releases mark the parameter behind `use_2nd_db_connection` as deprecated in favour of
  a separate method of `cl_bali_log_db`. That method is not part of the API level this
  library is checked against, so the parameter stays.

### Attach to a persisted log

A log saved earlier — by a previous run, another session, a job step — can be picked up again
by its handle and continued:

```abap
DATA(logger) = zcl_cloud_logger=>load( handle ).      " BALLOGHNDL from get_handle( ) or the log tables

logger->log_string_add( `second run started` ).       " appends to the persisted items
IF logger->log_contains_error( ).                     " queries see the persisted history
  ...
ENDIF.
logger->save_application_log( ).                      " updates the same log
```

The loaded logger is registered under the log's own object / subobject / external id, so a
later `get_instance( )` with that key returns it. Persisted items become internal log
entries with the item's severity, text and T100 key; their `item` reference and `context`
stay initial. The severity is read like every other entry's: in upper case, and a blank or
unknown severity becomes information. A log that was saved without entries loads as an empty logger. After
`reset_appl_log( )` the new log keeps the expiry date of the loaded one, or gets the default
retention from today when that is later. Loading a log
that is still held by a live logger in the session — same handle or same key — raises
`already_active` (`free( )` it first); an unknown handle raises `error_in_loading`; a
negative `trim_limit` raises `invalid_trim_limit` before the database is read.

`load( )` locks the log for the session, until `free( )`, until `reset_appl_log( )` replaces
it, or until the session ends. The lock is taken before the entries are read, so what
another session saved last is part of the history. A log that another session holds —
because it loaded the log, or because it created and saved it and still writes to it —
raises `log_locked`;
`previous` names the user who holds it. Without the lock both sessions save successfully,
and the later save replaces the entries the earlier one added (measured on S/4HANA 2025
FPS01). The Application Log does not check the lock when it saves, so the lock protects
only writers that take it. `load( handle, lock = abap_false )` loads without the lock, for
callers that make sure of one writer at a time themselves.

```abap
TRY.
    DATA(logger) = zcl_cloud_logger=>load( handle ).
  CATCH zcx_cloud_logger_error INTO DATA(error).
    IF error->if_t100_message~t100key = zcx_cloud_logger_error=>log_locked.
      " another session is writing to this log: retry later
    ENDIF.
ENDTRY.
```

### Reset, merge, free

```abap
logger->reset_appl_log( ).                     " fresh log, same instance and configuration
logger->reset_appl_log( abap_true ).           " also delete the persisted log

logger->merge_logs( other_logger ).            " copies entries and trail, other stays unchanged

logger->free( ).                               " deregisters, unlocks; any further write raises instance_released
```

* `reset_appl_log( )` creates the fresh log first. If that fails, the old log is untouched,
  in memory and on the database. A delete the database refuses (never saved, missing
  authorization, *keep until expiry*) goes to the internal error trail and does not stop the
  reset.
* `merge_logs( )` once per source: nothing is de-duplicated, a second merge of the same
  logger appends its entries again. Merging a fake or a released logger copies the internal
  entries only — there are no Application Log items to copy. The same happens when the
  Application Log refuses the items: `log_contains_error( )` still sees the merged errors,
  and the refusal is in the internal error trail.
* `free( )` deletes nothing from the database. Call it after the commit that follows a save.

### Internal error trail

Problems the logger swallows on purpose (failed emergency mirror, unresolvable message text,
refused lock after a save, failed delete during reset) are not lost:

```abap
LOOP AT logger->get_internal_errors( ) INTO DATA(problem).
  ...  " problem-timestamp, problem-method, problem-error_text
ENDLOOP.
logger->clear_internal_errors( ).
```

The trail is capped at `trim_limit` entries (default 100, oldest evicted first);
`trim_limit = 0` in `get_instance( )` and `load( )`, or `without_trail` in `create( )`,
switches the trail off. A save of a logger that does not persist leaves one entry in total,
not one per call, so it cannot push real problems out.

### High volume

Every entry is kept twice while the logger lives: as an Application Log item and as a row of
the internal log (`get_messages( )` copies that table). For jobs that log hundreds of
thousands of lines, save and reset per batch — `save_application_log( )` then
`reset_appl_log( )` — instead of holding one log for the whole run, and keep `trim_limit`
at its default. `reset_appl_log( )` and `free( )` release the old log from Application Log
memory (`if_bali_log~release_memory`), so the batches do not pile up there. A reference you
took from `get_log_handle( )` before is dead after that. `get_messages_flat( )` renders
every entry, so call it once, not per line. When only the problems matter, pass
`min_severity` to the getters: `get_messages_rap( 'E' )` creates message objects for the
errors, not for all entries.
`log_contains_error( )`, `log_contains_warning( )` and `get_message_count( )` are constant
time, so asking after every document is fine.

`zcl_cloud_logger_benchmark` (F9) measures adding, rendering, counting, saving and deleting
`entries` entries on your system and checks the emergency-log mirror; raise the constant to
find your limit. After each run it prints the internal error trail, so a delete or a mirror
that was refused shows as such instead of as a fast step. Watch memory from outside
(SM04 / SM50) — the memory utilities are not released for ABAP Cloud.

Measured on S/4HANA 2023 FPS03 (on-premise, 2026-09-17), 20,000 entries, every 10th an error:

| Step | Time | Per entry |
|---|---|---|
| `log_string_add` × 20,000 | 0.46 s | 0.023 ms |
| `get_messages_flat( )` (20,000 lines) | 0.016 s | 0.001 ms |
| `get_message_count( 'E' )` | 0.002 s | — |
| `save_application_log( )` + `COMMIT WORK` | 0.058 s | 0.003 ms |
| `reset_appl_log( abap_true )` + `COMMIT WORK` | 0.010 s | — |

Emergency-log mirror: 3 entries, 0 internal errors, visible in SLG1 without a commit. At these numbers the in-memory copy is
not the bottleneck for typical jobs; save-and-reset per batch remains the advice for runs
that keep hundreds of thousands of entries alive at once.

## API overview

| Group | Methods |
|---|---|
| Instance | `zcl_cloud_logger=>create( config )`, `zcl_cloud_logger=>get_instance( )`, `zcl_cloud_logger=>load( handle )`, `free( )`, `reset_appl_log( )`, `merge_logs( )` |
| Short calls (`zif_cloud_log`) | `error`, `warning`, `info`, `success` |
| Add | `log_string_add`, `log_message_add`, `log_syst_add`, `log_exception_add`, `log_bapiret2_structure_add`, `log_bapiret2_table_add`, `log_data_add` |
| Context / timer | `set_context`, `clear_context`, `start_timer`, `stop_timer` |
| Query | `log_is_empty`, `log_contains_messages`, `log_contains_error`, `log_contains_warning`, `get_message_count`, `search_message` |
| Read | `get_messages`, `get_messages_flat`, `get_messages_as_bapiret2`, `get_messages_rap`, `get_handle`, `get_log_handle` |
| RAP messages in | `zcx_cloud_logger_message=>symsg_from_message( )`, then `log_message_add` |
| Persist / show | `save_application_log`, `display( viewer )` |
| Diagnostics | `get_internal_errors`, `clear_internal_errors`, `zif_cloud_logger=>c_version` |
| Testing | `zcl_cloud_logger_fake` — in-memory implementation of both interfaces for consumer tests |

Every public method is documented with ABAP Doc; hover in ADT for parameters and behaviour.

## Errors

All failures surface as `zcx_cloud_logger_error`. Check `if_t100_message~t100key` against
the class constants:

| textid | Message | When |
|---|---|---|
| `error_in_creation` | 003 | `cl_bali_log` refused to create the log or header (e.g. unknown log object, or one the logger may not use, see [Installation](#installation)); `previous` has the reason |
| `object_required` | 006 | no Application Log object was passed |
| `invalid_trim_limit` | 008 | negative `trim_limit`, in `create( )`, `get_instance( )` and `load( )` |
| `invalid_retention` | 013 | negative `retention_days` in `create( )` |
| `config_mismatch` | 007 | an instance with the same key exists with different settings |
| `error_in_logging` | 004 | the Application Log rejected an entry (for a BAPIRET2 table: the first rejected row, raised after all rows) |
| `error_release` | 002 | `cl_bali_log_db` could not save the log |
| `error_in_emergency_log` | 005 | the XCO emergency log could not be created |
| `instance_released` | 009 | writing method called after `free( )` |
| `error_in_loading` | 010 | `load( )` found no log for the handle (`log_handle` names it) |
| `already_active` | 011 | `load( )` for a log still held by a live logger in this session (same handle or key) |
| `log_locked` | 012 | `load( )` for a log that another session holds locked, or a further `save_application_log( )` of such a log (`log_handle` names it, `previous` the holder) |

The original `cx_bali_runtime` / XCO exception is chained in `previous`, and `log_object`
names the Application Log object concerned; the message texts show it as `&1`.

## Viewers

`display( viewer )` hands the logger to any implementation of `zif_cloud_logger_viewer`
(one method: `view( logger )`).

* `zcl_cloud_logger_view_console` – writes header, entries and internal error trail to an
  `if_oo_adt_classrun_out` console.
* Your own – e.g. an ALV popup on an SAP GUI system, a Fiori app or a monitoring endpoint.
  `get_messages( )` and `get_messages_flat( )` give you the data in table form.

## Testing code that uses the logger

Depend on `zif_cloud_log` (or `zif_cloud_logger`), not on the class, and inject it:

```abap
CLASS zcl_import DEFINITION PUBLIC FINAL CREATE PUBLIC.
  PUBLIC SECTION.
    METHODS constructor IMPORTING logger TYPE REF TO zif_cloud_log.
  ...
ENDCLASS.
```

In the test, inject `zcl_cloud_logger_fake`: an in-memory implementation of both
interfaces that never writes an Application Log. Fluent methods return the fake, the query
methods work on what was logged, saves and resets are counted, and the released-instance
contract is mimicked.

The fake is held to the real logger by a contract test: the same scenarios run against both,
and entries, flat lines, BAPIRET2 and RAP conversions, counts and searches must be equal.
Severities, BAPIRET2 rows, exception keys and free text go through the same code in both.
What the fake does not have: an Application Log (`get_handle( )` and `get_log_handle( )` stay
initial), a clock (`user_name`, `date` and `time` of an entry stay initial, the timer reports
0.000 seconds) and translations (its own diagnostic texts are English).

```abap
METHOD given_missing_price_then_error_logged.
  DATA(logger) = NEW zcl_cloud_logger_fake( ).
  DATA(cut)    = NEW zcl_import( logger ).

  cut->import( order_without_price ).

  cl_abap_unit_assert=>assert_equals( act = logger->zif_cloud_logger~log_contains_error( )
                                      exp = abap_true
                                      msg = `A missing price must be logged as error` ).
  cl_abap_unit_assert=>assert_equals( act = logger->save_calls
                                      exp = 1
                                      msg = `The log must be saved once` ).
ENDMETHOD.
```

`cl_abap_testdouble=>create( 'zif_cloud_logger' )` works as well when you need to script
specific return values. The library's own tests show that style with hand-written doubles
for the two internal seams (`zif_cloud_logger_system`, `zif_cloud_logger_persistence`).

## Design

* **Owned or shared.** `create( )` hands out a logger that belongs to its caller.
  `get_instance( )` is a multiton: one instance per object / subobject / external id, created
  lazily, kept in a registry of its own (`lcl_registry`), removed by `free( )`. A released
  instance is dead: writes raise `instance_released`, queries return empty results.
* **One configuration, one way in.** All three factory methods build a logger from the same
  structure, `zif_cloud_log=>configuration`. Every `log_*` method turns its input into a
  draft and hands it to one private method, which writes the Application Log item, the
  internal entry and the emergency mirror and puts `SY-MSG*` back.
* **One writer per log.** The log is locked from the first save, or before `load( )` reads
  its entries. The lock comes after the first save, not before: until then no other session
  can know the log.
* **Two seams.** All environment access (date, time, time stamp, user, `sy-msg*`) goes
  through `zif_cloud_logger_system`; all database access — saving, loading, deleting and the
  emergency log — through `zif_cloud_logger_persistence`. Production defaults are injected
  by the constructor; the tests inject fixed-clock and spy doubles, so the unit tests never
  touch the database or a real clock.
* **One place for conversions.** Severity normalization, the split of free text into message
  variables, the T100 key of an exception or a RAP message, the chain of previous
  exceptions, the flat and BAPIRET2 renderings and the search comparison live in
  `zcl_cloud_logger_conversion`, pure functions used by the logger and by the fake.
* **Never bring the caller down.** Problems inside the logger (emergency mirror, text
  resolution, a lock refused after a save, delete during reset) are recorded in the internal
  error trail instead of raised. Problems in the Application Log API itself are raised,
  wrapped.
* **Strategy for output.** The logger knows nothing about UIs; viewers implement
  `zif_cloud_logger_viewer`.
* **Clean ABAP.** No Hungarian notation, final classes, ≤ 3 parameters where the API
  allows it (`get_instance` is the documented exception), ABAP Doc on every public element.
  Clean Core: released APIs only, checked by abaplint with the `steampunk-2305-api` snapshot.

## Development

The repository runs off-stack without an SAP system:

```bash
npm ci
npm run lint     # abaplint, full rule set curated to Clean ABAP, language version Cloud
npm test         # transpiles to JavaScript and runs the ABAP Unit tests on Node.js
```

GitHub Actions runs both on every push and pull request. Some things only the real compiler
catches; see [CONTRIBUTING.md](CONTRIBUTING.md) for the list and for the pull-request
checklist.

## Quality and verification

| Check | Result | Where |
|---|---|---|
| ABAP Unit | 350 tests, all green | ADT on S/4HANA 2025 FPS01, 2026-12-22; off-stack on every commit (all 350, none skipped) |
| ATC, variant `ABAP_CLOUD_READINESS` | 0 findings | ADT on S/4HANA 2025 FPS01, 2026-12-22 |
| ATC, variant `S4HANA_READINESS_2023` | 0 findings | ADT on S/4HANA 2023 FPS03, 2026-09-16 |
| abaplint, 178 rules, language version Cloud, API snapshot `steampunk-2305-api` | 0 findings | [GitHub Actions](https://github.com/greltel/abap-cloud-logger/actions/workflows/ci.yml) |

Verified on:

| System | Status |
|---|---|
| SAP S/4HANA 2025 FPS01, ABAP for Cloud Development | verified with 2.7.0: ABAP Unit, ATC, and a system check of the locks between two sessions, the load order and `SY-MSG*`; with 2.6.0 also an exception chain in the Application Log and in the emergency log |
| SAP S/4HANA 2023 FPS03 on-premise, ABAP for Cloud Development | verified up to 2.4.1 |
| SAP BTP ABAP Environment | not yet verified — a pull and an ABAP Unit run on a BTP system would be a welcome contribution ([issue template](.github/ISSUE_TEMPLATE/bug_report.yml)) |
| SAP S/4HANA Cloud Public Edition | not yet verified |

The library uses released APIs only; the checks above are what backs that statement, and the
table says exactly where it has been run.

## Changelog and roadmap

The version history lives in [CHANGELOG.md](CHANGELOG.md). Planned:

* Asynchronous saving via the Background Processing Framework for high-volume scenarios.
* A RAP service and Fiori dashboard for log analysis.

Issues and pull requests are welcome.

## License and author

[MIT](LICENSE). Created and maintained by [George Drakos](https://www.linkedin.com/in/george-drakos/).
