# Prompt de continuação – Separação Express (Buaiz, SAP ECC WM)

Cole o texto abaixo como primeira mensagem de um novo chat. Antes, adicione à sessão os
repositórios indicados em "Repositórios".

---

Você vai continuar um trabalho de desenvolvimento ABAP comigo (hildelopes, desenvolvedor ABAP
da Buaiz). Ambiente: SAP ECC, WM clássico, depósito `DFC` ("Depósito Fechado BUAIZ"), centro
`DPFE`, mandante de qualidade QAS (SAPECCQAS02). Responda sempre em português, de forma direta.
Faça as alterações sem me perguntar o que já está decidido aqui; pergunte só quando duas
leituras levarem a trabalho diferente.

## Repositórios (abapGit, todos commitados no branch `main`)

- `hildelopes/SeparacaoExpress` – o projeto principal (pacote `ZSEPEX`). Lint: `abaplint
  abaplint.json` na raiz (versão v740sp08, deve ficar em 0 issues; os objetos `ZSWM_RF_OPCAO`
  e `ZCWM_RF_OPCAO` do ZDEV precisam ser copiados para uma pasta de dependência temporária do
  abaplint, porque o RF os usa). Depois de cada alteração regenerar
  `dist/zsepex_abapgit.zip` com `rm -f dist/zsepex_abapgit.zip && zip -q -r
  dist/zsepex_abapgit.zip .abapgit.xml src`.
- `sistemasbuaiz/ZWMS` – pacote WM da Buaiz (ZWMR0010 monitor de separação, ZWMRF0002
  conferência de carga, RFs). Alterações pontuais só nos objetos citados.
- `sistemasbuaiz/ZDEV` – pacote geral (funções `ZFWM_*`, RFs `ZWMRF00xx`, templates ITS
  `zlm01 ...iatu`, `ZTWM_CONF_OV_*`). Normalmente só leitura/consulta.
- `hildelopes/ArmazemGeral` – Armazém Geral (classe `ZCL_ARMAZEM_GERAL`), já concluído.

Regras: commits sempre no `main` (não criar branch, salvo se eu pedir), identidade git
`hildelopes` / `animetk@gmail.com`, mensagens de commit em português descrevendo o objeto e a
regra; nunca colocar identificador de modelo em código ou commit. Textos de coluna do
`cl_salv_table`: curto ≤ 10, médio ≤ 20, longo ≤ 40 caracteres (o abaplint não valida e o QAS
já rejeitou por isso). `CALL FUNCTION` estático para FM inexistente passa na sintaxe e dá
dump em runtime (`ENQUEUE_ELTAKE` não existe; usar `ENQUEUE_E_TABLE`).

## O que é a Separação Express (leia `README.md` e `docs/04_especificacao_v0.4.md`)

Quando a carga precisa sair antes da separação física: o monitor ZWMR0010 chama o Express,
que cria uma **OT virtual** da posição `9EX/EXPRESS` para a 916 e confirma, a remessa de
transferência recebe saída de mercadoria e NF, e a posição virtual fica negativa. Nos dias
seguintes a **OT de regularização** (UD/posição real → `9EX/EXPRESS`, movimento 962 com tipo
de transporte A) zera o negativo quando confirmada no coletor. Objetos principais:
tabelas `ZSEPEX_T_CAB/ITM/OT/PAR/PAR_LT/VOL`; classes `ZCL_SEPEX_CONTROLE`, `_WM`, `_UD`
(seleção de UDs e paletização), `_SINC`, `_LOG`, `_AUTH`, `_RF`, `ZCX_SEPEX`,
`ZIF_SEPEX_CONST`; grupo de funções `ZSEPEX_FG` (`ZSEPEX_SEPARA_VIRTUAL`,
`ZSEPEX_CRIA_OT_REGUL`, `ZSEPEX_SALDO_PENDENTE`); transações `ZSEPEX02` (regularização, ALV
com botões Criar OTs / Sincronizar / OTs / Portão-Zona), `ZSEPEX03` (pendências),
`ZSEPEX04` (job de sincronização), `ZSEPEXRF` (RF); `ZSEPEX_R_CARGA_PAR` (carga dos
parâmetros); mensagens `ZSEPEX` 000–068; request de QAS `DERK989352`.

Regras já implementadas e validadas no QAS:
- Duas OTs por remessa: paletes inteiros (fila `SEPARA`, só de posições dos tipos da
  `ZSEPEX_T_PAR_LT`, UD com saldo ≥ paletização) e fração (fila `AVULSO`, só do tipo `AVS`).
  Quantidade de palete fechado nunca sai do AVS; se não há palete em posição, fica pendente
  (msg 035). Fração sem saldo no AVS gera reabastecimento 919 (`REAB_AUTO`).
