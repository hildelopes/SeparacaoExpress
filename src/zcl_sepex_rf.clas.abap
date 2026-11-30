"! Separação Express - lógica do RF de regularização (ZSEPEXRF).
"! O operador trabalha dirigido pela fila RF (LRF_WKQU): o RF traz a
"! próxima OT de regularização Express aberta da fila, mostra item a item
"! e, a cada HU pré-impressa lida, confirma o item (L_TO_CONFIRM) e grava
"! o volume em ZSEPEX_T_VOL. A HU é só o volume da carga para a
"! conferência de expedição (ZWMRF0002): VEKP/VEPO não são alteradas,
"! porque a remessa Express já tem saída de mercadoria.
CLASS zcl_sepex_rf DEFINITION
  PUBLIC
  FINAL
  CREATE PUBLIC.

  PUBLIC SECTION.
    TYPES: BEGIN OF ty_item,
             tanum   TYPE tanum,
             tapos   TYPE tapos,
             matnr   TYPE matnr,
             maktx   TYPE maktx,
             charg   TYPE charg_d,
             vltyp   TYPE ltap-vltyp,
             vlpla   TYPE ltap-vlpla,
             vlenr   TYPE lenum,
             vsola   TYPE zsepex_qtd,
             altme   TYPE meins,
             vsolm   TYPE zsepex_qtd,
             meins   TYPE meins,
             pquit   TYPE xfeld,
             vbeln   TYPE vbeln_vl,
             posnr   TYPE posnr_vl,
             inteira TYPE xfeld,
             tknum   TYPE tknum,
             lgtor   TYPE lgtor,
             lgbzo   TYPE lgbzo,
             volume  TYPE zsepex_volume,
           END OF ty_item.
    TYPES ty_t_item TYPE STANDARD TABLE OF ty_item WITH DEFAULT KEY.

    "! Depósito e fila ativa do usuário RF (LRFMD). Sem fila: msg 053
    CLASS-METHODS ler_fila_usuario
      IMPORTING
        !iv_uname TYPE uname DEFAULT sy-uname
      EXPORTING
        !ev_lgnum TYPE lgnum
        !ev_queue TYPE lrf_queue
      RAISING
        zcx_sepex.

    "! Próxima OT de regularização Express aberta na fila (mais antiga)
    CLASS-METHODS proxima_ot
      IMPORTING
        !iv_lgnum       TYPE lgnum
        !iv_queue       TYPE lrf_queue
      RETURNING
        VALUE(rv_tanum) TYPE tanum
      RAISING
        zcx_sepex.

    "! Itens da OT de regularização (LTAP + ZSEPEX_T_OT + cabeçalho +
    "! volume já gravado). OT fora do Express: msg 055
    CLASS-METHODS ler_ot
      IMPORTING
        !iv_lgnum TYPE lgnum
        !iv_tanum TYPE tanum
      EXPORTING
        !et_item  TYPE ty_t_item
      RAISING
        zcx_sepex.

    "! Valida a HU pré-impressa: existe na VEKP, vazia, sem remessa, não
    "! usada em outro volume e com a embalagem da ZSEPEX_T_PAR (se houver).
    "! Retorna o número no formato interno (ALPHA).
    CLASS-METHODS validar_hu
      IMPORTING
        !iv_lgnum       TYPE lgnum
        !iv_hu          TYPE clike
      RETURNING
        VALUE(rv_exidv) TYPE exidv
      RAISING
        zcx_sepex.

    "! Confirma o item na quantidade lida, grava o volume (HU) e o item
    "! da ZSEPEX_T_OT, COMMIT e sincroniza a remessa
    CLASS-METHODS confirmar_item_hu
      IMPORTING
        !iv_lgnum TYPE lgnum
        !is_item  TYPE ty_item
        !iv_exidv TYPE exidv
        !iv_nista TYPE zsepex_qtd
      RAISING
        zcx_sepex.

    "! X = nenhum item aberto na OT
    CLASS-METHODS ot_concluida
      IMPORTING
        !iv_lgnum   TYPE lgnum
        !iv_tanum   TYPE tanum
      RETURNING
        VALUE(rv_x) TYPE xfeld.

  PROTECTED SECTION.
  PRIVATE SECTION.
ENDCLASS.


