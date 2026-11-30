*&---------------------------------------------------------------------*
*& Module pool  ZSEPEX_RF - RF: Separação Express - regularização
*&---------------------------------------------------------------------*
*& Transação ZSEPEXRF. Dirigido pela fila RF do operador (LRFMD):
*& traz a próxima OT de regularização Express aberta da fila, mostra
*& item a item e, a cada HU pré-impressa lida, confirma o item
*& (L_TO_CONFIRM) e grava o volume (ZSEPEX_T_VOL) para a conferência
*& de expedição (ZWMRF0002). Lógica na classe ZCL_SEPEX_RF.
*& Padrão de telas/mensagens dos RFs Z (ZFWM_RF_MSG, ZFWM_RF_OPCOES).
*&---------------------------------------------------------------------*
INCLUDE zsepex_rf_top.  " global Data
INCLUDE zsepex_rf_o01.  " PBO-Modules
INCLUDE zsepex_rf_i01.  " PAI-Modules
INCLUDE zsepex_rf_f01.  " FORM-Routines
