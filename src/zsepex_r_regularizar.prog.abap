*&---------------------------------------------------------------------*
*& Report ZSEPEX_R_REGULARIZAR  (transação ZSEPEX02)
*&---------------------------------------------------------------------*
*& Separação Express - regularização física:
*&  - Exibir: itens com saldo pendente de regularização, por carga/
*&    remessa/material/lote, com a OT de regularização aberta (se houver)
*&  - Criar OTs: para as remessas selecionadas, cria a OT de regularização
*&    (bins -> posição virtual) para o saldo ainda sem OT - usado quando a
*&    criação imediata não cobriu tudo ou após diferença no RF
*&  - Sincronizar: lê LTAP/VBUK e atualiza status (igual ao job ZSEPEX04)
*&  - Filtros sem o número da carga: remessa, grupo, origem/nº do processo,
*&    data da separação virtual, portão, material, lote, OT e UD de
*&    regularização, e "só itens em aberto"
*&  - Botões no ALV: Criar OTs e Sincronizar para as remessas marcadas;
*&    OTs: popup com todas as OTs de regularização (abertas e confirmadas)
*&  - Botão Portão/Zona (ALV): define portão e zona de expedição para as
*&    remessas selecionadas: cabeçalho Express, remessa (só sem saída) e
*&    OTs de regularização abertas (LTAK-LGTOR/LGBZO + fila RF do portão:
*&    paletes SEPARA, avulso AVULSO)
*& Modo teste: seleciona as UDs e mostra, sem criar OT.
*&---------------------------------------------------------------------*
REPORT zsepex_r_regularizar MESSAGE-ID zsepex.

TABLES: zsepex_t_cab, zsepex_t_itm, zsepex_t_ot.

TYPES: BEGIN OF ty_saida,
         origem     TYPE zsepex_origem,
         tknum      TYPE tknum,
         vbeln      TYPE vbeln_vl,
         posnr      TYPE posnr_vl,
         werks      TYPE werks_d,
         matnr      TYPE matnr,
         maktx      TYPE maktx,
         charg      TYPE charg_d,
         menge      TYPE zsepex_qtd,
         qtd_regul  TYPE zsepex_qtd,
         qtd_em_ot  TYPE zsepex_qtd,
         qtd_pend   TYPE zsepex_qtd,
         meins      TYPE meins,
         qtd_palete TYPE zsepex_qtd,
         palet_mlgn TYPE c LENGTH 20,
         tanum      TYPE tanum,
         lenum      TYPE lenum,
         lgtor      TYPE lgtor,
         lgbzo      TYPE lgbzo,
         queue      TYPE lrf_queue,
         status     TYPE zsepex_status,
         status_txt TYPE val_text,
         dt_virt    TYPE datum,
         dias       TYPE i,
         msg        TYPE bapi_msg,
       END OF ty_saida.
TYPES: BEGIN OF ty_ot_lista,
         vbeln   TYPE vbeln_vl,
         posnr   TYPE posnr_vl,
         tanum   TYPE tanum,
         tapos   TYPE tapos,
         tipo    TYPE c LENGTH 7,
         matnr   TYPE matnr,
         charg   TYPE charg_d,
         vlenr   TYPE lenum,
         vltyp   TYPE ltap-vltyp,
         vlpla   TYPE ltap-vlpla,
         vsolm   TYPE zsepex_qtd,
         nistm   TYPE zsepex_qtd,
         ndifa   TYPE zsepex_qtd,
         meins   TYPE meins,
         pquit   TYPE xfeld,
         kquit   TYPE xfeld,
         queue   TYPE lrf_queue,
         lgtor   TYPE lgtor,
         lgbzo   TYPE lgbzo,
         bdatu   TYPE ltak-bdatu,
         qdatu   TYPE datum,
         qname   TYPE uname,
         volume  TYPE zsepex_volume,
         tipo_vol TYPE zsepex_tipo_vol,
       END OF ty_ot_lista.
DATA: gt_saida TYPE STANDARD TABLE OF ty_saida,
      gt_ots   TYPE STANDARD TABLE OF ty_ot_lista,
      go_alv   TYPE REF TO cl_salv_table,
      go_alv_ot TYPE REF TO cl_salv_table.

*----------------------------------------------------------------------*
* Botões do ALV (Portão/Zona)
*----------------------------------------------------------------------*
CLASS lcl_handler DEFINITION.
  PUBLIC SECTION.
    METHODS on_added_function FOR EVENT added_function OF cl_salv_events
      IMPORTING e_salv_function.
    METHODS on_ot_link_click FOR EVENT link_click OF cl_salv_events_table
      IMPORTING row column.
ENDCLASS.


DATA: go_handler TYPE REF TO lcl_handler.
" (implementação da classe no fim do programa, após a tela de seleção)

SELECTION-SCREEN BEGIN OF BLOCK b1 WITH FRAME TITLE TEXT-001.
PARAMETERS:     p_lgnum  TYPE lgnum OBLIGATORY.
SELECT-OPTIONS: s_tknum  FOR zsepex_t_cab-tknum,
                s_vbeln  FOR zsepex_t_cab-vbeln,
                s_status FOR zsepex_t_cab-status.
SELECTION-SCREEN END OF BLOCK b1.
" Filtros para quem não tem o número da carga (DT)
SELECTION-SCREEN BEGIN OF BLOCK b4 WITH FRAME TITLE TEXT-004.
SELECT-OPTIONS: s_refnr  FOR zsepex_t_cab-refnr,
                s_origem FOR zsepex_t_cab-origem,
                s_origid FOR zsepex_t_cab-origem_id,
                s_dtvirt FOR zsepex_t_cab-dt_virt,
                s_lgtor  FOR zsepex_t_cab-lgtor,
                s_matnr  FOR zsepex_t_itm-matnr,
                s_charg  FOR zsepex_t_itm-charg,
                s_tanum  FOR zsepex_t_ot-tanum,
                s_lenum  FOR zsepex_t_ot-vlenr.
PARAMETERS:     p_sopend AS CHECKBOX.
SELECTION-SCREEN END OF BLOCK b4.
SELECTION-SCREEN BEGIN OF BLOCK b2 WITH FRAME TITLE TEXT-002.
PARAMETERS: p_exibir RADIOBUTTON GROUP acao DEFAULT 'X',
            p_criar  RADIOBUTTON GROUP acao,
            p_sinc   RADIOBUTTON GROUP acao.
SELECTION-SCREEN END OF BLOCK b2.
SELECTION-SCREEN BEGIN OF BLOCK b3 WITH FRAME TITLE TEXT-003.
PARAMETERS: p_teste AS CHECKBOX.
SELECTION-SCREEN END OF BLOCK b3.

START-OF-SELECTION.
  PERFORM f_executar.

