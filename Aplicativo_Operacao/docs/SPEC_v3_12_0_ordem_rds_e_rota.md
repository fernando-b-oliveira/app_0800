# SPEC — Ordem Oficial das Estações no Caderno de Campo + Personalização RDS Sincronizada na OS de Rota

## 1. Problema
1. Algumas estações do campo estavam com parâmetros principais fora da sequência física de leitura anotada pelo técnico no caderno:
   - **`CGR1-UO` (`UO`):** `A_EE`, `M_INS` e `P_BOM` apareciam no fim da lista e `P_ENT` no começo; a sequência real de leitura é: `A_EE (AL)` → `EN_EL (KWH)` → `M_INS (MDI)` → `M_MED (INDX)` → `NIVEL (NO)` → `PSAI (PS)` → `P_BOM (PB)` → `P_ENT (PE)` → `P_NIT (PCN)` → `P_TAN (PT)` → `TELEM (TL)`.
   - **`CGR2-ERS3` (`ERS 3`):** `P_AÇ` (`PRA`) aparecia depois de `P_TB` (`TB`); o técnico puxou `PRA` para ficar logo ao lado de `P_ENT` (`PE`), antes de `XVTA`/`XVTB`: `EN_EL` → `P_ENT` → `P_AÇ/P_AC` → `XVTA/XVTB` → `S_A` → `S_B` → `P_TA` → `P_TB` → `PSAI` → `TELEM`.
   - **`CGR2-ADM`, `CGR2-ADM02` (`ADM21`/`ADM22`) e estações com `OL` (`%NO`) / `MDO` (`ME_OP`):** ordem principal ajustada conforme caderno, **mantendo o bloco de Corretor de Vazão (CV) separado** como o técnico aprovou.
2. O módulo de RDS já possuía `RdsParamConfigSheet` (reordenar, ocultar/silenciar e adicionar parâmetros), mas exigia digitar `CONFIRMAR` para abrir e **a personalização salva no RDS não estava sendo aplicada quando a estação abria dentro de uma OS de Rota** (`os_rota_card.dart` / `os_rota_estacao_screen.dart`).

## 2. Objetivo
Definir como padrão pré-configurado a ordem física anotada pelo técnico para `UO`, `ERS 3`, `ADM`, `ADM21`/`ADM22` e `Laogás` (mantendo o CV separado), liberar edição direta da ordem/visibilidade no módulo RDS e fazer com que toda OS de Rota vinculada àquela estação passe a seguir automaticamente a personalização salva pelo técnico ao atualizar a lista.

## 3. Entradas e Saídas
- **Entradas:**
  - `organizarParametrosEstacaoRds(params, {bool preservarOrdemRecebida, String? estacaoId})`
  - `aplicarPersonalizacaoParametrosRds(originais, config, {String? estacaoId})`
  - Preferência salva por estação em `CofreDispositivoService.obterRdsConfigEstacao(est.chaveUnica)` (editada no módulo RDS via `RdsParamConfigSheet`).
- **Saídas:**
  - Formulário do módulo **Medidas RDS** e formulários da **OS de Rota** (`OsRotaCard` e `OsRotaEstacaoScreen`) exibindo os parâmetros ativos na ordem pré-definida ou na ordem personalizada pelo técnico para aquela estação.
  - Botão de configuração no módulo RDS abrindo diretamente `RdsParamConfigSheet` (sem exigir digitação de `CONFIRMAR`).

