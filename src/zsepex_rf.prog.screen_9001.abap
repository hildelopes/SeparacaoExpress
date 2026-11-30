PROCESS BEFORE OUTPUT.
  MODULE status_9001.
  MODULE screen_campos_9001.
  MODULE set_cursor_9001.
  MODULE set_cursor_field.
*
PROCESS AFTER INPUT.
  MODULE get_cursor_field.
  CHAIN.
    FIELD: wa_9001-qtd_char,
           wa_9001-hu
      MODULE m_check_fields_9001 ON CHAIN-INPUT.
  ENDCHAIN.
  MODULE user_command_9001.
