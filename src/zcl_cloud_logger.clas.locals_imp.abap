"! The loggers get_instance( ) and load( ) share within this session, one per
"! object / subobject / external id. Loggers from create( ) are not in here.
CLASS lcl_registry DEFINITION FINAL CREATE PRIVATE.
  PUBLIC SECTION.
    "! @parameter result | Entry of the key; without logger when there is none
    CLASS-METHODS entry_of
      IMPORTING !object       TYPE cl_bali_header_setter=>ty_object
                subobject     TYPE cl_bali_header_setter=>ty_subobject
                ext_number    TYPE cl_bali_header_setter=>ty_external_id
      RETURNING VALUE(result) TYPE zif_cloud_logger=>t_logger_instance.

    "! @parameter result | Entry whose logger holds this log; without logger when there is none
    CLASS-METHODS entry_with_handle
      IMPORTING handle        TYPE balloghndl
      RETURNING VALUE(result) TYPE zif_cloud_logger=>t_logger_instance.

    CLASS-METHODS enter
      IMPORTING entry TYPE zif_cloud_logger=>t_logger_instance.

    "! Takes over a changed configuration. Only the logger that is registered
    "! under the key can change its entry
    CLASS-METHODS refresh
      IMPORTING entry TYPE zif_cloud_logger=>t_logger_instance.

    "! Removes a logger. Only the logger that is registered under the key can
    "! leave: a second free( ) on a stale reference must not orphan the logger
    "! that was created in the meantime
    CLASS-METHODS leave
      IMPORTING entry TYPE zif_cloud_logger=>t_logger_instance.

  PRIVATE SECTION.
    CLASS-DATA entries TYPE zif_cloud_logger=>logger_instances.

    CLASS-METHODS is_registered
      IMPORTING entry         TYPE zif_cloud_logger=>t_logger_instance
      RETURNING VALUE(result) TYPE abap_boolean.
ENDCLASS.


CLASS lcl_registry IMPLEMENTATION.

  METHOD entry_of.
    result = VALUE #( entries[ log_object    = object
                               log_subobject = subobject
                               extnumber     = ext_number ] OPTIONAL ).
  ENDMETHOD.

  METHOD entry_with_handle.
    LOOP AT entries INTO DATA(entry).
      IF entry-logger->get_handle( ) = handle.
        result = entry.
        RETURN.
      ENDIF.
    ENDLOOP.
  ENDMETHOD.

  METHOD enter.
    INSERT entry INTO TABLE entries.
  ENDMETHOD.

  METHOD refresh.
    IF is_registered( entry ) = abap_true.
      MODIFY TABLE entries FROM entry.
    ENDIF.
  ENDMETHOD.

  METHOD leave.
    IF is_registered( entry ) = abap_true.
      DELETE TABLE entries FROM entry.
    ENDIF.
  ENDMETHOD.

  METHOD is_registered.
    DATA(registered) = entry_of( object     = entry-log_object
                                 subobject  = entry-log_subobject
                                 ext_number = entry-extnumber ).

    result = xsdbool( registered-logger IS BOUND AND registered-logger = entry-logger ).
  ENDMETHOD.

ENDCLASS.
