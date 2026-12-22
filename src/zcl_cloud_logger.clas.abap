"! <p class="shorttext synchronized" lang="en">Cloud Logger Main</p>
"! Implementation of {@link zif_cloud_logger} and {@link zif_cloud_log} on top of
"! {@link cl_bali_log}. {@link zcl_cloud_logger.METH:get_instance} shares one
"! instance per object / subobject / external id within the session,
"! {@link zcl_cloud_logger.METH:create} hands out a logger that belongs to its
"! caller alone.
"! Environment and database access go through {@link zif_cloud_logger_system}
"! and {@link zif_cloud_logger_persistence}, so the class is unit-testable
"! without a clock or a database. Severities, free text, exception keys and
"! searches are handled by {@link zcl_cloud_logger_conversion}, which the test
"! double {@link zcl_cloud_logger_fake} uses as well.
CLASS zcl_cloud_logger DEFINITION
  PUBLIC
  FINAL
  CREATE PRIVATE.

  PUBLIC SECTION.
    INTERFACES zif_cloud_logger.
    INTERFACES zif_cloud_log.

    ALIASES clear_internal_errors        FOR zif_cloud_logger~clear_internal_errors.
    ALIASES get_internal_errors          FOR zif_cloud_logger~get_internal_errors.
    ALIASES c_default_message_attributes FOR zif_cloud_logger~c_default_message_attributes.
    ALIASES c_message_type               FOR zif_cloud_logger~c_message_type.
    ALIASES c_select_options             FOR zif_cloud_logger~c_select_options.
    ALIASES free                         FOR zif_cloud_logger~free.
    ALIASES get_handle                   FOR zif_cloud_logger~get_handle.
    ALIASES get_log_handle               FOR zif_cloud_logger~get_log_handle.
    ALIASES get_messages                 FOR zif_cloud_logger~get_messages.
    ALIASES get_messages_as_bapiret2     FOR zif_cloud_logger~get_messages_as_bapiret2.
    ALIASES get_messages_flat            FOR zif_cloud_logger~get_messages_flat.
    ALIASES get_messages_rap             FOR zif_cloud_logger~get_messages_rap.
    ALIASES get_message_count            FOR zif_cloud_logger~get_message_count.
    ALIASES log_bapiret2_structure_add   FOR zif_cloud_logger~log_bapiret2_structure_add.
    ALIASES log_bapiret2_table_add       FOR zif_cloud_logger~log_bapiret2_table_add.
    ALIASES log_contains_error           FOR zif_cloud_logger~log_contains_error.
    ALIASES log_contains_messages        FOR zif_cloud_logger~log_contains_messages.
    ALIASES log_contains_warning         FOR zif_cloud_logger~log_contains_warning.
    ALIASES log_data_add                 FOR zif_cloud_logger~log_data_add.
    ALIASES log_exception_add            FOR zif_cloud_logger~log_exception_add.
    ALIASES log_is_empty                 FOR zif_cloud_logger~log_is_empty.
    ALIASES log_message_add              FOR zif_cloud_logger~log_message_add.
    ALIASES log_string_add               FOR zif_cloud_logger~log_string_add.
    ALIASES log_syst_add                 FOR zif_cloud_logger~log_syst_add.
    ALIASES merge_logs                   FOR zif_cloud_logger~merge_logs.
    ALIASES reset_appl_log               FOR zif_cloud_logger~reset_appl_log.
    ALIASES save_application_log         FOR zif_cloud_logger~save_application_log.
    ALIASES search_message               FOR zif_cloud_logger~search_message.
    ALIASES bapiret2_messages            FOR zif_cloud_logger~bapiret2_messages.
    ALIASES flat_message                 FOR zif_cloud_logger~flat_message.
    ALIASES flat_messages                FOR zif_cloud_logger~flat_messages.
    ALIASES logger_instance              FOR zif_cloud_logger~t_logger_instance.
    ALIASES logger_instances_type        FOR zif_cloud_logger~logger_instances.
    ALIASES log_messages_type            FOR zif_cloud_logger~log_messages.
    ALIASES rap_messages                 FOR zif_cloud_logger~rap_messages.

    TYPES:
      "! What a logger needs from outside; the factory methods hand in the
      "! production objects, tests hand in doubles
      BEGIN OF collaborators,
        "! Date, time, user and SY-MSG*
        system      TYPE REF TO zif_cloud_logger_system,
        "! Database access, the emergency log included
        persistence TYPE REF TO zif_cloud_logger_persistence,
      END OF collaborators.

    "! <p class="shorttext synchronized" lang="en">Get or create the multiton logger instance</p>
    "!
    "! <p>Clean ABAP rule #2366: this factory intentionally exposes &gt; 3 optional
    "! parameters. They are genuinely independent configuration switches and the
    "! per-parameter IS SUPPLIED semantics drive the config-conflict detection;
    "! collapsing them into a single structure would lose that distinction and
    "! break the public API. Documented, accepted deviation.</p>
    "!
    "! @parameter enable_emergency_log   | abap_true mirrors every entry into a second, immediately
    "!                                     persisted log via XCO BAL (best-effort, one commit on a
    "!                                     second connection per entry, see README)
    "! @parameter object                 | Application Log object (BAL); always required - the
    "!                                     Application Log accepts no header without it
    "! @parameter subobject              | Application Log subobject
    "! @parameter ext_number             | External ID; also part of the multiton key
    "! @parameter db_save                | abap_true persists on save_application_log; abap_false makes save a no-op
    "! @parameter expiry_date            | Log expiry date (default = today + c_default_expiry_days). Pass the
    "!                                     same date on every call for a key: a date computed from today
    "!                                     changes at midnight and is a config conflict then. For a
    "!                                     retention in days use {@link zcl_cloud_logger.METH:create}
    "! @parameter trim_limit             | Max trail entries, FIFO (default 100; 0 = no trail; negative raises,
    "!                                     also when the key is already in use)
    "! @parameter result                 | Shared logger for the object / subobject / ext_number key
    "! @raising   zcx_cloud_logger_error | Invalid value, config conflict with an existing instance,
    "!                                     or creation failure
    CLASS-METHODS get_instance
      IMPORTING enable_emergency_log TYPE abap_boolean                          DEFAULT abap_false
                !object              TYPE cl_bali_header_setter=>ty_object      OPTIONAL
                subobject            TYPE cl_bali_header_setter=>ty_subobject   OPTIONAL
                ext_number           TYPE cl_bali_header_setter=>ty_external_id OPTIONAL
                db_save              TYPE abap_boolean                          DEFAULT abap_true
                expiry_date          TYPE xsddate_d                             OPTIONAL
                trim_limit           TYPE i DEFAULT zif_cloud_logger=>c_default_trim_limit
      RETURNING VALUE(result)        TYPE REF TO zif_cloud_logger
      RAISING   zcx_cloud_logger_error.

    "! <p class="shorttext synchronized" lang="en">Create a logger that belongs to the caller</p>
    "!
    "! <p>The logger is not shared: every call creates a new one, also for the same
    "! object, subobject and external id, and <em>get_instance( )</em> does not
    "! know it. Nobody else can free it, reset it or write to it. The caller
    "! passes it on to whoever has to log, and calls <em>free( )</em> at the end.</p>
    "!
    "! <p>An initial field of the configuration means the default, so
    "! <em>VALUE #( object = 'ZMYAPP' retention_days = 30 )</em> is complete.</p>
    "!
    "! @parameter config                 | Configuration, see {@link zif_cloud_log.TYPE:configuration}
    "! @parameter result                 | New logger, owned by the caller
    "! @raising   zcx_cloud_logger_error | No object (object_required), negative trim_limit or
    "!                                     retention_days (invalid_trim_limit, invalid_retention),
    "!                                     or creation failure
    CLASS-METHODS create
      IMPORTING config        TYPE zif_cloud_log=>configuration
      RETURNING VALUE(result) TYPE REF TO zif_cloud_log
      RAISING   zcx_cloud_logger_error.

    "! <p class="shorttext synchronized" lang="en">Attach to a persisted Application Log</p>
    "!
    "! <p>Loads the log with the given handle from the database and returns a logger
    "! that continues writing to it: the persisted items become internal log
    "! entries (their <em>item</em> and <em>context</em> stay initial, date and
    "! time are UTC, as the Application Log stores them), further
    "! <em>log_*</em> calls append, <em>save_application_log( )</em> updates the
    "! same log. A log that was saved without entries loads empty. After
    "! <em>reset_appl_log( )</em> the new log keeps the expiry date of the loaded
    "! one, or gets the default retention from today when that is later. The instance is
    "! registered under the log's own object / subobject / external id, so
    "! <em>get_instance( )</em> with that key returns it. Loaded loggers always
    "! persist (db_save) and never mirror to an emergency log. Reading needs the
    "! display authorization for the log object (S_APPL_LOG, activity 03).</p>
    "!
    "! <p>By default the log is locked for this session, until <em>free( )</em>, until
    "! <em>reset_appl_log( )</em> replaces it, or until the session ends. The lock
    "! is taken before the items are read, so the logger knows everything that was
    "! saved. A log that another session holds raises <em>log_locked</em>; a logger
    "! that created its log holds it from the first save on. Without the lock, two
    "! sessions that load the same log both save successfully, and the later save
    "! replaces the entries of the earlier one. The Application Log does not check
    "! the lock when it saves: only loggers that take it are kept apart.</p>
    "!
    "! @parameter handle                 | Application Log handle (BALLOGHNDL) of a saved log
    "! @parameter trim_limit             | Max trail entries, FIFO (default 100; 0 = no trail; negative raises)
    "! @parameter lock                   | abap_true (default) locks the log for this session;
    "!                                     abap_false loads it without a lock, for one writer at a time
    "! @parameter result                 | Logger attached to the persisted log
    "! @raising   zcx_cloud_logger_error | Negative trim_limit (invalid_trim_limit), no log with this
    "!                                     handle (error_in_loading), a logger with the same handle
    "!                                     or key is active (already_active), or another session
    "!                                     holds the lock (log_locked)
    CLASS-METHODS load
      IMPORTING handle        TYPE balloghndl
                trim_limit    TYPE i            DEFAULT zif_cloud_logger=>c_default_trim_limit
                !lock         TYPE abap_boolean DEFAULT abap_true
      RETURNING VALUE(result) TYPE REF TO zif_cloud_logger
      RAISING   zcx_cloud_logger_error.

    "! <p class="shorttext synchronized" lang="en">Initialize a logger instance</p>
    "!
    "! <p>Public so that CREATE PRIVATE governs instantiation instead of the
    "! constructor's visibility (Clean ABAP). Production code goes through the
    "! factory methods; tests (local friends) inject doubles.</p>
    "!
    "! @parameter config                 | Configuration, see {@link zif_cloud_log.TYPE:configuration}
    "! @parameter collaborators          | System and database access, both required
    "! @parameter loaded_log             | A log read back from the database: the instance attaches to
    "!                                     it instead of creating a new Application Log (see load)
    "! @raising   zcx_cloud_logger_error | Invalid configuration or creation failure
    METHODS constructor
      IMPORTING config        TYPE zif_cloud_log=>configuration
                collaborators TYPE collaborators
                loaded_log    TYPE zif_cloud_logger_persistence=>loaded_log OPTIONAL
      RAISING   zcx_cloud_logger_error.

  PRIVATE SECTION.
    TYPES:
      BEGIN OF severity_count,
        type    TYPE symsgty,
        entries TYPE i,
      END OF severity_count.
    TYPES severity_counts TYPE HASHED TABLE OF severity_count WITH UNIQUE KEY type.

    TYPES:
      " One entry on its way into the log, as the log_* methods hand it to write_entry( )
      BEGIN OF draft,
        " Severity; for a T100 message and an exception with T100 key also key and variables
        symsg       TYPE symsg,
        " The free text; for a T100 message the text to take when it cannot be resolved
        text        TYPE string,
        " Bound for an exception only
        exception   TYPE REF TO cx_root,
        " An exception that another one was raised with: XCO writes it to the
        " emergency log together with that one
        is_previous TYPE abap_boolean,
      END OF draft.

    CONSTANTS seconds_per_day   TYPE i VALUE 86400.
    " YYYYMMDDhhmmss DIV / MOD this value separates the date from the time part
    CONSTANTS time_part_divisor TYPE i VALUE 1000000.

    DATA config             TYPE zif_cloud_log=>configuration.
    DATA system             TYPE REF TO zif_cloud_logger_system.
    DATA persistence        TYPE REF TO zif_cloud_logger_persistence.
    DATA user_name          TYPE syuname.
    DATA log_handle         TYPE REF TO if_bali_log.
    " Expiry date of the Application Log this instance holds right now
    DATA effective_expiry   TYPE d.
    DATA log_messages       TYPE log_messages_type.
    " Entries per severity, kept in step with log_messages so the queries need no scan
    DATA counts             TYPE severity_counts.
    DATA internal_errors    TYPE zif_cloud_logger=>internal_errors.
    DATA context            TYPE string.
    DATA timer_start        TYPE timestampl.
    " abap_true while the persistence holds an emergency log for the current main log
    DATA emergency_log_open TYPE abap_boolean.
    " abap_true once the log is on the database, where other sessions can load it
    DATA is_persisted       TYPE abap_boolean.
    " abap_true while this instance holds the lock of its log
    DATA lock_held          TYPE abap_boolean.
    " abap_true once the trail has told that saving is switched off
    DATA no_op_recorded     TYPE abap_boolean.
    DATA released           TYPE abap_boolean.

    CLASS-METHODS check_configuration
      IMPORTING config TYPE zif_cloud_log=>configuration
      RAISING   zcx_cloud_logger_error.

    " The objects production loggers work with
    CLASS-METHODS production_collaborators
      RETURNING VALUE(result) TYPE collaborators.

    " load( ) with the collaborators handed in, so tests can load without a
    " database. Puts SY-MSG* of the caller back on every way out
    CLASS-METHODS load_from
      IMPORTING handle        TYPE balloghndl
                config        TYPE zif_cloud_log=>configuration
                collaborators TYPE collaborators
      RETURNING VALUE(result) TYPE REF TO zif_cloud_logger
      RAISING   zcx_cloud_logger_error.

    " Header, lock, items - in this order: what another session saves before the
    " lock is granted must be part of what is read
    CLASS-METHODS attached_logger
      IMPORTING handle        TYPE balloghndl
                config        TYPE zif_cloud_log=>configuration
                collaborators TYPE collaborators
      RETURNING VALUE(result) TYPE REF TO zcl_cloud_logger
      RAISING   zcx_cloud_logger_error.

    " Header of a persisted log that no logger of this session holds yet. The
    " caller releases the log
    CLASS-METHODS header_of_free_log
      IMPORTING handle        TYPE balloghndl
                persistence   TYPE REF TO zif_cloud_logger_persistence
      RETURNING VALUE(result) TYPE zif_cloud_logger_persistence=>loaded_log
      RAISING   zcx_cloud_logger_error.

    CLASS-METHODS lock_or_release
      IMPORTING handle      TYPE balloghndl
                header      TYPE zif_cloud_logger_persistence=>loaded_log
                persistence TYPE REF TO zif_cloud_logger_persistence
      RAISING   zcx_cloud_logger_error.

    CLASS-METHODS complete_log
      IMPORTING handle        TYPE balloghndl
                persistence   TYPE REF TO zif_cloud_logger_persistence
      RETURNING VALUE(result) TYPE zif_cloud_logger_persistence=>loaded_log
      RAISING   zcx_cloud_logger_error.

    " This instance with its effective configuration, as the registry keeps it
    METHODS registry_entry
      RETURNING VALUE(result) TYPE zif_cloud_logger=>t_logger_instance.

    METHODS attach_to
      IMPORTING loaded_log TYPE zif_cloud_logger_persistence=>loaded_log.

    " Creates the Application Log and, on request, its emergency log. When one of
    " them fails, nothing stays behind in Application Log memory
    METHODS start_log
      RAISING zcx_cloud_logger_error.

    " Entries the internal error trail may have, 0 for no trail
    METHODS trail_limit
      RETURNING VALUE(result) TYPE i.

    " Guards every writing method: a released instance is a caller bug, not a silent no-op
    METHODS ensure_active
      RAISING zcx_cloud_logger_error.

    " Expiry of a log created now: the configured date, else today plus the
    " retention - or the date of the log this instance holds, when that is later
    METHODS default_expiry
      RETURNING VALUE(result) TYPE d.

    " A new, empty Application Log with the header of this logger
    METHODS create_log
      IMPORTING expiry        TYPE d
      RETURNING VALUE(result) TYPE REF TO if_bali_log
      RAISING   zcx_cloud_logger_error.

    " A message without message class is no T100 message: the variables are all
    " there is, and they are logged as free text. Without variables it says
    " nothing and is ignored, which covers the initial structure too
    METHODS log_variables_as_text
      IMPORTING symsg TYPE symsg
      RAISING   zcx_cloud_logger_error.

    " The one way into the log for every kind of entry: Application Log item,
    " internal entry, emergency log. Puts SY-MSG* of the caller back on every way
    " out: the Application Log and XCO work with message statements of their own,
    " and the caller may still need the message that was there before
    " (MESSAGE ... INTO, log, RAISE ... USING MESSAGE)
    METHODS write_entry
      IMPORTING draft TYPE draft
      RAISING   zcx_cloud_logger_error.

    METHODS item_of
      IMPORTING draft         TYPE draft
      RETURNING VALUE(result) TYPE REF TO if_bali_item_setter.

    " Text of the internal entry, never cut
    METHODS text_of
      IMPORTING draft         TYPE draft
      RETURNING VALUE(result) TYPE string.

    " Best-effort copy into the emergency log; a failure goes to the internal
    " error trail. Abandon and terminate become error, the highest severity there
    METHODS mirror
      IMPORTING draft TYPE draft.

    METHODS emergency_message_of
      IMPORTING draft         TYPE draft
      RETURNING VALUE(result) TYPE symsg.

    " Adds an entry to the internal log, stamping context, user, date and time
    METHODS record_entry
      IMPORTING entry TYPE zif_cloud_logger=>t_log_messages.

    METHODS count_entry
      IMPORTING !type TYPE symsgty.

    METHODS count_entries
      IMPORTING entries TYPE zif_cloud_logger=>log_messages.

    METHODS count_of
      IMPORTING !type         TYPE symsgty
      RETURNING VALUE(result) TYPE i.

    " Resolves the T100 text; never raises. A message that cannot be resolved
    " falls back to the given text, else to the raw message components
    METHODS resolve_message_text
      IMPORTING symsg         TYPE symsg
                fallback      TYPE string OPTIONAL
      RETURNING VALUE(result) TYPE string.

    " Prefixes the sticky context, if any
    METHODS apply_context
      IMPORTING !text         TYPE string
      RETURNING VALUE(result) TYPE string.

    " Opens the emergency log for the current main log, if one was asked for
    METHODS open_emergency_log
      RAISING zcx_cloud_logger_error.

    " After a reset the emergency log is opened again; a failure is only trailed
    METHODS reopen_emergency_log.

    METHODS delete_from_database.

    " Removes a log from Application Log memory - dropping the reference frees nothing
    CLASS-METHODS release_from_memory
      IMPORTING !log TYPE REF TO if_bali_log.

    " Entries read from the database were written by any program: their severity is
    " brought to the form every other entry has (upper case; blank or unknown: I)
    METHODS normalized_entries
      IMPORTING entries       TYPE zif_cloud_logger=>log_messages
      RETURNING VALUE(result) TYPE zif_cloud_logger=>log_messages.

    " Locks the log against other sessions, unless it is locked already or the
    " configuration says not to
    METHODS take_lock
      RAISING cx_bali_runtime.

    " A log that is on the database may have been loaded elsewhere in the
    " meantime: it is only saved again under the lock
    METHODS require_lock
      RAISING zcx_cloud_logger_error.

    " After the first save. The save went well, so a refused lock does not raise:
    " it goes to the trail, and the next save asks again
    METHODS lock_saved_log.

    " Releases the lock, if any; a failure goes to the internal error trail
    METHODS release_lock
      IMPORTING method_name TYPE string.

    " Tells once that saving is switched off. Callers may save in a loop, and a
    " note per call would push real problems out of the trail
    METHODS record_no_op.

    " Copies the Application Log items of the other logger; a refusal goes to the
    " internal error trail
    METHODS copy_items_from
      IMPORTING external_log TYPE REF TO zif_cloud_logger.

    " Records a swallowed problem; either an exception or a plain text is supplied
    METHODS record_internal_error
      IMPORTING method_name TYPE string
                !exception  TYPE REF TO cx_root OPTIONAL
                error_text  TYPE string         OPTIONAL.

    " log_string_add for the logger's own diagnostics; never propagates to the caller
    METHODS safe_log_string
      IMPORTING !string     TYPE string
                msgty       TYPE symsgty DEFAULT c_message_type-information
                caller_name TYPE string.

    METHODS trim_internal_errors.

    " Difference of two UTC packed time stamps in seconds, fractions included
    METHODS seconds_between
      IMPORTING started_at    TYPE timestampl
                stopped_at    TYPE timestampl
      RETURNING VALUE(result) TYPE tzntstmpl.

    " Date and time part of a UTC packed time stamp
    METHODS stamp_date
      IMPORTING stamp         TYPE timestampl
      RETURNING VALUE(result) TYPE d.

    METHODS stamp_time
      IMPORTING stamp         TYPE timestampl
      RETURNING VALUE(result) TYPE t.