*&---------------------------------------------------------------------*
FORM f_executar.
  DATA: lx_erro TYPE REF TO zcx_sepex,
        lv_actvt TYPE activ_auth.

  IF p_exibir = 'X'.
    lv_actvt = zif_sepex_const=>gc_actvt-exibir.
  ELSE.
    lv_actvt = zif_sepex_const=>gc_actvt-regularizar.
  ENDIF.
  TRY.
      zcl_sepex_auth=>verificar( iv_actvt = lv_actvt iv_lgnum = p_lgnum ).
    CATCH zcx_sepex INTO lx_erro.
      DATA lv_texto TYPE bapi_msg.
      lv_texto = lx_erro->get_texto( ).
      MESSAGE lv_texto TYPE 'S' DISPLAY LIKE 'E'.
      RETURN.
  ENDTRY.

  CASE 'X'.
    WHEN p_criar.
      PERFORM f_criar_ots.
    WHEN p_sinc.
      PERFORM f_sincronizar.
  ENDCASE.

  PERFORM f_montar_saida.
  PERFORM f_exibir_alv.
ENDFORM.

*&---------------------------------------------------------------------*
*&      Form  F_CRIAR_OTS_CABS
*&---------------------------------------------------------------------*
*  Cria as OTs de regularização das remessas informadas (tela de seleção
*  ou botão do ALV); mensagens viram linhas no fim da lista
*----------------------------------------------------------------------*
FORM f_criar_ots_cabs USING    pt_cab   TYPE zsepex_t_cab_tt
                               pv_teste TYPE xfeld
                      CHANGING ct_msg   LIKE gt_saida
                               cv_ok    TYPE i
                               cv_erro  TYPE i.
  DATA: ls_cab    TYPE zsepex_t_cab,
        lt_return TYPE STANDARD TABLE OF bapiret2,
        ls_return TYPE bapiret2,
        lt_ud     TYPE STANDARD TABLE OF zsepex_s_ud,
        ls_ud     TYPE zsepex_s_ud,
        lv_tanum  TYPE tanum,
        ls_saida  TYPE ty_saida.

  LOOP AT pt_cab INTO ls_cab.
    CLEAR: lt_return, lt_ud, lv_tanum.
    CALL FUNCTION 'ZSEPEX_CRIA_OT_REGUL'
      EXPORTING
        i_lgnum  = p_lgnum
        i_vbeln  = ls_cab-vbeln
        i_teste  = pv_teste
      IMPORTING
        e_tanum  = lv_tanum
      TABLES
        t_return = lt_return
        t_ud     = lt_ud
      EXCEPTIONS
        e_erro   = 1
        OTHERS   = 2.
    IF sy-subrc <> 0.
      cv_erro = cv_erro + 1.
    ELSEIF lv_tanum IS NOT INITIAL OR pv_teste = 'X'.
      cv_ok = cv_ok + 1.
    ENDIF.
    " Em modo teste, mostra as UDs que seriam usadas
    IF pv_teste = 'X'.
      LOOP AT lt_ud INTO ls_ud.
        CLEAR ls_saida.
        ls_saida-origem = ls_cab-origem.
        ls_saida-tknum  = ls_cab-tknum.
        ls_saida-vbeln  = ls_cab-vbeln.
        ls_saida-matnr  = ls_ud-matnr.
        ls_saida-charg  = ls_ud-charg.
        ls_saida-menge  = ls_ud-menge.
        ls_saida-meins  = ls_ud-meins.
        ls_saida-lenum  = ls_ud-lenum.
        ls_saida-msg    = |UD { ls_ud-lenum } { ls_ud-lgtyp }/{ ls_ud-lgpla } (teste)|.
        APPEND ls_saida TO ct_msg.
      ENDLOOP.
    ENDIF.
    LOOP AT lt_return INTO ls_return WHERE type CA 'EAXWS'.
      CLEAR ls_saida.
      ls_saida-origem = ls_cab-origem.
      ls_saida-tknum  = ls_cab-tknum.
      ls_saida-vbeln  = ls_cab-vbeln.
      ls_saida-msg    = ls_return-message.
      " Mensagem vinda de função do WM / exit (fora da classe ZSEPEX):
      " mostra a classe e o número para localizar a origem
      IF ls_return-id IS NOT INITIAL AND ls_return-id <> 'ZSEPEX'.
        ls_saida-msg = |{ ls_return-id } { ls_return-number }: { ls_return-message }|.
      ENDIF.
      APPEND ls_saida TO ct_msg.
    ENDLOOP.
  ENDLOOP.
ENDFORM.

*&---------------------------------------------------------------------*
*&      Form  F_ACAO_SELECAO  (botões Criar OTs / Sincronizar do ALV)
*&---------------------------------------------------------------------*
*  Age só nas remessas das linhas marcadas, grava de verdade (sem modo
*  teste) após confirmação, e remonta a lista
*----------------------------------------------------------------------*
FORM f_acao_selecao USING pv_acao TYPE c.
  DATA: lo_sel    TYPE REF TO cl_salv_selections,
        lt_rows   TYPE salv_t_row,
        lv_row    TYPE i,
        ls_saida  TYPE ty_saida,
        lt_cab    TYPE zsepex_t_cab_tt,
        ls_cab    TYPE zsepex_t_cab,
        lt_msg    LIKE gt_saida,
        lo_log    TYPE REF TO zcl_sepex_log,
        lv_ext    TYPE balnrext,
        lx_erro   TYPE REF TO zcx_sepex,
        lv_texto  TYPE bapi_msg,
        lv_resp   TYPE c,
        lv_quest  TYPE string,
        lv_ok     TYPE i,
        lv_erro   TYPE i.

  TRY.
      zcl_sepex_auth=>verificar( iv_actvt = zif_sepex_const=>gc_actvt-regularizar
                                 iv_lgnum = p_lgnum ).
    CATCH zcx_sepex INTO lx_erro.
      lv_texto = lx_erro->get_texto( ).
      MESSAGE lv_texto TYPE 'S' DISPLAY LIKE 'E'.
      RETURN.
  ENDTRY.

  " Remessas distintas das linhas marcadas
  lo_sel  = go_alv->get_selections( ).
  lt_rows = lo_sel->get_selected_rows( ).
  LOOP AT lt_rows INTO lv_row.
    READ TABLE gt_saida INTO ls_saida INDEX lv_row.
    CHECK sy-subrc = 0 AND ls_saida-vbeln IS NOT INITIAL.
    READ TABLE lt_cab TRANSPORTING NO FIELDS WITH KEY vbeln = ls_saida-vbeln.
    CHECK sy-subrc <> 0.
    ls_cab = zcl_sepex_controle=>ler_cab( iv_lgnum = p_lgnum iv_vbeln = ls_saida-vbeln ).
    IF ls_cab IS NOT INITIAL.
      APPEND ls_cab TO lt_cab.
    ENDIF.
  ENDLOOP.
  IF lt_cab IS INITIAL.
    MESSAGE s021 DISPLAY LIKE 'E'.
    RETURN.
  ENDIF.

  IF pv_acao = 'C'.
    lv_quest = |Criar as OTs de regularização de { lines( lt_cab ) } remessa(s)?|.
  ELSE.
    lv_quest = |Sincronizar { lines( lt_cab ) } remessa(s) com WM/remessa?|.
  ENDIF.
  CALL FUNCTION 'POPUP_TO_CONFIRM'
    EXPORTING
      titlebar              = 'Separação Express'
      text_question         = lv_quest
      display_cancel_button = abap_false
    IMPORTING
      answer                = lv_resp
    EXCEPTIONS
      OTHERS                = 1.
  IF sy-subrc <> 0 OR lv_resp <> '1'.
    RETURN.
  ENDIF.

  IF pv_acao = 'C'.
    PERFORM f_criar_ots_cabs USING lt_cab space CHANGING lt_msg lv_ok lv_erro.
    MESSAGE s022 WITH lv_ok lv_erro.
  ELSE.
    lv_ext = 'ZSEPEX02'.
    CREATE OBJECT lo_log EXPORTING iv_extnumber = lv_ext.
    LOOP AT lt_cab INTO ls_cab.
      TRY.
          zcl_sepex_sinc=>sincronizar_remessa( iv_lgnum = ls_cab-lgnum
                                               iv_vbeln = ls_cab-vbeln
                                               io_log   = lo_log ).
        CATCH zcx_sepex INTO lx_erro.
          lo_log->add_excecao( lx_erro ).
          CLEAR ls_saida.
          ls_saida-origem = ls_cab-origem.
          ls_saida-tknum  = ls_cab-tknum.
          ls_saida-vbeln  = ls_cab-vbeln.
          ls_saida-msg    = lx_erro->get_texto( ).
          APPEND ls_saida TO lt_msg.
      ENDTRY.
    ENDLOOP.
    lo_log->salvar( ).
    lv_ok = lines( lt_cab ).
    MESSAGE s030 WITH lv_ok 0.
  ENDIF.

  gt_saida = lt_msg.
  PERFORM f_montar_saida.
  go_alv->refresh( refresh_mode = if_salv_c_refresh=>full ).
