"! The adapter works on the real SY-MSG* fields: these tests set them with
"! MESSAGE ... INTO, the way a caller of the logger does.
CLASS ltc_restore_message DEFINITION FINAL
  FOR TESTING RISK LEVEL HARMLESS DURATION SHORT.

  PRIVATE SECTION.
    CONSTANTS message_class TYPE symsgid VALUE 'Z_CLOUD_LOGGER'.

    DATA cut TYPE REF TO zif_cloud_logger_system.

    METHODS setup.

    "! Leaves a message of the caller in SY-MSG* and returns it
    METHODS caller_message
      RETURNING VALUE(result) TYPE symsg.
    "! Overwrites SY-MSG* the way a foreign API does and returns that message
    METHODS foreign_message
      RETURNING VALUE(result) TYPE symsg.

    METHODS given_changed_then_restored     FOR TESTING.
    METHODS given_no_class_then_left_alone  FOR TESTING.
    METHODS given_bad_type_then_left_alone  FOR TESTING.

ENDCLASS.


CLASS ltc_restore_message IMPLEMENTATION.

  METHOD setup.
    cut = NEW zcl_cloud_logger_system( ).
  ENDMETHOD.

  METHOD caller_message.
    MESSAGE ID message_class TYPE 'S' NUMBER '002'
            WITH 'of the caller' INTO DATA(unused) ##NEEDED.

    result = cut->current_message( ).
  ENDMETHOD.

  METHOD foreign_message.
    MESSAGE ID message_class TYPE 'E' NUMBER '003'
            WITH 'of a foreign API' INTO DATA(unused) ##NEEDED.

    result = cut->current_message( ).
  ENDMETHOD.

  METHOD given_changed_then_restored.
    DATA(of_caller) = caller_message( ).
    foreign_message( ).

    cut->restore_message( of_caller ).

    cl_abap_unit_assert=>assert_equals( act = cut->current_message( )
                                        exp = of_caller
                                        msg = `SY-MSG* must hold the message of the caller again` ).
  ENDMETHOD.

  METHOD given_no_class_then_left_alone.
    DATA(of_foreign_api) = foreign_message( ).

    cut->restore_message( VALUE #( msgty = 'E'
                                   msgv1 = 'no message class' ) ).

    cl_abap_unit_assert=>assert_equals( act = cut->current_message( )
                                        exp = of_foreign_api
                                        msg = `A message without class cannot be put back: SY-MSG* must stay` ).
  ENDMETHOD.

  METHOD given_bad_type_then_left_alone.
    DATA(of_foreign_api) = foreign_message( ).

    cut->restore_message( VALUE #( msgty = '?'
                                   msgid = message_class
                                   msgno = '001' ) ).

    cl_abap_unit_assert=>assert_equals( act = cut->current_message( )
                                        exp = of_foreign_api
                                        msg = `A type the message statement does not know must be left out` ).
  ENDMETHOD.

ENDCLASS.
