# Separação Express (pacote ZSEPEX)

Separação virtual no WM do DPFE (depósito DFC) para faturar as cargas no último dia do
mês sem esperar o picking físico, com regularização física nos dias seguintes por OT
confirmada no RF e conferência de expedição no carregamento. Vale para a transferência
intercentros (engine `ZWM_ICENTROS`, Monitor de Carga `ZWMR0010`) e para a carga do
depositante do Armazém Geral (classe `ZCL_ARMAZEM_GERAL`).

Documentação do desenho em `docs/` (ler na ordem: `04_especificacao_v0.4.md`,
`03_decisoes_e_pendencias.md`, `02_analise_zwmr0010_fluxo_atual.md`,
`05_analise_armazem_geral_express.md`). Apresentação para a Logística em
`docs/apresentacao/separacao_express_fluxo.html`.

## 1. Conteúdo do repositório

```
.abapgit.xml           abapGit: pasta /src/, idioma PT
abaplint.json          verificação de sintaxe (v740sp08) - 0 issues
src/                   pacote ZSEPEX (abapGit)
alteracoes/            trechos a aplicar em ZWMR0010, ZWM_ICENTROS,
                       ZTM_REG_TRANSFERENCIA e ZCL_ARMAZEM_GERAL (marcados "SEPEX")
docs/                  especificação, análises, decisões, apresentação e requests (06_request_DERK989352.md)
```

### Dicionário (`src/`)

| Objeto | Tipo | Descrição |
|---|---|---|
| `ZSEPEX_T_PAR` | Tabela (C) | Parâmetros por depósito: tipo/área/posição virtual, tipo de movimento da regularização, OT imediata, tipo de depósito do avulso (`LGTYP_AVS`), reabastecimento automático (`REAB_AUTO`), UD parcial (`UD_PARCIAL`), filas RF das OTs de regularização (`FILA_PAL` paletes, `FILA_AVS` avulso), material de embalagem da HU lida no RF (`VHILM`, opcional), dias de alerta, e-mails, ativo |
| `ZSEPEX_T_PAR_LT` | Tabela (C) | Tipos de depósito de origem da regularização, com prioridade (ex.: DIA, DTA, XDC, DII) |
| `ZSEPEX_T_CAB` | Tabela (A) | Processo Express por remessa de saída: origem (I/A), id de origem, carga, grupo, portão/zona de expedição (`LGTOR`/`LGBZO`), status, datas |
| `ZSEPEX_T_ITM` | Tabela (A) | Itens de lote da remessa: quantidade, OT virtual, quantidade regularizada, status |
| `ZSEPEX_T_OT` | Tabela (A) | Itens das OTs de regularização: UD, palete inteiro ou fração (`INTEIRA`), quantidades teórica/real/diferença, confirmação |
| `ZSEPEX_T_VOL` | Tabela (A) | Volumes da carga: HU pré-impressa lida no RF `ZSEPEXRF` por item da OT de regularização (`TIPO_VOL` U = item com UD, E = avulso), com remessa/item/material/lote/quantidade; lida pela conferência de expedição `ZWMRF0002` |
| `ZSEPEX_S_SALDO`, `ZSEPEX_T_SALDO_TT` | Estrutura / tipo tabela | Saldo pendente por material/centro/lote (interface da `ZSEPEX_SALDO_PENDENTE`) |
| `ZSEPEX_S_UD`, `ZSEPEX_T_UD_TT` | Estrutura / tipo tabela | UD selecionada para regularização |
| `ZSEPEX_A_ICENTROS`, `ZSEPEX_A_ZAGT_LOG` | Appends | Campo `ZZEXPRESS` em `ZWM_ICENTROS` e `ZAGT_LOG` |
| `ZSEPEX_D_*`, `ZSEPEX_*` | Domínios / elementos | Status (0,1,2,3,4,5,9), origem (I/A), tipo de volume (U/E), dias, quantidade, tipo de depósito do avulso, reabastecimento automático, UD parcial, prefixo da fila RF |
| `EZSEPEX_CAB` | Bloqueio | Por depósito + remessa |
| `ZSEPEX_EXP` | Autorização (**criar na SU21, não vem pelo abapGit**) | ACTVT (01 liberar, 03 exibir, 16 regularizar, 85 desfazer) + LGNUM |
| `ZSEPEX` | Mensagens | 000 a 068 |

### Código