ENDFORM.

*&---------------------------------------------------------------------*
FORM f_ler_cabs CHANGING ct_cab TYPE zsepex_t_cab_tt.
  DATA: lr_status TYPE RANGE OF zsepex_status,
        ls_rst    LIKE LINE OF lr_status.

  IF s_status[] IS INITIAL.
    ls_rst-sign = 'I'. ls_rst-option = 'BT'.
    ls_rst-low  = zif_sepex_const=>gc_status-registrado.
    ls_rst-high = zif_sepex_const=>gc_status-em_regul.
    APPEND ls_rst TO lr_status.
  ELSE.
    lr_status = s_status[].
  ENDIF.
  ct_cab = zcl_sepex_controle=>ler_cabs_por_status( iv_lgnum  = p_lgnum
                                                   it_status = lr_status
                                                   it_tknum  = s_tknum[] ).
  DELETE ct_cab WHERE vbeln     NOT IN s_vbeln
                   OR refnr     NOT IN s_refnr
                   OR origem    NOT IN s_origem
                   OR origem_id NOT IN s_origid
                   OR dt_virt   NOT IN s_dtvirt.
  PERFORM f_filtrar_cabs CHANGING ct_cab.
ENDFORM.

*&---------------------------------------------------------------------*
*&      Form  F_FILTRAR_CABS
*&---------------------------------------------------------------------*
*  Filtros que não estão no cabeçalho: portão (cabeçalho ou, se vazio,
*  remessa), material/lote dos itens e OT/UD de regularização. Vale para
*  exibir, criar OTs e sincronizar, para as ações agirem só no filtrado.
*----------------------------------------------------------------------*
FORM f_filtrar_cabs CHANGING ct_cab TYPE zsepex_t_cab_tt.
  DATA: ls_cab   TYPE zsepex_t_cab,
        lt_itm   TYPE zsepex_t_itm_tt,
        ls_itm   TYPE zsepex_t_itm,
        lt_ot    TYPE zsepex_t_ot_tt,
        ls_ot    TYPE zsepex_t_ot,
        lv_lgtor TYPE lgtor,
        lv_lgbzo TYPE lgbzo,
        lv_ok    TYPE xfeld,
        lv_idx   TYPE i.

  IF s_lgtor[] IS INITIAL AND s_matnr[] IS INITIAL AND s_charg[] IS INITIAL
     AND s_tanum[] IS INITIAL AND s_lenum[] IS INITIAL.
    RETURN.
  ENDIF.

  LOOP AT ct_cab INTO ls_cab.
    lv_idx = sy-tabix.
    lv_ok  = 'X'.

    IF s_lgtor[] IS NOT INITIAL.
      lv_lgtor = ls_cab-lgtor.
      IF lv_lgtor IS INITIAL.
        zcl_sepex_wm=>ler_portao_remessa( EXPORTING iv_vbeln = ls_cab-vbeln
                                          IMPORTING ev_lgtor = lv_lgtor
                                                    ev_lgbzo = lv_lgbzo ).
      ENDIF.
      IF lv_lgtor NOT IN s_lgtor.
        CLEAR lv_ok.
      ENDIF.
    ENDIF.

    IF lv_ok = 'X' AND ( s_matnr[] IS NOT INITIAL OR s_charg[] IS NOT INITIAL ).
      lt_itm = zcl_sepex_controle=>ler_itens( iv_lgnum = ls_cab-lgnum iv_vbeln = ls_cab-vbeln ).
      CLEAR lv_ok.
      LOOP AT lt_itm INTO ls_itm WHERE matnr IN s_matnr AND charg IN s_charg.
        lv_ok = 'X'.
        EXIT.
      ENDLOOP.
    ENDIF.

    IF lv_ok = 'X' AND ( s_tanum[] IS NOT INITIAL OR s_lenum[] IS NOT INITIAL ).
      lt_ot = zcl_sepex_controle=>ler_ots( iv_lgnum = ls_cab-lgnum iv_vbeln = ls_cab-vbeln ).
      CLEAR lv_ok.
      LOOP AT lt_ot INTO ls_ot WHERE tanum IN s_tanum AND vlenr IN s_lenum
                                 AND matnr IN s_matnr AND charg IN s_charg.
        lv_ok = 'X'.
        EXIT.
      ENDLOOP.
    ENDIF.

    IF lv_ok IS INITIAL.
      DELETE ct_cab INDEX lv_idx.
    ENDIF.
  ENDLOOP.
ENDFORM.

*&---------------------------------------------------------------------*
FORM f_criar_ots.
  DATA: lt_cab  TYPE zsepex_t_cab_tt,
        lv_ok   TYPE i,
        lv_erro TYPE i.

  PERFORM f_ler_cabs CHANGING lt_cab.
  IF lt_cab IS INITIAL.
    MESSAGE s021.
    RETURN.
  ENDIF.
  PERFORM f_criar_ots_cabs USING lt_cab p_teste CHANGING gt_saida lv_ok lv_erro.
  MESSAGE s022 WITH lv_ok lv_erro.
ENDFORM.

*&---------------------------------------------------------------------*
FORM f_sincronizar.
  DATA: lo_log  TYPE REF TO zcl_sepex_log,
        lx_erro TYPE REF TO zcx_sepex,
        lt_cab  TYPE zsepex_t_cab_tt,
        ls_cab  TYPE zsepex_t_cab.

  DATA lv_ext TYPE balnrext.
  lv_ext = 'ZSEPEX02'.
  CREATE OBJECT lo_log EXPORTING iv_extnumber = lv_ext.
  PERFORM f_ler_cabs CHANGING lt_cab.
  LOOP AT lt_cab INTO ls_cab.
    TRY.
        zcl_sepex_sinc=>sincronizar_remessa( iv_lgnum = ls_cab-lgnum
                                             iv_vbeln = ls_cab-vbeln
                                             io_log   = lo_log ).
      CATCH zcx_sepex INTO lx_erro.
        lo_log->add_excecao( lx_erro ).
    ENDTRY.
  ENDLOOP.
  lo_log->salvar( ).
  DATA lv_qtd TYPE i.
  lv_qtd = lines( lt_cab ).
  MESSAGE s030 WITH lv_qtd 0.
