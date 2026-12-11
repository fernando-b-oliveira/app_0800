# PLANO — Ordem Oficial das Estações + Personalização RDS Sincronizada na OS de Rota

## 1. Arquivos Impactados
1. **`lib/features/medidas_rds/domain/estacoes_primordiais.dart`:**
   - Adicionar mapas de prioridade por estação (`_kOrdemPorEstacao`: `'CGR1-UO'`, `'CGR2-ERS3'`, `'CGR2-ADM'`, `'CGR2-ADM02'`, além de suporte ao padrão `ME_OP` junto de `%NO` / `M_MED`).
   - Reordenar também `_paramsErs3` e `_paramsUo` na definição base para espelhar a mesma ordem.
   - Atualizar `organizarParametrosEstacaoRds(params, {preservarOrdemRecebida, String? estacaoId})` e `aplicarPersonalizacaoParametrosRds(originais, config, {String? estacaoId})` mantendo retrocompatibilidade total com chamadas antigas sem `estacaoId`.
2. **`lib/features/medidas_rds/presentation/widgets/rds_param_config_sheet.dart`:**
   - Liberar abertura direta do `RdsParamConfigSheet` sem exigir digitação manual de `CONFIRMAR`.
3. **`lib/features/medidas_rds/presentation/medidas_rds_screen.dart`:**
   - Passar `estacaoId: est.id` em `aplicarPersonalizacaoParametrosRds` e `StationMeasurementForm`.
4. **`lib/features/os_movel/presentation/os_rota_card.dart` e `os_rota_estacao_screen.dart`:**
   - Aplicar `aplicarPersonalizacaoParametrosRds(params, _cofre.obterRdsConfigEstacao(est.chaveUnica), estacaoId: est.id)` ao montar os parâmetros da estação da rota, passando `preservarOrdemRecebida` quando houver `ordemChaves` personalizada e `estacaoId: est.id` para `StationMeasurementForm`.
5. **`test/medidas_rds_test.dart`:**
   - Adicionar testes `CA-88` a `CA-92` validando UO, ERS3, ADM, ADM21/ADM22 e propagação da personalização.

## 2. Riscos e Mitigações
- **Risco:** Quebrar testes existentes em `medidas_rds_test.dart` que chamam `organizarParametrosEstacaoRds` sem `estacaoId`.
  - **Mitigação:** Manter `_kOrdemFisicaPrincipal` intacta quando `estacaoId == null` (ou apenas ajustes seguros), aplicando os mapas dedicados quando `estacaoId` corresponder à estação.
- **Risco:** Estourar teto `ARQ-03` em `medidas_rds_screen.dart` (1373/1380 linhas!).
  - **Mitigação:** Manter lógica de mapeamento/resolução dentro de `estacoes_primordiais.dart` e fazer apenas repasse de parâmetro de 1 linha em `medidas_rds_screen.dart`.