- Paletização: `MLGN-LHMG1/2/3` está gravada na **unidade base** do material (a MM03 só
  exibe convertida para `LHME`); converter da base para a unidade do item
  (`ZCL_SEPEX_UD=>ler_paletizacao`, fallback pela MARM). Mensagens 051/052 quando fica zero.
- Posição bloqueada só por `SKZUA/SKZSA`; `SPGRU = 'A'` é bloqueio de entrada automático e
  não exclui o quant. UD com OT aberta é excluída.
- Portão/zona da remessa (LIKP-LGTOR/LGBZO) vão para `ZSEPEX_T_CAB` e para `LTAK` das OTs de
  regularização (UPDATE sob `ENQUEUE_E_TABLE`); fila por `L_RFMON_TO_REASSIGN`.
- Tipo de movimento 962 precisa de tipo de transporte **A** na OMLR (já ajustado no QAS).

## Último trabalho (01.12.2026) – ainda não testado no QAS

RF Z de regularização **`ZSEPEXRF`** (pool `ZSEPEX_RF` + `ZCL_SEPEX_RF`), commit `4f3ff9d`
do SeparacaoExpress, e adaptação do **`ZWMRF0002`** no ZWMS (commit `dd64ef6`, mesclado no
main). Decisões tomadas: volume = **HU pré-impressa** (já existe na VEKP, criada pelo operador
com embalagem `423423`, sem remessa; VEKP/VEPO não são alteradas porque a remessa já tem
saída); RF **dirigido pela fila** do operador (`LRF_WKQU`); **uma HU por item** da OT;
**confirmação item a item** (`L_TO_CONFIRM` só do item, sem commit, + `INSERT ZSEPEX_T_VOL`
+ `UPDATE ZSEPEX_T_OT` + `COMMIT` + `ZCL_SEPEX_SINC=>sincronizar_remessa`); conferência de
**carga mista** (ZWMRF0002 junta HUs da VEKP das remessas normais com `ZSEPEX_T_VOL` das
remessas Express, e não aplica E05/E20 às remessas Express). A LM45 não serve porque só lista
OT vinculada a remessa; LM05 fica como contingência.

Passos manuais pendentes no QAS: pull dos dois repositórios e ativação; SE54 regerar a SM30
da `ZSEPEX_T_PAR` (campo novo `VHILM` = 423423); SE80 serviço ITS Mobile `ZLM01` gerar
templates MOBILE4 das dynpros 9000/9001 do `ZSEPEX_RF` e publicar; LRFMD do operador com fila
`AVULSO` ou `SEPARA`. Teste: ZSEPEXRF F1 traz a OT 2233868 (160009 lote 45, item avulso de
10 PAC); ler a HU 1001119750; esperado msg 060, OT concluída, `ZSEPEX_T_VOL` gravada, LX03 da
EXPRESS com "a armazenar" zerado, ZSEPEX03 status 5; depois ZWMRF0002 com a DT 631451 lista a
HU. Pontos que não pude verificar sem SAP: nome do campo `QUEUE` na `LRF_WKQU`;
`L_TO_CONFIRM` com um item e `i_commit_work = space`; `VPOBJ` das HUs pré-impressas (a
validação rejeita 01/03 e HU com itens na VEPO). Se der erro de ativação ou mensagem no
teste, me peça a linha/mensagem e corrija.

Dados de teste no QAS: remessas 81898291 (140001 lote 39), 81898292 (150001 lote 43),
81898293 (120002 lote 44, concluída), 81898304 (160009 lote 45), 81898305 (110005 lote 44,
2.052 PAC, paletização 170 FD = 2.040 PAC); cargas DT 631446/631447/631450/631451;
posição virtual `9EX/EXPRESS`; operador RF `DIONED`.

## Pendências e ofertas em aberto

- Opcional: coluna "a armazenar" da posição virtual (LQUA-EINME) no ZSEPEX02 para apontar OT
  aberta fora do Express.
- Opcional: no ZWMS, `ZWMR0010` form `ZF_FILTRA_LQUA_DISPONIVEL` exclui posições por
  `SKZUE/SKZSE/SPGRU`; provavelmente deveria ser `SKZUA/SKZSA` como no Express. Aguardando
  minha confirmação.
- Adiado: separar LES/WM do ZDEV em pacote próprio (branch `split-les-wm` no ZDEV, não
  mesclado); hoje o pacote ZWMS cumpre esse papel.
- Fase 1b restante: etiqueta/impressão a partir do RF, se a logística pedir.