ENDFORM.

*&---------------------------------------------------------------------*
FORM f_montar_saida.
  DATA: lt_cab   TYPE zsepex_t_cab_tt,
        ls_cab   TYPE zsepex_t_cab,
        lt_itm   TYPE zsepex_t_itm_tt,
        ls_itm   TYPE zsepex_t_itm,
        lt_ot    TYPE zsepex_t_ot_tt,
        ls_ot    TYPE zsepex_t_ot,
        ls_saida TYPE ty_saida,
        lv_lgtor TYPE lgtor,
        lv_lgbzo TYPE lgbzo,
        lv_idx   TYPE i,
        lv_tem_ot TYPE xfeld,
        lv_palet_txt TYPE string,
        lt_saida_msg LIKE gt_saida.

  " Mensagens já acumuladas pelas ações ficam no fim
  lt_saida_msg = gt_saida.
  CLEAR gt_saida.

  PERFORM f_ler_cabs CHANGING lt_cab.
  LOOP AT lt_cab INTO ls_cab.
    lt_itm = zcl_sepex_controle=>ler_itens( iv_lgnum = ls_cab-lgnum iv_vbeln = ls_cab-vbeln ).
    lt_ot  = zcl_sepex_controle=>ler_ots( iv_lgnum = ls_cab-lgnum iv_vbeln = ls_cab-vbeln ).
    DELETE lt_itm WHERE matnr NOT IN s_matnr OR charg NOT IN s_charg.
    " OT / UD de regularização: fica só o item que tem OT no filtro
    IF s_tanum[] IS NOT INITIAL OR s_lenum[] IS NOT INITIAL.
      LOOP AT lt_itm INTO ls_itm.
        lv_idx = sy-tabix.
        CLEAR lv_tem_ot.
        LOOP AT lt_ot INTO ls_ot WHERE vbeln = ls_itm-vbeln AND posnr = ls_itm-posnr
                                   AND tanum IN s_tanum AND vlenr IN s_lenum.
          lv_tem_ot = 'X'.
          EXIT.
        ENDLOOP.
        IF lv_tem_ot IS INITIAL.
          DELETE lt_itm INDEX lv_idx.
        ENDIF.
      ENDLOOP.
    ENDIF.
    " Portão/zona: cabeçalho Express; registros antigos caem na remessa
    lv_lgtor = ls_cab-lgtor.
    lv_lgbzo = ls_cab-lgbzo.
    IF lv_lgtor IS INITIAL.
      zcl_sepex_wm=>ler_portao_remessa( EXPORTING iv_vbeln = ls_cab-vbeln
                                        IMPORTING ev_lgtor = lv_lgtor
                                                  ev_lgbzo = lv_lgbzo ).
    ENDIF.
    LOOP AT lt_itm INTO ls_itm.
      CLEAR ls_saida.
      MOVE-CORRESPONDING ls_itm TO ls_saida.
      ls_saida-origem  = ls_cab-origem.
      ls_saida-tknum   = ls_cab-tknum.
      ls_saida-dt_virt = ls_cab-dt_virt.
      ls_saida-lgtor   = lv_lgtor.
      ls_saida-lgbzo   = lv_lgbzo.
      IF ls_cab-dt_virt IS NOT INITIAL.
        ls_saida-dias = sy-datum - ls_cab-dt_virt.
      ENDIF.
      LOOP AT lt_ot INTO ls_ot WHERE vbeln = ls_itm-vbeln AND posnr = ls_itm-posnr
                                 AND pquit = space.
        ls_saida-qtd_em_ot = ls_saida-qtd_em_ot + ls_ot-vsolm.
        ls_saida-tanum = ls_ot-tanum.
        ls_saida-lenum = ls_ot-vlenr.
      ENDLOOP.
      IF ls_saida-tanum IS NOT INITIAL.
        SELECT SINGLE queue FROM ltak INTO ls_saida-queue
          WHERE lgnum = ls_cab-lgnum AND tanum = ls_saida-tanum.
      ENDIF.
      ls_saida-qtd_pend = ls_itm-menge - ls_itm-qtd_regul - ls_saida-qtd_em_ot.
      IF ls_saida-qtd_pend < 0.
        ls_saida-qtd_pend = 0.
      ENDIF.
      " Só itens em aberto: com saldo sem OT ou com OT ainda não confirmada
      IF p_sopend = 'X' AND ls_saida-qtd_pend = 0 AND ls_saida-qtd_em_ot = 0.
        CONTINUE.
      ENDIF.
      ls_saida-status_txt = zcl_sepex_controle=>texto_status( ls_itm-status ).
      SELECT SINGLE maktx FROM makt INTO ls_saida-maktx
        WHERE matnr = ls_itm-matnr AND spras = sy-langu.
      " Paletização (MLGN) na unidade do item: é o que separa palete
      " fechado (posições) de fração (avulso). 0 com MLGN preenchida =
      " unidade da paletização sem conversão para a unidade do item
      zcl_sepex_ud=>ler_paletizacao( EXPORTING iv_lgnum = ls_cab-lgnum
                                               iv_matnr = ls_itm-matnr
                                               iv_meins = ls_itm-meins
                                     IMPORTING ev_lhmg      = ls_saida-qtd_palete
                                               ev_palet_txt = lv_palet_txt ).
      ls_saida-palet_mlgn = lv_palet_txt.
      APPEND ls_saida TO gt_saida.
    ENDLOOP.
  ENDLOOP.
  APPEND LINES OF lt_saida_msg TO gt_saida.
ENDFORM.

