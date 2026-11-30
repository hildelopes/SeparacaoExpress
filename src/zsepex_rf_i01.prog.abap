*&---------------------------------------------------------------------*
*&  Include           ZSEPEX_RF_I01
*&---------------------------------------------------------------------*
MODULE get_cursor_field INPUT.
  GET CURSOR FIELD wa_param-cursor_field
              LINE wa_param-cursor_line.
ENDMODULE.

MODULE user_command_9000 INPUT.
  DATA lv_ucomm_9000 TYPE sy-ucomm.
  lv_ucomm_9000 = ok_code.
  CLEAR ok_code.
  CASE lv_ucomm_9000.
    WHEN 'F1'.
      "Botão Próxima OT da fila
      PERFORM f_abrir_ot USING abap_false.
    WHEN 'F2' OR 'ENTE'.
      "Botão OT digitada (Enter com número também abre)
      IF wa_9000-tanum IS NOT INITIAL.
        PERFORM f_abrir_ot USING abap_true.
      ELSE.
        wa_param-cursor_field = 'WA_9000-TANUM'.
      ENDIF.
    WHEN 'F3'.
      "Botão Sair
      PERFORM f_sair.
  ENDCASE.
ENDMODULE.

MODULE m_check_fields_9001 INPUT.
  PERFORM f_check_fields_9001.
ENDMODULE.

MODULE user_command_9001 INPUT.
  DATA lv_ucomm_9001 TYPE sy-ucomm.
  lv_ucomm_9001 = ok_code.
  CLEAR ok_code.
  CASE lv_ucomm_9001.
    WHEN 'F1'.
      "Botão Confirmar item com a HU lida
      PERFORM f_confirmar_item.
    WHEN 'F2'.
      "Botão Pular item (sem confirmar)
      PERFORM f_pular_item.
    WHEN 'F3'.
      "Botão Voltar (OT continua aberta)
      PERFORM f_vltr_9001.
    WHEN 'F4'.
      "Botão Lista de itens da OT
      PERFORM f_chamar_lista.
  ENDCASE.
ENDMODULE.
