*&---------------------------------------------------------------------*
*&  Include           ZSEPEX_RF_O01
*&---------------------------------------------------------------------*
MODULE set_cursor_field OUTPUT.
  SET CURSOR FIELD wa_param-cursor_field
              LINE wa_param-cursor_line.
ENDMODULE.

MODULE status_9000 OUTPUT.
  SET PF-STATUS 'PF9000'.
  SET TITLEBAR 'TIT9000'.
ENDMODULE.

MODULE get_global_data OUTPUT.
  IF wa_param-lgnum IS INITIAL.
    PERFORM f_ler_fila.
  ENDIF.
  wa_9000-lgnum = wa_param-lgnum.
  wa_9000-queue = wa_param-queue.
ENDMODULE.

MODULE set_cursor_9000 OUTPUT.
  wa_param-cursor_field = 'WA_9000-TANUM'.
ENDMODULE.

MODULE status_9001 OUTPUT.
  SET PF-STATUS 'PF9001'.
  SET TITLEBAR 'TIT9001'.
ENDMODULE.

MODULE screen_campos_9001 OUTPUT.
  PERFORM f_screen_9001.
ENDMODULE.

MODULE set_cursor_9001 OUTPUT.
  IF wa_9001-aberto = abap_true.
    wa_param-cursor_field = 'WA_9001-HU'.
  ELSE.
    wa_param-cursor_field = 'BTN02'.
  ENDIF.
ENDMODULE.