*&---------------------------------------------------------------------*
FORM f_exibir_alv.
  DATA: lo_cols    TYPE REF TO cl_salv_columns_table,
        lo_col     TYPE REF TO cl_salv_column_table,
        lo_funcs   TYPE REF TO cl_salv_functions_list,
        lo_sel     TYPE REF TO cl_salv_selections,
        lo_events  TYPE REF TO cl_salv_events_table,
        lx_salv    TYPE REF TO cx_salv_error,
        lx_nf      TYPE REF TO cx_salv_not_found.

  IF gt_saida IS INITIAL.
    MESSAGE s021.
    RETURN.
  ENDIF.

  TRY.
      " No container padrão da tela de lista (e não em tela cheia), para o
      " ALV aceitar o botão próprio (ADD_FUNCTION); por isso o WRITE no fim
      cl_salv_table=>factory( EXPORTING r_container  = cl_gui_container=>default_screen
                              IMPORTING r_salv_table = go_alv
                              CHANGING  t_table      = gt_saida ).
      lo_funcs = go_alv->get_functions( ).
      lo_funcs->set_all( abap_true ).
      lo_funcs->add_function( name     = 'CRIAR_OT'
                              icon     = '@15@'
                              text     = 'Criar OTs'
                              tooltip  = 'Criar OTs de regularização das remessas selecionadas'
                              position = if_salv_c_function_position=>right_of_salv_functions ).
      lo_funcs->add_function( name     = 'SINCRONIZAR'
                              icon     = '@42@'
                              text     = 'Sincronizar'
                              tooltip  = 'Sincronizar as remessas selecionadas com WM/remessa'
                              position = if_salv_c_function_position=>right_of_salv_functions ).
      lo_funcs->add_function( name     = 'OTS'
                              icon     = '@10@'
                              text     = 'OTs'
                              tooltip  = 'Todas as OTs de regularização das remessas selecionadas (abertas e confirmadas)'
                              position = if_salv_c_function_position=>right_of_salv_functions ).
      lo_funcs->add_function( name     = 'PORTAO'
                              icon     = '@3P@'
                              text     = 'Portão/Zona'
                              tooltip  = 'Definir portão e zona de expedição (remessa e OTs de regularização)'
                              position = if_salv_c_function_position=>right_of_salv_functions ).
      lo_sel = go_alv->get_selections( ).
      lo_sel->set_selection_mode( if_salv_c_selection_mode=>row_column ).
      lo_events = go_alv->get_event( ).
      CREATE OBJECT go_handler.
      SET HANDLER go_handler->on_added_function FOR lo_events.
      lo_cols = go_alv->get_columns( ).
      lo_cols->set_optimize( abap_true ).
      TRY.
          lo_col ?= lo_cols->get_column( 'QTD_EM_OT' ).
          lo_col->set_short_text( 'Em OT' ).
          lo_col->set_medium_text( 'Qtd em OT aberta' ).
          lo_col->set_long_text( 'Quantidade em OT de regulariz. aberta' ).
          lo_col ?= lo_cols->get_column( 'QTD_PEND' ).
          lo_col->set_short_text( 'Pendente' ).
          lo_col->set_medium_text( 'Qtd pendente' ).
          lo_col->set_long_text( 'Quantidade pendente sem OT' ).
          lo_col ?= lo_cols->get_column( 'STATUS_TXT' ).
          lo_col->set_short_text( 'Status' ).
          lo_col->set_medium_text( 'Status Express' ).
          lo_col->set_long_text( 'Status Separação Express' ).
          lo_col ?= lo_cols->get_column( 'DIAS' ).
          lo_col->set_short_text( 'Dias' ).
          lo_col->set_medium_text( 'Dias em aberto' ).
          lo_col->set_long_text( 'Dias desde a separação virtual' ).
          lo_col ?= lo_cols->get_column( 'MSG' ).
          lo_col->set_short_text( 'Mensagem' ).
          lo_col->set_medium_text( 'Mensagem' ).
          lo_col->set_long_text( 'Mensagem da ação' ).
          lo_col ?= lo_cols->get_column( 'LENUM' ).
          lo_col->set_short_text( 'UD' ).
          lo_col->set_medium_text( 'UD da OT' ).
          lo_col->set_long_text( 'UD de origem da OT de regulariz.' ).
          lo_col ?= lo_cols->get_column( 'LGTOR' ).
          lo_col->set_short_text( 'Portão' ).
          lo_col->set_medium_text( 'Portão' ).
          lo_col->set_long_text( 'Portão de expedição' ).
          lo_col ?= lo_cols->get_column( 'LGBZO' ).
          lo_col->set_short_text( 'Zona' ).
          lo_col->set_medium_text( 'Zona' ).
          lo_col->set_long_text( 'Zona de disponibilização' ).
          lo_col ?= lo_cols->get_column( 'QUEUE' ).
          lo_col->set_short_text( 'Fila RF' ).
          lo_col->set_medium_text( 'Fila RF' ).
          lo_col->set_long_text( 'Fila RF da OT de regularização' ).
          lo_col ?= lo_cols->get_column( 'QTD_PALETE' ).
          lo_col->set_short_text( 'Qtd palete' ).
          lo_col->set_medium_text( 'Qtd por palete' ).
          lo_col->set_long_text( 'Paletização (MLGN) na unid. do item' ).
          lo_col ?= lo_cols->get_column( 'PALET_MLGN' ).
          lo_col->set_short_text( 'Palet.MLGN' ).
          lo_col->set_medium_text( 'Paletização MLGN' ).
          lo_col->set_long_text( 'Paletização na MLGN (qtd + unidade)' ).
        CATCH cx_salv_not_found INTO lx_nf.
      ENDTRY.
      go_alv->display( ).
    CATCH cx_salv_error INTO lx_salv.
      MESSAGE lx_salv TYPE 'S' DISPLAY LIKE 'E'.
      RETURN.
  ENDTRY.
  " Tela de lista que hospeda o DEFAULT_SCREEN
  WRITE space.
ENDFORM.

*&---------------------------------------------------------------------*
*&      Form  F_PORTAO_ZONA  (botão do ALV)
*&---------------------------------------------------------------------*
*  Portão/zona para as remessas das linhas selecionadas: pergunta no
*  popup (padrão = 1ª linha), valida em T30B/T30C e aplica por remessa
*----------------------------------------------------------------------*
FORM f_portao_zona.
  DATA: lo_sel    TYPE REF TO cl_salv_selections,
        lt_rows   TYPE salv_t_row,
        lv_row    TYPE i,
        ls_saida  TYPE ty_saida,
        ls_prim   TYPE ty_saida,
        lt_vbeln  TYPE STANDARD TABLE OF vbeln_vl,
        lv_vbeln  TYPE vbeln_vl,
        lv_lgtor  TYPE lgtor,
        lv_lgbzo  TYPE lgbzo,
        lv_cancel TYPE xfeld,
        lt_msg    LIKE gt_saida,
        lo_log    TYPE REF TO zcl_sepex_log,
        lv_ext    TYPE balnrext,
        lx_erro   TYPE REF TO zcx_sepex,
        lv_texto  TYPE bapi_msg.

  " Autorização de regularização (a lista pode ter sido aberta só com exibir)
  TRY.
      zcl_sepex_auth=>verificar( iv_actvt = zif_sepex_const=>gc_actvt-regularizar
                                 iv_lgnum = p_lgnum ).
    CATCH zcx_sepex INTO lx_erro.
      lv_texto = lx_erro->get_texto( ).
      MESSAGE lv_texto TYPE 'S' DISPLAY LIKE 'E'.
      RETURN.
  ENDTRY.

  " Remessas distintas das linhas marcadas (ignora linhas só de mensagem)
  lo_sel  = go_alv->get_selections( ).
  lt_rows = lo_sel->get_selected_rows( ).
  LOOP AT lt_rows INTO lv_row.
    READ TABLE gt_saida INTO ls_saida INDEX lv_row.
    IF sy-subrc = 0 AND ls_saida-vbeln IS NOT INITIAL.
      IF ls_prim IS INITIAL.
        ls_prim = ls_saida.
      ENDIF.
      APPEND ls_saida-vbeln TO lt_vbeln.
    ENDIF.
  ENDLOOP.
  SORT lt_vbeln.
  DELETE ADJACENT DUPLICATES FROM lt_vbeln.
  IF lt_vbeln IS INITIAL.
    MESSAGE s021 DISPLAY LIKE 'E'.
    RETURN.
  ENDIF.

  PERFORM f_popup_portao USING    ls_prim-lgtor ls_prim-lgbzo
                         CHANGING lv_lgtor lv_lgbzo lv_cancel.
  IF lv_cancel = 'X'.
    RETURN.
  ENDIF.

  " Validação: portão (T30B) e zona do portão (T30C), no depósito
  SELECT SINGLE lgtor FROM t30b INTO lv_lgtor
    WHERE lgnum = p_lgnum AND lgtor = lv_lgtor.
  IF sy-subrc <> 0.
    MESSAGE s037 WITH lv_lgtor p_lgnum DISPLAY LIKE 'E'.
    RETURN.
  ENDIF.
  IF lv_lgbzo IS NOT INITIAL.
    SELECT SINGLE lgbzo FROM t30c INTO lv_lgbzo
      WHERE lgnum = p_lgnum AND lgtor = lv_lgtor AND lgbzo = lv_lgbzo.
    IF sy-subrc <> 0.
      MESSAGE s038 WITH lv_lgbzo lv_lgtor DISPLAY LIKE 'E'.
      RETURN.
    ENDIF.
  ENDIF.

  lv_ext = 'ZSEPEX02'.
  CREATE OBJECT lo_log EXPORTING iv_extnumber = lv_ext.
  LOOP AT lt_vbeln INTO lv_vbeln.
    PERFORM f_aplicar_portao_remessa USING    lv_vbeln lv_lgtor lv_lgbzo lo_log
                                     CHANGING lt_msg.
  ENDLOOP.
  lo_log->salvar( ).

  " Remonta a lista (F_MONTAR_SAIDA guarda o conteúdo atual como
  " mensagens no fim) e atualiza o ALV
  gt_saida = lt_msg.
  PERFORM f_montar_saida.
  go_alv->refresh( refresh_mode = if_salv_c_refresh=>full ).