| Objeto | Descrição |
|---|---|
| `ZIF_SEPEX_CONST` | Constantes (status, origem, tipo de volume, atividades, BAL) |
| `ZCX_SEPEX` | Exceção T100 (`raise_msg`, `raise_sy`, `raise_from_bapiret`, `get_bapiret`) |
| `ZCL_SEPEX_CONTROLE` | Parâmetros, cabeçalho/itens/OTs, portão/zona do cabeçalho (`gravar_portao_zona`), bloqueio, saldo pendente, texto de status |
| `ZCL_SEPEX_UD` | Seleção de UDs/quants do lote: paletes inteiros das posições, fração de palete do avulso, fallback parcial opcional |
| `ZCL_SEPEX_WM` | OT virtual (`L_TO_CREATE_DN` + `L_TO_CONFIRM`), OT de regularização (`L_TO_CREATE_MULTIPLE`), LTAP, saldo da posição virtual, reabastecimento do avulso (NT 919 pendente e chamada dinâmica de `ZFWM_REABASTECIMENTO`), portão/zona (`ler_portao_remessa`, `atualizar_portao_remessa` via `WS_DELIVERY_UPDATE`, `aplicar_portao_ot`: `LTAK-LGTOR/LGBZO` + fila RF por `L_RFMON_TO_REASSIGN`) |
| `ZCL_SEPEX_SINC` | Sincroniza itens/OTs/remessa e fecha o processo |
| `ZCL_SEPEX_LOG` | Application Log (objeto `ZSEPEX`, subobjeto `EXPRESS`) |
| `ZCL_SEPEX_AUTH` | Verificação de `ZSEPEX_EXP` |
| `ZSEPEX_FG` | FMs `ZSEPEX_SEPARA_VIRTUAL`, `ZSEPEX_CRIA_OT_REGUL`, `ZSEPEX_SALDO_PENDENTE` (interface clássica para o engine e a classe) |
| `ZSEPEX_R_REGULARIZAR` / **ZSEPEX02** | Itens pendentes (com portão, zona e fila RF da OT); filtros também sem a DT: remessa, grupo, origem/nº do processo, data da separação virtual, portão, material, lote, OT, UD, só itens em aberto; botões no ALV **Criar OTs**, **Sincronizar** e **OTs** (popup com todas as OTs de regularização, clique abre a LT21) para as remessas marcadas; criar OTs de regularização; sincronizar; modo teste; botão **Portão/Zona** (remessa sem saída, cabeçalho Express e OTs abertas + fila RF) |
| `ZSEPEX_R_PENDENCIAS` / **ZSEPEX03** | Pendências com alerta de prazo; versão de fechamento (saldo da posição virtual); e-mail |
| `ZSEPEX_R_SINCRONIZAR` / **ZSEPEX04** | Job de sincronização (SM36); com `P_CRIAOT` tenta criar as OTs de regularização dos itens ainda sem OT (p.ex. após o reabastecimento) |
| `ZCL_SEPEX_RF` | Lógica do RF de regularização: fila do usuário (`LRF_WKQU`), próxima OT Express da fila, itens da OT, validação da HU (VEKP vazia, sem remessa, não usada, embalagem da `ZSEPEX_T_PAR-VHILM`), confirmação do item (`L_TO_CONFIRM` sem commit + `ZSEPEX_T_VOL` + `ZSEPEX_T_OT` + `COMMIT` + sincronização da remessa) |
| `ZSEPEX_RF` (pool de módulos `_TOP/_O01/_I01/_F01`, telas 9000/9001) / **ZSEPEXRF** | RF de regularização dirigido pela fila: F1 traz a próxima OT de regularização aberta da fila em que o operador está logado (SEPARA ou AVULSO), ou abre a OT digitada; mostra um item por vez (material, lote, origem, UD, quantidade, portão/zona); o operador lê a HU pré-impressa e Enter confirma o item e grava o volume; ao fechar a OT busca a próxima da fila. F2 pula item, F4 lista itens. Mensagens pelo `ZFWM_RF_MSG` (padrão dos RFs Z) |
| `ZSEPEX_R_CARGA_PAR` (SE38, sem transação) | Carga inicial de `ZSEPEX_T_PAR` e `ZSEPEX_T_PAR_LT` com os valores padrão da instalação; modo teste; usar após recarga do QAS ou na entrada em PRD |

