"! <p class="shorttext synchronized" lang="en">ABAP Cloud Logger with short calls</p>
"! Everything {@link zif_cloud_logger} offers plus one short call per severity.
"! {@link zcl_cloud_logger.METH:create} returns it, and it can be passed
"! wherever a {@link zif_cloud_logger} is expected. The methods of
"! {@link zif_cloud_logger} are available under their own names; they return a
"! {@link zif_cloud_logger}, so in a chain the short calls come first.
INTERFACE zif_cloud_log
  PUBLIC.

  INTERFACES zif_cloud_logger.

  ALIASES merge_logs                 FOR zif_cloud_logger~merge_logs.
  ALIASES log_string_add             FOR zif_cloud_logger~log_string_add.
  ALIASES log_message_add            FOR zif_cloud_logger~log_message_add.
  ALIASES log_syst_add               FOR zif_cloud_logger~log_syst_add.
  ALIASES log_exception_add          FOR zif_cloud_logger~log_exception_add.
  ALIASES log_bapiret2_table_add     FOR zif_cloud_logger~log_bapiret2_table_add.
  ALIASES log_bapiret2_structure_add FOR zif_cloud_logger~log_bapiret2_structure_add.
  ALIASES log_data_add               FOR zif_cloud_logger~log_data_add.
  ALIASES save_application_log       FOR zif_cloud_logger~save_application_log.
  ALIASES get_messages               FOR zif_cloud_logger~get_messages.
  ALIASES get_messages_flat          FOR zif_cloud_logger~get_messages_flat.
  ALIASES get_messages_as_bapiret2   FOR zif_cloud_logger~get_messages_as_bapiret2.
  ALIASES get_messages_rap           FOR zif_cloud_logger~get_messages_rap.
  ALIASES get_handle                 FOR zif_cloud_logger~get_handle.
  ALIASES get_log_handle             FOR zif_cloud_logger~get_log_handle.
  ALIASES get_message_count          FOR zif_cloud_logger~get_message_count.
  ALIASES reset_appl_log             FOR zif_cloud_logger~reset_appl_log.
  ALIASES log_is_empty               FOR zif_cloud_logger~log_is_empty.
  ALIASES log_contains_messages      FOR zif_cloud_logger~log_contains_messages.
  ALIASES log_contains_error         FOR zif_cloud_logger~log_contains_error.
  ALIASES log_contains_warning       FOR zif_cloud_logger~log_contains_warning.
  ALIASES search_message             FOR zif_cloud_logger~search_message.
  ALIASES free                       FOR zif_cloud_logger~free.
  ALIASES start_timer                FOR zif_cloud_logger~start_timer.
  ALIASES stop_timer                 FOR zif_cloud_logger~stop_timer.
  ALIASES display                    FOR zif_cloud_logger~display.
  ALIASES set_context                FOR zif_cloud_logger~set_context.
  ALIASES clear_context              FOR zif_cloud_logger~clear_context.
  ALIASES get_internal_errors        FOR zif_cloud_logger~get_internal_errors.
  ALIASES clear_internal_errors      FOR zif_cloud_logger~clear_internal_errors.

  TYPES:
    "! How a logger from {@link zcl_cloud_logger.METH:create} behaves. An initial
    "! field means the default, so a caller fills only what differs.
    BEGIN OF configuration,
      "! Application Log object, the only required field
      object                  TYPE cl_bali_header_setter=>ty_object,
      "! Application Log subobject
      subobject               TYPE cl_bali_header_setter=>ty_subobject,
      "! External id of the log
      ext_number              TYPE cl_bali_header_setter=>ty_external_id,
      "! Retention in days from the day the log is created, also after a reset.
      "! Initial: {@link zif_cloud_logger.DATA:c_default_expiry_days} days; negative raises
      retention_days          TYPE i,
      "! Fixed expiry date; when it is filled, retention_days is not used
      expiry_date             TYPE xsddate_d,
      "! abap_true: housekeeping may delete the log before it expires
      deletable_before_expiry TYPE abap_boolean,
      "! abap_true: nothing is persisted, save_application_log( ) does nothing
      memory_only             TYPE abap_boolean,
      "! abap_true: the log is not locked against other sessions once it is saved
      without_lock            TYPE abap_boolean,
      "! abap_true: every entry is mirrored into a second, immediately persisted log
      enable_emergency_log    TYPE abap_boolean,
      "! Most entries of the internal error trail; initial:
      "! {@link zif_cloud_logger.DATA:c_default_trim_limit}, negative raises
      trim_limit              TYPE i,
      "! abap_true: no internal error trail
      without_trail           TYPE abap_boolean,
    END OF configuration.

  "! Adds a free text of severity error, see {@link zif_cloud_logger.METH:log_string_add}.
  "! @parameter text                   | Text to log
  "! @parameter self                   | This logger, for chaining
  "! @raising   zcx_cloud_logger_error | The Application Log rejected the entry, or the instance was released
  METHODS error
    IMPORTING !text       TYPE string
    RETURNING VALUE(self) TYPE REF TO zif_cloud_log
    RAISING   zcx_cloud_logger_error.

  "! Adds a free text of severity warning, see {@link zif_cloud_logger.METH:log_string_add}.
  "! @parameter text                   | Text to log
  "! @parameter self                   | This logger, for chaining
  "! @raising   zcx_cloud_logger_error | The Application Log rejected the entry, or the instance was released
  METHODS warning
    IMPORTING !text       TYPE string
    RETURNING VALUE(self) TYPE REF TO zif_cloud_log
    RAISING   zcx_cloud_logger_error.

  "! Adds a free text of severity information, see {@link zif_cloud_logger.METH:log_string_add}.
  "! @parameter text                   | Text to log
  "! @parameter self                   | This logger, for chaining
  "! @raising   zcx_cloud_logger_error | The Application Log rejected the entry, or the instance was released
  METHODS info
    IMPORTING !text       TYPE string
    RETURNING VALUE(self) TYPE REF TO zif_cloud_log
    RAISING   zcx_cloud_logger_error.

  "! Adds a free text of severity success, see {@link zif_cloud_logger.METH:log_string_add}.
  "! @parameter text                   | Text to log
  "! @parameter self                   | This logger, for chaining
  "! @raising   zcx_cloud_logger_error | The Application Log rejected the entry, or the instance was released
  METHODS success
    IMPORTING !text       TYPE string
    RETURNING VALUE(self) TYPE REF TO zif_cloud_log
    RAISING   zcx_cloud_logger_error.

ENDINTERFACE.