ENDFORM.

*&---------------------------------------------------------------------*
*&      Form  F_LISTAR_OTS  (botão OTs)
*&---------------------------------------------------------------------*
*  Todas as OTs de regularização (ZSEPEX_T_OT) das remessas marcadas,
*  abertas e confirmadas, com dados do cabeçalho WM (LTAK). Sem linha
*  marcada: todas as remessas da lista. Clique na OT abre a LT21.
*----------------------------------------------------------------------*
FORM f_listar_ots.
  TYPES: BEGIN OF lty_ltak,
           lgnum TYPE lgnum,
           tanum TYPE tanum,
           kquit TYPE ltak-kquit,
           queue TYPE lrf_queue,
           lgtor TYPE lgtor,
           lgbzo TYPE lgbzo,
           bdatu TYPE ltak-bdatu,
         END OF lty_ltak,
         BEGIN OF lty_ltap,
           lgnum TYPE lgnum,
           tanum TYPE tanum,
           tapos TYPE tapos,
           vltyp TYPE ltap-vltyp,
           vlpla TYPE ltap-vlpla,
         END OF lty_ltap,
         BEGIN OF lty_vol,
           tanum    TYPE tanum,
           tapos    TYPE tapos,
           volume   TYPE zsepex_volume,
           tipo_vol TYPE zsepex_tipo_vol,
         END OF lty_vol.
  DATA: lo_sel    TYPE REF TO cl_salv_selections,
        lt_rows   TYPE salv_t_row,
        lv_row    TYPE i,
        ls_saida  TYPE ty_saida,
        lt_vbeln  TYPE STANDARD TABLE OF vbeln_vl,
        lv_vbeln  TYPE vbeln_vl,
        lt_ot     TYPE zsepex_t_ot_tt,
        ls_ot     TYPE zsepex_t_ot,
        ls_lista  TYPE ty_ot_lista,
        lt_ltak   TYPE STANDARD TABLE OF lty_ltak,
        ls_ltak   TYPE lty_ltak,
        lt_ltap   TYPE STANDARD TABLE OF lty_ltap,
        ls_ltap   TYPE lty_ltap,
        lt_vol    TYPE STANDARD TABLE OF lty_vol,
        ls_vol    TYPE lty_vol,
        lo_cols   TYPE REF TO cl_salv_columns_table,
        lo_col    TYPE REF TO cl_salv_column_table,
        lo_events TYPE REF TO cl_salv_events_table,
        lx_salv   TYPE REF TO cx_salv_error,
        lx_nf     TYPE REF TO cx_salv_not_found.
  FIELD-SYMBOLS <ls_lista> TYPE ty_ot_lista.

  " Remessas: linhas marcadas ou, sem marcação, toda a lista
  lo_sel  = go_alv->get_selections( ).
  lt_rows = lo_sel->get_selected_rows( ).
  IF lt_rows IS INITIAL.
    LOOP AT gt_saida INTO ls_saida WHERE vbeln IS NOT INITIAL.
      APPEND ls_saida-vbeln TO lt_vbeln.
    ENDLOOP.
  ELSE.
    LOOP AT lt_rows INTO lv_row.
      READ TABLE gt_saida INTO ls_saida INDEX lv_row.
      IF sy-subrc = 0 AND ls_saida-vbeln IS NOT INITIAL.
        APPEND ls_saida-vbeln TO lt_vbeln.
      ENDIF.
    ENDLOOP.
  ENDIF.
  SORT lt_vbeln.
  DELETE ADJACENT DUPLICATES FROM lt_vbeln.
  IF lt_vbeln IS INITIAL.
    MESSAGE s021 DISPLAY LIKE 'E'.
    RETURN.
  ENDIF.

  CLEAR gt_ots.
  LOOP AT lt_vbeln INTO lv_vbeln.
    lt_ot = zcl_sepex_controle=>ler_ots( iv_lgnum = p_lgnum iv_vbeln = lv_vbeln ).
    LOOP AT lt_ot INTO ls_ot.
      CLEAR ls_lista.
      MOVE-CORRESPONDING ls_ot TO ls_lista.
      IF ls_ot-inteira = 'X'.
        ls_lista-tipo = 'Palete'.
      ELSE.
        ls_lista-tipo = 'Avulso'.
      ENDIF.
      APPEND ls_lista TO gt_ots.
    ENDLOOP.
  ENDLOOP.
  IF gt_ots IS INITIAL.
    MESSAGE 'Nenhuma OT de regularização para as remessas selecionadas' TYPE 'S' DISPLAY LIKE 'W'.
    RETURN.
  ENDIF.

  " Cabeçalho WM: confirmação, fila, portão, zona, data de criação
  SELECT lgnum tanum kquit queue lgtor lgbzo bdatu
    FROM ltak INTO TABLE lt_ltak
    FOR ALL ENTRIES IN gt_ots
    WHERE lgnum = p_lgnum
      AND tanum = gt_ots-tanum.
  SORT lt_ltak BY lgnum tanum.
  " Posição de origem de cada item (tipo de depósito / posição da UD)
  SELECT lgnum tanum tapos vltyp vlpla
    FROM ltap INTO TABLE lt_ltap
    FOR ALL ENTRIES IN gt_ots
    WHERE lgnum = p_lgnum
      AND tanum = gt_ots-tanum.
  SORT lt_ltap BY lgnum tanum tapos.
  " Volume (HU) gravado pelo RF Express (ZSEPEXRF)
  SELECT tanum tapos volume tipo_vol
    FROM zsepex_t_vol INTO TABLE lt_vol
    FOR ALL ENTRIES IN gt_ots
    WHERE lgnum = p_lgnum
      AND tanum = gt_ots-tanum.
  SORT lt_vol BY tanum tapos.
  LOOP AT gt_ots ASSIGNING <ls_lista>.
    READ TABLE lt_ltak INTO ls_ltak WITH KEY lgnum = p_lgnum tanum = <ls_lista>-tanum
                                    BINARY SEARCH.
    IF sy-subrc = 0.
      <ls_lista>-kquit = ls_ltak-kquit.
      <ls_lista>-queue = ls_ltak-queue.
      <ls_lista>-lgtor = ls_ltak-lgtor.
      <ls_lista>-lgbzo = ls_ltak-lgbzo.
      <ls_lista>-bdatu = ls_ltak-bdatu.
    ENDIF.
    READ TABLE lt_ltap INTO ls_ltap WITH KEY lgnum = p_lgnum tanum = <ls_lista>-tanum
                                             tapos = <ls_lista>-tapos BINARY SEARCH.
    IF sy-subrc = 0.
      <ls_lista>-vltyp = ls_ltap-vltyp.
      <ls_lista>-vlpla = ls_ltap-vlpla.
    ENDIF.
    READ TABLE lt_vol INTO ls_vol WITH KEY tanum = <ls_lista>-tanum
                                           tapos = <ls_lista>-tapos BINARY SEARCH.
    IF sy-subrc = 0.
      <ls_lista>-volume   = ls_vol-volume.
      <ls_lista>-tipo_vol = ls_vol-tipo_vol.
    ENDIF.
  ENDLOOP.
  SORT gt_ots BY vbeln tanum tapos.

  TRY.
      cl_salv_table=>factory( IMPORTING r_salv_table = go_alv_ot
                              CHANGING  t_table      = gt_ots ).
      go_alv_ot->set_screen_popup( start_column = 2 end_column = 160
                                   start_line   = 2 end_line   = 22 ).
      go_alv_ot->get_functions( )->set_all( abap_true ).
      go_alv_ot->get_display_settings( )->set_list_header( 'OTs de regularização' ).
      lo_cols = go_alv_ot->get_columns( ).
      lo_cols->set_optimize( abap_true ).
      TRY.
          lo_col ?= lo_cols->get_column( 'TANUM' ).
          lo_col->set_cell_type( if_salv_c_cell_type=>hotspot ).
          lo_col ?= lo_cols->get_column( 'TIPO' ).
          lo_col->set_short_text( 'Tipo' ).
          lo_col->set_medium_text( 'Tipo da OT' ).
          lo_col->set_long_text( 'Tipo da OT (palete inteiro / avulso)' ).
          lo_col ?= lo_cols->get_column( 'VLTYP' ).
          lo_col->set_short_text( 'TpDep orig' ).
          lo_col->set_medium_text( 'Tipo dep. origem' ).
          lo_col->set_long_text( 'Tipo de depósito de origem da UD' ).
          lo_col ?= lo_cols->get_column( 'VLPLA' ).
          lo_col->set_short_text( 'Pos.origem' ).
          lo_col->set_medium_text( 'Posição de origem' ).
          lo_col->set_long_text( 'Posição de origem da UD' ).
          lo_col ?= lo_cols->get_column( 'VOLUME' ).
          lo_col->set_short_text( 'HU' ).
          lo_col->set_medium_text( 'HU (volume)' ).
          lo_col->set_long_text( 'HU lida no RF Express (volume)' ).
          lo_col ?= lo_cols->get_column( 'TIPO_VOL' ).
          lo_col->set_short_text( 'Tp vol' ).
          lo_col->set_medium_text( 'Tipo volume' ).
          lo_col->set_long_text( 'Tipo do volume (U = UD, E = avulso)' ).
          lo_col ?= lo_cols->get_column( 'PQUIT' ).
          lo_col->set_short_text( 'Item conf' ).
          lo_col->set_medium_text( 'Item confirmado' ).
          lo_col->set_long_text( 'Item da OT confirmado' ).
          lo_col ?= lo_cols->get_column( 'KQUIT' ).
          lo_col->set_short_text( 'OT conf' ).
          lo_col->set_medium_text( 'OT confirmada' ).
          lo_col->set_long_text( 'OT confirmada (cabeçalho)' ).
          lo_col ?= lo_cols->get_column( 'QUEUE' ).
          lo_col->set_short_text( 'Fila RF' ).
          lo_col->set_medium_text( 'Fila RF' ).
          lo_col->set_long_text( 'Fila RF da OT' ).
          lo_col ?= lo_cols->get_column( 'VSOLM' ).
          lo_col->set_short_text( 'Qtd teór' ).
          lo_col->set_medium_text( 'Qtd teórica' ).
          lo_col->set_long_text( 'Quantidade teórica da OT' ).
          lo_col ?= lo_cols->get_column( 'NISTM' ).
          lo_col->set_short_text( 'Qtd real' ).
          lo_col->set_medium_text( 'Qtd real' ).
          lo_col->set_long_text( 'Quantidade real confirmada' ).
          lo_col ?= lo_cols->get_column( 'NDIFA' ).
          lo_col->set_short_text( 'Diferença' ).
          lo_col->set_medium_text( 'Qtd diferença' ).
          lo_col->set_long_text( 'Quantidade de diferença' ).
        CATCH cx_salv_not_found INTO lx_nf.
      ENDTRY.
      lo_events = go_alv_ot->get_event( ).
      SET HANDLER go_handler->on_ot_link_click FOR lo_events.
      go_alv_ot->display( ).
    CATCH cx_salv_error INTO lx_salv.
      MESSAGE lx_salv TYPE 'S' DISPLAY LIKE 'E'.
  ENDTRY.