Fase 1b (ainda não no repositório): RF Express `ZSEPEXRF` e adaptação do `ZWMRF0002`.

## 2. Instalação

1. Criar o pacote `ZSEPEX` (ou aceitar o proposto no pull).
2. abapGit → New Online → este repositório → branch `main` → Pull. Idioma original PT.
3. Ativar na ordem: domínios → elementos → tabelas/estruturas/appends → tipos de tabela →
   bloqueio → interface → exceção → classes → grupo de funções → programas → transações.

### Passos manuais (uma vez)

| Passo | Transação | O quê |
|---|---|---|
| 0 | **SU21** | **Antes do pull.** Criar o objeto `ZSEPEX_EXP` na classe `AAAB`, texto "Separação Express - execução", campos `ACTVT` e `LGNUM`, atividades permitidas 01, 03, 16, 85. Salvar na request, clicar em "Gerar posteriormente SAP_ALL" (ou `RSUSR406`), logoff/logon. O SUSO não está em `src/` porque o import via abapGit gravou o objeto sem campos e o SAP_ALL regenerado trava a correção (ver `docs/referencia_zsepex_exp.suso.xml` só como referência). Leva o objeto para QAS/PRD pela request de transporte. |
| 1 | **SLG0** | Objeto `ZSEPEX`, subobjeto `EXPRESS` |
| 2 | **SE54** | Gerar manutenção SM30 para `ZSEPEX_T_PAR` e `ZSEPEX_T_PAR_LT` (grupo de funções `ZSEPEX_TMG`). Depois de um pull que acrescente campos à `ZSEPEX_T_PAR` (como `LGTYP_AVS`, `REAB_AUTO`, `UD_PARCIAL`, `FILA_PAL`, `FILA_AVS`), regerar a manutenção na SE54 (também para `VHILM`) |
| 3 | **SM30** (ou `ZSEPEX_R_CARGA_PAR` na SE38, que grava tudo abaixo) | `ZSEPEX_T_PAR`: `LGNUM = DFC`, `LGTYP_VIRT = 9EX`, `LGBER_VIRT = 001`, `LGPLA_VIRT = EXPRESS`, `BWLVS_REG` = tipo de movimento WM da regularização, `OT_IMEDIATA = X`, `LGTYP_AVS = AVS` (tipo de depósito do avulso, posição fixa da MLGT), `REAB_AUTO = X` (cria NT/OT 919 quando o avulso não cobre), `UD_PARCIAL` em branco (não tira fração de palete de UD de posição), `FILA_PAL = SEPARA` e `FILA_AVS = AVULSO` (fila RF fixa da OT de paletes inteiros e da OT de avulso, cadastradas na LRF1; em branco não mexe na fila), `VHILM = 423423` (material de embalagem das HUs pré-impressas; o RF rejeita HU com outra embalagem; em branco não valida), `DIAS_ALERTA = 7`, e-mails separados por `;`, `ATIVO = X`. `ZSEPEX_T_PAR_LT`: `DIA`, `DTA`, `XDC`, `DII` com prioridade |
| 4 | **PFCG** | Perfis com `ZSEPEX_EXP` (01 encarregado, 16 regularização, 03 consulta) e transações ZSEPEX02/03/04 |
| 5 | **SM36** | `ZSEPEX_R_SINCRONIZAR` a cada 30 min; `ZSEPEX_R_PENDENCIAS` diário com `P_EMAIL = X` |
| 6 | **OMLR** | Tipo de movimento da regularização (`BWLVS_REG`, 962) com **tipo de transporte A** (saída); com X as transações RF de separação não listam a OT |
| 7 | **SE80 → serviço ITS Mobile `ZLM01`** | Gerar os templates (estilo MOBILE4, tema 99) das dynpros 9000 e 9001 do `ZSEPEX_RF`, como os `zlm01 ...zwmrf0002` do ZDEV, e publicar o serviço. Os RFs Z rodam no ITS Mobile e o template é gerado a partir da dynpro final; refazer se a tela mudar |
| 8 | **LRFMD** | Operador com fila ativa `SEPARA` ou `AVULSO` no DFC; `ZSEPEXRF` no menu do coletor. HUs pré-impressas criadas como hoje (VEKP com embalagem `VHILM`, sem remessa) |

### Customizing WM (consultor) e prova em QAS

