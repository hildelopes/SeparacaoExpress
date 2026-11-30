*&---------------------------------------------------------------------*
*&  Include           ZSEPEX_RF_TOP
*&---------------------------------------------------------------------*
*& RF: Separação Express - regularização dirigida pela fila (ZSEPEXRF)
*& Lógica de negócio na classe ZCL_SEPEX_RF.
*&---------------------------------------------------------------------*
PROGRAM zsepex_rf MESSAGE-ID zsepex.

DATA: BEGIN OF wa_param,
        lgnum        TYPE lgnum,       " depósito do usuário RF (LRF_WKQU)
        queue        TYPE lrf_queue,   " fila ativa do usuário RF
        por_numero   TYPE xfeld,       " OT aberta pelo número digitado
        cursor_field TYPE fieldname,
        cursor_line  TYPE i,
      END OF wa_param.

DATA: BEGIN OF wa_9000,
        lgnum TYPE lgnum,
        queue TYPE lrf_queue,
        tanum TYPE tanum,
      END OF wa_9000.

DATA: BEGIN OF wa_9001,
        tanum    TYPE tanum,
        idxtot   TYPE c LENGTH 5,      " item/total
        matnr    TYPE matnr,
        descr1   TYPE c LENGTH 20,
        descr2   TYPE c LENGTH 20,
        charg    TYPE charg_d,
        orig     TYPE c LENGTH 15,     " tipo depósito + posição de origem
        ud       TYPE c LENGTH 16,     " UD de origem ou "avulso"
        qtd_char TYPE char14,
        qtd      TYPE zsepex_qtd,
        um       TYPE meins,
        hu       TYPE exidv,
        portao   TYPE c LENGTH 14,     " portão / zona
        aberto   TYPE xfeld,           " item ainda não confirmado
      END OF wa_9001.

DATA: gt_item TYPE zcl_sepex_rf=>ty_t_item,
      gs_item TYPE zcl_sepex_rf=>ty_item,
      gv_idx  TYPE i.

DATA ok_code TYPE sy-ucomm.

CONSTANTS: c_0 TYPE c VALUE '0',
           c_1 TYPE c VALUE '1',
           c_2 TYPE c VALUE '2'.