## 4. Regras de Negócio
1. **Botão/Bloco de Corretor de Vazão (CV):** continua separado abaixo dos parâmetros principais em todas as estações (exceto se o técnico explicitamente reordenar manualmente dentro do `RdsParamConfigSheet` — quando houver `ordemChaves` salva, respeita a ordem escolhida; quando usar a ordem padrão, CV continua isolado).
2. **Ordens pré-definidas por estação (bloco principal):**
   - **`CGR1-UO`:** `A_EE` → `EN_EL` → `M_INS` → `M_MED` → `NIVEL` → `PSAI` → `P_BOM` → `P_ENT` → `P_NIT` → `P_TAN` → `TELEM` (demais parâmetros eventuais após `P_TAN` e antes de `TELEM`).
   - **`CGR2-ERS3`:** `EN_EL` → `P_ENT` → `P_AÇ`/`P_AC` → `XVTA` → `XVTB` → `S_A` → `S_B` → `P_TA` → `P_TB` → `PSAI` → `TELEM`.
   - **`CGR2-ADM`:** `%NO` → `M_MED` → `PSAI` → `P_ENT` → `TELEM` → `T_SAI` → `XVTA` → `XVTB` (com CV separado).
   - **`CGR2-ADM02` (`ADM21`/`ADM22`):** `2-1LM` → `2-2LM` → `21PEN` → `22PEN` → `21PS` → `22PS` → `21TS` → `22TS` → `21XVA` → `22XVB` → `TELEM` (com CV `21*` antes de `22*` separado).
   - **Estações com `ME_OP` (`MDO`) / `%NO` (`OL`) (ex. Laogás):** `%NO` → `ME_OP` → `M_MED` → `P_ENT` → `TELEM` → `T_SAI` (quando `ME_OP` presente).
3. **Personalização livre no módulo RDS:**
   - Abrir `RdsParamConfigSheet` diretamente (sem trava inicial), permitindo arrastar/mover para cima ou baixo e ocultar/mostrar parâmetros livremente, exigindo a digitação de `CONFIRMAR` apenas no momento de **salvar** a nova configuração (ou ao restaurar padrão).
4. **Propagação automática para a OS de Rota:**
   - Sempre que `os_rota_card.dart` e `os_rota_estacao_screen.dart` montarem os parâmetros de uma estação da rota (incluindo após puxar para cima/Atualizar OS), devem ler `_cofre.obterRdsConfigEstacao(est.chaveUnica)` e aplicar `aplicarPersonalizacaoParametrosRds(..., config, estacaoId: est.id)`.

## 5. Casos de Aceite
| Caso | Entrada | Saída Esperada |
|---|---|---|
| CA-88 | `organizarParametrosEstacaoRds(paramsUo, estacaoId: 'CGR1-UO')` | Principais na ordem exata `A_EE, EN_EL, M_INS, M_MED, NIVEL, PSAI, P_BOM, P_ENT, P_NIT, P_TAN, TELEM` |
| CA-89 | `organizarParametrosEstacaoRds(paramsErs3, estacaoId: 'CGR2-ERS3')` | `P_AÇ` (`PRA`) aparece logo após `P_ENT` (`PE`) e antes de `XVTA`/`XVTB`/`S_A`/`P_TA`/`P_TB`/`PSAI`/`TELEM` |
| CA-90 | `organizarParametrosEstacaoRds(paramsAdm, estacaoId: 'CGR2-ADM')` e `'CGR2-ADM02'` | Principais na ordem do caderno e bloco CV mantido separado |
| CA-91 | Personalização salva em `RdsConfigEstacao` (ex.: ocultar `TELEM` e mover `PSAI` para 1º) aplicada na estação da rota | `aplicarPersonalizacaoParametrosRds` retorna `PSAI` em 1º, sem `TELEM`, mantendo efeito na OS de Rota |
| CA-92 | Sem personalização salva (`config == null`) | Usa automaticamente a ordem pré-definida da estação com CV separado |

## 6. Fora de Escopo
- Alteração de códigos/parâmetros no banco do IFS10 (toda organização e silenciamento é visual/local por técnico no aparelho).

## 7. Ambiente
- Flutter / Dart (`estacoes_primordiais.dart`, `rds_param_config_sheet.dart`, `os_rota_card.dart`, `os_rota_estacao_screen.dart`).
