*&---------------------------------------------------------------------*
*&  Include           ZSEPEX_RF_F01
*&---------------------------------------------------------------------*

*&---------------------------------------------------------------------*
*& Mensagens da classe ZSEPEX no popup do RF (ZFWM_RF_MSG)
*&---------------------------------------------------------------------*
FORM f_msg USING p_msgno TYPE symsgno
                 p_v1 TYPE any
                 p_v2 TYPE any
                 p_v3 TYPE any
                 p_v4 TYPE any
                 p_tp TYPE char01
        CHANGING p_resp TYPE char01.
  DATA lv_texto TYPE char200.

  MESSAGE ID zif_sepex_const=>gc_msgid TYPE 'S' NUMBER p_msgno
    WITH p_v1 p_v2 p_v3 p_v4 INTO lv_texto.
  PERFORM f_msg_texto USING lv_texto p_tp CHANGING p_resp.
ENDFORM.

FORM f_aviso USING p_msgno TYPE symsgno
                   p_v1 TYPE any
                   p_v2 TYPE any
                   p_v3 TYPE any
                   p_v4 TYPE any.
  DATA lv_resp TYPE char01.
  PERFORM f_msg USING p_msgno p_v1 p_v2 p_v3 p_v4 '!' CHANGING lv_resp.
ENDFORM.

"! Pergunta: p_sim = X quando o operador responde Sim (F5 / '1')
FORM f_pergunta USING p_msgno TYPE symsgno
                      p_v1 TYPE any
                      p_v2 TYPE any
                      p_v3 TYPE any
                      p_v4 TYPE any
             CHANGING p_sim TYPE xfeld.
  DATA lv_resp TYPE char01.
  CLEAR p_sim.
  PERFORM f_msg USING p_msgno p_v1 p_v2 p_v3 p_v4 '?' CHANGING lv_resp.
  IF lv_resp = c_1.
    p_sim = abap_true.
  ENDIF.
ENDFORM.

FORM f_msg_texto USING p_texto TYPE clike
                       p_tp TYPE char01
              CHANGING p_resp TYPE char01.
  DATA lv_msg TYPE char200.
  lv_msg = p_texto.
  CALL FUNCTION 'ZFWM_RF_MSG'
    EXPORTING
      e_msg  = lv_msg
      e_tp   = p_tp
    IMPORTING
      i_resp = p_resp.
ENDFORM.

FORM f_erro_excecao USING px_sepex TYPE REF TO zcx_sepex.
  DATA: lv_resp  TYPE char01,
        lv_texto TYPE bapi_msg.
  lv_texto = px_sepex->get_texto( ).
  PERFORM f_msg_texto USING lv_texto '!' CHANGING lv_resp.
ENDFORM.

*&---------------------------------------------------------------------*
*& Depósito e fila do usuário RF (LRFMD)
*&---------------------------------------------------------------------*
FORM f_ler_fila.
  DATA lx_sepex TYPE REF TO zcx_sepex.

  CLEAR wa_param.
  TRY.
      zcl_sepex_rf=>ler_fila_usuario( IMPORTING ev_lgnum = wa_param-lgnum
                                                ev_queue = wa_param-queue ).
    CATCH zcx_sepex INTO lx_sepex.
      PERFORM f_erro_excecao USING lx_sepex.
      LEAVE PROGRAM.
  ENDTRY.
ENDFORM.

FORM f_sair.
  DATA lv_sim TYPE xfeld.
  PERFORM f_pergunta USING '067' space space space space CHANGING lv_sim.
  IF lv_sim = abap_true.
    LEAVE PROGRAM.
  ENDIF.
ENDFORM.

*&---------------------------------------------------------------------*
*& Abre a OT: próxima da fila (p_por_numero = space) ou a digitada
*&---------------------------------------------------------------------*
FORM f_abrir_ot USING p_por_numero TYPE xfeld.
  DATA: lv_tanum TYPE tanum,
        lv_achou TYPE xfeld,
        lv_n     TYPE i,
        lx_sepex TYPE REF TO zcx_sepex.

  TRY.
      IF p_por_numero = abap_true.
        lv_tanum = wa_9000-tanum.
      ELSE.
        lv_tanum = zcl_sepex_rf=>proxima_ot( iv_lgnum = wa_param-lgnum
                                             iv_queue = wa_param-queue ).
      ENDIF.
      zcl_sepex_rf=>ler_ot( EXPORTING iv_lgnum = wa_param-lgnum
                                      iv_tanum = lv_tanum
                            IMPORTING et_item  = gt_item ).
    CATCH zcx_sepex INTO lx_sepex.
      PERFORM f_erro_excecao USING lx_sepex.
      RETURN.
  ENDTRY.
  wa_param-por_numero = p_por_numero.
  CLEAR wa_9000-tanum.
  gv_idx = 0.
  PERFORM f_proximo_aberto CHANGING lv_achou.
  IF lv_achou = abap_false.
    "OT sem item aberto
    lv_n = lines( gt_item ).
    PERFORM f_aviso USING '061' lv_tanum lv_n space space.
    RETURN.
  ENDIF.
  CALL SCREEN 9001.
