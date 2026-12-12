"! <p class="shorttext synchronized" lang="en">Cloud Logger system access (production)</p>
"! Reads the system context through the released Cloud APIs.
CLASS zcl_cloud_logger_system DEFINITION
  PUBLIC
  FINAL
  CREATE PUBLIC.

  PUBLIC SECTION.
    INTERFACES zif_cloud_logger_system.

  PRIVATE SECTION.
    "! The types a message statement accepts
    CONSTANTS message_types TYPE string VALUE `AEISWX`.

ENDCLASS.


CLASS zcl_cloud_logger_system IMPLEMENTATION.

  METHOD zif_cloud_logger_system~system_date.
    result = cl_abap_context_info=>get_system_date( ).
  ENDMETHOD.

  METHOD zif_cloud_logger_system~system_moment.
    result-date = cl_abap_context_info=>get_system_date( ).
    result-time = cl_abap_context_info=>get_system_time( ).

    " Midnight passed between the two readings: read both again, on the new day
    IF cl_abap_context_info=>get_system_date( ) <> result-date.
      result-date = cl_abap_context_info=>get_system_date( ).
      result-time = cl_abap_context_info=>get_system_time( ).
    ENDIF.
  ENDMETHOD.

  METHOD zif_cloud_logger_system~now.
    GET TIME STAMP FIELD result.
  ENDMETHOD.

  METHOD zif_cloud_logger_system~user_name.
    " The technical name is always filled and always fits; the alias is optional
    " on-premise and longer than the user name field of a log entry.
    result = cl_abap_context_info=>get_user_technical_name( ).
  ENDMETHOD.

  METHOD zif_cloud_logger_system~current_message.
    " The SY message fields are on the Cloud allow-list; this adapter is the
    " single place in the library that reads them.
    result = VALUE #( msgty = sy-msgty
                      msgid = sy-msgid
                      msgno = sy-msgno
                      msgv1 = sy-msgv1
                      msgv2 = sy-msgv2
                      msgv3 = sy-msgv3
                      msgv4 = sy-msgv4 ).
  ENDMETHOD.

  METHOD zif_cloud_logger_system~restore_message.
    " The message fields cannot be assigned. A message statement with the same
    " values puts them back; INTO keeps it from being sent anywhere. Without
    " message class there is nothing to put back, and a type the statement
    " does not know would end in a runtime error.
    DATA(held_now) = zif_cloud_logger_system~current_message( ).

    IF message-msgid IS INITIAL OR message-msgty NA message_types OR held_now = message.
      RETURN.
    ENDIF.

    MESSAGE ID message-msgid TYPE message-msgty NUMBER message-msgno
            WITH message-msgv1 message-msgv2 message-msgv3 message-msgv4
            INTO DATA(unused) ##NEEDED.
  ENDMETHOD.

ENDCLASS.