ENDCLASS.


CLASS zcl_cloud_logger IMPLEMENTATION.

  METHOD get_instance.
    " An invalid value is reported as such, whether or not the key is already in use
    IF trim_limit < 0.
      RAISE EXCEPTION NEW zcx_cloud_logger_error( textid     = zcx_cloud_logger_error=>invalid_trim_limit
                                                  log_object = object ).
    ENDIF.

    DATA(registered) = lcl_registry=>entry_of( object     = object
                                               subobject  = subobject
                                               ext_number = ext_number ).

    IF registered-logger IS BOUND.
      " A supplied parameter that differs from the stored value is a configuration
      " conflict. Omitted parameters mean "no preference" and are compatible.
      DATA(mismatch) = xsdbool(
           (     db_save              IS SUPPLIED
             AND db_save              <> registered-db_save )
        OR (     enable_emergency_log IS SUPPLIED
             AND enable_emergency_log <> registered-enable_emergency_log )
        OR (     expiry_date          IS SUPPLIED
             AND expiry_date          IS NOT INITIAL
             AND expiry_date          <> registered-expiry_date )
        OR (     trim_limit           IS SUPPLIED
             AND trim_limit           <> registered-trim_limit ) ).

      IF mismatch = abap_true.
        RAISE EXCEPTION NEW zcx_cloud_logger_error( textid     = zcx_cloud_logger_error=>config_mismatch
                                                    log_object = object ).
      ENDIF.

      result = registered-logger.
      RETURN.
    ENDIF.

    DATA(logger) = NEW zcl_cloud_logger(
        config        = VALUE #( object               = object
                                 subobject            = subobject
                                 ext_number           = ext_number
                                 expiry_date          = expiry_date
                                 memory_only          = xsdbool( db_save = abap_false )
                                 enable_emergency_log = enable_emergency_log
                                 trim_limit           = trim_limit
                                 without_trail        = xsdbool( trim_limit = 0 ) )
        collaborators = production_collaborators( ) ).

    lcl_registry=>enter( logger->registry_entry( ) ).
    result = logger.
  ENDMETHOD.

  METHOD create.
    result = NEW zcl_cloud_logger( config        = config
                                   collaborators = production_collaborators( ) ).
  ENDMETHOD.

  METHOD production_collaborators.
    result = VALUE #( system      = NEW zcl_cloud_logger_system( )
                      persistence = NEW zcl_cloud_logger_persistence( ) ).
  ENDMETHOD.

  METHOD constructor.
    check_configuration( config ).

    me->config  = config.
    system      = collaborators-system.
    persistence = collaborators-persistence.
    user_name   = system->user_name( ).

    IF loaded_log-log IS BOUND.
      attach_to( loaded_log ).
    ELSE.
      start_log( ).
    ENDIF.
  ENDMETHOD.

  METHOD check_configuration.
    " The Application Log refuses a header without object, also for a log that is
    " never saved; reported here by name instead of as a creation failure
    IF config-object IS INITIAL.
      RAISE EXCEPTION NEW zcx_cloud_logger_error( textid = zcx_cloud_logger_error=>object_required ).
    ENDIF.

    IF config-trim_limit < 0.
      RAISE EXCEPTION NEW zcx_cloud_logger_error( textid     = zcx_cloud_logger_error=>invalid_trim_limit
                                                  log_object = config-object ).
    ENDIF.

    IF config-retention_days < 0.
      RAISE EXCEPTION NEW zcx_cloud_logger_error( textid     = zcx_cloud_logger_error=>invalid_retention
                                                  log_object = config-object ).
    ENDIF.
  ENDMETHOD.

  METHOD attach_to.
    " The persisted log is the log, its items are the history
    log_handle       = loaded_log-log.
    log_messages     = normalized_entries( loaded_log-entries ).
    effective_expiry = loaded_log-expiry_date.
    is_persisted     = abap_true.
    count_entries( log_messages ).
  ENDMETHOD.

  METHOD start_log.
    " Creating the log must not cost the caller the message in SY-MSG*, neither
    " when it works (MESSAGE ... INTO, then get_instance( )->log_syst_add( )) nor
    " when it fails (RAISE ... USING MESSAGE in the CATCH)
    DATA(caller_message) = system->current_message( ).

    TRY.
        effective_expiry = default_expiry( ).
        log_handle       = create_log( effective_expiry ).
        open_emergency_log( ).

      CATCH zcx_cloud_logger_error INTO DATA(error).
        release_from_memory( log_handle ).
        system->restore_message( caller_message ).
        RAISE EXCEPTION error.
    ENDTRY.

    system->restore_message( caller_message ).
  ENDMETHOD.

  METHOD load.
    result = load_from( handle        = handle
                        config        = VALUE #( without_lock  = xsdbool( lock = abap_false )
                                                 trim_limit    = trim_limit
                                                 without_trail = xsdbool( trim_limit = 0 ) )
                        collaborators = production_collaborators( ) ).
  ENDMETHOD.

  METHOD load_from.
    DATA(caller_message) = collaborators-system->current_message( ).

    TRY.
        DATA(logger) = attached_logger( handle        = handle
                                        config        = config
                                        collaborators = collaborators ).

      CATCH zcx_cloud_logger_error INTO DATA(error).
        collaborators-system->restore_message( caller_message ).
        RAISE EXCEPTION error.
    ENDTRY.

    collaborators-system->restore_message( caller_message ).
    lcl_registry=>enter( logger->registry_entry( ) ).
    result = logger.
  ENDMETHOD.

  METHOD attached_logger.
    " Checked before the database is read: an invalid value needs no round trip
    IF config-trim_limit < 0.
      RAISE EXCEPTION NEW zcx_cloud_logger_error( textid     = zcx_cloud_logger_error=>invalid_trim_limit
                                                  log_handle = handle ).
    ENDIF.

    DATA(persistence) = collaborators-persistence.
    DATA(header)      = header_of_free_log( handle      = handle
                                            persistence = persistence ).

    IF config-without_lock = abap_false.
      lock_or_release( handle      = handle
                       header      = header
                       persistence = persistence ).
    ENDIF.

    " The Application Log does not load a log that is in its memory already. The
    " lock belongs to the session and outlives the header
    release_from_memory( header-log ).

    DATA(loaded) = complete_log( handle      = handle
                                 persistence = persistence ).

    result = NEW zcl_cloud_logger( config        = VALUE #( BASE config
                                                            object     = loaded-object
                                                            subobject  = loaded-subobject
                                                            ext_number = loaded-external_id )
                                   collaborators = collaborators
                                   loaded_log    = loaded ).
    result->lock_held = xsdbool( config-without_lock = abap_false ).
  ENDMETHOD.

  METHOD header_of_free_log.
    " A log that is still held by a live logger cannot be loaded a second time -
    " the Application Log itself refuses it - so the session check comes first,
    " by handle, to report the real reason instead of a generic load failure.
    DATA(active) = lcl_registry=>entry_with_handle( handle ).

    IF active-logger IS BOUND.
      RAISE EXCEPTION NEW zcx_cloud_logger_error( textid     = zcx_cloud_logger_error=>already_active
                                                  log_object = active-log_object
                                                  log_handle = handle ).
    ENDIF.

    TRY.
        result = persistence->load_header( handle ).

      CATCH cx_bali_runtime INTO DATA(error).
        RAISE EXCEPTION NEW zcx_cloud_logger_error( textid     = zcx_cloud_logger_error=>error_in_loading
                                                    previous   = error
                                                    log_handle = handle ).
    ENDTRY.

    active = lcl_registry=>entry_of( object     = result-object
                                     subobject  = result-subobject
                                     ext_number = result-external_id ).

    IF active-logger IS BOUND.
      " The header is in memory by now and nobody will own it: give it back
      release_from_memory( result-log ).

      RAISE EXCEPTION NEW zcx_cloud_logger_error( textid     = zcx_cloud_logger_error=>already_active
                                                  log_object = result-object
                                                  log_handle = handle ).
    ENDIF.
  ENDMETHOD.

  METHOD lock_or_release.
    " The Application Log saves a loaded log over what another session saved in
    " the meantime, and it does not check locks when it saves: only the lock
    " keeps two writers of the same log apart
    TRY.
        persistence->lock_log( header-log ).

      CATCH cx_bali_runtime INTO DATA(error).
        release_from_memory( header-log ).

        RAISE EXCEPTION NEW zcx_cloud_logger_error( textid     = zcx_cloud_logger_error=>log_locked
                                                    previous   = error
                                                    log_object = header-object
                                                    log_handle = handle ).
    ENDTRY.
  ENDMETHOD.

  METHOD complete_log.
    TRY.
        result = persistence->load_log( handle ).

      CATCH cx_bali_runtime INTO DATA(error).
        " Header readable, items not: a lock taken before ends with the session,
        " there is no log left to give it back with
        RAISE EXCEPTION NEW zcx_cloud_logger_error( textid     = zcx_cloud_logger_error=>error_in_loading
                                                    previous   = error
                                                    log_handle = handle ).
    ENDTRY.
  ENDMETHOD.

  METHOD registry_entry.
    " The effective expiry, so a later caller who spells out the default
    " explicitly is not reported as a configuration conflict
    result = VALUE #( log_object           = config-object
                      log_subobject        = config-subobject
                      extnumber            = config-ext_number
                      db_save              = xsdbool( config-memory_only = abap_false )
                      enable_emergency_log = config-enable_emergency_log
                      expiry_date          = effective_expiry
                      trim_limit           = trail_limit( )
                      logger               = me ).
  ENDMETHOD.

  METHOD trail_limit.
    result = COND #( WHEN config-without_trail = abap_true
                     THEN 0
                     WHEN config-trim_limit = 0
                     THEN zif_cloud_logger=>c_default_trim_limit
                     ELSE config-trim_limit ).
  ENDMETHOD.

  METHOD write_entry.
    DATA(caller_message) = system->current_message( ).

    TRY.
        DATA(item) = item_of( draft ).

        log_handle->add_item( item ).

        record_entry( VALUE #( symsg   = draft-symsg
                               item    = item
                               message = text_of( draft ) ) ).

        mirror( draft ).

      CATCH cx_bali_runtime INTO DATA(error).
        system->restore_message( caller_message ).
        RAISE EXCEPTION NEW zcx_cloud_logger_error( textid     = zcx_cloud_logger_error=>error_in_logging
                                                    previous   = error
                                                    log_object = config-object ).
    ENDTRY.

    system->restore_message( caller_message ).
  ENDMETHOD.

  METHOD item_of.
    IF draft-exception IS BOUND.
      result = cl_bali_exception_setter=>create( severity  = draft-symsg-msgty
                                                 exception = draft-exception ).
    ELSEIF draft-symsg-msgid IS NOT INITIAL.
      result = cl_bali_message_setter=>create( severity   = draft-symsg-msgty
                                               id         = draft-symsg-msgid
                                               number     = draft-symsg-msgno
                                               variable_1 = draft-symsg-msgv1
                                               variable_2 = draft-symsg-msgv2
                                               variable_3 = draft-symsg-msgv3
                                               variable_4 = draft-symsg-msgv4 ).
    ELSE.
      result = cl_bali_free_text_setter=>create( severity = draft-symsg-msgty
                                                 text     = CONV #( apply_context( draft-text ) ) ).
    ENDIF.
  ENDMETHOD.

  METHOD text_of.
    IF draft-exception IS BOUND.
      result = draft-exception->get_text( ).
    ELSEIF draft-symsg-msgid IS NOT INITIAL.
      result = resolve_message_text( symsg    = draft-symsg
                                     fallback = draft-text ).
    ELSE.
      result = draft-text.
    ENDIF.
  ENDMETHOD.

  METHOD mirror.
    IF emergency_log_open = abap_false OR draft-is_previous = abap_true.
      RETURN.
    ENDIF.

    TRY.
        IF draft-exception IS BOUND.
          persistence->mirror_exception(
              exception = draft-exception
              severity  = zcl_cloud_logger_conversion=>emergency_severity( draft-symsg-msgty ) ).
        ELSE.
          persistence->mirror_message( emergency_message_of( draft ) ).
        ENDIF.

      CATCH cx_root INTO DATA(error).
        " The emergency log is best-effort and must never break the main flow;
        " the trail makes an "all mirrors failed" situation visible.
        record_internal_error( method_name = `mirror_to_emergency_log`
                               exception   = error ).
    ENDTRY.
  ENDMETHOD.

  METHOD emergency_message_of.
    " Free text goes as the carrier message: XCO's add_text has no severity, and an
    " emergency log where errors show as green is useless. With the context, like
    " the main item: the emergency log is read when the main log is gone, and must
    " say which document a line belongs to.
    result = COND #( WHEN draft-symsg-msgid IS NOT INITIAL
                     THEN draft-symsg
                     ELSE zcl_cloud_logger_conversion=>text_to_symsg(
                              text  = apply_context( draft-text )
                              msgty = draft-symsg-msgty ) ).

    result-msgty = zcl_cloud_logger_conversion=>emergency_severity( draft-symsg-msgty ).
  ENDMETHOD.

  METHOD zif_cloud_log~error.
    log_string_add( string = text
                    msgty  = c_message_type-error ).
    self = me.
  ENDMETHOD.

  METHOD zif_cloud_log~warning.
    log_string_add( string = text
                    msgty  = c_message_type-warning ).
    self = me.
  ENDMETHOD.

  METHOD zif_cloud_log~info.
    log_string_add( string = text
                    msgty  = c_message_type-information ).
    self = me.
  ENDMETHOD.

  METHOD zif_cloud_log~success.
    log_string_add( string = text
                    msgty  = c_message_type-success ).
    self = me.
  ENDMETHOD.

  METHOD zif_cloud_logger~log_string_add.
    self = me.
    ensure_active( ).

    write_entry( VALUE #( symsg = VALUE #( msgty = zcl_cloud_logger_conversion=>normalized_severity(
                                                       msgty    = msgty
                                                       fallback = c_default_message_attributes-type ) )
                          text  = string ) ).
  ENDMETHOD.

  METHOD zif_cloud_logger~log_message_add.
    self = me.
    ensure_active( ).

    IF symsg-msgid IS INITIAL.
      log_variables_as_text( symsg ).
      RETURN.
    ENDIF.

    " A message without a valid severity would be invisible to every log_contains_* query
    write_entry( VALUE #( symsg = VALUE #( BASE symsg
                                           msgty = zcl_cloud_logger_conversion=>normalized_severity(
                                                       msgty    = symsg-msgty
                                                       fallback = c_default_message_attributes-type ) ) ) ).
  ENDMETHOD.

  METHOD log_variables_as_text.
    DATA(variables) = zcl_cloud_logger_conversion=>variables_as_text( symsg ).

    IF variables IS NOT INITIAL.
      log_string_add( string = variables
                      msgty  = symsg-msgty ).
    ENDIF.
  ENDMETHOD.

  METHOD zif_cloud_logger~log_syst_add.
    " The system fields are read in exactly one place; an empty SY message is
    " ignored by log_message_add instead of producing a blank entry.
    self = log_message_add( system->current_message( ) ).
  ENDMETHOD.

  METHOD zif_cloud_logger~log_exception_add.
    self = me.
    ensure_active( ).

    IF exception IS NOT BOUND.
      RETURN.
    ENDIF.

    DATA(entry_severity) = zcl_cloud_logger_conversion=>normalized_severity( msgty    = severity
                                                                             fallback = c_message_type-error ).

    " The T100 key is kept, so that search, RAP and BAPIRET2 conversions see the
    " real message instead of free text
    write_entry( VALUE #( symsg     = zcl_cloud_logger_conversion=>symsg_from_exception(
                                          exception = exception
                                          severity  = entry_severity )
                          exception = exception ) ).

    IF include_previous = abap_false.
      RETURN.
    ENDIF.

    " The exception that was caught often only wraps the one that says what
    " went wrong: every exception of the chain gets an entry of its own. The
    " emergency log has them already: XCO writes the previous exceptions of
    " the exception it is given (seen on S/4HANA 2025 FPS01).
    LOOP AT zcl_cloud_logger_conversion=>previous_exceptions( exception ) INTO DATA(cause).
      write_entry( VALUE #( symsg       = zcl_cloud_logger_conversion=>symsg_from_exception(
                                              exception = cause
                                              severity  = entry_severity )
                            exception   = cause
                            is_previous = abap_true ) ).
    ENDLOOP.
  ENDMETHOD.

  METHOD zif_cloud_logger~log_bapiret2_structure_add.
    self = me.
    ensure_active( ).

    " BAPIs leave the type of a success message blank now and then
    DATA(severity) = zcl_cloud_logger_conversion=>normalized_severity( msgty    = bapiret2-type
                                                                       fallback = c_message_type-success ).

    IF bapiret2-id IS INITIAL.
      " No message class, no T100 message: the text of the BAPI is all there is.
      " A row without class and without text says nothing and is ignored.
      IF bapiret2-message IS NOT INITIAL.
        log_string_add( string = CONV #( bapiret2-message )
                        msgty  = severity ).
      ENDIF.
      RETURN.
    ENDIF.

    write_entry( VALUE #( symsg = VALUE #( msgty = severity
                                           msgid = bapiret2-id
                                           msgno = bapiret2-number
                                           msgv1 = bapiret2-message_v1
                                           msgv2 = bapiret2-message_v2
                                           msgv3 = bapiret2-message_v3
                                           msgv4 = bapiret2-message_v4 )
                          text  = CONV #( bapiret2-message ) ) ).
  ENDMETHOD.

  METHOD zif_cloud_logger~log_bapiret2_table_add.
    DATA first_error TYPE REF TO zcx_cloud_logger_error.

    self = me.
    ensure_active( ).

    LOOP AT bapiret2_t REFERENCE INTO DATA(row).
      DATA(severity) = zcl_cloud_logger_conversion=>normalized_severity( msgty    = row->type
                                                                         fallback = c_message_type-success ).

      IF zcl_cloud_logger_conversion=>reaches_severity( severity = severity
                                                        minimum  = min_severity ) = abap_true.
        TRY.
            log_bapiret2_structure_add( row->* ).

          CATCH zcx_cloud_logger_error INTO DATA(error).
            " One rejected row must not cost the caller the rows behind it
            IF first_error IS NOT BOUND.
              first_error = error.
            ENDIF.
        ENDTRY.
      ENDIF.
    ENDLOOP.

    IF first_error IS BOUND.
      RAISE EXCEPTION first_error.
    ENDIF.
  ENDMETHOD.

  METHOD zif_cloud_logger~log_data_add.
    self = me.
    ensure_active( ).

    TRY.
        log_string_add( string = xco_cp_json=>data->from_abap( data )->to_string( )
                        msgty  = msgty ).

      CATCH zcx_cloud_logger_error INTO DATA(not_logged).
        " Serialization and logging problems must not break the caller's chain;
        " they are logged as an error entry and, if even that fails, trailed.
        " Here the data was serialized and the log did not take the entry: the
        " error entry says that, not "serialization"
        safe_log_string( string      = not_logged->get_text( )
                         msgty       = c_message_type-error
                         caller_name = `log_data_add (fallback emit)` ).

      CATCH cx_root INTO DATA(not_serialized).
        safe_log_string( string      = |{ 'Error serializing data to JSON:'(008) } { not_serialized->get_text( ) }|
                         msgty       = c_message_type-error
                         caller_name = `log_data_add (fallback emit)` ).
    ENDTRY.
  ENDMETHOD.

  METHOD zif_cloud_logger~merge_logs.
    self = me.
    ensure_active( ).

    IF external_log IS NOT BOUND OR external_log = me.
      RETURN.
    ENDIF.

    copy_items_from( external_log ).

    " In memory in any case: when the Application Log refuses the copy, an error
    " of the other logger must still be visible to log_contains_error( )
    DATA(merged) = external_log->get_messages( ).

    INSERT LINES OF merged                               INTO TABLE log_messages.
    INSERT LINES OF external_log->get_internal_errors( ) INTO TABLE internal_errors.
    count_entries( merged ).

    " Keep the merged trail chronological so trimming evicts the oldest entries;
    " STABLE, because entries of the same instant must keep their order
    SORT internal_errors STABLE BY timestamp.
    trim_internal_errors( ).
  ENDMETHOD.

  METHOD copy_items_from.
    TRY.
        DATA(external_handle) = external_log->get_log_handle( ).

        IF external_handle IS BOUND.
          log_handle->add_all_items_from_other_log( external_handle ).
        ENDIF.

      CATCH cx_bali_runtime INTO DATA(error).
        record_internal_error( method_name = `merge_logs`
                               exception   = error ).
    ENDTRY.
  ENDMETHOD.

  METHOD zif_cloud_logger~save_application_log.
    self = me.
    ensure_active( ).

    IF config-memory_only = abap_true.
      record_no_op( ).
      RETURN.
    ENDIF.

    require_lock( ).

    TRY.
        persistence->save_log( log                        = log_handle
                               use_2nd_db_connection      = use_2nd_db_connection
                               assign_to_current_appl_job = assign_to_current_appl_job ).

      CATCH cx_bali_runtime INTO DATA(error).
        RAISE EXCEPTION NEW zcx_cloud_logger_error( textid     = zcx_cloud_logger_error=>error_release
                                                    previous   = error
                                                    log_object = config-object ).
    ENDTRY.

    is_persisted = abap_true.
    lock_saved_log( ).
  ENDMETHOD.

  METHOD record_no_op.
    " The trail, not the user-facing log: saving is switched off on purpose
    IF no_op_recorded = abap_true.
      RETURN.
    ENDIF.

    no_op_recorded = abap_true.
    record_internal_error( method_name = `save_application_log`
                           error_text  = CONV #( 'db_save is disabled - no-op'(007) ) ).
  ENDMETHOD.

  METHOD take_lock.
    IF config-without_lock = abap_true OR lock_held = abap_true.
      RETURN.
    ENDIF.

    persistence->lock_log( log_handle ).
    lock_held = abap_true.
  ENDMETHOD.

  METHOD require_lock.
    IF is_persisted = abap_false.
      RETURN.
    ENDIF.

    TRY.
        take_lock( ).

      CATCH cx_bali_runtime INTO DATA(error).
        RAISE EXCEPTION NEW zcx_cloud_logger_error( textid     = zcx_cloud_logger_error=>log_locked
                                                    previous   = error
                                                    log_object = config-object
                                                    log_handle = log_handle->get_handle( ) ).
    ENDTRY.
  ENDMETHOD.

  METHOD lock_saved_log.
    TRY.
        take_lock( ).

      CATCH cx_bali_runtime INTO DATA(error).
        record_internal_error( method_name = `save_application_log (lock)`
                               exception   = error ).
    ENDTRY.
  ENDMETHOD.

  METHOD zif_cloud_logger~reset_appl_log.
    ensure_active( ).

    DATA(new_expiry) = default_expiry( ).

    TRY.
        DATA(new_log) = create_log( new_expiry ).

      CATCH zcx_cloud_logger_error INTO DATA(error).
        record_internal_error( method_name = `reset_appl_log`
                               exception   = error->previous ).
        RAISE EXCEPTION error.
    ENDTRY.

    " The persisted log goes only now that its successor exists: a failure above
    " leaves the old log intact, in memory and on the database
    IF delete_from_db = abap_true.
      delete_from_database( ).
    ENDIF.

    " After the delete, before the release: the lock belongs to the old log
    release_lock( `reset_appl_log` ).

    " After the delete: the Application Log refuses to delete a released log
    release_from_memory( log_handle ).

    log_handle       = new_log.
    effective_expiry = new_expiry.
    CLEAR log_messages.
    CLEAR counts.
    CLEAR timer_start.
    CLEAR context.
    CLEAR emergency_log_open.
    CLEAR is_persisted.

    lcl_registry=>refresh( registry_entry( ) ).
    reopen_emergency_log( ).
  ENDMETHOD.

  METHOD zif_cloud_logger~free.
    lcl_registry=>leave( registry_entry( ) ).

    released = abap_true.
    " The trail is cleared below, so a lock that stays is not reported: it ends with the session
    release_lock( `free` ).
    release_from_memory( log_handle ).
    CLEAR log_handle.
    CLEAR log_messages.
    CLEAR counts.
    CLEAR emergency_log_open.
    CLEAR timer_start.
    CLEAR context.
    CLEAR internal_errors.
    " Last: the adapter holds the emergency log, and every method that uses it
    " is behind ensure_active( )
    CLEAR persistence.
  ENDMETHOD.

  METHOD zif_cloud_logger~get_messages.
    result = zcl_cloud_logger_conversion=>entries_reaching( entries = log_messages
                                                            minimum = min_severity ).
  ENDMETHOD.

  METHOD zif_cloud_logger~get_messages_flat.
    result = VALUE #( FOR msg IN zif_cloud_logger~get_messages( min_severity )
                      ( zcl_cloud_logger_conversion=>entry_as_flat( msg ) ) ).
  ENDMETHOD.

  METHOD zif_cloud_logger~get_messages_as_bapiret2.
    result = zcl_cloud_logger_conversion=>entries_as_bapiret2( zif_cloud_logger~get_messages( min_severity ) ).
  ENDMETHOD.

  METHOD zif_cloud_logger~get_messages_rap.
    result = VALUE #( FOR msg IN zif_cloud_logger~get_messages( min_severity )
                      ( COND #( WHEN msg-symsg-msgid IS NOT INITIAL
                                THEN zcx_cloud_logger_message=>new_message_from_symsg( msg-symsg )
                                ELSE zcx_cloud_logger_message=>new_message_from_symsg(
                                         zcl_cloud_logger_conversion=>text_to_symsg(
                                             text  = msg-message
                                             msgty = msg-symsg-msgty ) ) ) ) ).
  ENDMETHOD.

  METHOD zif_cloud_logger~get_handle.
    IF log_handle IS BOUND.
      result = log_handle->get_handle( ).
    ENDIF.
  ENDMETHOD.

  METHOD zif_cloud_logger~get_log_handle.
    result = log_handle.
  ENDMETHOD.

  METHOD zif_cloud_logger~get_message_count.
    result = COND #( WHEN msgty IS INITIAL
                     THEN lines( log_messages )
                     ELSE count_of( to_upper( msgty ) ) ).
  ENDMETHOD.

  METHOD zif_cloud_logger~log_is_empty.
    result = xsdbool( log_messages IS INITIAL ).
  ENDMETHOD.

  METHOD zif_cloud_logger~log_contains_messages.
    result = xsdbool( log_messages IS NOT INITIAL ).
  ENDMETHOD.

  METHOD zif_cloud_logger~log_contains_error.
    DATA(errors) = count_of( c_message_type-error )
                 + count_of( c_message_type-abandon )
                 + count_of( c_message_type-terminate ).

    result = xsdbool( errors > 0 ).
  ENDMETHOD.

  METHOD zif_cloud_logger~log_contains_warning.
    result = xsdbool( log_contains_error( ) = abap_true OR count_of( c_message_type-warning ) > 0 ).
  ENDMETHOD.

  METHOD zif_cloud_logger~search_message.
    LOOP AT log_messages REFERENCE INTO DATA(entry).
      IF zcl_cloud_logger_conversion=>matches_search( symsg  = entry->symsg
                                                      search = search ) = abap_true.
        result = abap_true.
        RETURN.
      ENDIF.
    ENDLOOP.
  ENDMETHOD.

  METHOD zif_cloud_logger~start_timer.
    self = me.
    ensure_active( ).

    IF timer_start IS NOT INITIAL.
      safe_log_string( string      = CONV #( 'start_timer called twice without stop_timer - previous timer reset'(006) )
                       msgty       = c_message_type-warning
                       caller_name = `start_timer` ).
    ENDIF.

    timer_start = system->now( ).
  ENDMETHOD.

  METHOD zif_cloud_logger~stop_timer.
    self = me.
    ensure_active( ).

    IF timer_start IS INITIAL.
      safe_log_string( string      = CONV #( 'Timer stopped but never started.'(002) )
                       msgty       = c_message_type-warning
                       caller_name = `stop_timer` ).
      RETURN.
    ENDIF.

    DATA(elapsed_seconds) = seconds_between( started_at = timer_start
                                             stopped_at = system->now( ) ).
    " Without label there is no gap where the label would be
    DATA(label)           = COND string( WHEN text IS NOT INITIAL
                                         THEN | { text }| ).
    DATA(timer_text)      = |{ 'Timer Result:'(003) }{ label } { 'took'(004) } | &&
                            |{ elapsed_seconds DECIMALS = 3 } { 'seconds.'(005) }|.

    safe_log_string( string      = timer_text
                     msgty       = c_message_type-information
                     caller_name = `stop_timer (result emit)` ).

    CLEAR timer_start.
  ENDMETHOD.

  METHOD zif_cloud_logger~display.
    IF viewer IS BOUND.
      viewer->view( me ).
    ENDIF.
  ENDMETHOD.

  METHOD zif_cloud_logger~set_context.
    self        = me.
    me->context = context.
  ENDMETHOD.

  METHOD zif_cloud_logger~clear_context.
    self = me.
    CLEAR context.
  ENDMETHOD.

  METHOD zif_cloud_logger~get_internal_errors.
    result = internal_errors.
  ENDMETHOD.

  METHOD zif_cloud_logger~clear_internal_errors.
    self = me.
    CLEAR internal_errors.
    CLEAR no_op_recorded.
  ENDMETHOD.

  METHOD ensure_active.
    IF released = abap_true.
      RAISE EXCEPTION NEW zcx_cloud_logger_error( textid     = zcx_cloud_logger_error=>instance_released
                                                  log_object = config-object ).
    ENDIF.
  ENDMETHOD.

  METHOD default_expiry.
    IF config-expiry_date IS NOT INITIAL.
      result = config-expiry_date.
      RETURN.
    ENDIF.

    " Without a configured date the retention counts from today. A loaded log
    " brings the date it was created with: it stays when it is the later one, so
    " a reset neither inherits a date of the past nor shortens a long retention
    DATA(retention)  = COND i( WHEN config-retention_days IS INITIAL
                               THEN zif_cloud_logger=>c_default_expiry_days
                               ELSE config-retention_days ).
    DATA(from_today) = CONV d( system->system_date( ) + retention ).

    result = COND #( WHEN effective_expiry > from_today
                     THEN effective_expiry
                     ELSE from_today ).
  ENDMETHOD.

  METHOD create_log.
    TRY.
        result = cl_bali_log=>create( ).
        result->set_header( cl_bali_header_setter=>create(
                                object      = config-object
                                subobject   = config-subobject
                                external_id = config-ext_number
                              )->set_expiry(
                                expiry_date       = expiry
                                keep_until_expiry = xsdbool( config-deletable_before_expiry = abap_false ) ) ).

      CATCH cx_bali_runtime cx_uuid_error INTO DATA(error).
        release_from_memory( result ).
        RAISE EXCEPTION NEW zcx_cloud_logger_error( textid     = zcx_cloud_logger_error=>error_in_creation
                                                    previous   = error
                                                    log_object = config-object ).
    ENDTRY.
  ENDMETHOD.

  METHOD record_entry.
    " System date and time, read as one moment: they cannot disagree around midnight
    DATA(moment) = system->system_moment( ).

    INSERT VALUE #( BASE entry
                    type      = entry-symsg-msgty
                    context   = context
                    user_name = user_name
                    date      = moment-date
                    time      = moment-time ) INTO TABLE log_messages.

    count_entry( entry-symsg-msgty ).
  ENDMETHOD.

  METHOD count_entry.
    IF line_exists( counts[ type = type ] ).
      counts[ type = type ]-entries += 1.
    ELSE.
      INSERT VALUE #( type    = type
                      entries = 1 ) INTO TABLE counts.
    ENDIF.
  ENDMETHOD.

  METHOD count_entries.
    LOOP AT entries REFERENCE INTO DATA(entry).
      count_entry( entry->type ).
    ENDLOOP.
  ENDMETHOD.

  METHOD count_of.
    result = VALUE #( counts[ type = type ]-entries OPTIONAL ).
  ENDMETHOD.

  METHOD resolve_message_text.
    TRY.
        DATA(resolved) = xco_cp=>message( symsg )->get_text( ).

      CATCH cx_root INTO DATA(error).
        " An unknown or malformed message class must never bring the logger down
        " (audit #19). XCO's exception hierarchy is not narrowed here on purpose -
        " verify in ADT which cx_xco_* class applies before tightening the CATCH.
        record_internal_error( method_name = `resolve_message_text`
                               exception   = error ).
    ENDTRY.

    result = zcl_cloud_logger_conversion=>text_or_fallback( symsg    = symsg
                                                            resolved = resolved
                                                            fallback = fallback ).
  ENDMETHOD.

  METHOD apply_context.
    result = COND #( WHEN context IS NOT INITIAL
                     THEN |[{ context }] { text }|
                     ELSE text ).
  ENDMETHOD.

  METHOD open_emergency_log.
    IF config-enable_emergency_log = abap_false.
      RETURN.
    ENDIF.

    DATA(caller_message) = system->current_message( ).

    " Without external id the handle of the main log ties the two logs together
    TRY.
        persistence->open_emergency_log(
            object      = config-object
            subobject   = config-subobject
            external_id = COND #( WHEN config-ext_number IS NOT INITIAL
                                  THEN config-ext_number
                                  ELSE log_handle->get_handle( ) ) ).
        emergency_log_open = abap_true.
        system->restore_message( caller_message ).

      CATCH cx_root INTO DATA(error).
        system->restore_message( caller_message ).
        RAISE EXCEPTION NEW zcx_cloud_logger_error( textid     = zcx_cloud_logger_error=>error_in_emergency_log
                                                    previous   = error
                                                    log_object = config-object ).
    ENDTRY.
  ENDMETHOD.

  METHOD reopen_emergency_log.
    " At creation a failing emergency log raises (an explicit request that cannot
    " be honoured); during a reset it is only trailed so the main log survives.
    TRY.
        open_emergency_log( ).

      CATCH zcx_cloud_logger_error INTO DATA(error).
        record_internal_error( method_name = `reset_appl_log (emergency log recreation)`
                               exception   = error ).
    ENDTRY.
  ENDMETHOD.

  METHOD delete_from_database.
    TRY.
        persistence->delete_log( log_handle ).

      CATCH cx_bali_runtime INTO DATA(error).
        " A log that was never saved cannot be deleted - not fatal for a reset
        record_internal_error( method_name = `reset_appl_log (db delete - log not persisted?)`
                               exception   = error ).
    ENDTRY.
  ENDMETHOD.

  METHOD release_from_memory.
    IF log IS BOUND.
      log->release_memory( ).
    ENDIF.
  ENDMETHOD.

  METHOD normalized_entries.
    result = entries.

    LOOP AT result REFERENCE INTO DATA(entry).
      entry->type = zcl_cloud_logger_conversion=>normalized_severity(
                        msgty    = entry->type
                        fallback = zif_cloud_logger=>c_message_type-information ).
      entry->symsg-msgty = entry->type.
    ENDLOOP.
  ENDMETHOD.

  METHOD release_lock.
    IF lock_held = abap_false.
      RETURN.
    ENDIF.

    CLEAR lock_held.

    TRY.
        persistence->unlock_log( log_handle ).

      CATCH cx_bali_runtime INTO DATA(error).
        record_internal_error( method_name = method_name
                               exception   = error ).
    ENDTRY.
  ENDMETHOD.

  METHOD record_internal_error.
    INSERT VALUE #( timestamp  = system->now( )
                    method     = method_name
                    error_text = COND #( WHEN exception IS BOUND
                                         THEN exception->get_text( )
                                         ELSE error_text ) ) INTO TABLE internal_errors.

    trim_internal_errors( ).
  ENDMETHOD.

  METHOD safe_log_string.
    TRY.
        log_string_add( string = string
                        msgty  = msgty ).

      CATCH zcx_cloud_logger_error INTO DATA(error).
        record_internal_error( method_name = caller_name
                               exception   = error ).
    ENDTRY.
  ENDMETHOD.

  METHOD trim_internal_errors.
    DATA(surplus) = lines( internal_errors ) - trail_limit( ).

    IF surplus > 0.
      DELETE internal_errors FROM 1 TO surplus.
    ENDIF.
  ENDMETHOD.

  METHOD seconds_between.
    " Both stamps are UTC by definition (GET TIME STAMP), so the packed digits
    " YYYYMMDDhhmmss.fffffff are split numerically and the parts are subtracted
    " with plain date/time arithmetic. cl_abap_tstmp=>subtract is not used: it
    " rejected these long stamps with cx_parameter_invalid_* during the 2.0.0
    " verification on S/4HANA 2023.
    result = ( stamp_date( stopped_at ) - stamp_date( started_at ) ) * seconds_per_day
           + ( stamp_time( stopped_at ) - stamp_time( started_at ) )
           + ( frac( stopped_at ) - frac( started_at ) ).
  ENDMETHOD.

  METHOD stamp_date.
    result = |{ CONV int8( trunc( stamp ) ) DIV time_part_divisor }|.
  ENDMETHOD.

  METHOD stamp_time.
    result = |{ CONV int8( trunc( stamp ) ) MOD time_part_divisor WIDTH = 6 PAD = '0' ALIGN = RIGHT }|.
  ENDMETHOD.

ENDCLASS.