ENDFORM.

*&---------------------------------------------------------------------*
*& Posiciona no próximo item não confirmado (circular a partir de gv_idx)
*&---------------------------------------------------------------------*
FORM f_proximo_aberto CHANGING p_achou TYPE xfeld.
  DATA: lv_tot TYPE i,
        lv_i   TYPE i.
  FIELD-SYMBOLS <ls_item> TYPE zcl_sepex_rf=>ty_item.

  CLEAR p_achou.
  lv_tot = lines( gt_item ).
  IF lv_tot = 0.
    RETURN.
  ENDIF.
  lv_i = gv_idx.
  DO lv_tot TIMES.
    lv_i = lv_i + 1.
    IF lv_i > lv_tot.
      lv_i = 1.
    ENDIF.
    READ TABLE gt_item ASSIGNING <ls_item> INDEX lv_i.
    IF sy-subrc = 0 AND <ls_item>-pquit = space.
      gv_idx = lv_i.
      p_achou = abap_true.
      PERFORM f_carregar_item.
      RETURN.
    ENDIF.
  ENDDO.
ENDFORM.

FORM f_carregar_item.
  DATA lv_ud TYPE c LENGTH 20.

  READ TABLE gt_item INTO gs_item INDEX gv_idx.
  CHECK sy-subrc = 0.
  CLEAR wa_9001.
  wa_9001-tanum  = gs_item-tanum.
  wa_9001-idxtot = |{ gv_idx WIDTH = 2 ALIGN = RIGHT PAD = '0' }/{ lines( gt_item ) WIDTH = 2 ALIGN = RIGHT PAD = '0' }|.
  wa_9001-matnr  = gs_item-matnr.
  wa_9001-descr1 = gs_item-maktx(20).
  wa_9001-descr2 = gs_item-maktx+20(20).
  wa_9001-charg  = gs_item-charg.
  wa_9001-orig   = |{ gs_item-vltyp } { gs_item-vlpla }|.
  IF gs_item-vlenr IS NOT INITIAL.
    CALL FUNCTION 'CONVERSION_EXIT_ALPHA_OUTPUT'
      EXPORTING
        input  = gs_item-vlenr
      IMPORTING
        output = lv_ud.
    wa_9001-ud = lv_ud.
  ELSE.
    wa_9001-ud = 'avulso'.
  ENDIF.
  wa_9001-qtd = gs_item-vsola.
  wa_9001-um  = gs_item-altme.
  WRITE wa_9001-qtd TO wa_9001-qtd_char UNIT wa_9001-um LEFT-JUSTIFIED.
  wa_9001-portao = |{ gs_item-lgtor } / { gs_item-lgbzo }|.
  IF gs_item-pquit = space.
    wa_9001-aberto = abap_true.
  ELSE.
    wa_9001-hu = gs_item-volume.
  ENDIF.
ENDFORM.

FORM f_screen_9001.
  LOOP AT SCREEN.
    IF screen-name = 'WA_9001-HU' OR screen-name = 'WA_9001-QTD_CHAR'.
      IF wa_9001-aberto = abap_true.
        screen-input = 1.
      ELSE.
        screen-input = 0.
      ENDIF.
      MODIFY SCREEN.
    ENDIF.
  ENDLOOP.
ENDFORM.

*&---------------------------------------------------------------------*
*& Enter na tela 9001: HU lida confirma o item (um Enter por item)
*&---------------------------------------------------------------------*
FORM f_check_fields_9001.
  CHECK ok_code = 'ENTE'.
  CHECK wa_9001-aberto = abap_true.
  IF wa_9001-hu IS NOT INITIAL.
    PERFORM f_confirmar_item.
  ELSE.
    PERFORM f_verifica_qtde.
  ENDIF.
ENDFORM.