ENDFORM.

*&---------------------------------------------------------------------*
*&      Form  F_POPUP_PORTAO
*&---------------------------------------------------------------------*
*  Campos LIKP-LGTOR / LIKP-LGBZO: F4 pelas tabelas de verificação
*----------------------------------------------------------------------*
FORM f_popup_portao USING    pv_lgtor_ini TYPE lgtor
                             pv_lgbzo_ini TYPE lgbzo
                    CHANGING cv_lgtor     TYPE lgtor
                             cv_lgbzo     TYPE lgbzo
                             cv_cancel    TYPE xfeld.
  DATA: lt_sval TYPE STANDARD TABLE OF sval,
        ls_sval TYPE sval,
        lv_rc   TYPE c LENGTH 1.

  CLEAR: cv_cancel, cv_lgtor, cv_lgbzo.
  ls_sval-tabname   = 'LIKP'.
  ls_sval-fieldname = 'LGTOR'.
  ls_sval-value     = pv_lgtor_ini.
  ls_sval-field_obl = 'X'.
  ls_sval-fieldtext = 'Portão'.
  APPEND ls_sval TO lt_sval.
  CLEAR ls_sval.
  ls_sval-tabname   = 'LIKP'.
  ls_sval-fieldname = 'LGBZO'.
  ls_sval-value     = pv_lgbzo_ini.
  ls_sval-fieldtext = 'Zona'.
  APPEND ls_sval TO lt_sval.

  CALL FUNCTION 'POPUP_GET_VALUES'
    EXPORTING
      popup_title     = 'Portão / zona de expedição'
    IMPORTING
      returncode      = lv_rc
    TABLES
      fields          = lt_sval
    EXCEPTIONS
      error_in_fields = 1
      OTHERS          = 2.
  IF sy-subrc <> 0 OR lv_rc = 'A'.
    cv_cancel = 'X'.
    RETURN.
  ENDIF.
  READ TABLE lt_sval INTO ls_sval INDEX 1.
  cv_lgtor = ls_sval-value.
  READ TABLE lt_sval INTO ls_sval INDEX 2.
  cv_lgbzo = ls_sval-value.