| # | Item |
|---|---|
| C1 | Tipo de depósito `9EX` no DFC: cópia do 999, estoque negativo permitido, sem UD, estoque misto, fora das estratégias; posição `EXPRESS` (LS01N) |
| C2 | Tipo de movimento WM para a regularização (cópia do 999), destino `9EX`, confirmação exigida |
| C3 | Prova: `L_TO_CREATE_DN` com `IT_DELIT` origem `9EX/EXPRESS` em posição vazia cria quant negativo. Fallback: posição `EXPRESS` no 999 |
| C4 | Prova: `L_TO_CREATE_MULTIPLE` com `T_LTAP_CREAT-VLENR` (UD de origem) e destino `9EX/EXPRESS`, confirmável na LM05 (por OT) ou LM07 (dirigida pela fila); a LM45 não serve, exige remessa |

### Portão e zona na OT de regularização

A regularização gera até duas OTs por remessa, como o Monitor de Carga separa palete x avulso:
uma com os paletes inteiros e outra com as frações de palete (avulso). Cada OT nasce com o
portão/zona da remessa de transferência (`LIKP-LGTOR/LGBZO`, gravados pela tela 0101 do Monitor
de Carga antes do Express) no cabeçalho (`LTAK-LGTOR/LGBZO`, visíveis na LT21/LT23) e vai para a
fila RF fixa do tipo: paletes `FILA_PAL` (SEPARA), avulso `FILA_AVS` (AVULSO), filas da LRF1.
Quantidade de palete fechado nunca sai do avulso: o AVS cobre só a fração da paletização; palete
que falta nas posições fica pendente. O valor fica em `ZSEPEX_T_CAB-LGTOR/LGBZO`; registros antigos
sem portão caem na remessa. No ZSEPEX02 o botão **Portão/Zona** redefine para as remessas
selecionadas: remessa (só sem saída de mercadoria, senão mensagem 039), cabeçalho Express e
OTs de regularização abertas (portão/zona + fila). A tela padrão de destino da LM05 continua
mostrando a posição `9EX/EXPRESS`; exibir portão/zona no próprio coletor é do RF Express
(fase 1b).

### Alterações nos objetos compartilhados

Ver `alteracoes/README.md`. Aplicar depois do pull e da ativação do pacote.

## 3. Regras de negócio implementadas

- O lote fixado na separação virtual é **obrigatório** na regularização (regra 1): as OTs
  de regularização nomeiam UDs do mesmo lote; sem UD do lote, o saldo fica pendente
  (mensagem 027) até o encarregado resolver pela ZSEPEX02.
- Regra do armazém na OT de regularização (mesma da separação normal e da paletização do
  monitor): **paletes inteiros** saem das posições com UD (`ZSEPEX_T_PAR_LT`, só UD com
  saldo igual ou maior que a paletização da MLGN, primeira das três linhas LHMG1/2/3
  preenchida; a MLGN grava LHMG na unidade base do material e a MM03 só exibe em LHME, então
  o valor é convertido da unidade base para a unidade do item pela MD_CONVERT_MATERIAL_UNIT
  ou, se ela falhar, pelos fatores da MARM; sem conversão possível o material é tratado como
  sem paletização e a ZSEPEX02 avisa com a mensagem 052, 051 quando a MLGN está vazia); a
  **fração de palete** sai do
  **avulso** (`LGTYP_AVS`, posição fixa da MLGT, sem UD). Se o avulso não cobre e
  `REAB_AUTO = X`, o Express cria o reabastecimento NT/OT 919 pela mesma função do botão
  Palletização do monitor (`ZFWM_REABASTECIMENTO`, um palete para o avulso) e deixa o item
  pendente (mensagens 031 a 034); a OT de regularização sai na próxima execução da ZSEPEX02
  ou do job ZSEPEX04, depois da confirmação do reabastecimento. Com `UD_PARCIAL = X` a fração
  é tirada de uma UD de posição (comportamento antigo). Material sem paletização: qualquer
  quant, parcial permitido.
- OT de regularização aberta reserva as UDs; o saldo Express sem OT é descontado da
  disponibilidade do monitor e da classe (`ZSEPEX_SALDO_PENDENTE`).
- Prazo (`DIAS_ALERTA`) só sinaliza; a separação continua.
- Estorno da saída depois de registrada marca o processo como cancelado (status 9); as OTs
  de regularização abertas devem ser estornadas na LT15.
- Remessa já com saída de mercadoria não aceita separação virtual (mensagem 003).