"! Quantidade digitada -> wa_9001-qtd (formato BR: 1.234,5)
FORM f_verifica_qtde.
  DATA lv_char TYPE char14.

  lv_char = wa_9001-qtd_char.
  REPLACE ALL OCCURRENCES OF '.' IN lv_char WITH ''.
  REPLACE ALL OCCURRENCES OF ',' IN lv_char WITH '.'.
  CONDENSE lv_char NO-GAPS.
  IF lv_char CN '0123456789.' OR lv_char IS INITIAL.
    CLEAR wa_9001-qtd.
  ELSE.
    TRY.
        wa_9001-qtd = lv_char.
      CATCH cx_sy_conversion_no_number.
        CLEAR wa_9001-qtd.
    ENDTRY.
  ENDIF.
  IF wa_9001-qtd <= 0.
    "Quantidade inválida: volta para a do item
    wa_9001-qtd = gs_item-vsola.
  ENDIF.
  WRITE wa_9001-qtd TO wa_9001-qtd_char UNIT wa_9001-um LEFT-JUSTIFIED.
ENDFORM.

*&---------------------------------------------------------------------*
*& Confirma o item atual com a HU lida
*&---------------------------------------------------------------------*
FORM f_confirmar_item.
  DATA: lv_exidv TYPE exidv,
        lv_hu    TYPE c LENGTH 20,
        lv_dif   TYPE zsepex_qtd,
        lv_sim   TYPE xfeld,
        lv_achou TYPE xfeld,
        lv_n     TYPE i,
        lx_sepex TYPE REF TO zcx_sepex.
  FIELD-SYMBOLS <ls_item> TYPE zcl_sepex_rf=>ty_item.

  IF wa_9001-aberto = abap_false.
    PERFORM f_aviso USING '066' gs_item-tanum gs_item-tapos space space.
    RETURN.
  ENDIF.
  IF wa_9001-hu IS INITIAL.
    wa_param-cursor_field = 'WA_9001-HU'.
    RETURN.
  ENDIF.
  PERFORM f_verifica_qtde.
  CALL FUNCTION 'CONVERSION_EXIT_ALPHA_OUTPUT'
    EXPORTING
      input  = wa_9001-hu
    IMPORTING
      output = lv_hu.

  TRY.
      lv_exidv = zcl_sepex_rf=>validar_hu( iv_lgnum = wa_param-lgnum iv_hu = wa_9001-hu ).
      IF wa_9001-qtd > gs_item-vsola.
        PERFORM f_aviso USING '063' gs_item-vsola gs_item-altme space space.
        wa_9001-qtd = gs_item-vsola.
        WRITE wa_9001-qtd TO wa_9001-qtd_char UNIT wa_9001-um LEFT-JUSTIFIED.
        RETURN.
      ENDIF.
      IF wa_9001-qtd < gs_item-vsola.
        lv_dif = gs_item-vsola - wa_9001-qtd.
        PERFORM f_pergunta USING '064' lv_dif gs_item-altme space space CHANGING lv_sim.
        IF lv_sim = abap_false.
          RETURN.
        ENDIF.
      ENDIF.
      zcl_sepex_rf=>confirmar_item_hu( iv_lgnum = wa_param-lgnum
                                       is_item  = gs_item
                                       iv_exidv = lv_exidv
                                       iv_nista = wa_9001-qtd ).
    CATCH zcx_sepex INTO lx_sepex.
      PERFORM f_erro_excecao USING lx_sepex.
      CLEAR wa_9001-hu.
      "Pode ter sido confirmado/bloqueado por outro operador: relê a OT
      PERFORM f_reler_ot.
      RETURN.
  ENDTRY.

  "Item &1/&2 confirmado na HU &3
  PERFORM f_aviso USING '060' gs_item-tanum gs_item-tapos lv_hu space.
  READ TABLE gt_item ASSIGNING <ls_item> INDEX gv_idx.
  IF sy-subrc = 0.
    <ls_item>-pquit  = abap_true.
    <ls_item>-volume = lv_exidv.
  ENDIF.
  CLEAR wa_9001.

  IF zcl_sepex_rf=>ot_concluida( iv_lgnum = wa_param-lgnum iv_tanum = gs_item-tanum ) = abap_true.
    "OT &1 concluída (&2 itens)
    lv_n = lines( gt_item ).
    PERFORM f_aviso USING '061' gs_item-tanum lv_n space space.
    PERFORM f_proxima_ot_ou_sair.
    RETURN.
  ENDIF.
  PERFORM f_proximo_aberto CHANGING lv_achou.
  IF lv_achou = abap_false.
    PERFORM f_proxima_ot_ou_sair.
  ENDIF.
ENDFORM.

