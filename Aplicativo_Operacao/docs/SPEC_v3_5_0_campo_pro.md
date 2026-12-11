# SPEC — Campo Pro (`v3.5.0+32`): RDS Confiável (`BUG-021`), 0800 Outro, 1º Ponto Automático no Bolso, Cache Delta OS, Histórico do Técnico, Backoff/DLQ & Placas em Arquivo

> **Referências Normativas:** [PLANO_BLINDAGEM.md](file:///C:/Projetos/Aplicativo_Operacao/Flutter/PLANO_BLINDAGEM.md) · [AGENTS.md](file:///C:/Projetos/Aplicativo_Operacao/Flutter/AGENTS.md) · [ARQUITETURA_E_SEGURANCA.md](file:///C:/Projetos/Aplicativo_Operacao/Flutter/docs/ARQUITETURA_E_SEGURANCA.md)  
> **Versão Alvo:** `3.5.0+32` (Forward-Fix `G7` acima do último release compilado `30`)

---

## 1. Problema

1. **Falso positivo silencioso ao enviar Medidas RDS (`BUG-021`):** em [medidas_rds_service.dart](file:///C:/Projetos/Aplicativo_Operacao/Flutter/lib/features/medidas_rds/data/medidas_rds_service.dart#L995-L1013), quando `TestPntSeq` está nulo ou `NewMeasurement` falha, o código recorre a `POST MeasurementsForObjectHandling.svc/EquipmentObjMeasDlgSet`. Na auditoria ao vivo no IFS10 (`CGR2-ERS1 / EN_EL = 1 kWh`), comprovou-se que esse diálogo virtual responde HTTP `201 Created` (`ok: true`) sem persistir na tabela real `EquipmentObjectMeasSet`, fazendo o app marcar o card como verde (`1 ok, 0 erro(s)`) mesmo sem gravar no IFS10. Além disso, consultas de estação por `MaintEngApp/EquipmentObjectMeasSet` sem filtro de data levavam `2,6s–7,3s`, enquanto `TechPortalMeasurementHandling/MeasurementHistorySet` respondeu em `179 ms`.
2. **Chip `Outro` no 0800 sem obrigar descrição (`BUG-022`):** na tela de abertura antecipada de OS, o técnico precisa de um atalho `Outro` que deixe o prefixo `0800 - ` e o obrigue a descrever o motivo na diretriz (nunca criando OS apenas com `"0800 - Outro"` ou vazio).
3. **Tempo perdido ao sair para atendimento `0800` / `Acompanhamento Emergencial`:** hoje o técnico cria a OS em segundo plano, precisa esperar ela abrir e depois abrir o card só para bater `1. Saída` (`Em Rota`). Ele quer poder deixar ligado (ou desligado, com escolha persistida no aparelho) um botão **"1º ponto automático no bolso"** para que a OS seja criada, o 1º ponto seja batido automaticamente em seguida (usando `WorkTaskHandling`/`MaintEngApp`, `67–131 ms` vs `11,8s` do `TechPortal`), e o Android não corte a rede nos primeiros segundos após apagar a tela.
4. **Latência no carregamento de OS e peso de fotos em Base64:** consultas em lote de tarefas/OS rodavam sequencialmente (`for`) e `GetUserDefaults`/`ResourceSet` eram repetidos a cada "Atualizar", enquanto Placas salvava imagens Base64 dentro do JSON monolítico e a `SyncEngine` tentava imediatamente sem backoff nem DLQ.
5. **Troca de celular do técnico sem histórico:** ao trocar de aparelho, a aba Histórico começava vazia mesmo com o histórico oficial disponível no IFS10 (`JtExecutionInstanceSet` com `WorkFinish ge ...` em `146 ms` e `EquipmentObjectMeasSet` com `RegDate ge ... and contains(Remark, ...)` em `181 ms` no perfil `MSG_TEC_AURENA`), enquanto `HistoricalSeparateSet` e `EquipmentFunctionalSet` retornam `403` no perfil técnico.

---

## 2. Objetivo

Dado um técnico operando em campo sob 4G/5G instável no perfil `MSG_TEC_AURENA`, garantir gravação RDS 100% real (zero falso positivo), abertura 0800 com opção `Outro` validada, 1º ponto automático no bolso com preferência salva e serviço curto de envio, carregamento rápido por Cache Delta de OS, hidratação cacheada de histórico do IFS10 (`7d/15d/30d/Data`), fila com backoff/DLQ e Placas sem Base64 — tudo validado via API e suíte automatizada sem quebrar compatibilidade offline (`G1..G7`).

---

## 3. Entradas e Saídas

- **Entradas:** Preferência local do técnico (`pref_os_primeiro_ponto_auto_v1`), entradas da tela `AbrirOsForm` (0800/Acomp/Genérica + chip `Outro`), endpoints OData validados em `MSG_TEC_AURENA` (`WorkTaskHandling`, `MaintEngApp`, `WorkOrderHandling`, `TechPortalMeasurementHandling`), fotos de Placas e snapshots/caches locais no `CofreDispositivoService`.
- **Saídas:**
  - `MedidasRdsService` sem `EquipmentObjMeasDlgSet`, com resolução de `TestPntSeq` em `MeasurementHistorySet` e erro explícito se não gravar;
  - `validarDiretrizOs` exigindo complemento real em `Outro`, switch persistido de 1º ponto automático em `AbrirOsForm`, encadeamento `criarOs → migração rascunho localId → '$woNo' → osMovelPonto('saida')` em `AppSyncRunner`, `WorkTaskHandling`/`MaintEngApp` priorizados em `OsClockRepository` e `SyncForegroundService.kt` em Kotlin;
  - `executarEmLotesParalelos` + `calcularDiffCacheOrdensIfs` em `os_atribuicao_regras.dart`, cache de `TecnicoMovel` em `OsMovelService` e renderização instantânea por snapshot + delta em `OsMovelScreen`;
  - `HistoricoHidratacaoService` (`7d/15d/30d/Data` + cache de cobertura `historico_hidratacao_cache.json`) integrado à `HistoricoDispositivoView`;
  - `SyncJob.proximoIntentoIso` + `calcularBackoffExponencial` + DLQ em `SyncEngine`, e `MediaLocalStore.preservarBytesFotoOffline` em `PlacasService`/`PlacasScreen`.

---

## 4. Regras de Negócio

- **RN01 (`BUG-021`):** Proibido retornar sucesso de gravação RDS fora de `MaintEngApp.svc/NewMeasurement` ou `TechPortalMeasurementHandling.svc/NewMeasurement`. Sem `TestPntSeq`, consulta `MeasurementHistorySet` por `(Contract, MchCode, ParameterCode)`; se ainda ausente, falha como `server5xx` mantendo o lançamento pendente.
- **RN02 (`BUG-022` — Chip `Outro` 0800):** O atalho `Outro` limpa a caixa de texto, foca o campo mantendo prefixo `0800 - `, e `validarDiretrizOs(..., exigiuOutro0800: true)` recusa submissão vazia, literal `"Outro"`/`"Outros"` ou complemento `< 3` caracteres.
- **RN03 (1º Ponto Automático Persistido no Bolso):** A preferência do técnico é salva em `SharedPreferences` (`padrao: true`). Quando ativa ao criar OS otimista, crava `horaSaida` do momento do clique, cria OS, migra/semeia rascunho `localId → '$woNo'` com `pontos['saida']` e `pontosBatidos['saida']`, executa `osMovelPonto('saida')` (`ONROUTE`, idempotente pós-crash se já avançou) e mantém `SyncForegroundService` (`dataSync`) ativo apenas enquanto houver jobs pendentes.
- **RN04 (Cache Delta de OS & Paralelização):** `OsMovelScreen` exibe imediatamente o snapshot válido do técnico e envia `cacheAnterior` para `listarAtribuicoesMoveis`. Apenas tarefas/OS novas ou alteradas são buscadas em paralelo (`maxConcorrencia: 3`); OS removidas no IFS10 são expurgadas do cache. `TecnicoMovel` é cacheado na sessão com invalidação imediata ao trocar `usuarioSessao`.
- **RN05 (Hidratação de Histórico do Técnico):** Puxa OS concluídas via `WorkTaskHandling/JtExecutionInstanceSet` (`WorkFinish ge ...` — sem depender de `HistoricalSeparateSet`, `403` no técnico) e RDS via `MaintEngApp/EquipmentObjectMeasSet` (`RegDate ge ... and contains(Remark, ...)`). Padrão automático inicial de `15d` quando histórico estiver vazio; chips `7d / 15d / 30d / 📅 Data` reaproveitam o cache se o intervalo já tiver sido baixado recentemente para o técnico.
- **RN06 (Backoff/DLQ & Placas sem Base64):** `SyncEngine` (com `usarBackoffExponencial: true` no app) espaça retentativas (`5s, 15s, 45s, 120s, 300s` + jitter determinístico por hash do `id`) e move para `erroRegra` (DLQ) após `maxTentativasTransitorias`. Placas offline gravam fotos em `MediaLocalStore` (`fotoLocalPath` + `fotoHash`) preservando leitura de `fotoBase64` legado (`G7`).

---

## 5. Casos de Aceite (`CA-44` a `CA-51`)

| Caso | Entrada / Ação | Saída Esperada |
| :--- | :--- | :--- |
| **CA-44** | Lançamento RDS com `NewMeasurement` falhando ou `testPntSeq == null` (`BUG-021`) | Nunca chama `EquipmentObjMeasDlgSet`; retorna erro/falha recuperável mantendo status pendente (`0 ok`); fallback de histórico prioriza `MeasurementHistorySet` |
| **CA-45** | Abertura `0800` usando chip `Outro` (`BUG-022`) | Limpa campo mantendo prefixo `0800 - `, foca entrada, recusa vazio/`"Outro"`/`< 3` chars e aceita descrição válida (`"0800 - Rompimento de ramal"`) |
| **CA-46** | Criação otimista com `1º ponto automático` ligado + persistência após reinício | Preferência persiste entre instâncias; no mesmo ciclo `pull-next`, cria OS, migra rascunho `localId → '$woNo'`, bate `saida` → `ONROUTE` priorizando `WorkTaskHandling` e não regride se já estiver `ONROUTE`/`WAITINGATLOCATION` |
| **CA-47** | `SyncEngine` com `usarBackoffExponencial: true` e falhas transitórias / definitivas | Incrementa `tentativas`, define `proximoIntentoIso` crescente com jitter determinístico, pula item até vencer o prazo (`ignorarBackoff: true` força envio) e promove para DLQ ao atingir limite |
| **CA-48** | Enfileiramento offline de Placa com foto (`MediaLocalStore` vs `fotoBase64` legado) | Salva bytes em arquivo (`fotoLocalPath` + `fotoHash`, sem `fotoBase64` no payload) e envia normalmente; registros antigos com `fotoBase64` seguem funcionando (`G7`) |
| **CA-49** | `listarAtribuicoesMoveis` com `cacheAnterior` + sessões consecutivas de `identificarTecnicoLogado` | Sem mudanças = zero chamadas de `JtTaskSet`/`WorkOrderSet`; 1 OS nova = busca só a nova; 1 OS removida = expurgada; `identificarTecnicoLogado` usa cache da sessão e invalida ao trocar usuário |
| **CA-50** | `HistoricoHidratacaoService` (`7d/15d/30d/Data`) no perfil técnico (`HistoricalSeparateSet` 403) | Hidrata OS e RDS por data/autor sem falhar com `403`, agrupa RDS por estação/janela, deduplica eventos repetidos e serve consultas já cobertas a partir do cache (`usouCache == true`) |
| **CA-51** | Contrato nativo Android/Kotlin `SyncForegroundService` + regressão + `CA-42`/`ARQ-01..14` | Manifest declara `FOREGROUND_SERVICE_DATA_SYNC` + serviço; `MainActivity` integra `manterSyncBolso` com `SyncForegroundService` sem `catch (_)`; `flutter analyze` `0 issues` e 100% dos testes verdes |

---

## 6. Fora de Escopo

- Sincronização de rascunhos locais em aberto (`_osRascunhos`) entre celulares diferentes.
- Mudanças de rede TLS estrito (`Onda 1b`) e criação de servidor BFF externo.
- Compilação imediata do APK (pendente disparo de `Executar-Compilar-Flutter.bat` pelo usuário).
