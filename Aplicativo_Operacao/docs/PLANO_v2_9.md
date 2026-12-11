# PLANO — MSGÁS Serviço de Campo v2.9.0+11

## Arquitetura em 3 Camadas para Catálogo Total de Estações RDS
1. **Catálogo Embutido Offline (`kTodasEstacoesRdsBase`):** 72 estações/pontos (`6` primordiais + `21` RDS Central/Periférica + `45` pontos catódicos SPC) sempre disponíveis offline em `estacoes_primordiais.dart`, com dicionário `kDicionarioParametrosRds` e função `inferirParametroRds`.
2. **Cofre Permanente do Dispositivo (`CofreDispositivoService`):** campo `rdsCatalogoIfs` persistido em JSON GZIP no cofre interno/externo, com merge por `chaveUnica` (`SITE::TAG`) preservando sempre o conjunto mais completo de parâmetros.
3. **Sincronização e Busca Viva no IFS10 (`MedidasRdsService`):**
   - `sincronizarTodasEstacoesIfs()` pagina `EquipmentObjectParamSet` + `EquipmentFunctionalSet` / `EquipmentObjectListSet` + `MeasurementParameterSet` e grava todas as estações com parâmetros ativos no cofre.
   - `buscarEstacoesNoIfs(termo)` consulta objetos ao vivo por código ou nome no IFS10.
   - `carregarEstacaoComParametrosVivos(estacao)` carrega os `TestPntSeq`/`TestPointId` reais da estação ao selecioná-la.

## Arquivos Alterados
- `pubspec.yaml` -> versão `2.9.0+11`
- `lib/features/medidas_rds/domain/estacoes_primordiais.dart` -> catálogo completo, busca sem acento, merge, resolução dinâmica, inferência de parâmetros
- `lib/core/storage/cofre_dispositivo_service.dart` -> cache `rdsCatalogoIfs` + merge + cabeçalho Excel `v2.9.0+11`
- `lib/features/medidas_rds/data/medidas_rds_service.dart` -> sync total, busca viva, carregamento dinâmico de parâmetros, snapshot no histórico e envio
- `lib/features/medidas_rds/presentation/medidas_rds_screen.dart` -> barra de pesquisa, chips de categoria, sync IFS10, busca ao vivo, TAG manual, adição de parâmetro extra e resumo compacto da estação selecionada
- `test/medidas_rds_test.dart` e `test/cofre_dispositivo_test.dart` -> cobertura unitária completa
- `CHANGELOG.md` e `docs/TAREFAS_v2_9.md`

## Riscos e Mitigações
- **Estação sem sessão IFS10 ou objeto novo digitado manualmente:** resolvido com `resolverEstacaoRds` + `parametrosSnapshot` no rascunho/pré-salvo e botão `+ Adicionar parâmetro`.
- **Diferença de projeções/permissões por perfil:** cascata em `MaintEngApp.svc`, `FunctionalObjectHandling.svc`, `EquipmentObjectNavigatorHandling.svc`, `MeasurementsForObjectHandling.svc`, `MeasurementsHandling.svc` e `TechPortalMeasurementHandling.svc`.
- **Compilação Gradle no Windows:** script `Executar-Compilar-Flutter.bat` já aponta `TEMP`/`TMP` para `build\tmp_gradle` e limpa `ReadOnly`/`mergeReleaseResources`.