CLASS zcl_sepex_rf IMPLEMENTATION.

  METHOD ler_fila_usuario.
    CLEAR: ev_lgnum, ev_queue.
    SELECT lgnum queue FROM lrf_wkqu
      UP TO 1 ROWS
      INTO (ev_lgnum, ev_queue)
      WHERE bname = iv_uname
        AND statu = 'X'.
    ENDSELECT.
    IF ev_lgnum IS INITIAL OR ev_queue IS INITIAL.
      zcx_sepex=>raise_msg( iv_msgno = '053' iv_msgv1 = iv_uname iv_msgv2 = ev_lgnum ).
    ENDIF.
  ENDMETHOD.

  METHOD proxima_ot.
    TYPES: BEGIN OF lty_ot,
             tanum TYPE tanum,
             bdatu TYPE ltak-bdatu,
             bzeit TYPE ltak-bzeit,
           END OF lty_ot.
    DATA: lt_ot TYPE STANDARD TABLE OF lty_ot,
          ls_ot TYPE lty_ot.

    CLEAR rv_tanum.
    " OT aberta da fila que seja de regularização Express (ZSEPEX_T_OT)
    SELECT DISTINCT k~tanum k~bdatu k~bzeit
      FROM ltak AS k
      INNER JOIN zsepex_t_ot AS o
        ON  o~lgnum = k~lgnum
        AND o~tanum = k~tanum
      INTO TABLE lt_ot
      WHERE k~lgnum = iv_lgnum
        AND k~queue = iv_queue
        AND k~kquit = space.
    IF lt_ot IS INITIAL.
      zcx_sepex=>raise_msg( iv_msgno = '054' iv_msgv1 = iv_queue ).
    ENDIF.
    SORT lt_ot BY bdatu bzeit tanum.
    READ TABLE lt_ot INTO ls_ot INDEX 1.
    rv_tanum = ls_ot-tanum.
  ENDMETHOD.

  METHOD ler_ot.
    TYPES: BEGIN OF lty_ltak,
             lgtor TYPE lgtor,
             lgbzo TYPE lgbzo,
           END OF lty_ltak,
           BEGIN OF lty_vol,
             tapos  TYPE tapos,
             volume TYPE zsepex_volume,
           END OF lty_vol.
    DATA: lt_ltap  TYPE zcl_sepex_wm=>ty_t_ltap,
          ls_ltap  TYPE ltap,
          lt_ot    TYPE STANDARD TABLE OF zsepex_t_ot,
          ls_ot    TYPE zsepex_t_ot,
          ls_ltak  TYPE lty_ltak,
          lt_vol   TYPE STANDARD TABLE OF lty_vol,
          ls_vol   TYPE lty_vol,
          ls_cab   TYPE zsepex_t_cab,
          ls_item  TYPE ty_item.

    CLEAR et_item.
    SELECT * FROM zsepex_t_ot INTO TABLE lt_ot
      WHERE lgnum = iv_lgnum
        AND tanum = iv_tanum.
    IF sy-subrc <> 0.
      zcx_sepex=>raise_msg( iv_msgno = '055' iv_msgv1 = iv_tanum ).
    ENDIF.
    SORT lt_ot BY tapos.

    lt_ltap = zcl_sepex_wm=>ler_ltap( iv_lgnum = iv_lgnum iv_tanum = iv_tanum ).
    IF lt_ltap IS INITIAL.
      zcx_sepex=>raise_msg( iv_msgno = '042' iv_msgv1 = iv_tanum iv_msgv2 = iv_lgnum ).
    ENDIF.
    SELECT SINGLE lgtor lgbzo FROM ltak INTO ls_ltak
      WHERE lgnum = iv_lgnum AND tanum = iv_tanum.
    SELECT tapos volume FROM zsepex_t_vol INTO TABLE lt_vol
      WHERE lgnum = iv_lgnum AND tanum = iv_tanum.
    SORT lt_vol BY tapos.

    LOOP AT lt_ltap INTO ls_ltap.
      CLEAR ls_item.
      ls_item-tanum = ls_ltap-tanum.
      ls_item-tapos = ls_ltap-tapos.
      ls_item-matnr = ls_ltap-matnr.
      ls_item-charg = ls_ltap-charg.
      ls_item-vltyp = ls_ltap-vltyp.
      ls_item-vlpla = ls_ltap-vlpla.
      ls_item-vlenr = ls_ltap-vlenr.
      ls_item-vsola = ls_ltap-vsola.
      ls_item-altme = ls_ltap-altme.
      ls_item-vsolm = ls_ltap-vsolm.
      ls_item-meins = ls_ltap-meins.
      ls_item-pquit = ls_ltap-pquit.
      ls_item-lgtor = ls_ltak-lgtor.
      ls_item-lgbzo = ls_ltak-lgbzo.
      READ TABLE lt_ot INTO ls_ot WITH KEY tapos = ls_ltap-tapos BINARY SEARCH.
      IF sy-subrc = 0.
        ls_item-vbeln   = ls_ot-vbeln.
        ls_item-posnr   = ls_ot-posnr.
        ls_item-inteira = ls_ot-inteira.
        IF ls_cab-vbeln <> ls_ot-vbeln.
          ls_cab = zcl_sepex_controle=>ler_cab( iv_lgnum = iv_lgnum iv_vbeln = ls_ot-vbeln ).
        ENDIF.
        ls_item-tknum = ls_cab-tknum.
        IF ls_item-lgtor IS INITIAL.
          ls_item-lgtor = ls_cab-lgtor.
          ls_item-lgbzo = ls_cab-lgbzo.
        ENDIF.
      ENDIF.
      READ TABLE lt_vol INTO ls_vol WITH KEY tapos = ls_ltap-tapos BINARY SEARCH.
      IF sy-subrc = 0.
        ls_item-volume = ls_vol-volume.
      ENDIF.
      SELECT SINGLE maktx FROM makt INTO ls_item-maktx
        WHERE matnr = ls_ltap-matnr AND spras = sy-langu.
      APPEND ls_item TO et_item.
    ENDLOOP.
  ENDMETHOD.

  METHOD validar_hu.
    DATA: lv_venum TYPE venum,
          lv_vpobj TYPE vekp-vpobj,
          lv_vhilm TYPE vekp-vhilm,
          lv_cnt   TYPE i,
          ls_vol   TYPE zsepex_t_vol,
          ls_par   TYPE zsepex_t_par.

    CLEAR rv_exidv.
    CALL FUNCTION 'CONVERSION_EXIT_ALPHA_INPUT'
      EXPORTING
        input  = iv_hu
      IMPORTING
        output = rv_exidv.
    SELECT SINGLE venum vpobj vhilm FROM vekp
      INTO (lv_venum, lv_vpobj, lv_vhilm)
      WHERE exidv = rv_exidv.
    IF sy-subrc <> 0.
      zcx_sepex=>raise_msg( iv_msgno = '056' iv_msgv1 = iv_hu ).
    ENDIF.
    " HU já embalada em remessa (objeto 01 saída / 03 entrada)
    IF lv_vpobj = '01' OR lv_vpobj = '03'.
      zcx_sepex=>raise_msg( iv_msgno = '058' iv_msgv1 = iv_hu ).
    ENDIF.
    SELECT COUNT(*) FROM vepo INTO lv_cnt WHERE venum = lv_venum.
    IF lv_cnt > 0.
      zcx_sepex=>raise_msg( iv_msgno = '065' iv_msgv1 = iv_hu ).
    ENDIF.
    SELECT SINGLE * FROM zsepex_t_vol INTO ls_vol
      WHERE lgnum = iv_lgnum AND volume = rv_exidv.
    IF sy-subrc = 0.
      zcx_sepex=>raise_msg( iv_msgno = '057' iv_msgv1 = iv_hu
                            iv_msgv2 = ls_vol-tanum iv_msgv3 = ls_vol-tapos ).
    ENDIF.
    TRY.
        ls_par = zcl_sepex_controle=>ler_param( iv_lgnum ).
      CATCH zcx_sepex.
        CLEAR ls_par.
    ENDTRY.
    IF ls_par-vhilm IS NOT INITIAL AND lv_vhilm <> ls_par-vhilm.
      zcx_sepex=>raise_msg( iv_msgno = '059' iv_msgv1 = iv_hu
                            iv_msgv2 = lv_vhilm iv_msgv3 = ls_par-vhilm ).
    ENDIF.
  ENDMETHOD.

  METHOD confirmar_item_hu.
    DATA: lt_ltap_conf TYPE STANDARD TABLE OF ltap_conf,
          ls_ltap_conf TYPE ltap_conf,
          ls_vol       TYPE zsepex_t_vol,
          lv_nistm     TYPE zsepex_qtd,
          lv_ndifa     TYPE zsepex_qtd,
          lv_texto     TYPE bapi_msg,
          lx_sepex     TYPE REF TO zcx_sepex.

    IF is_item-pquit = 'X'.
      zcx_sepex=>raise_msg( iv_msgno = '066' iv_msgv1 = is_item-tanum iv_msgv2 = is_item-tapos ).
    ENDIF.
    IF iv_nista <= 0 OR iv_nista > is_item-vsola.
      zcx_sepex=>raise_msg( iv_msgno = '063' iv_msgv1 = is_item-vsola iv_msgv2 = is_item-altme ).
    ENDIF.

    " 1. Confirmação só deste item, sem COMMIT (o COMMIT vai junto com o volume)
    CLEAR ls_ltap_conf.
    ls_ltap_conf-tanum = is_item-tanum.
    ls_ltap_conf-tapos = is_item-tapos.
    ls_ltap_conf-nista = iv_nista.
    ls_ltap_conf-altme = is_item-altme.
    IF iv_nista < is_item-vsola.
      ls_ltap_conf-ndifa = is_item-vsola - iv_nista.
    ENDIF.
    APPEND ls_ltap_conf TO lt_ltap_conf.

    CALL FUNCTION 'L_TO_CONFIRM'
      EXPORTING
        i_lgnum                        = iv_lgnum
        i_tanum                        = is_item-tanum
        i_quknz                        = zif_sepex_const=>gc_quknz
        i_commit_work                  = space
      TABLES
        t_ltap_conf                    = lt_ltap_conf
      EXCEPTIONS
        two_step_confirmation_required = 8
        error_message                  = 15
        OTHERS                         = 14.
    IF sy-subrc <> 0.
      IF sy-msgid IS NOT INITIAL.
        MESSAGE ID sy-msgid TYPE 'S' NUMBER sy-msgno
          WITH sy-msgv1 sy-msgv2 sy-msgv3 sy-msgv4 INTO lv_texto.
      ELSE.
        lv_texto = |L_TO_CONFIRM sy-subrc { sy-subrc }|.
      ENDIF.
      ROLLBACK WORK.
      zcx_sepex=>raise_msg( iv_msgno = '062' iv_msgv1 = is_item-tanum
                            iv_msgv2 = is_item-tapos iv_msgv3 = lv_texto ).
    ENDIF.

    " 2. Volume (HU) da carga
    CLEAR ls_vol.
    ls_vol-lgnum  = iv_lgnum.
    ls_vol-volume = iv_exidv.
    IF is_item-vlenr IS NOT INITIAL.
      ls_vol-tipo_vol = zif_sepex_const=>gc_tipo_vol-ud.
    ELSE.
      ls_vol-tipo_vol = zif_sepex_const=>gc_tipo_vol-etiqueta.
    ENDIF.
    ls_vol-tknum = is_item-tknum.
    ls_vol-vbeln = is_item-vbeln.
    ls_vol-posnr = is_item-posnr.
    ls_vol-matnr = is_item-matnr.
    ls_vol-charg = is_item-charg.
    ls_vol-menge = iv_nista.
    ls_vol-meins = is_item-altme.
    ls_vol-tanum = is_item-tanum.
    ls_vol-tapos = is_item-tapos.
    ls_vol-ernam = sy-uname.
    ls_vol-erdat = sy-datum.
    ls_vol-erzet = sy-uzeit.
    INSERT zsepex_t_vol FROM ls_vol.
    IF sy-subrc <> 0.
      ROLLBACK WORK.
      zcx_sepex=>raise_msg( iv_msgno = '057' iv_msgv1 = iv_exidv
                            iv_msgv2 = is_item-tanum iv_msgv3 = is_item-tapos ).
    ENDIF.

    " 3. Item da ZSEPEX_T_OT (na unidade base, proporcional); a
    "    sincronização ajusta pelo LTAP depois
    IF is_item-vsola > 0.
      lv_nistm = is_item-vsolm * iv_nista / is_item-vsola.
    ELSE.
      lv_nistm = is_item-vsolm.
    ENDIF.
    lv_ndifa = is_item-vsolm - lv_nistm.
    UPDATE zsepex_t_ot
      SET pquit = 'X'
          nistm = lv_nistm
          ndifa = lv_ndifa
          qdatu = sy-datum
          qname = sy-uname
      WHERE lgnum = iv_lgnum
        AND tanum = is_item-tanum
        AND tapos = is_item-tapos.

    " 4. Tudo junto
    COMMIT WORK AND WAIT.

    " 5. Status do item/processo (falha aqui não desfaz a confirmação)
    IF is_item-vbeln IS NOT INITIAL.
      TRY.
          zcl_sepex_sinc=>sincronizar_remessa( iv_lgnum = iv_lgnum iv_vbeln = is_item-vbeln ).
        CATCH zcx_sepex INTO lx_sepex.
          CLEAR lx_sepex.
      ENDTRY.
    ENDIF.
  ENDMETHOD.

  METHOD ot_concluida.
    DATA lv_cnt TYPE i.
    CLEAR rv_x.
    SELECT COUNT(*) FROM ltap INTO lv_cnt
      WHERE lgnum = iv_lgnum
        AND tanum = iv_tanum
        AND pquit = space.
    IF lv_cnt = 0.
      rv_x = 'X'.
    ENDIF.
  ENDMETHOD.

ENDCLASS.