"! Relê a OT atual depois de um erro; sem item aberto, sai para a 9000
FORM f_reler_ot.
  DATA: lv_achou TYPE xfeld,
        lx_sepex TYPE REF TO zcx_sepex.

  TRY.
      zcl_sepex_rf=>ler_ot( EXPORTING iv_lgnum = wa_param-lgnum
                                      iv_tanum = gs_item-tanum
                            IMPORTING et_item  = gt_item ).
    CATCH zcx_sepex INTO lx_sepex.
      PERFORM f_erro_excecao USING lx_sepex.
      PERFORM f_vltr_9001.
      RETURN.
  ENDTRY.
  gv_idx = gv_idx - 1.
  PERFORM f_proximo_aberto CHANGING lv_achou.
  IF lv_achou = abap_false.
    PERFORM f_vltr_9001.
  ENDIF.
ENDFORM.

"! OT fechada: dirigido pela fila busca a próxima; por número volta à 9000
FORM f_proxima_ot_ou_sair.
  DATA: lv_tanum TYPE tanum,
        lv_achou TYPE xfeld,
        lx_sepex TYPE REF TO zcx_sepex.

  IF wa_param-por_numero = abap_true.
    PERFORM f_vltr_9001.
    RETURN.
  ENDIF.
  TRY.
      lv_tanum = zcl_sepex_rf=>proxima_ot( iv_lgnum = wa_param-lgnum
                                           iv_queue = wa_param-queue ).
      zcl_sepex_rf=>ler_ot( EXPORTING iv_lgnum = wa_param-lgnum
                                      iv_tanum = lv_tanum
                            IMPORTING et_item  = gt_item ).
    CATCH zcx_sepex INTO lx_sepex.
      PERFORM f_erro_excecao USING lx_sepex.
      PERFORM f_vltr_9001.
      RETURN.
  ENDTRY.
  gv_idx = 0.
  PERFORM f_proximo_aberto CHANGING lv_achou.
  IF lv_achou = abap_false.
    PERFORM f_vltr_9001.
  ENDIF.
ENDFORM.

FORM f_pular_item.
  DATA: lv_sim   TYPE xfeld,
        lv_achou TYPE xfeld.

  IF wa_9001-aberto = abap_true.
    PERFORM f_pergunta USING '068' space space space space CHANGING lv_sim.
    IF lv_sim = abap_false.
      RETURN.
    ENDIF.
  ENDIF.
  PERFORM f_proximo_aberto CHANGING lv_achou.
  IF lv_achou = abap_false.
    PERFORM f_proxima_ot_ou_sair.
  ENDIF.
ENDFORM.

FORM f_vltr_9001.
  CLEAR: wa_9001, gt_item, gs_item, gv_idx.
  SET SCREEN 0.
  LEAVE SCREEN.
ENDFORM.

*&---------------------------------------------------------------------*
*& Lista dos itens da OT (ZFWM_RF_OPCOES)
*&---------------------------------------------------------------------*
FORM f_chamar_lista.
  DATA: ls_item   TYPE zcl_sepex_rf=>ty_item,
        lt_opcoes TYPE TABLE OF zswm_rf_opcao,
        ls_opcao  TYPE zswm_rf_opcao,
        lv_cont   TYPE numc2,
        lv_matnr  TYPE char18,
        lv_qtd    TYPE c LENGTH 20.

  LOOP AT gt_item INTO ls_item.
    CLEAR ls_opcao.
    lv_cont = lv_cont + 1.
    ls_opcao-opcao = lv_cont.
    CALL FUNCTION 'CONVERSION_EXIT_MATN1_OUTPUT'
      EXPORTING
        input  = ls_item-matnr
      IMPORTING
        output = lv_matnr.
    ls_opcao-key01 = |{ ls_item-tapos } { lv_matnr }|.
    ls_opcao-key02 = |{ ls_item-charg } { ls_item-vltyp } { ls_item-vlpla }|.
    WRITE ls_item-vsola TO lv_qtd UNIT ls_item-altme LEFT-JUSTIFIED.
    ls_opcao-det01 = |{ lv_qtd } { ls_item-altme }|.
    IF ls_item-pquit = abap_true.
      ls_opcao-status = 'OK'.
    ELSE.
      ls_opcao-status = '-'.
    ENDIF.
    APPEND ls_opcao TO lt_opcoes.
  ENDLOOP.
  CALL FUNCTION 'ZFWM_RF_OPCOES'
    EXPORTING
      e_opcoes     = lt_opcoes
      e_tit_janela = 'Itens da OT'
      e_tit_coluna = 'Item'
      e_sem_selec  = abap_true.
ENDFORM.