ENDFORM.

*&---------------------------------------------------------------------*
*&      Form  F_APLICAR_PORTAO_REMESSA
*&---------------------------------------------------------------------*
*  Uma remessa: bloqueio Express -> cabeçalho (MODIFY) -> remessa via
*  WS_DELIVERY_UPDATE se ainda sem saída (o commit dela leva o cabeçalho)
*  -> cada OT de regularização aberta (portão/zona + fila, commit por OT)
*----------------------------------------------------------------------*
FORM f_aplicar_portao_remessa USING    pv_vbeln TYPE vbeln_vl
                                       pv_lgtor TYPE lgtor
                                       pv_lgbzo TYPE lgbzo
                                       po_log   TYPE REF TO zcl_sepex_log
                              CHANGING ct_msg   LIKE gt_saida.
  DATA: ls_cab   TYPE zsepex_t_cab,
        ls_par   TYPE zsepex_t_par,
        lt_ot    TYPE zsepex_t_ot_tt,
        ls_ot    TYPE zsepex_t_ot,
        lv_kostk TYPE kostk,
        lv_lvstk TYPE lvstk,
        lv_wbstk TYPE wbstk,
        lv_qtd   TYPE i,
        lv_pref  TYPE zsepex_fila_reg,
        lv_bloq  TYPE xfeld,
        lx_erro  TYPE REF TO zcx_sepex,
        ls_msg   TYPE ty_saida.

  ls_msg-vbeln = pv_vbeln.
  TRY.
      ls_par = zcl_sepex_controle=>ler_param( p_lgnum ).
      zcl_sepex_controle=>bloquear( iv_lgnum = p_lgnum iv_vbeln = pv_vbeln ).
      lv_bloq = 'X'.

      " a) cabeçalho Express (sem commit ainda)
      ls_cab = zcl_sepex_controle=>gravar_portao_zona( iv_lgnum = p_lgnum
                                                       iv_vbeln = pv_vbeln
                                                       iv_lgtor = pv_lgtor
                                                       iv_lgbzo = pv_lgbzo ).
      IF ls_cab IS INITIAL.
        zcx_sepex=>raise_msg( iv_msgno = '002' iv_msgv1 = pv_vbeln ).
      ENDIF.
      ls_msg-origem = ls_cab-origem.
      ls_msg-tknum  = ls_cab-tknum.

      " b) remessa, só sem saída de mercadoria
      zcl_sepex_wm=>ler_status_remessa( EXPORTING iv_vbeln = pv_vbeln
                                        IMPORTING ev_kostk = lv_kostk
                                                  ev_lvstk = lv_lvstk
                                                  ev_wbstk = lv_wbstk ).
      IF lv_wbstk <> 'C'.
        zcl_sepex_wm=>atualizar_portao_remessa( iv_vbeln = pv_vbeln
                                                iv_lgtor = pv_lgtor
                                                iv_lgbzo = pv_lgbzo ).
      ELSE.
        COMMIT WORK AND WAIT.
        po_log->add_msg( iv_msgty = 'W' iv_msgno = '039' iv_msgv1 = pv_vbeln ).
        MESSAGE s039 WITH pv_vbeln INTO ls_msg-msg.
        APPEND ls_msg TO ct_msg.
      ENDIF.

      " c) OTs de regularização abertas: fila por tipo (OT com palete
      "    inteiro -> FILA_PAL; só frações/avulso -> FILA_AVS)
      lt_ot = zcl_sepex_controle=>ler_ots( iv_lgnum = p_lgnum iv_vbeln = pv_vbeln ).
      DELETE lt_ot WHERE pquit = 'X'.
      SORT lt_ot BY tanum inteira DESCENDING.
      DELETE ADJACENT DUPLICATES FROM lt_ot COMPARING tanum.
      LOOP AT lt_ot INTO ls_ot.
        IF ls_ot-inteira = 'X'.
          lv_pref = ls_par-fila_pal.
        ELSE.
          lv_pref = ls_par-fila_avs.
        ENDIF.
        TRY.
            zcl_sepex_wm=>aplicar_portao_ot( iv_lgnum     = p_lgnum
                                             iv_tanum     = ls_ot-tanum
                                             iv_lgtor     = pv_lgtor
                                             iv_lgbzo     = pv_lgbzo
                                             iv_fila      = lv_pref ).
            lv_qtd = lv_qtd + 1.
          CATCH zcx_sepex INTO lx_erro.
            po_log->add_excecao( lx_erro ).
            ls_msg-tanum = ls_ot-tanum.
            ls_msg-msg   = lx_erro->get_texto( ).
            APPEND ls_msg TO ct_msg.
            CLEAR ls_msg-tanum.
        ENDTRY.
      ENDLOOP.

      zcl_sepex_controle=>desbloquear( iv_lgnum = p_lgnum iv_vbeln = pv_vbeln ).
      po_log->add_msg( iv_msgno = '036' iv_msgv1 = pv_lgtor iv_msgv2 = pv_lgbzo
                       iv_msgv3 = pv_vbeln iv_msgv4 = lv_qtd ).
      MESSAGE s036 WITH pv_lgtor pv_lgbzo pv_vbeln lv_qtd INTO ls_msg-msg.
      APPEND ls_msg TO ct_msg.

    CATCH zcx_sepex INTO lx_erro.
      ROLLBACK WORK.
      IF lv_bloq = 'X'.
        zcl_sepex_controle=>desbloquear( iv_lgnum = p_lgnum iv_vbeln = pv_vbeln ).
      ENDIF.
      po_log->add_excecao( lx_erro ).
      ls_msg-msg = lx_erro->get_texto( ).
      APPEND ls_msg TO ct_msg.
  ENDTRY.
ENDFORM.

*----------------------------------------------------------------------*
* Implementação dos eventos do ALV (depois da tela de seleção, usa P_LGNUM)
*----------------------------------------------------------------------*
CLASS lcl_handler IMPLEMENTATION.
  METHOD on_added_function.
    CASE e_salv_function.
      WHEN 'PORTAO'.
        PERFORM f_portao_zona.
      WHEN 'CRIAR_OT'.
        PERFORM f_acao_selecao USING 'C'.
      WHEN 'SINCRONIZAR'.
        PERFORM f_acao_selecao USING 'S'.
      WHEN 'OTS'.
        PERFORM f_listar_ots.
    ENDCASE.
  ENDMETHOD.

  METHOD on_ot_link_click.
    DATA ls_ot TYPE ty_ot_lista.
    READ TABLE gt_ots INTO ls_ot INDEX row.
    CHECK sy-subrc = 0 AND column = 'TANUM' AND ls_ot-tanum IS NOT INITIAL.
    SET PARAMETER ID 'LGN' FIELD p_lgnum.
    SET PARAMETER ID 'TAN' FIELD ls_ot-tanum.
    CALL TRANSACTION 'LT21' AND SKIP FIRST SCREEN.
  ENDMETHOD.
ENDCLASS.
