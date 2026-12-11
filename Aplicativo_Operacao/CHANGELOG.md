# CHANGELOG — MSGÁS Serviço de Campo (Flutter & Protótipo Web)

## [3.10.7] - 2026-12-10 *(em preparação — pendente compilação)*
- **Anexo opcional de PDF com renomeação (`CA-79`):** Adicionado seletor nativo `.pdf` (`MainActivity.kt` `escolherPdfNativo` com supressão de PiP), diálogo pré-envio exibindo o tamanho do arquivo com recomendação de até **15 MB** e campo para renomear `Title` / `UserFileName` antes do upload (`os_pdf_anexo_dialog.dart`), integração ao Docman (`OsDocumentRepository` via `DocumentHome.svc` com `DocClass = 'PDF'`) e fila offline (`SyncJobTipo.pdfOs` + `MediaLocalStore.preservarPdfOffline`). Botão **`Anexar PDF`** disponível em todas as OSs (`OsMovelCard` e `OsRotaCard`), com destaque visual em **0800** e **Acompanhamento Emergencial**, mantendo-se sempre opcional.
- **Blindagem de rede, Docman e cache (`Fase 1`):**
  - `IfsClient.calcularTimeoutBinarioSegundos` em `patchBinarioIfs` escala o timeout de upload binário no 4G (`30s` até 2 MB; até `120s` para PDFs maiores).
  - `OsDocumentRepository.enviarPdfParaOs` consulta `DocumentHome.svc/GetOCTResultSet` antes de `CreateAndConnect` e reaproveita eventual `DocNo` pendente sem `Checked In` (evitando duplicatas/órfãos em retries no 4G).
  - Limpeza automática de arquivos temporários `pdf_pick_*.pdf` no `cacheDir` nativo (`> 1h` em `MainActivity.kt`) e no `finally` de `os_pdf_anexo_dialog.dart`.
- **Fatiamento modular anti-monólito (`Fase 2`):**
  - `os_clock_repository.dart` (`1.210` → `769` linhas) + `os_clock_conclusao_part.dart` (`447` linhas).
  - `medidas_rds_service.dart` (`1.296` → `692` linhas) + `medidas_rds_catalogo_part.dart` (`611` linhas).
  - `medidas_rds_screen.dart` (`1.374` → `583` linhas) + `widgets/medidas_rds_envio_part.dart` (`293` linhas) + `widgets/medidas_rds_coletar_part.dart` (`513` linhas).
  - `os_movel_screen.dart` (`1.336` → `723` linhas) + `widgets/os_movel_vincular_offline_part.dart` (`187` linhas) + `widgets/os_movel_lista_part.dart` (`445` linhas).
  - Tetos `ARQ-03` atualizados em `test/arquitetura_seguranca_guard_test.dart`.
- **Cancelamento sem Fatura Paga + Opção Outros:** Removido `FPG` (`FATURA PAGA`) dos motivos de cancelamento e adicionada a opção **`OUTROS`** exigindo descrição do B.O. (mapeada para `MOB` no IFS10 com o texto digitado).

## [3.10.6] - 2026-12-10 (Hotfix de Campo: Retomada em Viagem, Cancelamento, Caixa 60 cm e Preservação de Apontamentos)
- **Retomada de viagem após pausa (`BUG-031` / `CA-75`):** `estadosAtivos` passa a incluir `'ONHOLD'`; `OsClockRepository` valida o estado pós-pausa (`PauseTravelAssignment` com fallback `JtExecutionInstance_Pending`), infere viagem quando `WorkStart` é nulo no IFS10 (`lerDadosExecucao`), e retoma `ONROUTE` via `ContinueTravelAssignment`/`emRota()` (aceitando `ONHOLD`/`PENDING`, nunca `iniciar()`). UI distingue **`Retomar Viagem`** de **`Retomar Serviço`**.
- **Cancelamento de OS e tarefa de trabalho (`BUG-032` / `CA-76`):** Extraído `OsCancelRepository` (`listarMotivosCancelamento`, `cancelarTarefaNoIfs`, `cancelarOsNoIfs`) com seleção de motivo oficial (`CancelTaskCauseSet`/`CancelAssignmentSet`) + justificativa opcional. **`Cancelar OS`** liberado para qualquer OS ativa (mantendo `Editar Diretriz` restrita a `criadaNoApp`) e **`Cancelar`** adicionado em cada tarefa da rota (`OsRotaCard` e `OsRotaEstacaoScreen`).
- **Caixa tampa 60 cm sem lacre (`BUG-033` / `CA-77`):** `ehCaixaValvulaSemLacre` e `caixaValvulaExigeLacre` dispensam o gate de lacre quando a caixa possui `Tampa 60 cm`/`60 cm`/`sem lacre` e não há lacre filho `*LCG` ativo no IFS10; diálogo **`🔒 Trocou lacre?`** recebe o botão explícito **`Não possui lacre`**.
- **Preservação de apontamentos, câmera e conclusão (`BUG-034` / `CA-78`):** `suprimirProximoPip()` nativo acionado antes da câmera/galeria; `tirarFotoLacre` prioriza canal nativo `tirarFotoCameraNativa`; `enfileirarFotosLacre` remove o `timeout(45s)` bloqueante (`unawaited`); `scoreRascunhoOs` pontua campos de rota protegendo contra sobrescrita no `CofreMerge`; `_enviarEConcluirEstacao` retorna `Future<bool>` para só fechar `OsRotaEstacaoScreen` quando a conclusão obtiver sucesso.
- **Documentação e Testes:** Adicionados `test/hotfix_campo_v3_10_6_test.dart`, `docs/PLANO_MANUTENCAO_v3_10_6.md` e atualizados `SPEC.md` e `arquitetura_seguranca_guard_test.dart`.

## [3.10.5+47] - 2026-12-09 (Máscara DD/MM/AAAA e Filtro Persistente "Até Hoje" em Minhas Metas)
- **Máscara automática (`metas_data_input.dart`):** Campos `DE` e `ATÉ` aceitam digitação numérica com inserção automática das barras (`01042026` → `01/04/2026`) e validação estrita de datas reais, mantendo o botão de calendário.
- **Filtro dinâmico `Hoje` persistente (`metas_screen.dart`):** Preferência de período e `ateHoje` salva por usuário; ao reabrir o app nos dias seguintes, `ATÉ` acompanha automaticamente a data atual.

## [3.10.4+46] - 2026-12-09 (Correção Paginação e Filtros De/Até em Minhas Metas)
- **Paginação completa no IFS10 (`metas_service.dart`):** Removido `$top=500` da consulta a `JtTaskClockingSet` para permitir que o IFS10 retorne todos os lotes via `@odata.nextLink` (eliminando o teto artificial de 500 apontamentos), com atualização da chave de cache (`metas_cache_v2_`).
- **Filtros De/Até em português (`metas_screen.dart`):** Substituído o `showDateRangePicker` (em inglês/formato americano) por seletores diretos `DE` e `ATÉ` (`DD/MM/AAAA`) com `showDatePicker` em modo calendário e chip rápido `Desde 01/04`.

## [3.10.3] - 2026-12-09 (Correções de Campo: Retorno MSGÁS, PiP Global e Retomada de Rota)
- **Retorno p/ MSGÁS (`BUG-028` / `CA-72`):** Concluir a última estação com retorno p/ MSGÁS iniciado não fecha mais a OS pai para `WORKDONE` nem a remove da aba ativa (`wosEmRetorno` em `filtrarAtribuicoesPorAba`). A conclusão para `WORKDONE` acontece somente ao bater **"Cheguei na MSGÁS · Parar retorno"** (`retorno_parar`), tanto online quanto na fila offline (`AppSyncRunner`).
- **PiP Global (`BUG-029` / `CA-73`):** `ModoFocoOverlay` movido para o `MaterialApp.builder` em `lib/main.dart` (cobrindo `OsFocoFullscreenScreen` e `OsRotaEstacaoScreen`), `ModoFocoPipView` blindado contra overflow em mini-janela 16:9 com `LayoutBuilder`/`FittedBox`/`TextScaler.noScaling`, e `MainActivity.kt` com `suprimirPipPorIntentExterno` para não entrar em PiP ao abrir câmera/galeria.
- **Pausar e Retomar em Rota (`BUG-030` / `CA-74`):** `OsDraft` agora persiste `rotaEstadosAntesPausa`; retomar a partir de `ONROUTE` mantém estado otimista `ONROUTE` (sem abrir Modo Foco de serviço iniciado) e `OsClockRepository.executarPontoTarefaRota` prioriza `TechPortalTaskExecution.svc/ContinueTravelAssignment` (com fallback `emRota()`, nunca `iniciar()`).
- **Testes:** Adicionados `CA-72`, `CA-73` e `CA-74` em `test/classificar_servico_retorno_test.dart` e `test/modo_foco_test.dart`.
- **Novo Módulo `Minhas Metas` (`CA-M01..CA-M05`):** Adicionado como 4º módulo no seletor do topo (`AppShell`), consultando `WorkTaskClockingsHandling.svc/JtTaskClockingSet` filtrado estritamente pelo `EmployeeId` logado, com paridade integral às regras da extensão (`metas_regras.dart`), cache offline isolado por usuário/ano (`metas_service.dart`), Gauge circular animado, KPIs 2×2, anéis de diagnóstico, gráfico mensal interativo Jan–Dez e lista de Pontos de Atenção (`metas_screen.dart`).

## [3.10.2] - 2026-12-08 (Refatoração Arquitetural Modular — Fatiamento Anti-Monólito)

### Alterado (Refatoração Interna sem Quebra de Contrato)
- **Onda 1 — `core/storage`:** extraídos `cofre_models.dart` (`IconeAppOption`, `PreferenciasApp`, `EventoHistoricoDispositivo`, `InfoCofreDispositivo`) e `cofre_merge.dart` (`sanitizarDetalhesCompactos`, `mesclarCofres`) de `cofre_dispositivo_service.dart` (`1.745` → `1.201` linhas), mantendo `export` retrocompatível.
- **Onda 2 — `os_movel` (`domain` + `data`):**
  - Extraídos `os_movel_models.dart` (`532` linhas) e `os_horarios_regras.dart` (`319` linhas) de `formatar_falha_campo.dart` (`1.994` → `1.151` linhas) com `export` retrocompatível.
  - Fatiado `os_movel_service.dart` (`1.659` → `745` linhas) com `os_movel_consulta_part.dart` (`331` linhas) e `os_movel_abertura_part.dart` (`592` linhas).
- **Onda 3 — `os_movel` (`presentation`):**
  - Fatiado `os_movel_card.dart` (`2.685` → `1.227` linhas) com `widgets/os_movel_card_acoes_part.dart` (`1.025` linhas) e `widgets/os_movel_card_campos_part.dart` (`446` linhas).
  - Fatiado `os_rota_card.dart` (`1.958` → `671` linhas) com `widgets/os_rota_card_operacoes_part.dart` (`645` linhas) e `widgets/os_rota_card_estacoes_part.dart` (`657` linhas).
- **Onda 4 — `placas` (`data` + `presentation`):**
  - Fatiado `placas_service.dart` (`1.471` → `858` linhas) com `placas_os_part.dart` (`274` linhas) e `placas_lixeira_midia_part.dart` (`350` linhas).
  - Fatiado `placas_screen.dart` (`2.123` → `1.018` linhas) com `widgets/placas_modais_part.dart` (`599` linhas) e `widgets/placas_conferir_tab.dart` (`517` linhas).
- **Guardrails (`ARQ-03` e `ARQ-08`):** atualizado `test/arquitetura_seguranca_guard_test.dart` com tetos anti-monólito reduzidos para todos os módulos fatiados e verificação `ARQ-08` estendida aos novos arquivos de apresentação de Placas.

## [3.10.1+44] - 2026-12-08 (Filtro GPS estrito para Placas)

### Corrigido
- **Filtro GPS restrito a Placas (`ehTagDePlaca`):** `PlacasService.buscarPlacasProximas` agora ignora objetos que não sejam placas de sinalização (como `TNT-001`, estações, válvulas e caixas) retornados pelo `MapPositionSet`.

## [3.10.0+43] - 2026-12-08 (Devolução automática MWO, Modo Foco/PiP, Ordem RDS e Aguardando no Local)

### Adicionado
- **Devolução automática no MWO (`MaintEngApp.svc/SetReturnWA`):** ao concluir ou marcar como incompleta uma execução em `OsClockRepository`, o app devolve a atribuição móvel automaticamente (best-effort quando não estiver no MWO), evitando que a tarefa fique presa em "Trabalho Concluído" no IFS MWO oficial aguardando clique manual em "Devolução".
- **Encerramento de instâncias irmãs (`_processarInstanciasIrmasMesmoTecnico`):** ao concluir ou marcar como incompleta uma estação da rota, eventuais `ExecutionInstanceSeq` duplicadas do mesmo técnico (`ResourceSeq`) na mesma `TaskSeq` são encerradas e devolvidas juntas (preservando instâncias de outros técnicos).
- **Sincronização 1:1 com "Meu Serviço" do MWO:** em `OsMovelService`, atribuições ativas que ainda constam no `MobileWorkOrderSet` de uma OS `STARTED` não são mais ocultadas quando apenas a `JtTask` está `WORKDONE` (caso `214177:2 ONROUTE`), mantendo a contagem idêntica ao MWO oficial e permitindo sua devolução pelo app.
- **Consolidação por `TaskSeq` (`consolidarAtribuicoesPorTaskSeq`):** `finalizarListaOrdensMoveisIfs` consolida múltiplas `ExecutionInstanceSeq` da mesma tarefa em um único card na rota (priorizando instância ativa de maior andamento).
- **Confirmação real do fechamento da OS (`WORKDONE`):** `concluirTarefaRotaNoIfs` agora valida via `lerEstadoAtualOs` se a OS realmente atingiu `kEstadosOsConcluidos` antes de retornar `true`.
- **Testes:** 6 novos casos em `test/devolucao_rota_test.dart` (`CA-72` a `CA-78`).
- **Modo Foco em Tarefa Iniciada (`CA-81..CA-87`):**
  - **Configurações:** novos switches *Modo Foco em Tarefa Iniciada* e *Picture-in-Picture automático* (ativados por padrão) dentro da seção `SEGUNDO PLANO, BATERIA & NOTIFICAÇÕES`.
  - **Tela cheia e proteção em 2º plano:** ao marcar `Serviço Iniciado` (`WORKSTARTED`) em OS de Rota ou Avulsa/0800, abre em tela cheia focada (com botão de minimizar), ativa `SyncForegroundService` em modo foco contínuo e dispara auto-save ao pausar/ir para o bolso.
  - **Pop-up flutuante ("pop-it") e PiP automático:** ao minimizar dentro do app, exibe mini-card arrastável (duplo clique amplia; `X` oculta só o pop-up mantendo o foco salvo); ao sair do app no Android 8+, entra automaticamente em Picture-in-Picture estilo vídeo e fechar no `X` mantém o estado salvo e protegido em segundo plano.
- **Ordem oficial das estações RDS e sincronização na OS de Rota (`CA-88..CA-92`):**
  - Ajustada a ordem pré-definida de `CGR1-UO`, `CGR2-ERS3` (`P_AÇ`/`PRA` ao lado de `P_ENT`), `CGR2-ADM`, `CGR2-ADM02` (`ADM21`/`ADM22`) e estações com `ME_OP` conforme caderno de campo, mantendo o bloco do Corretor de Vazão (CV) separado.
  - `RdsParamConfigSheet` agora abre direto para o técnico reordenar ou ocultar/exibir parâmetros, solicitando `CONFIRMAR` apenas ao salvar.
  - Personalização salva por estação no módulo RDS passa a ser aplicada automaticamente também nas tarefas da OS de Rota (`os_rota_card.dart` e `os_rota_estacao_screen.dart`).

## [3.9.0+42] - 2026-12-04 (Lacre na posse de outro técnico, CA-71)

### Adicionado
- Ao confirmar o nº do lacre novo, o app lê com quem ele está (`PartSerialHandling` → "Recebido no local X"). Se for de outro técnico, pergunta **"Este lacre está na posse de X. Tirar da posse de X e passar para você?"**.
- Nova etapa **Posse transferida para você** (antes da baixa): `MoveInventoryPart` 1 un. de X para o local do técnico, confirmada pelo saldo; 403 → Aguardando escritório.
- Nota livre: "O lacre estava na posse de X e foi transferido para <técnico>."; nota da tarefa: `POSSE X->técnico` no fim da linha do lacre.
## [3.8.4+41] - 2026-12-04 (Lacre em Notas Livres da OS, CA-70)

### Alterado
- **Registro do lacre vai para as Notas Livres da OS** (`WorkOrderReportPage`, via `WorkOrderNotesHandling.svc`), no padrão do módulo Manutenção da extensão: título `Lacre <nº>` (máx. 20) e texto "O lacre <antigo> constava em <válvula> (<equipamento>) e foi trocado pelo <cód>-<novo> (<tipo>). Tarefa, técnico e data". Página = próxima livre; mesmo texto não duplica.
- **Também na nota da tarefa (`InspectionNote`)**, sempre por último: falhas primeiro, linhas de lacre no fim.
- Conferência sem troca ("Não trocou") também vira nota livre (fila offline).
- **Fotos do lacre na tarefa, por último:** ficam guardadas no aparelho e só sobem na conclusão, depois das fotos de falha.

### Validado ao vivo (perfil técnico FERNANDO, OS 38473)
- `WorkOrderNotesHandling` leitura 200 e gravação 201; a projeção da extensão (`PrepareWorkOrderHandling`) dá 403 ao técnico. Mesmo servidor/rota do app no Wi-Fi e 4G.
## [3.8.3+40] - 2026-12-04 (Concluir rota MWO + checklist do lacre ao vivo)

### Corrigido
- **Concluir tarefa da rota (ORA-20110):** sempre tenta `MaintEngApp CustomCompleteWork` primeiro (com a hora atual quando a rota não informa); `_Complete` comum também trava ao vivo.
- **Checklist do lacre parado em 'na fila':** relê o estado salvo enquanto a fila termina.

### Validado ao vivo (perfil técnico, OS 38473)
- Pontos CustomTravel/Arrived/CustomStartWork e conclusão CustomCompleteWork passam pela trava; requisição + linha do lacre criadas pelo técnico; Baixar Manualmente = 403 (aguardando escritório).

## [3.8.2+39] - 2026-12-04 (Hotfix do teste ao vivo: ponto em rota MWO + baixa do lacre)

### Corrigido
- **Ponto travado (ORA-20110 NOSTATUSCHGALLOWSTATUSLOCKED)** em atribuições baixadas para o móvel (rotas de PM): Em Rota e Iniciar usam primeiro `MaintEngApp CustomTravel`/`CustomStartWork` (validado ao vivo no perfil técnico); caminho antigo vira fallback.
- **Baixa do lacre (ORA-20111 Work Task does not exist):** linha da requisição agora vai com o `TaskSeq` da tarefa.
- Erro `ORA-` do IFS na troca de lacre vira erro visível da etapa (não fica re-tentando); etapa confirmada é salva na hora.

## [3.8.1+38] - 2026-12-04 (Lacre no cartão da rota)

### Corrigido
- Botão **Trocar lacre** e pergunta **Trocou lacre?** também no cartão da rota (botão Enviar e Concluir), não só na Tela Focada; linhas de lacre preservadas na nota.
- Chave **Ponto automático no bolso** no topo da tela Abrir OS (sempre visível; ligar já ativa o envio ao celular).

## [3.8.0+37] - 2026-12-04 (Troca de lacre em campo)

### Adicionado
- **Trocar lacre (`CA-65..68`):** botão na tarefa da OS: equipamento (com lacre atual) → foto do antigo e do novo → número → Confirmar. Etapas no IFS10 com releitura: nota `LACRE TROCA ...`, baixa na OS, instalação (`SetOk`) e antigo Fora de Operação. Checklist por etapa.
- **Sem permissão:** etapa fica "Aguardando escritório" (não vai para erros); sem sinal, vai para a fila offline.
- **Caixa de válvula obrigatória (`CA-69`):** concluir pergunta "Trocou lacre?"; Não exige foto do lacre atual. Demais OS: opcional.

## [3.6.0+35] - 2026-12-04 (Lançamentos RDS: Pendentes × Enviados + Cancelar no IFS10)

### Adicionado
- **Sub-abas Pendentes × Enviados (`CA-59`):** offline/parcial/erro em Pendentes; 100% no IFS em Enviados (sem Editar/Excluir).
- **Cancelar no IFS10 (`CA-60`, `CA-61`):** 1 medida ou "Cancelar tudo", com confirmação; marca `IncorrectReading` via `TechPortalMeasurementHandling.svc/MarkAsIncorrect` usando o `ValuesSeq` capturado no envio (ou localizado para lançamentos antigos) e confirma por releitura. Nunca apaga do IFS. Histórico `RDS_CANCELADO`.
- Vale para RDS avulso e RDS lançado pela OS de estação (mesma lista).
- Excluir local avisa quando há medidas já gravadas no IFS.

## [3.5.2+34] - 2026-12-04 (Hotfix RDS: gravação real no IFS10)

### Corrigido
- **RDS não gravava no IFS10 (`BUG-027`, `CA-57`, `CA-58`):**
  - `MaintEngApp.svc/NewMeasurement` devolvia 204 sem gravar; agora `TechPortalMeasurementHandling.svc/NewMeasurement` é o primário (expõe o erro real) e todo sucesso é confirmado por read-after-write em `EquipmentObjectMeasSet`.
  - `NewReadDate` limitada a `agora - 90s` (`ajustarDataMedicaoNaoFutura`) para evitar `ORA-20105 WRONGDATE`.
  - Reconciliação pós-crash prioriza `EquipmentObjectMeasSet` (RegDate com hora) e `MeasurementParameterSet` sem `$select` (500 com `UnitCode`).
  - Validado em produção com perfil de técnico: medição de teste gravada e marcada como `IncorrectReading` via `TechPortalMeasurementHandling.svc/MarkAsIncorrect`.

## [3.5.1+33] - 2026-12-03 (Hotfix de Campo: OS em Placa, Limpeza de Mídia, Foto EXIF em Pé, Conclusão MWO & Data RDS)

### Corrigido
- **OS em Placa & Limpeza de Mídia Órfã (`BUG-023`, `CA-52`, `CA-53`):**
  - [placas_service.dart](file:///C:/Projetos/Aplicativo_Operacao/Flutter/lib/features/placas/data/placas_service.dart) (`abrirOsPlaca`): reutiliza `montarPayloadNovaOsTechPortal` e `montarPayloadNovaOsMaintEngApp` (eliminando `'Contract'`/`'MchCode'` inválidos em `NewWorkVirtual` e garantindo `ReportedBy`/`AuthorizeCode`/`OriginatingSystem: 'MWO'` no fallback `MaintEngApp`).
  - Adicionado `excluirMidiasObjetoIfs` integrado a `excluirPlacaCompletaIfs` para remover `MediaLibraryItemSet`, `MediaItemSet` e `MediaLibrarySet` de `EquipmentObject` ao apagar placa.
- **Fotos em Pé sem Rotação no IFS10 (`BUG-024`, `CA-54`):**
  - [MainActivity.kt](file:///C:/Projetos/Aplicativo_Operacao/Flutter/android/app/src/main/kotlin/br/com/msgas/app_ifs_flutter/MainActivity.kt), [media_local_store.dart](file:///C:/Projetos/Aplicativo_Operacao/Flutter/lib/core/storage/media_local_store.dart) e [os_fault_media_repository.dart](file:///C:/Projetos/Aplicativo_Operacao/Flutter/lib/features/os_movel/data/os_fault_media_repository.dart): leitura da tag EXIF `Orientation` (`0x0112`) e rotação física dos pixels via `ExifInterface` + `Matrix` na câmera, galeria, cópia offline e upload para IFS10 (`normalizarFotoExifLocal`).
- **Conclusão de Tarefa MWO Baixada & Classificação de Erros (`BUG-025`, `CA-55`):**
  - [os_clock_repository.dart](file:///C:/Projetos/Aplicativo_Operacao/Flutter/lib/features/os_movel/data/os_clock_repository.dart) prioriza `MaintEngApp.svc/JtExecutionInstanceSet.../JtExecutionInstance_Complete` (evitando `ORA-20110: NOSTATUSCHGALLOWSTATUSLOCKED` de `WorkTaskHandling` e `404` de `TechPortalTaskExecution`).
  - [ifs_error.dart](file:///C:/Projetos/Aplicativo_Operacao/Flutter/lib/core/network/ifs_error.dart) deixa de mascarar `ORA-20110`, `ODP_RESOURCE_NOTFOUND`/`Resource not found` e `Insufficient privileges` (`status == 0` pós-cascata) como `IfsErrorKind.offline`.
- **Data/Hora de Rascunho RDS Entre Dias (`BUG-026`, `CA-56`):**
  - [medidas_rds_screen.dart](file:///C:/Projetos/Aplicativo_Operacao/Flutter/lib/features/medidas_rds/presentation/medidas_rds_screen.dart): restauração de rascunho de dia anterior e troca de estação atualizam `_dataHora` para a data atual.

## [3.5.0+32] - 2026-12-03 (Campo Pro: RDS Confiável, 0800 Outro, 1º Ponto no Bolso, Cache Delta OS, Histórico Técnico, Backoff/DLQ & Placas em Arquivo)

### Corrigido, Estruturado & Otimizado
- **Correção crítica `BUG-021` em Medidas RDS ([medidas_rds_service.dart](file:///C:/Projetos/Aplicativo_Operacao/Flutter/lib/features/medidas_rds/data/medidas_rds_service.dart)):**
  - Removido definitivamente o fallback virtual `MeasurementsForObjectHandling.svc/EquipmentObjMeasDlgSet` (que respondia HTTP 201 sem persistir em `EquipmentObjectMeasSet`, gerando falso positivo verde).
  - Adicionada busca complementar de `TestPntSeq` via `TechPortalMeasurementHandling.svc/MeasurementHistorySet` e erro explícito `server5xx` quando `TestPntSeq` ou `NewMeasurement` falharem; leitura histórica por estação priorizando `MeasurementHistorySet` (`179 ms`).
- **Chip `Outro` obrigatório no `0800` & 1º Ponto Automático no Bolso (`BUG-022`):**
  - [formatar_falha_campo.dart](file:///C:/Projetos/Aplicativo_Operacao/Flutter/lib/features/os_movel/domain/formatar_falha_campo.dart) e [abrir_os_form.dart](file:///C:/Projetos/Aplicativo_Operacao/Flutter/lib/features/os_movel/presentation/abrir_os_form.dart) passam a oferecer o atalho `Outro` (limpando a caixa mantendo `0800 - `, focando e exigindo complemento real `>= 3` chars) e o switch persistido no aparelho **`Bater 1º ponto (Saída) automático no bolso`**.
  - [app_sync_runner.dart](file:///C:/Projetos/Aplicativo_Operacao/Flutter/lib/app/app_sync_runner.dart) e [cofre_dispositivo_service.dart](file:///C:/Projetos/Aplicativo_Operacao/Flutter/lib/core/storage/cofre_dispositivo_service.dart) migram o rascunho `localId → '$woNo'` já com `1. Saída` batida e executam `osMovelPonto('saida')` no mesmo ciclo `pull-next`, enquanto [os_clock_repository.dart](file:///C:/Projetos/Aplicativo_Operacao/Flutter/lib/features/os_movel/data/os_clock_repository.dart) prioriza `WorkTaskHandling`/`MaintEngApp` (`67–131 ms`) e garante idempotência se já estiver em rota/local/andamento.
  - Adicionado `SyncForegroundService.kt` (`FOREGROUND_SERVICE_DATA_SYNC`) integrado a `manterSyncBolso` em [MainActivity.kt](file:///C:/Projetos/Aplicativo_Operacao/Flutter/android/app/src/main/kotlin/br/com/msgas/app_ifs_flutter/MainActivity.kt).
- **Cache Delta Inteligente de OS & Leveza:**
  - [os_atribuicao_regras.dart](file:///C:/Projetos/Aplicativo_Operacao/Flutter/lib/features/os_movel/domain/os_atribuicao_regras.dart), [os_movel_service.dart](file:///C:/Projetos/Aplicativo_Operacao/Flutter/lib/features/os_movel/data/os_movel_service.dart) e [os_movel_screen.dart](file:///C:/Projetos/Aplicativo_Operacao/Flutter/lib/features/os_movel/presentation/os_movel_screen.dart) exibem o snapshot na hora ao abrir, fazem diff do delta baixando em paralelo (`maxConcorrencia: 3`) apenas OS/tarefas novas ou alteradas, expurgam OS removidas e mantêm cache de sessão de `TecnicoMovel`.
- **Hidratação de Histórico do Técnico (`7d / 15d / 30d / 📅 Data`) com Cache Local:**
  - Criado [historico_hidratacao_service.dart](file:///C:/Projetos/Aplicativo_Operacao/Flutter/lib/core/storage/historico_hidratacao_service.dart) integrado à [historico_dispositivo_view.dart](file:///C:/Projetos/Aplicativo_Operacao/Flutter/lib/core/widgets/historico_dispositivo_view.dart) puxando OS concluídas e medições RDS do técnico usando somente projeções compatíveis com `MSG_TEC_AURENA` e cache de cobertura (`historico_hidratacao_cache.json`).
- **Backoff Exponencial + DLQ & Placas sem Base64:**
  - [sync_engine.dart](file:///C:/Projetos/Aplicativo_Operacao/Flutter/lib/core/sync/sync_engine.dart), [sync_job.dart](file:///C:/Projetos/Aplicativo_Operacao/Flutter/lib/core/sync/sync_job.dart) e [app_dependencies.dart](file:///C:/Projetos/Aplicativo_Operacao/Flutter/lib/app/app_dependencies.dart) ativam backoff com jitter determinístico e DLQ em produção (`usarBackoffExponencial: true`).
  - [media_local_store.dart](file:///C:/Projetos/Aplicativo_Operacao/Flutter/lib/core/storage/media_local_store.dart), [placas_service.dart](file:///C:/Projetos/Aplicativo_Operacao/Flutter/lib/features/placas/data/placas_service.dart) e [placas_screen.dart](file:///C:/Projetos/Aplicativo_Operacao/Flutter/lib/features/placas/presentation/placas_screen.dart) gravam fotos offline em arquivo (`fotoLocalPath`) com leitura retrocompatível de `fotoBase64` (`G7`).

## [3.4.0+31] - 2026-12-02 (Paridade Atribuição & Despacho — Extensão IFS2 vs App Móvel)

### Corrigido & Estruturado
- **Paridade completa de atribuições por técnico (`BUG-020`, `CA-43`):**
  - Criado o módulo de domínio [os_atribuicao_regras.dart](file:///C:/Projetos/Aplicativo_Operacao/Flutter/lib/features/os_movel/domain/os_atribuicao_regras.dart) com limpeza de caracteres de controle (`limparIdentificadorIfs`), normalização PT-BR → códigos DB do IFS10 (`CompletedAssignmentsSet`, `JtExecutionInstance`, `JtTask`, `WorkOrder`), filtro estrito de propriedade do técnico (`pertenceAoTecnicoIfs`), prioridade `WORKSTARTED > WAITINGATLOCATION > ONROUTE > ASSIGNED` (`prioridadeEstadoExecIfs`), `montarEndpointsExecAtivasIfs`, `finalizarListaOrdensMoveisIfs` e ordenação determinística ativas-primeiro / `woNo desc` (`ordenarOrdensMoveisIfs`).
  - [ifs_client.dart](file:///C:/Projetos/Aplicativo_Operacao/Flutter/lib/core/network/ifs_client.dart) passou a usar `ResponseType.plain` em `requestTipado` e detectar streams de erro `<ERROR>{"error":...}</ERROR>` retornados com HTTP `200` (`ODP_SERIALIZATION_ERROR`, inclusive parciais) e classificá-los como `IfsErrorKind.server5xx` sem disparar falso logout nem `onFalhaRedeDetectada`, acionando normalmente os fallbacks OData (`ActiveSeparateSet`).
  - [os_movel_service.dart](file:///C:/Projetos/Aplicativo_Operacao/Flutter/lib/features/os_movel/data/os_movel_service.dart) corrigiu a aspa espúria `\"` em `WorkTaskHandling.svc/JtExecutionInstanceSet`, removeu `ErrDescrLo` de `WorkOrderSet` (com enriquecimento opcional seguro em `MaintEngApp.svc/ActiveSeparateSet`) e o fallback lento `AssignedAssignmentsSet`, priorizou filtro `TaskObjState` aberto + `CreatedDate desc` com `$top=500`, resolveu `ResourceId`/`ResourceSeq` via `MaintEngApp.svc/ResourceSet` quando `UserId` vem nulo e impediu vazamento de `mwoRows` sem `UserId`.
  - [os_queue_repository.dart](file:///C:/Projetos/Aplicativo_Operacao/Flutter/lib/features/os_movel/data/os_queue_repository.dart) e [os_movel_screen.dart](file:///C:/Projetos/Aplicativo_Operacao/Flutter/lib/features/os_movel/presentation/os_movel_screen.dart) passaram a exigir `usuarioEsperado` no snapshot offline e limpar seleção aberta ao trocar de técnico.
  - Adicionada a suíte [os_atribuicao_despacho_regra_test.dart](file:///C:/Projetos/Aplicativo_Operacao/Flutter/test/os_atribuicao_despacho_regra_test.dart) e atualizada a rastreabilidade `BUG-001..020` / `CA-27..43` em [meta_auditoria_e_mutacao_test.dart](file:///C:/Projetos/Aplicativo_Operacao/Flutter/test/meta_auditoria_e_mutacao_test.dart).

## [3.4.0+30] - 2026-12-02 (Onda 0 + Onda 1a + Fila Viva + Blindagem Extrema de Campo)

### Blindado, Corrigido, Adicionado & Estruturado
- **Blindagem Extrema de Campo, Fuzzing JSON & Meta-Mutação (`BUG-019`, `CA-39..CA-42`):**
  - `normalizarValorMedida` em [estacoes_primordiais.dart](file:///C:/Projetos/Aplicativo_Operacao/Flutter/lib/features/medidas_rds/domain/estacoes_primordiais.dart) passou a aceitar milhar PT-BR/US (`12.345,67`), sinal com espaço (`- 0,850`) e rejeitar `NaN`/`Infinity`.
  - Erros locais de foto ausente/`0` bytes, `FileSystemException`, `FormatException` e `TypeError` agora são isolados como `IfsErrorKind.businessRule400` em [ifs_error.dart](file:///C:/Projetos/Aplicativo_Operacao/Flutter/lib/core/network/ifs_error.dart) e [app_sync_runner.dart](file:///C:/Projetos/Aplicativo_Operacao/Flutter/lib/app/app_sync_runner.dart), sem travar o lote como `offline`.
  - [os_offline_sync_orchestrator.dart](file:///C:/Projetos/Aplicativo_Operacao/Flutter/lib/features/os_movel/data/os_offline_sync_orchestrator.dart) recebeu trava single-flight `_emVooPorId`, preservação monotônica de `maiorEtapaAnterior` para reconciliação RDS pós-crash na Etapa 5 (`verificarDuplicidadeRecente`) e tratamento de `erroInterrupcao`; [os_offline_repository.dart](file:///C:/Projetos/Aplicativo_Operacao/Flutter/lib/features/os_movel/data/os_offline_repository.dart) recebeu `SerialAsyncLock` e isolamento de itens corrompidos.
  - [os_movel_service.dart](file:///C:/Projetos/Aplicativo_Operacao/Flutter/lib/features/os_movel/data/os_movel_service.dart) passa a abortar imediatamente `criarNovaOsComTarefas`/`_criarOsViaTechPortal` em erros `abortaCascata` (`offline`/`tls`/`sessionExpired`); [os_ifs_transport.dart](file:///C:/Projetos/Aplicativo_Operacao/Flutter/lib/features/os_movel/data/os_ifs_transport.dart) compara `ErrDescr` de forma case-insensitive e escapa apóstrofos OData; [formatar_falha_campo.dart](file:///C:/Projetos/Aplicativo_Operacao/Flutter/lib/features/os_movel/domain/formatar_falha_campo.dart) e [os_fault_media_repository.dart](file:///C:/Projetos/Aplicativo_Operacao/Flutter/lib/features/os_movel/data/os_fault_media_repository.dart) passam a usar `truncarTextoUtf16Seguro`; casts frágeis blindados contra JSON corrompido em [os_offline_models.dart](file:///C:/Projetos/Aplicativo_Operacao/Flutter/lib/features/os_movel/domain/os_offline_models.dart) e [cofre_dispositivo_service.dart](file:///C:/Projetos/Aplicativo_Operacao/Flutter/lib/core/storage/cofre_dispositivo_service.dart).
  - Criadas as baterias permanentes [bateria_campo_extremo_caos_test.dart](file:///C:/Projetos/Aplicativo_Operacao/Flutter/test/bateria_campo_extremo_caos_test.dart) e [meta_auditoria_e_mutacao_test.dart](file:///C:/Projetos/Aplicativo_Operacao/Flutter/test/meta_auditoria_e_mutacao_test.dart) (auditoria de toda a suíte + 10 mutantes sabotados).
- **Fila Viva na `SyncEngine` pós-revisão cruzada (`BUG-018`, `53f21aa`):**
  - Recuperação pós-crash `F27` (`_recuperacaoPosCrashFeita`) passou a rodar **uma única vez por instância** no boot de [app_shell.dart](file:///C:/Projetos/Aplicativo_Operacao/Flutter/lib/app/app_shell.dart) e no primeiro ciclo de `sincronizarPendentes()` em [sync_engine.dart](file:///C:/Projetos/Aplicativo_Operacao/Flutter/lib/core/sync/sync_engine.dart), evitando bloqueio quando a aba OS não é aberta e impedindo marcação indevida de `possivelmenteEnviado` em envios ativos.
  - Adicionado `IfsErrorKind.aguardandoDependencia` em [ifs_error.dart](file:///C:/Projetos/Aplicativo_Operacao/Flutter/lib/core/network/ifs_error.dart) e nos 4 despachos dependentes de `WoNo`/`TaskSeq` em [app_sync_runner.dart](file:///C:/Projetos/Aplicativo_Operacao/Flutter/lib/app/app_sync_runner.dart) para pular itens dependentes sem consumir tentativas nem bloquear OS independentes (fim do head-of-line).
  - `atualizarJobsDependentes()` agora também injeta o `WoNo` real em dependentes em `SyncJobStatus.erroRegra`, zerando `tentativas`/`ultimoErro` e devolvendo-os para `pendente`.
  - Adicionada suíte permanente [sync_engine_fila_viva_v3_4_test.dart](file:///C:/Projetos/Aplicativo_Operacao/Flutter/test/sync_engine_fila_viva_v3_4_test.dart) (`CA-35..CA-38`, totalizando `140` testes).
- **Fundação de Release Forward-Fix (`Onda 0`) & Isolamento do Keystore (`F22`, `F24`, `F29`):**
  - Tag estável `flutter-v3.3.1` registrada no monorepo pai; criado [.editorconfig](file:///C:/Projetos/Aplicativo_Operacao/Flutter/.editorconfig) UTF-8 e reforçado `.gitignore` (raiz e Flutter) contra `releases/`, `*.jks`, `*.keystore` e `key.properties`.
  - Keystore `msgas_release.jks` movido para fora da árvore (`%USERPROFILE%\.msgas_keys\`) com backup redundante verificado por SHA-256 e [key.properties](file:///C:/Projetos/Aplicativo_Operacao/Flutter/android/key.properties) usando barras `/`.
  - [Executar-Compilar-Flutter.bat](file:///C:/Projetos/Aplicativo_Operacao/Flutter/Executar-Compilar-Flutter.bat) ganhou trava obrigatória `G7` (`versionCode > releases/ultimo_version_code.txt`) e arquivamento automático de `APK + mapping.txt + symbols + SHA256SUMS.txt` em `releases/`.
  - Arquivos legados de `backup/` arquivados externamente (`backup_historico_pre_v3_4.zip`) após tag `flutter-v3.3.1`.
  - Adicionada suíte de caracterização [caracterizacao_ifs_v3_3_test.dart](file:///C:/Projetos/Aplicativo_Operacao/Flutter/test/caracterizacao_ifs_v3_3_test.dart) (`Onda 0.5`).
- **Outbox Blindada com Mutex FIFO, `pull-next`, `sucessor` e Recuperação/Reconciliação Pós-Crash (`BUG-016`, `BUG-017`):**
  - Criado [serial_async_lock.dart](file:///C:/Projetos/Aplicativo_Operacao/Flutter/lib/core/sync/serial_async_lock.dart) e evoluídos [sync_job.dart](file:///C:/Projetos/Aplicativo_Operacao/Flutter/lib/core/sync/sync_job.dart) (`SyncJobStatus.emExecucao`, `iniciadoEmIso`, `possivelmenteEnviado`, `sucessor`, `SyncJobEstrategiaReconciliacao`) e [sync_engine.dart](file:///C:/Projetos/Aplicativo_Operacao/Flutter/lib/core/sync/sync_engine.dart) (loop `pull-next` fresco do disco resolvendo `WoNo` de `fotoOs`/`fotoTarefa` no mesmo ciclo, proteção `emExecucao` com promoção pós-sucesso do `sucessor` e restauração pós-crash em `inicializar()`).
  - Implementada reconciliação idempotente pós-crash para OS em [os_ifs_transport.dart](file:///C:/Projetos/Aplicativo_Operacao/Flutter/lib/features/os_movel/data/os_ifs_transport.dart) / [os_movel_service.dart](file:///C:/Projetos/Aplicativo_Operacao/Flutter/lib/features/os_movel/data/os_movel_service.dart) / [os_offline_sync_orchestrator.dart](file:///C:/Projetos/Aplicativo_Operacao/Flutter/lib/features/os_movel/data/os_offline_sync_orchestrator.dart) (compatível `MSG_TEC_AURENA` e `SEC-08`, suporte a `0800` sem `MchCode`, detecção de ambiguidade `>= 2` e bloqueio de reenvio quando o GET falha) e para medições RDS em [medidas_rds_service.dart](file:///C:/Projetos/Aplicativo_Operacao/Flutter/lib/features/medidas_rds/data/medidas_rds_service.dart) / [app_sync_runner.dart](file:///C:/Projetos/Aplicativo_Operacao/Flutter/lib/app/app_sync_runner.dart).
- **Contrato HTTP Tipado, Erro `tls` Explícito & Single-Flight no `IfsClient`:**
  - Criado [ifs_result.dart](file:///C:/Projetos/Aplicativo_Operacao/Flutter/lib/core/network/ifs_result.dart) (`Result<T>`, `Ok`, `Err`, `IfsResponse<T>`); adicionado `IfsErrorKind.tls` em [ifs_error.dart](file:///C:/Projetos/Aplicativo_Operacao/Flutter/lib/core/network/ifs_error.dart).
  - Adicionado `requestTipado` em [ifs_gateway.dart](file:///C:/Projetos/Aplicativo_Operacao/Flutter/lib/core/network/ifs_gateway.dart), [ifs_client.dart](file:///C:/Projetos/Aplicativo_Operacao/Flutter/lib/core/network/ifs_client.dart) e [fake_ifs_gateway.dart](file:///C:/Projetos/Aplicativo_Operacao/Flutter/test/helpers/fake_ifs_gateway.dart) com adaptador `httpIfs` seguro (`status >= 400` nunca `ok: true`), single-flight em `_garantirSeedXsrfSingleFlight` / `verificarSessaoDetalhada()` e construtor `@visibleForTesting IfsClient.testavel`.
  - Adicionados guardrails `ARQ-13` e `ARQ-14` em [arquitetura_seguranca_guard_test.dart](file:///C:/Projetos/Aplicativo_Operacao/Flutter/test/arquitetura_seguranca_guard_test.dart) e suíte permanente [sync_outbox_blindagem_v3_4_test.dart](file:///C:/Projetos/Aplicativo_Operacao/Flutter/test/sync_outbox_blindagem_v3_4_test.dart) (`CA-27`–`CA-34`).

## [3.3.1+27] - 2026-12-01 (Reforço Anti-Mojibake ARQ-06 & Alerta de Permissões por Módulo por Sessão/Cookie)

### Verificado, Adicionado & Reforçado
- **Auditoria total de encoding e reforço do guardrail `ARQ-06` (`BUG-015`):**
  - Varredura caractere a caractere em `lib/`, `test/`, `assets/` e `android/app/src/` confirmou **0 ocorrências** de mojibake UTF-8/Windows-1252, controles C1 (`0x80-0x9F`) ou `\uFFFD` na base atual (os 4 textos corrompidos no print das 11:55 — `localizaÃ§Ã£o`, `Ãšltima leitura`, `AutomÃ¡tica`, `âš ï¸` — pertenciam à versão anterior à `v3.2.1+24` e já estavam limpos em [placas_screen.dart](file:///C:/Projetos/Aplicativo_Operacao/Flutter/lib/features/placas/presentation/placas_screen.dart)).
  - Expandido o guardrail `ARQ-06` em [arquitetura_seguranca_guard_test.dart](file:///C:/Projetos/Aplicativo_Operacao/Flutter/test/arquitetura_seguranca_guard_test.dart) para cobrir sequências Windows-1252 (`Ãš`/`âš`/`Ã‰`/`Ã“`), controles C1, `.json` em `assets/` e `.xml` em `android/app/src/main/res/`.
- **Verificação preventiva de permissões ao logar e alerta dispensável (`X`) por módulo e por cookie:**
  - Adicionado identificador único de sessão/cookie `sessionId` / `sessaoIdAtual` em [secure_cookie_store.dart](file:///C:/Projetos/Aplicativo_Operacao/Flutter/lib/core/storage/secure_cookie_store.dart), [ifs_gateway.dart](file:///C:/Projetos/Aplicativo_Operacao/Flutter/lib/core/network/ifs_gateway.dart), [ifs_client.dart](file:///C:/Projetos/Aplicativo_Operacao/Flutter/lib/core/network/ifs_client.dart) e [fake_ifs_gateway.dart](file:///C:/Projetos/Aplicativo_Operacao/Flutter/test/helpers/fake_ifs_gateway.dart), preservando o mesmo `sessionId` em keep-alive e gerando novo ID a cada novo login.
  - Criado [ifs_permissions_service.dart](file:///C:/Projetos/Aplicativo_Operacao/Flutter/lib/core/security/ifs_permissions_service.dart) executando sondas GET leves somente leitura 1x por sessão/cookie (sem falsos alertas em erro de rede, `401` ou `5xx`, respeitando fallbacks `MaintEngApp`/`TechPortal` e `SEC-08`) e persistindo dispensa independente por módulo.
  - Criado [permission_alert_banner.dart](file:///C:/Projetos/Aplicativo_Operacao/Flutter/lib/core/ui/permission_alert_banner.dart) e integrado em [app_shell.dart](file:///C:/Projetos/Aplicativo_Operacao/Flutter/lib/app/app_shell.dart) no topo dos 3 módulos (`Placas`, `OS Dispositivo Móvel`, `Medidas RDS`) exibindo restrições exatas apenas quando houver bloqueio e ocultando até o próximo login ao tocar no `X`.
  - Adicionada suíte permanente [ifs_permissions_alert_test.dart](file:///C:/Projetos/Aplicativo_Operacao/Flutter/test/ifs_permissions_alert_test.dart) (`CA-26`) e casos de aceite `CA-25` / `CA-26` no [SPEC.md](file:///C:/Projetos/Aplicativo_Operacao/Flutter/SPEC.md).

## [3.3.0+26] - 2026-12-01 (Classificação IFS10, Correção Caixa de Válvula × RDS, Seletor Discreto & Retorno Opcional)

### Corrigido & Adicionado
- **Classificador oficial de serviços IFS10 (`classificar_servico_os.dart`) e fim da mistura Caixa de Válvula × RDS (`BUG-013`):**
  - Mapeamento baseado na varredura ao vivo de 500+ OS reais do IFS10 distinguindo **Caixa de Válvula** (`BA-1T-R1`, `PR-2T-R2`, `VALV*`, `-VE-`), **Estação RDS / EMRP** (`CENTRAL`, `PERIF`, `RDSSAB`, `INS-14*`, `INS-ELD*`), **Odorização / COG** (`ODOCENT`, `ODOPERIF`, `ISPCOG_R`, `REC-ODO`), **Proteção Catódica / SPC** (`CATOCGR*`, `CATO_*`, `-PT-`, `-RET`), **Leitura Comercial**, **Patrulha de Faixa** e **Inspeção Geral**.
  - Impedido o fallback falso `kParamsClienteRdsPadrao` (`P_ENT`, `M_MED`, `%NO`) fora de RDS em [estacoes_primordiais.dart](file:///C:/Projetos/Aplicativo_Operacao/Flutter/lib/features/medidas_rds/domain/estacoes_primordiais.dart), substituída a mesclagem contaminada em [medidas_rds_service.dart](file:///C:/Projetos/Aplicativo_Operacao/Flutter/lib/features/medidas_rds/data/medidas_rds_service.dart) para `ifs_dinamica` e adicionada autocura automática de caches anteriores via `sanitizarParametrosEstacaoDinamica`.
- **Correção dos campos Sim/Não em Caixas de Válvula (`BUG-014`):**
  - `_inferirTipoCampoRds` e `kDicionarioParametrosRds` em [estacoes_primordiais.dart](file:///C:/Projetos/Aplicativo_Operacao/Flutter/lib/features/medidas_rds/domain/estacoes_primordiais.dart) e [station_measurement_form.dart](file:///C:/Projetos/Aplicativo_Operacao/Flutter/lib/features/medidas_rds/presentation/widgets/station_measurement_form.dart) agora renderizam **`Sim (1)` / `Não (0)`** para `CADEA`, `LIMP` (`Válvula com barro/ inundada?`), `MANOB`, `PLTAG`, `ENCO`, `PROB`, `VAZG` e perguntas terminadas em `?`, reservando `Aberta (1)/Fechada (0)` exclusivamente para `ST`/XV/SIOP.
- **Seletor discreto de serviço e Ponto opcional de Retorno à Base (`StartReturnTravel` / `StopReturnTravel`):**
  - Criado [rota_servico_controles.dart](file:///C:/Projetos/Aplicativo_Operacao/Flutter/lib/features/os_movel/presentation/widgets/rota_servico_controles.dart) com `SeletorTipoServicoDiscreto` e `BarraRetornoBaseOpcional`, integrado em [os_rota_card.dart](file:///C:/Projetos/Aplicativo_Operacao/Flutter/lib/features/os_movel/presentation/os_rota_card.dart), [os_rota_estacao_screen.dart](file:///C:/Projetos/Aplicativo_Operacao/Flutter/lib/features/os_movel/presentation/os_rota_estacao_screen.dart), [os_clock_repository.dart](file:///C:/Projetos/Aplicativo_Operacao/Flutter/lib/features/os_movel/data/os_clock_repository.dart) e [app_sync_runner.dart](file:///C:/Projetos/Aplicativo_Operacao/Flutter/lib/app/app_sync_runner.dart).
  - Adicionada suíte permanente [classificar_servico_retorno_test.dart](file:///C:/Projetos/Aplicativo_Operacao/Flutter/test/classificar_servico_retorno_test.dart), registros em [AGENTS.md](file:///C:/Projetos/Aplicativo_Operacao/Flutter/AGENTS.md) e CAs `CA-22..CA-24` no [SPEC.md](file:///C:/Projetos/Aplicativo_Operacao/Flutter/SPEC.md).

## [3.2.2+25] - 2026-12-01 (Correção `BUG-011` e `BUG-012` — Espelhamento Exato da Fila Móvel × App Oficial)

### Corrigido
- **Eliminado vazamento de OS reatribuída a outro técnico e instâncias `CANCELLED` (`BUG-011`):**
  - Em [os_movel_service.dart](file:///C:/Projetos/Aplicativo_Operacao/Flutter/lib/features/os_movel/data/os_movel_service.dart), a validação em lote das linhas `KeepReturn='Keep'` de `MaintEngApp.svc/MobileWorkOrderSet` (`mwoSemExec`) agora filtra obrigatoriamente por `ResourceSeq eq <tecnico.resourceSeq>`, descarta registros de outro técnico em memória e impede que atribuições `CANCELLED`/`CANCELED` (como as tarefas `210219`/`210220` da `OS #36676` reatribuídas a `GUSTAVOG`) entrem em `Ativas`, `No Celular` ou `Serv. Concl.`.
- **Filtragem exata de `TaskObjState` encerrado e `TransferredToMobile = false` (`BUG-012`):**
  - Adicionado `kEstadosTarefaConcluidos` em [formatar_falha_campo.dart](file:///C:/Projetos/Aplicativo_Operacao/Flutter/lib/features/os_movel/domain/formatar_falha_campo.dart) e seleção de `TaskObjState` em [os_movel_service.dart](file:///C:/Projetos/Aplicativo_Operacao/Flutter/lib/features/os_movel/data/os_movel_service.dart) para mover automaticamente para `Serv. Concl.` tarefas já encerradas (`WORKDONE`/`FINISHED`/`CANCELLED` mesmo com atribuição ainda aberta, como `#38113`/`#37721`) e impedir que itens retirados do dispositivo móvel (`TransferredToMobile = false` e ausentes em `MobileWorkOrderSet`, como `#37933`/`#30407`) entrem na aba `No Celular`.
  - Adicionados testes permanentes `BUG-011` e `BUG-012` em [arquitetura_offline_v3_test.dart](file:///C:/Projetos/Aplicativo_Operacao/Flutter/test/arquitetura_offline_v3_test.dart), registros em [AGENTS.md](file:///C:/Projetos/Aplicativo_Operacao/Flutter/AGENTS.md) e casos de aceite `CA-20` / `CA-21` no [SPEC.md](file:///C:/Projetos/Aplicativo_Operacao/Flutter/SPEC.md).

## [3.2.1+24] - 2026-12-01 (Correção Integral Placas/RDS `MSG_TEC_AURENA`, Zero Mojibake & Regra Inquebrável de Manutenção)

### Corrigido & Melhorado
- **Módulo Placas 100% compatível com o perfil técnico `MSG_TEC_AURENA`:**
  - [placas_service.dart](file:///C:/Projetos/Aplicativo_Operacao/Flutter/lib/features/placas/data/placas_service.dart): cascatas priorizando projeções liberadas ao técnico em `buscarPlacasProximas` (`MaintEngApp.svc/MapPositionSet` sem `DefaultPosition`/`Notes`), `consultarPlacaPorTag` e `listarTagsDaRegiao` (`MaintEngApp.svc/EquipmentObjectSet` / `TechPortalTaskExecution.svc/MaintenanceObjectSet`), `renovarLocalizacaoIfs` (`PATCH MaintEngApp.svc/MapPositionSet(PositionId=...)` com `@odata.etag` em `If-Match` e `LocationHandling` em best-effort), `abrirOsPlaca` (`TechPortalTaskExecution.svc/NewWorkSet` -> `CreateNewWork` -> `MaintEngApp.svc/ActiveSeparateSet` -> `FaultReportHandling`, `ErrDescrLo` via `ReportInWorkOrderHandling` sem `$select` no GET e upload de foto com `LuName='WorkOrder'`, `KeyRef='WO_NO=...'`), `excluirOsIfs` (`ReportInWorkOrderHandling` / `ActiveSeparate_Cancel`) e detecção clara de `permissaoNegada` (HTTP 403) ao criar/excluir `EquipmentFunctional` no perfil técnico (orientando Fila Offline / liberação pela TI).
  - [placas_screen.dart](file:///C:/Projetos/Aplicativo_Operacao/Flutter/lib/features/placas/presentation/placas_screen.dart) e [placas_acoes_tabs.dart](file:///C:/Projetos/Aplicativo_Operacao/Flutter/lib/features/placas/presentation/widgets/placas_acoes_tabs.dart): removidas todas as chamadas cruas `IfsClient().httpIfs` da camada UI (100% delegadas ao `_placasService`) e eliminados loops enganosos pedindo reautenticação quando o erro for 403 de permissão.
- **Busca ao vivo de Estações RDS (`MSG_TEC_AURENA`):**
  - [medidas_rds_service.dart](file:///C:/Projetos/Aplicativo_Operacao/Flutter/lib/features/medidas_rds/data/medidas_rds_service.dart): adicionada `MaintEngApp.svc/EquipmentObjectSet` em primeiro lugar na busca ao vivo `buscarEstacoesNoIfs`.
- **Higiene UTF-8 Total (Zero Mojibake):**
  - Corrigida integralmente a dupla/tripla codificação UTF-8 em [placas_screen.dart](file:///C:/Projetos/Aplicativo_Operacao/Flutter/lib/features/placas/presentation/placas_screen.dart) (122 linhas), [placas_acoes_tabs.dart](file:///C:/Projetos/Aplicativo_Operacao/Flutter/lib/features/placas/presentation/widgets/placas_acoes_tabs.dart) (14 linhas) e [MainActivity.kt](file:///C:/Projetos/Aplicativo_Operacao/Flutter/android/app/src/main/kotlin/br/com/msgas/app_ifs_flutter/MainActivity.kt) (3 linhas).
- **Regra Inquebrável de Manutenção & Guardrails (`AGENTS.md`, `ARQ-06..ARQ-09`):**
  - Criado [AGENTS.md](file:///C:/Projetos/Aplicativo_Operacao/Flutter/AGENTS.md) tornando inquebrável a Regressão Acumulativa (`1 Bug Corrigido = +1 Teste Permanente`), Blast Radius e matriz oficial `MSG_TEC_AURENA`, com Catálogo `BUG-001..BUG-010`.
  - Adicionados guardrails executáveis `ARQ-06` (Zero Mojibake), `ARQ-07` (Paridade Dart ↔ Kotlin `MethodChannel`), `ARQ-08` (Compatibilidade `MSG_TEC_AURENA` e zero `httpIfs` cru em UI) e `ARQ-09` (Governança `AGENTS.md`) em [arquitetura_seguranca_guard_test.dart](file:///C:/Projetos/Aplicativo_Operacao/Flutter/test/arquitetura_seguranca_guard_test.dart), além da nova suíte [placas_regressao_test.dart](file:///C:/Projetos/Aplicativo_Operacao/Flutter/test/placas_regressao_test.dart) e CAs `CA-12..CA-19` no [SPEC.md](file:///C:/Projetos/Aplicativo_Operacao/Flutter/SPEC.md).

## [3.2.0+23] - 2026-12-01 (Atualização Fila OS, Bateria & Notificação no Topo)

### Confiabilidade de Fila de OS, Bateria sem Restrição (Modo Econômico) & Aviso no Topo ao Abrir OS
- **Teams sem `OBSERVAÇÃO DE HORÁRIOS`:**
  - Adicionada função `removerObservacaoHorariosParaTeams` em [formatar_falha_campo.dart](file:///C:/Projetos/Aplicativo_Operacao/Flutter/lib/features/os_movel/domain/formatar_falha_campo.dart) e aplicada exclusivamente nos compartilhamentos/cópias para o Microsoft Teams em [os_movel_card.dart](file:///C:/Projetos/Aplicativo_Operacao/Flutter/lib/features/os_movel/presentation/os_movel_card.dart) e [os_offline_card.dart](file:///C:/Projetos/Aplicativo_Operacao/Flutter/lib/features/os_movel/presentation/os_offline_card.dart), preservando o bloco na descrição gravada dentro do IFS10 (`ErrDescrLo`).
- **Fila de OS e Transição para Histórico:**
  - Hardening de fallbacks em [os_movel_service.dart](file:///C:/Projetos/Aplicativo_Operacao/Flutter/lib/features/os_movel/data/os_movel_service.dart): removido `SentDate ne null` da query em `MaintEngApp`, adicionado filtro de estados em `WorkAssignmentsHandling` (`IfsApp.WorkAssignmentsHandling.JtExecutionInstanceState`) e descartadas linhas órfãs de `MobileWorkOrderSet` sem correspondência nem `EiStatusDb`/`EiStatus`.
  - [formatar_falha_campo.dart](file:///C:/Projetos/Aplicativo_Operacao/Flutter/lib/features/os_movel/domain/formatar_falha_campo.dart): `COMPLETED` sem subtarefas move imediatamente para `Serv. Concl.` e sai das abas abertas (`celular`/`todas`).
  - [os_movel_screen.dart](file:///C:/Projetos/Aplicativo_Operacao/Flutter/lib/features/os_movel/presentation/os_movel_screen.dart) e [os_rota_card.dart](file:///C:/Projetos/Aplicativo_Operacao/Flutter/lib/features/os_movel/presentation/os_rota_card.dart): sobreposição de conclusões pendentes offline em `_carregar`, persistência de snapshot em `onFinalizada` e atualização imediata da OS pai em rotas.
- **Segundo Plano Econômico, Permissão de Bateria & Notificação ao Abrir OS no IFS10:**
  - Adicionadas permissões `REQUEST_IGNORE_BATTERY_OPTIMIZATIONS` e `POST_NOTIFICATIONS` em [AndroidManifest.xml](file:///C:/Projetos/Aplicativo_Operacao/Flutter/android/app/src/main/AndroidManifest.xml).
  - Criado [DevicePowerNotificationHelper.kt](file:///C:/Projetos/Aplicativo_Operacao/Flutter/android/app/src/main/kotlin/br/com/msgas/app_ifs_flutter/DevicePowerNotificationHelper.kt) e integrado em [MainActivity.kt](file:///C:/Projetos/Aplicativo_Operacao/Flutter/android/app/src/main/kotlin/br/com/msgas/app_ifs_flutter/MainActivity.kt) com canal de notificação `msgas_os_confirmacoes` e monitor de rede orientado a eventos (`registerDefaultNetworkCallback`), eliminando polling contínuo.
  - Criados [energia_notificacao_service.dart](file:///C:/Projetos/Aplicativo_Operacao/Flutter/lib/core/platform/energia_notificacao_service.dart) e [top_notification_banner.dart](file:///C:/Projetos/Aplicativo_Operacao/Flutter/lib/core/ui/top_notification_banner.dart) exibindo banner no topo do [app_shell.dart](file:///C:/Projetos/Aplicativo_Operacao/Flutter/lib/app/app_shell.dart) e notificação nativa do Android sempre que uma OS é confirmada no IFS10 (online ou em segundo plano via [app_sync_runner.dart](file:///C:/Projetos/Aplicativo_Operacao/Flutter/lib/app/app_sync_runner.dart) / [abrir_os_form.dart](file:///C:/Projetos/Aplicativo_Operacao/Flutter/lib/features/os_movel/presentation/abrir_os_form.dart)), com atualização automática de `Minhas OS`.
  - [session_keep_alive.dart](file:///C:/Projetos/Aplicativo_Operacao/Flutter/lib/core/network/session_keep_alive.dart) e [app_shell.dart](file:///C:/Projetos/Aplicativo_Operacao/Flutter/lib/app/app_shell.dart) agora pausam checagens em segundo plano quando não há pendências, preservando bateria.
  - Novo card **`SEGUNDO PLANO, BATERIA & NOTIFICAÇÕES`** em [configuracoes_screen.dart](file:///C:/Projetos/Aplicativo_Operacao/Flutter/lib/features/configuracoes/presentation/configuracoes_screen.dart) para liberar bateria sem restrições e ativar/testar avisos no topo.

### Fechamento RDS, Modo Otimista "No Bolso", Terminal Discreto & Usabilidade/Segurança
- **Módulo RDS 100% Finalizado:**
  - Suporte a valores negativos em **SPC** (`PTMAX`, `PTMIN`, `PTPRE`, `PTCA`) via `signed: true` em [station_measurement_form.dart](file:///C:/Projetos/Aplicativo_Operacao/Flutter/lib/features/medidas_rds/presentation/widgets/station_measurement_form.dart).
  - Criado [validacao_rds.dart](file:///C:/Projetos/Aplicativo_Operacao/Flutter/lib/features/medidas_rds/domain/validacao_rds.dart) com alertas não-bloqueantes de sanidade (acumulador decrescente, negativo incomum, discrepância `5x` de vírgula).
  - Edição de lançamento parcial preservando `enviadosCodigos` via `mesclarEdicaoLancamentoRds` em [estacoes_primordiais.dart](file:///C:/Projetos/Aplicativo_Operacao/Flutter/lib/features/medidas_rds/domain/estacoes_primordiais.dart) (zero duplicação no IFS10), badge `"Já enviado"`, filtro por `TestPointId`, campo `MeterId` obrigatório e observação opcional (`MeasurementNote: null` se vazia).
  - Modularizado [medidas_rds_screen.dart](file:///C:/Projetos/Aplicativo_Operacao/Flutter/lib/features/medidas_rds/presentation/medidas_rds_screen.dart) (`2.043` → `< 900` linhas) com extração de `rds_station_selector.dart`, `rds_lancamentos_list.dart` e `rds_dialogs.dart`, além de envio em 1 toque (`Enviar para o IFS` / `Salvar na Fila Offline`) integrado ao `SyncEngine` global.
- **Modo Otimista "No Bolso" + Fila Unificada:**
  - Criado [app_sync_runner.dart](file:///C:/Projetos/Aplicativo_Operacao/Flutter/lib/app/app_sync_runner.dart) com `SyncEngine` único no [app_shell.dart](file:///C:/Projetos/Aplicativo_Operacao/Flutter/lib/app/app_shell.dart) compartilhado entre OS Móvel, OS de Rota e RDS Avulso.
  - Ponto em tempo real e Criação de OS convertidos para **UI Otimista** (`OsMovelCard`, `OsRotaCard`, `AbrirOsForm`), com resolução de dependência `localId -> (WoNo, TaskSeq)`, checagem anti-duplicidade (`buscarOsRecenteAntiDuplicidade`), `WakeLock` curto em `MainActivity.kt` (`manterSyncBolso`) e auto-drenagem no retorno do app/KeepAlive.
- **Terminal Discreto, Usabilidade de Campo & Segurança:**
  - Adicionado botão discreto de **Terminal** no topo (`AppShell`) abrindo [terminal_diagnostico_sheet.dart](file:///C:/Projetos/Aplicativo_Operacao/Flutter/lib/core/ui/terminal_diagnostico_sheet.dart) com logs de sucesso/erro sanitizados e cópia completa, mantendo SnackBars curtas e diretas para os técnicos.
  - Ergonomia de campo: `TextInputAction.next` encadeado, botão `✕` para limpar leitura e alvos `>= 48dp` nos botões de opção.
  - Segurança: cooldown de `30s` após `5` erros de PIN em [app_lock_service.dart](file:///C:/Projetos/Aplicativo_Operacao/Flutter/lib/core/security/app_lock_service.dart) e auto-trava após `5 min` em segundo plano no `AppShell` (prints de tela mantidos liberados).

## [3.1.0+22] - 2026-12-01

### Segurança, Acesso Rápido Offline (Biometria/PIN Livre), Sessão Persistente, Vínculo de OS Offline & Guardrails
- **Diretriz Oficial & Guardrails Executáveis:**
  - Criada constituição normativa [ARQUITETURA_E_SEGURANCA.md](file:///C:/Projetos/Aplicativo_Operacao/Flutter/docs/ARQUITETURA_E_SEGURANCA.md) (`SEC-01..08`, `AUTH-01..05`, `ARQ-01..05`).
  - Criada suíte [arquitetura_seguranca_guard_test.dart](file:///C:/Projetos/Aplicativo_Operacao/Flutter/test/arquitetura_seguranca_guard_test.dart) e gate pré-compilação [Executar-Validar-Projeto.bat](file:///C:/Projetos/Aplicativo_Operacao/Flutter/Executar-Validar-Projeto.bat) integrado ao [Executar-Compilar-Flutter.bat](file:///C:/Projetos/Aplicativo_Operacao/Flutter/Executar-Compilar-Flutter.bat) (com `--obfuscate --split-debug-info=build/symbols`).
- **Acesso Rápido Offline (Biometria / Credencial do Celular + PIN Livre) & Sessão Persistente:**
  - `MainActivity.kt` ampliado com `biometriaDisponivel` e `autenticarDispositivo` nativos (`BiometricPrompt` / `KeyguardManager`, zero dependência externa) e cifragem em repouso (`ENC1:` AES-256-GCM) para `os_queue_cache.json`, `os_offline_queue.json` e `sync_outbox.json` com migração transparente de JSON legado.
  - Criados [app_lock_service.dart](file:///C:/Projetos/Aplicativo_Operacao/Flutter/lib/core/security/app_lock_service.dart) (PIN livre de qualquer texto `>= 4` chars em SHA-256 + salt cifrado, vínculo único de 1 usuário por vez, bloqueio após 5 erros), [app_lock_screen.dart](file:///C:/Projetos/Aplicativo_Operacao/Flutter/lib/core/ui/app_lock_screen.dart), [session_keep_alive.dart](file:///C:/Projetos/Aplicativo_Operacao/Flutter/lib/core/network/session_keep_alive.dart) (keep-alive silencioso a cada 10 min sem expulsar em queda de rede) e [app_dependencies.dart](file:///C:/Projetos/Aplicativo_Operacao/Flutter/lib/app/app_dependencies.dart).
  - Integrado gerenciamento de Acesso Rápido em [configuracoes_screen.dart](file:///C:/Projetos/Aplicativo_Operacao/Flutter/lib/features/configuracoes/presentation/configuracoes_screen.dart) e desbloqueio offline em [app_shell.dart](file:///C:/Projetos/Aplicativo_Operacao/Flutter/lib/app/app_shell.dart).
- **Hardening Android & WebView:**
  - Criados `network_security_config.xml` (`cleartextTrafficPermitted="false"`) e `proguard-rules.pro`.
  - Atualizados `AndroidManifest.xml` (`allowBackup="false"`, `fullBackupContent="false"`, `networkSecurityConfig`) e `build.gradle` (bloqueio de release sem `key.properties` + R8 `minifyEnabled true` / `shrinkResources true`).
  - Whitelist de domínios corporativos e bloqueio de acesso a arquivos locais em [ifs_login_webview.dart](file:///C:/Projetos/Aplicativo_Operacao/Flutter/lib/features/placas/presentation/ifs_login_webview.dart) e suporte a pin de certificado em [ifs_client.dart](file:///C:/Projetos/Aplicativo_Operacao/Flutter/lib/core/network/ifs_client.dart).
- **OS Offline Provisória → Vínculo em OS Real:**
  - Opção explícita de criar **OS Offline** em [abrir_os_form.dart](file:///C:/Projetos/Aplicativo_Operacao/Flutter/lib/features/os_movel/presentation/abrir_os_form.dart) restrita exclusivamente ao modo offline (`modoOffline == true`).
  - Criado [os_offline_linker.dart](file:///C:/Projetos/Aplicativo_Operacao/Flutter/lib/features/os_movel/domain/os_offline_linker.dart) e adicionado **`🔗 Vincular a uma OS Real que chegou`** em [os_offline_card.dart](file:///C:/Projetos/Aplicativo_Operacao/Flutter/lib/features/os_movel/presentation/os_offline_card.dart), [os_movel_screen.dart](file:///C:/Projetos/Aplicativo_Operacao/Flutter/lib/features/os_movel/presentation/os_movel_screen.dart) e [os_offline_sync_orchestrator.dart](file:///C:/Projetos/Aplicativo_Operacao/Flutter/lib/features/os_movel/data/os_offline_sync_orchestrator.dart), levando os 4 horários offline exclusivamente para a **Descrição (`ErrDescrLo`)** sem tentar Lançamento retroativo e sem criar OS duplicada.

## [3.0.0+21] - 2026-11-30

### Arquitetura Blindada, Modo Offline Total, OS Offline & Alinhamento "Meu Serviço" (IFS10)
- **Onda 1 — Fundação Blindada, Hardening Android, Sessão Cifrada & RDS Oficial:**
  - Criados `AppLogger` (buffer circular + sanitização de segredos/base64 + exportação diagnóstica em `ConfiguracoesScreen`), `IfsError` (classificação tipada + aborto de cascata em 400/401/offline), `IfsGateway`, `SecureCookieStore` (cookies cifrados via `AndroidKeyStore` AES-GCM), `SessionReauthSheet` e `bootstrap.dart` (`runZonedGuarded` + `ErrorWidget`).
  - Hardening Android em `MainActivity.kt` e `AndroidManifest.xml` (IO em `SingleThreadExecutor`, escrita atômica, remoção de `StrictMode`/`usesCleartextTraffic`, keystore de release local `msgas_release.jks`).
  - `MedidasRdsService` alinhado ao payload oficial `MaintEngApp.svc/NewMeasurement` (`MeasurementNote: null`, `MeterId`, `Remark` de autoria e aborto imediato em HTTP 400).
- **Onda 2 — Cache das Últimas OS, Outbox Único & OS Offline Transacional:**
  - Criados `OsQueueRepository` (fallback automático das últimas OS em caso de falha de login/servidor), `OsOfflineRepository` + `OsOfflineRegistro`, `MediaLocalStore` (hash determinístico local), `SyncEngine` (prioridade de dependência + idempotência + parada limpa em 401/offline) e `OsOfflineSyncOrchestrator` (7 etapas com checkpoint em disco, retomando sem duplicar OS/tarefa/foto).
  - UI completa de `SyncStatusBar` com botão **`🔄 Sincronizar OS`**, `OsOfflineCard`, criação de OS Offline em `AbrirOsForm` e enfileiramento offline de pontos, fotos e falhas em `OsMovelCard`, `OsRotaCard` e `BlocoFalhaTarefaPainel`.
- **Alinhamento "Meu Serviço" IFS10 (`CA16`):**
  - `OsMovelService.listarAtribuicoesMoveis` atualizado para espelhar exatamente o aplicativo oficial IFS MWO (`SentDate ne null`, enum `IfsApp.WorkTaskHandling.JtExecutionInstanceState` em MAIÚSCULAS, ordenação por `AllocatedStart asc`, validação em lote contra linhas `KeepReturn='Keep'` já concluídas e separação correta na aba `Serv. Concl.` via `filtrarAtribuicoesPorAba`).
- **Onda 3 — Desmembramento Modular & Unificação RDS:**
  - `lib/core/` 100% desacoplado de `lib/features/` (`PlacasService`, `core/geo/regioes.dart`, extensão `CofreRdsTipadoX`).
  - `lib/main.dart` reduzido a 62 linhas com extração de `AppShell` (`lib/app/app_shell.dart`) e `PlacasScreen`.
  - Catálogo base externalizado em `assets/data/estacoes_base.json` (`CatalogoEstacoesData`) e formulário único `StationMeasurementForm` (`SIOP` fora do CV + sanfona `Corretor de Vazão (CV)` na ordem 1..5).
  - `OsMovelService` fatiado em `OsIfsTransport`, `OsClockRepository` e `OsFaultMediaRepository`; rascunhos tipados em `os_draft_models.dart` (`OsDraft`, `OsPontosDraft`, `OsDados0800Draft`, `OsDadosAcompDraft`); modais de `OsMovelCard` extraídos para `widgets/os_movel_horarios_sheet.dart`, `widgets/os_movel_fotos_widgets.dart` e `widgets/os_movel_dialogs.dart`.
- **Onda 4 — Design System de Campo & Tela Focada:**
  - Criado `lib/core/ui/field_components.dart` (`FieldPrimaryButton`, `FieldSecondaryButton`, `FieldStatusPill`, `FieldSectionCard`, `FieldTechnicalDetailsTile`).
  - Criada tela focada de estação `OsRotaEstacaoScreen` (`Abrir Tela Focada` em `OsRotaCard`) e recolhimento de metadados técnicos em `OsRotaCard`, `OsMovelCard`, `OsOfflineCard` e `MedidasRdsScreen`.
- **Onda 5 — Blindagem Estática & Testes:**
  - Eliminados 100% dos `catch (_)` silenciosos em `lib/`.
  - Ativadas regras estritas em `analysis_options.yaml` (`empty_catches`, `unawaited_futures`, `cancel_subscriptions`, `close_sinks`, `use_build_context_synchronously`) com 0 alertas.
  - Adicionados guards arquiteturais `CA01`/`CA02` em `test/arquitetura_offline_v3_test.dart` e testes responsivos (`360x640`, fonte `1.3x`) em `test/widget_test.dart`.
  - `Executar-Compilar-Flutter.bat` atualizado com detecção automática de JDK 17 (`17.0.21.103` / `17.0.21.102`). *(Compilação APK `O5.5` mantida pausada aguardando autorização do usuário.)*

## [2.11.0+20] - 2026-11-27

### Adicionado e Alterado
- **OS de Rota com Ponto Real e Medidas Integráveis (`OsRotaCard`):**
  - Detecção automática via `ehOsDeRota` (`RounddefId` preenchido ou 2+ tarefas/atribuições com `ActualObjectId`) exibindo o novo card dedicado [os_rota_card.dart](file:///C:/Projetos/Aplicativo_Operacao/Flutter/lib/features/os_movel/presentation/os_rota_card.dart) diretamente na aba de OS Móveis ([os_movel_screen.dart](file:///C:/Projetos/Aplicativo_Operacao/Flutter/lib/features/os_movel/presentation/os_movel_screen.dart)).
  - Preserva todas as estações atribuídas à OS mesmo quando `OrderNo` é `null`/`0` no IFS10, com ordenação livre por setas ▲/▼ persistida por `WoNo` no cofre local ([cofre_dispositivo_service.dart](file:///C:/Projetos/Aplicativo_Operacao/Flutter/lib/core/storage/cofre_dispositivo_service.dart)).
  - Ponto em tempo real por tarefa usando `WorkflowConfigId = 2` (`Em Rota`, `Cheguei`, `Iniciar Trabalho`, `Pausar / Retomar`), `Incompleta` com os 11 motivos oficiais de `IncompletionCauseSet`, checklist `JtTaskStep` (`StepsSet`/`JtTaskStepSet`) e alerta preventivo ao passar de `> 12h` em atendimento.
  - Trava estrita `permitirPreenchimentoEstacaoRota`: campos da estação só liberam após `WORKSTARTED`; ao finalizar todas as tarefas, transiciona automaticamente a OS pai para `WORKDONE`.
- **Ordem Física Real RDS + Isolamento do Corretor de Vazão (CV):**
  - `organizarParametrosEstacaoRds` em [estacoes_primordiais.dart](file:///C:/Projetos/Aplicativo_Operacao/Flutter/lib/features/medidas_rds/domain/estacoes_primordiais.dart) ordena o bloco principal na sequência física de inspeção em campo (`EN_EL -> P_ENT/T_ENT -> Medidor/%NO -> XV -> SIOP -> Tramos -> PSAI/T_SAI -> ... -> TELEM`), mantendo **SIOP (`S_A`, `S_B`, `SOP`) em cima** no bloco principal.
  - Parâmetros do **Corretor de Vazão (CV)** isolados em aba clicável separada tanto na OS de Rota quanto na tela avulsa [medidas_rds_screen.dart](file:///C:/Projetos/Aplicativo_Operacao/Flutter/lib/features/medidas_rds/presentation/medidas_rds_screen.dart), ordenados estritamente (`Volume Corrigido -> Volume Não Corrigido -> Pressão CV -> Temperatura CV -> Bateria`) e agrupando `ADM21` antes de `ADM22`.
  - Deduplicação por `(TestPntSeq, ParameterCode)` via `chaveParametro`, exibição de `Última leitura` (`LatestRecordValue`/`LastRegistrationDate`), priorização das projeções liberadas no perfil `MSG_TEC_AURENA` (`MaintEngApp`/`MeasurementsForObjectHandling`/`TechPortalMeasurementHandling`) e `Remark: 'Criado por <USUARIO>'` em [medidas_rds_service.dart](file:///C:/Projetos/Aplicativo_Operacao/Flutter/lib/features/medidas_rds/data/medidas_rds_service.dart).
- **Apontamento de Falhas e Fotos por Tarefa compatível com o Painel Desktop (`Extensao_IFS2`):**
  - Novo widget compartilhado [bloco_falha_tarefa_painel.dart](file:///C:/Projetos/Aplicativo_Operacao/Flutter/lib/features/os_movel/presentation/bloco_falha_tarefa_painel.dart) integrado a **todas as tarefas** da OS de Rota (`OsRotaCard`) e de OS avulsa/corretiva (`OsMovelCard`).
  - Grava 1 falha por linha em texto limpo (`formatarNotaInspecaoPainel`, sem prefixo `[FALHA SINALIZADA]`, limite 2000 chars) diretamente em `JtTask.InspectionNote` (`PATCH JtTaskSet -> WorkTaskSet -> ModifyInspectionNote` sem `TaskStepSeq: 0`) e anexa fotos diretamente na tarefa (`LuName: 'JtTask'`, `KeyRef: 'TASK_SEQ=<TaskSeq>^'`) via `enviarFotoParaTarefaRota`, chegando pronto na triagem desktop (`🔍 Triar Falhas`) quando a OS atingir `WORKDONE`.
  - Mantém intocado o fluxo de fotos na OS (`WorkOrder`) para 0800/Acompanhamento em [os_movel_card.dart](file:///C:/Projetos/Aplicativo_Operacao/Flutter/lib/features/os_movel/presentation/os_movel_card.dart).

## [2.10.1+19] - 2026-11-27
### Corrigido
- **Upload Binário Real de Fotos (`MediaObject` + `MediaThumb`) no IFS10 (`ifs_client.dart` / `os_movel_service.dart` / `formatar_falha_campo.dart`):**
  - Corrigida a regressão identificada na `OS #38307` (`ItemId=42876` no perfil `ADEMIR`), em que o registro `MediaItem` era criado e vinculado à `WorkOrder`, porém permanecia com `MediaObject` e `MediaThumb` nulos no banco (exibindo câmera riscada no IFS Enterprise Explorer).
  - Novos métodos `patchBinarioIfs` e `verificarBinarioIfs` em `IfsClient` enviam bytes crus (`Uint8List`) com `Content-Type: application/octet-stream`, `Content-Length` explícito, tokens XSRF/CSRF, `If-Match: <etag>` e **`X-IFS-Content-Disposition: filename=<base64url com padding '='>`** (idêntico ao `l.urlEncode` do cliente web Aurena), removendo também o `.replaceAll('=', '')` e o fallback JSON de `anexarFotoIfs` e `enviarFotoParaOsETarefa`.
  - Adicionada verificação obrigatória pós-upload no servidor (`_verificarMidiaGravadaNoIfs` checando `MediaThumb` ou `MediaObject/$value`) e padronização de nomes limpos para arquivos temporários do picker (`gerarNomeFotoOsIfs` -> `OS_<woNo>_<AAAAMMDD>_<HHmmss>.<ext>`).

### Removido / Higiene
- Removidas as 6 pastas legadas obsoletas exclusivas do aplicativo mobile antigo (`Aplicativo_Operacao\Java_Android`, `Aplicativo_Operacao\Prototipo_Web`, `Aplicativo_Operacao\Flutter_Legado_Rascunho`, `App_Placas_Mobile`, `App_IFS_Desktop_Distribuicao`, `App_IFS_Flutter_Novo`) e atualizados `Aplicativo_Operacao\Executar-Aplicativo-Operacao.bat` e `Aplicativo_Operacao\README.md`, mantendo intactos o projeto `Aplicativo_Operacao\Flutter` e todas as pastas de extensões.

## [2.10.0] - 2026-11-27
### Adicionado e Corrigido
- **Anexo de Fotos Exclusivo na Ordem de Serviço para Técnicos `MSG_TEC_AURENA` (`os_movel_service.dart` / `MainActivity.kt` / `cofre_dispositivo_service.dart`):**
  - `enviarFotoParaOsETarefa` agora cria e conecta mídia **exclusivamente na Ordem de Serviço (`WorkOrder` / `WO_NO=<woNo>^`)** via `TechPortalTaskExecution.svc/CreateAndConnectMedia`, `WorkTaskHandling.svc/AssistantCreateAndConnectMedia`, `ReportInWorkOrderHandling.svc/AssistantCreateAndConnectMedia` e fallback `MaintEngApp.svc/CreateAndConnectMedia`, **sem** vínculo secundário em `JtTask`.
  - Upload de binário `MediaObject` e metadados em `MediaItemSet(ItemId=...)` usa projeções liberadas no perfil técnico (`TechPortalTaskExecution.svc`, `WorkTaskHandling.svc`, `ReportInWorkOrderHandling.svc`, `WorkTaskExecutionHandling.svc`) com fallback JSON `base64url` e cópia local permanente em `filesDir/fotos_os/`.
- **Compartilhamento Direto para o Microsoft Teams (`MainActivity.kt` / `AndroidManifest.xml` / `os_movel_card.dart`):**
  - Nova ação nativa `compartilharParaTeams` (Intent `ACTION_SEND` / `ACTION_SEND_MULTIPLE` via `FileProvider` direcionado para `com.microsoft.teams`, com cópia automática do texto para a área de transferência).
  - Envia a descrição 100% idêntica à gravada na OS (`ErrDescrLo`) junto com todas as fotos anexadas imediatamente no diálogo pós-conclusão (`Enviar para o Teams`) e também pelo botão fixo `Enviar Teams` no topo do card dentro da aba `Serv. Concl.`.
- **Remoção do Campo de TAG e Novo Modo `Acomp. Emergencial` (`formatar_falha_campo.dart` / `abrir_os_form.dart` / `os_movel_screen.dart`):**
  - Removido o campo `ID do Objeto / TAG (opcional)` da tela `Abrir OS`.
  - Seletor superior ampliado com **`Acomp. Emergencial`** (`WorkTypeId = 'ACOMP'`, `PriorityId = '2'`, prefixo automático `"Acomp. Emergencial - "`, atalhos de situação e pré-marcação automática como `isAcomp = true` e `is0800 = false` via `detectarTipoAtendimentoInicial`), mantendo Editar Diretriz, Cancelar OS, Fotos e Envio para o Teams.

## [2.9.6] - 2026-11-26
### Corrigido
- **Conclusão de Atribuição e Tarefa (`4. Fim` / `Revisar Horários e Marcar Serviço Concluído`) para Técnicos `MSG_TEC_AURENA` (`os_movel_service.dart`):**
  - Corrigido o erro `Insufficient privileges.` ao finalizar OS no perfil técnico (caso real `OS #38298` / `TaskSeq=214406` do usuário `ADEMIR`).
  - `_invocarAcaoExecucaoComCorpo` e `_lerEstadoAtualExecucao` agora priorizam `TechPortalTaskExecution.svc` (`OngoingAssignmentsSet` / `AssignedAssignmentsSet` -> `MyAssignmentEntity_*` com `GET` sem `$select` para `@odata.etag`) e `WorkTaskHandling.svc` / `WorkTaskExecutionHandling.svc` / `MaintEngApp.svc`, removendo `WorkAssignmentsHandling.svc` (`403`) e exibindo erros acumulados via `formatarErroCascataIfs`.
  - Criado método unificado `_concluirExecucaoNoIfs` (usado tanto em `executarPontoCampo` quanto na Etapa 2/4 de `sincronizarHorariosEConcluirNoIFS`): verifica se já concluiu, tenta `CustomCompleteWork`, fluxo nativo `TechPortalTaskExecution` (`MyAssignmentEntity_CompleteAssignment` com `WorkflowConfigId` e `MyAssignmentEntity_Complete`), `CompleteAssignmentWithoutSignOffReq` (sem `TimeToComplete`), `CompleteWorkAssignmentWithoutSignOffReq` e `JtExecutionInstance_Complete`, re-checando o estado antes de lançar erro.
  - Etapa 1/4 (`patchPreConclusao`) não grava mais `ActualStart`/`ActualFinish` antes da conclusão da atribuição móvel (ficando para Etapa 3/4 logo após concluir a atribuição); Etapa 4/4 adiciona fallbacks `WorkTaskEntity_StartWork`, `WorkTaskEntity_EndWork` e `ReportInWorkOrderHandling` (`JtTaskWorkDone`, `JtTask_EndWork`, `ActiveSeparate_Release`/`ActiveSeparate_StartOrder`/`ActiveSeparate_Work`).

## [2.9.5] - 2026-11-26
### Corrigido
- **Gravação (`ErrDescrLo` / `ErrDescr`), Conclusão (`WORKDONE`) e Cancelamento Exclusivo de OS do App para Técnicos `MSG_TEC_AURENA` (`os_movel_service.dart` / `os_movel_card.dart`):**
  - Corrigido o erro `Insufficient privileges.` no Enviar/Concluir, Salvar Parcial, Editar Diretriz e Cancelar OS criadas no app (caso real `OS #38293` no perfil `ADEMIR`): operações de cabeçalho de OS (`_patchActiveSeparateNoIfs`, `_lerEstadoAtualOs`, `sincronizarHorariosEConcluirNoIFS` Etapa 4/4 e `cancelarOsCriadaNoAppNoIFS`) agora priorizam **`ReportInWorkOrderHandling.svc/ActiveSeparateSet(WoNo=...)`**, buscando `@odata.etag` via `GET` **sem `$select`** (evitando o falso `404` dessa projeção).
  - Adicionado `TechPortalTaskExecution.svc/CancelAssignment` no cancelamento da atribuição móvel e priorizado `WorkTaskHandling.svc/CancelWorkAssignmentWithoutSignOffReq` (`GRANTED` em `MSG_TEC_AURENA`) antes dos fallbacks desktop (`TransferredTasksWorkAssignmentsHandling`).
  - Mantida rigorosamente a trava de governança `criadaNoApp` (somente OS abertas no próprio dispositivo exibem/executam `Editar Diretriz` e `Cancelar OS`) e aplicada `limparPrefixoException` em todos os alertas de erro do card de OS.

## [2.9.4] - 2026-11-26
### Corrigido
- **Horários Obrigatórios (`AllocatedStart` / `AllocatedFinish` / `EarliestStart` / `Duration`) e Fallback `RequestWork` no `TechPortalTaskExecution` (`formatar_falha_campo.dart` / `os_movel_service.dart`):**
  - Corrigido o erro `ORA-20124: Error.NULLVALUE: Field [START_TIME] is mandatory for Resource Activity Alloc and requires a value.` ao abrir OS `0800`/Genérica via `TechPortalTaskExecution.svc/NewWorkSet`.
  - `_criarOsViaTechPortal` agora envia `AllocatedStart`, `EarliestStart` (horário civil local atual), `AllocatedFinish` (`+1h`) e `Duration: 1` no `CreateWork`, além de executar fallback automático para `NewWorkOption: 'RequestWork'` (sem alocação de recurso no assistente) caso necessário.
  - Garantido ajuste não-bloqueante da diretriz exata (`ErrDescr` / `ErrDescrLo`) no cabeçalho da OS criada via `PATCH MaintEngApp.svc/ActiveSeparateSet(WoNo=...)`.

## [2.9.3] - 2026-11-26
### Corrigido
- **Grupo de Recurso (`ResourceGroupSeq` / `ResourceParentId`) e Priorização `TechPortalTaskExecution` (`formatar_falha_campo.dart` / `os_movel_service.dart`):**
  - Corrigido o erro `ORA-20110: JtTaskResourceUtil.RESOURCEGRPNULL: Resouce Group must be selected with a Resource` reportado ao abrir OS `0800` no perfil técnico (`ADEMIR`).
  - `TecnicoMovel` agora resolve e carrega automaticamente `resourceGroupSeq` (via `GetUserDefaults()` / `MaintEngApp.svc/ResourceConnectionSet`) e `resourceParentId` (via `ResourceSet` / `TechPortalTaskExecution.svc/Reference_Resource`, ex.: `'TEC'` para técnicos).
  - `montarPayloadNovaOsTechPortal` envia `ResourceGroupSeq`, `UserResourceGroup` e `ResourceParentId` junto com `ResourceId` e bloqueia envio de `ResourceId` sem grupo válido; `_criarOsViaTechPortal` também faz retry automático com `assignToMe: false` caso ocorra erro de grupo de recurso.
  - Priorizado o fluxo oficial de técnico `TechPortalTaskExecution.svc/NewWorkSet` + `NewWorkVirtual_CreateNewWork` na 1ª tentativa de `criarNovaOsComTarefas` e `abrirOsDeFalha` (com fallback em `MaintEngApp.svc/ActiveSeparateSet` e `PrepareWorkOrderHandling.svc`), reaproveitando `execSeqInicial` na etapa `TransferToMobile` para evitar atribuição duplicada.

## [2.9.2] - 2026-11-26
### Corrigido
- **Tipos de Serviço (`WorkTypeId`) e Organizações (`OrgCode`) oficiais em `Abrir OS` (`formatar_falha_campo.dart` / `os_movel_service.dart` / `abrir_os_form.dart`):**
  - Corrigido o erro `ORA-20111: WorkType.FND_RECORD_NOT_EXIST` ao alternar para `OS Genérica`, substituindo o código inexistente `'CORR'` pelo código oficial `'CONP'` (`Corretiva Não Programada`).
  - Substituída a lista fixa antiga pela tabela completa dos **30 Tipos de Serviço válidos** do IFS10 da MSGÁS (`kTiposServicoIfsPadrao` — `0800`, `ACOMP`, `CONP`, `COPR`, `INSP`, `PREV`, etc.) e **20 Organizações de Manutenção** por site (`kOrgsManutIfsPadrao` — `OCGR`, `MCGR`, `TLG-OP`, `CRB`, etc.), com atualização silenciosa via `MaintEngApp.svc/WorkTypeSet` / `TechPortalTaskExecution.svc/Reference_WorkTypeEntity` e `MaintEngApp.svc/OrganizationSet` (todos `GRANTED` em `MSG_TEC_AURENA`).

## [2.9.1] - 2026-11-26
### Corrigido
- **Abertura de OS (`0800` / Genérica / Falha) e Tarefas para Técnicos `MSG_TEC_AURENA` (`formatar_falha_campo.dart` / `os_movel_service.dart`):**
  - Corrigido o payload de `POST MaintEngApp.svc/ActiveSeparateSet` (`montarPayloadNovaOsMaintEngApp`), removendo `Company` e `ConnectionType` (ausentes no `$openapi` de insert) e enviando `FaultRepFlag: 1` (numérico), evitando falha silenciosa que caía no fallback `PrepareWorkOrderHandling.svc` (`MSG_FULL`) e gerava `Insufficient privileges.` para técnicos como `FERNANDO` e `SERGIO`.
  - Adicionado fluxo nativo de técnico via `TechPortalTaskExecution.svc/NewWorkSet` + `NewWorkVirtual_CreateNewWork` (`_criarOsViaTechPortal`) como 2ª tentativa antes do fallback legado supervisor (`PrepareWorkOrderHandling.svc`).
  - Adequada criação de tarefas (`_criarTarefaComSchemaAdequado`) aos schemas oficiais de `WorkTaskHandling.svc/JtTaskSet` (`ActualConnectionType`, `ReportedConnectionType`, `AllowMultipleVisitsDb`, `Handover`) e `MaintEngApp.svc/JtTaskSet` (`GenerateNoteMobile`, `ObjectId`/`ObjectSite`).
  - Atualizada conclusão da OS (`WORKDONE`) na Etapa 4/4 de `sincronizarHorariosEConcluirNoIFS` para priorizar `MaintEngApp.svc/ActiveSeparateSet` (`ActiveSeparate_Work` / `ActiveSeparate_StartOrder`) antes do fallback `PrepareWorkOrderHandling.svc`.
  - Melhorado `_reqCascata` e `AbrirOsForm` com `limparPrefixoException` e `formatarErroCascataIfs`, preservando erros reais de todos os endpoints tentados sem duplicar `Exception:`.

## [2.9.0] - 2026-11-25
### Adicionado
- **Catálogo Universal de Estações e Pontos no Módulo Medidas RDS (`estacoes_primordiais.dart` / `medidas_rds_screen.dart`):**
  - **72 Estações/Pontos Offline Embutidos (`kTodasEstacoesRdsBase`):** Mantidas as 6 estações primordiais no topo (`kEstacoesPrimordiais`), acrescidas de **21 estações RDS Central/Periférica** (`kOutrasEstacoesRds` — `CGR1-UO2`, `CGR2-ADM`, `CGR2-ADM02`, `CGR2-BR`, `CGR2-MI`, `CGR2-SM`, `CGR3-ECPS`, `CGR3-JBS`, `CGR3-YN`, `CGRE-EAL-001`, `CGRE-EPT-001`, `CGRE-ESH-001`, `CGRE-ESH-002`, `CGRE-KPW-001`, `CGR2-CC`, `CGR3-TX`, `CGRE-ESC-001`, `CGR3-PS`, `CGR1-WA`, `CGR2-HR`, `CGRE-OMR-001`) e **45 pontos de teste SPC/Catódica** (`kPontosSpcBase` — `CGR1-PT-01` a `CGR2-PT-45`).
  - **Barra de Pesquisa Total + Chips de Categoria (`filtrarEstacoesRds`):** Pesquisa em tempo real insensível a acentos e maiúsculas por TAG, nome, descrição ou site (`CGR`, `TLG`, `CRB`, etc.), ordenada por relevância, com chips `Todas`, `Primordiais`, `RDS`, `SPC` e `IFS10`.
  - **Sincronização Total e Busca ao Vivo no IFS10 (`sincronizarTodasEstacoesIfs` / `buscarEstacoesNoIfs` / `carregarEstacaoComParametrosVivos`):** Paginação completa de `EquipmentObjectParamSet` + `EquipmentFunctionalSet` / `EquipmentObjectListSet` + `MeasurementParameterSet` no IFS10, carregamento automático dos parâmetros reais da estação selecionada (`TestPntSeq`, `TestPointId`, unidade), além de botão para **Usar TAG Manual** e **Adicionar parâmetro extra** mesmo offline.
  - **Cache Permanente no Cofre (`CofreDispositivoService.rdsCatalogoIfs` + `parametrosSnapshot`):** Catálogo sincronizado do IFS10 e snapshots de parâmetros das estações dinâmicas salvos no cofre GZIP (`mesclarCofres`), sobrevivendo a reinícios, trocas de usuário e reinstalações.
  - **Novos Testes Unitários e Versão `2.9.0+11` (`test/medidas_rds_test.dart`, `test/cofre_dispositivo_test.dart`):** Cobertura ampliada para as 72 estações base, pesquisa sem acento, merge com outro site (`TLG`), inferência de campos, envio dinâmico via `parametrosSnapshot` e persistência do `rdsCatalogoIfs`.

## [2.8.0] - 2026-11-25
### Adicionado
- **Cofre Permanente Vinculado ao Dispositivo (`CofreDispositivoService` + `MainActivity.kt`):** Todo o histórico (`OS_Móvel`, `Medidas RDS` e `Placas`), rascunhos de OS, marcação de OS criadas no app, ordenação, lançamentos RDS pré-salvos, rascunho contínuo de coleta RDS, fila offline/lixeira de Placas e preferências globais passaram a ser persistidos de forma compacta (GZIP, limite de 3.000 eventos, sem Base64 pesado) em `filesDir/cofre_dispositivo.json.gz` e em `/storage/emulated/0/Documents/MSGAS_Servico_Campo/cofre_dispositivo.json.gz` (com backup `.bak.json.gz` e exportar/importar JSON manual via SAF), sobrevivendo a troca de conta, atualização do app e desinstalação/reinstalação, sempre registrando a autoria (`usuario` da sessão + `dispositivo`) em cada evento.
- **Aba `Histórico` Minimizado/Expansível nos 3 Módulos (`HistoricoDispositivoView`):** Adicionada 3ª aba `Histórico` em `OS Dispositivo Móvel` (acessível inclusive offline) e `Medidas RDS`, além da aba `Histórico` modernizada em `Placas`, com cartões compactos que expandem ao toque exibindo auditoria e detalhes completos, busca e filtros por período/status.
- **Tela Global de Configurações (`ConfiguracoesScreen` / ⚙️ no `AppBar` e aba `Ajustes` em `Placas`):**
  - **Exportação Real em Excel (`.xlsx`):** Gera planilha OpenXML nativa com 4 abas (`Resumo_Geral`, `OS_Movel`, `Medidas_RDS`, `Placas`) contendo dispositivo, técnico/usuário da sessão, horários, medições, coordenadas e relatos, com compartilhamento imediato via `FileProvider`.
  - **Temas Escuro / Claro / Sistema e Escala Global de Fonte (`AppTheme` / `FieldOpsColors`):** Suporte completo a modo Escuro, Claro e Sistema + controle contínuo de fonte (`85%` a `140%`) aplicado globalmente no `MaterialApp` e em todos os módulos.
  - **6 Ícones Personalizáveis de Aplicativo (`<activity-alias>`):** Seleção dinâmica do ícone no launcher Android entre `msgas_chama`, `msgas_branco`, `ifs_roxo`, `ifs_msgas`, `campo_radar` e `rds_manometro`.
- **Testes Unitários do Cofre (`test/cofre_dispositivo_test.dart`) e Bump de Versão (`2.8.0+10`):** Cobertura para sanitização sem Base64, merge pós-reinstalação, teto de 3.000 eventos, autoria multiusuário, migração automática do legado de `SharedPreferences`, preferências e payload `.xlsx`.

### Alterado
- **Migração de Chaves por Usuário para Vínculo ao Dispositivo (`os_movel_screen.dart` / `abrir_os_form.dart` / `os_movel_card.dart`):** Rascunhos, lista de OS criadas no app e ordenação deixaram de depender do `${resourceId}` do técnico logado e passaram a residir no `CofreDispositivoService`.
- **Auditoria de Sessão (`ifs_client.dart` / `os_movel_service.dart` / `ifs_login_webview.dart`):** Captura unificada do `usuarioSessao` no login WebView ou identificação da OS Móvel para marcação automática nos eventos do dispositivo.

### Corrigido
- **Compilação Gradle no Windows + JDK 17 (`Executar-Compilar-Flutter.bat` / `android/gradle.properties`):** Redirecionados `TEMP` e `TMP` para a pasta local `build\tmp_gradle` e adicionado `-Djava.net.preferIPv4Stack=true` (contornando a falha `UnixDomainSockets.connect0` / `Unable to establish loopback connection` no daemon Gradle), além de limpeza de atributos `Somente leitura` e cache incremental `mergeReleaseResources` em `build\`.
- **Preferências na Migração Legada (`cofre_dispositivo_service.dart`):** Atribuído timestamp base às preferências migradas do legado de `SharedPreferences` e ignorados snapshots vazios antes do merge em `_executarInicializacao`, evitando sobrescrita de configurações anteriores.

## [2.7.0] - 2026-11-25
### Adicionado
- **Batida de Ponto em Tempo Real no IFS + Aviso Automático de Edição Manual (`OsMovelCard` / `montarTextoFalhaCampo`):** Tocar no botão sequencial (`Saída`, `Chegada`, `Diagnóstico`, `Fim`) registra o ponto imediatamente no apontamento do IFS10 (`executarPontoCampo`), mas todos os horários continuam livremente editáveis no aparelho. Caso o técnico edite qualquer ponto manualmente, todos os 4 horários continuam presentes na `Descrição da Falha` (`ErrDescrLo`) e é incluído automaticamente o bloco `OBSERVAÇÃO DE HORÁRIOS` orientando considerar os horários da descrição (inclusive chegada) e não os da aba `Lançamento`.
- **Padronização Visual "Field Ops Pro" em Todos os Módulos (`main.dart`, `medidas_rds_screen.dart`, `abrir_os_form.dart`):** Unificado o tema escuro `#07111C` / `#101F34`, headers Hero em gradiente, KPIs interativos, barra de progresso na coleta RDS, botões de ação refinados e feedback háptico no Portão Inicial, `Placas` (5 abas), `Medidas RDS` (`Coletar` e `Lançamentos`) e `Abrir OS`.

### Corrigido
- **API Medidas RDS Testada e Validada no IFS10 (`estacoes_primordiais.dart` / `medidas_rds_service.dart`):**
  - Removido `.toUtc()` de `formatarDataODataSemMs` (que deslocava `+4h` no Oracle `MSPRD10`).
  - Atualizada action `NewMeasurement` com os nomes reais do `$openapi` (`TestPointSeq`, `TestSeqId`, `NewReadValue`, `NewReadDate`, `MeterId: null`), corrigida ordenação do histórico `TechPortalMeasurementHandling` para `RegistrationDate desc`, adicionado `POST EquipmentObjMeasDlgSet` em `MeasurementsForObjectHandling.svc` / `MeasurementsHandling.svc` e removido acesso inválido em `MeasurementsForObjectHandling.svc/EquipmentObjectMeasSet`.
  - Validado em campo controlado via API na estação `CGR2-ERS1` (`TELEM`, `ValuesSeq = 383414`) com imediato cancelamento (`IncorrectReading` via `MarkReadingInCorrect`).
- **Módulo `Placas` (`ifs_client.dart` / `main.dart`):** Corrigido `RegDate` para horário civil local em `abrirOsPlaca` e `_dispararAberturaOsProblema`, e adicionado fallback `MaintEngApp.svc/CreateAndConnectMedia` / `TechPortalTaskExecution.svc` em `anexarFotoIfs` para compatibilidade com perfis `MSG_TEC_AURENA`.
- **Cancelamento de OS Móvel (`os_movel_service.dart`):** Adicionadas chamadas oficiais `TransferredTasksWorkAssignmentsHandling.svc/CancelAssignment` e `CancelPoolTask` com motivo `'MOB'` e campo `CancelletionCmnt` antes do cancelamento da tarefa/OS.

## [2.6.1] - 2026-11-25
### Corrigido
- **Cancelamento de OS Criadas no App (`ORA-20110: JtTask.CANCELTASKMOBILE`):** `cancelarOsCriadaNoAppNoIFS` agora envia o motivo obrigatório `'MOB'` em `CancelWorkAssignmentWithoutSignOffReq` (com fallback em `CancelAssignmentVirtual_CancelAssignment`), cancela a Tarefa (`CancelTask`) e a OS (`BulkCancelWo`) na sequência correta exigida pelo IFS10 para tarefas transferidas ao dispositivo móvel.
- **Bloqueio de Diretriz `"testando"` / `"testar"`:** Expandido `contemPalavraTeste` para impedir também variações como `"Testando"` na abertura e edição de diretriz.

## [2.6.0] - 2026-11-24
### Adicionado
- **Preservação e Consulta de Campos em `Serv. Concl.` (`extrairRascunhoDeFalhaOriginal`):** Ao marcar uma OS como Serviço Concluído (`WORKDONE`), o rascunho local não é mais apagado. Além disso, caso o rascunho não exista localmente, o app reconstrói automaticamente todos os campos (horários, 0800, acompanhamento e relato) a partir do `ErrDescrLo` salvo no IFS10 e exibe em modo consulta na aba `Serv. Concl.`.

### Alterado
- **Nome Oficial do App:** Alterado de `MSGÁS Placas` para **`MSGÁS SERVIÇO DE CAMPO`** (`AndroidManifest.xml`, `MaterialApp` e tela inicial).
- **Fluxo Focado na `Descrição da Falha` (`ErrDescrLo`) sem `Lançamento` (`AddJournalEntry`):** Removidas as chamadas manuais de `AddJournalEntry` na conclusão; o app segue com as transições padrão (`Travel` -> `Arrived` -> `StartWork` -> `CompleteWork` + `WORKDONE`), mantendo horários exatos nas datas da Tarefa e na `Descrição da Falha`.

### Corrigido
- **Filtro de OS Históricas (`HistoricalSeparateSet` / `filtrarAtribuicoesPorAba`):** OS já encerradas como `FINISHED` no IFS Desktop (como a `38221`) deixam de aparecer presas na aba `No Celular` e passam corretamente para `Serv. Concl.`.

## [2.5.0] - 2026-11-24
### Adicionado
- **Registro Limpo dos 4 Pontos no Lançamento (`AddJournalEntry` em Envio Único):** Na conclusão em campo, os horários preenchidos pelo técnico (`1. Saída da MSGÁS`, `2. Chegada no Local`, `3. Início do Diagnóstico`, `4. Finalização / Saída do Local`) são gravados de uma só vez no `WorkOrderJournal` via `MaintEngApp.svc/AddJournalEntry` com `DateTimeStamp` exato (incluindo virada de meia-noite).
- **Edição de Diretriz e Cancelamento Controlado (`Editar Diretriz` / `Cancelar OS`):** O app agora persiste os `WoNo` criados no próprio dispositivo (`os_movel_criadas_app_<TECNICO>`). Somente essas OS exibem o selo `APP` e os botões **Editar Diretriz** (`PATCH ErrDescr`, máx. 60 caracteres) e **Cancelar OS** (cancelamento em cascata da execução, tarefas e OS no IFS10), protegendo OS enviadas pelo escritório.
- **Bloqueio de Diretriz com Palavra `"teste"` (`validarDiretrizOs`):** Impede abrir ou renomear OS contendo `"teste"` / `"testes"` na diretriz em produção.

### Alterado
- **Conclusão em Campo Limitada a `Serviço Concluído` (`WORKDONE`):** Removidas integralmente as chamadas `ActiveSeparate_Finish` e `JtTask_Finish`. Ao finalizar, a OS avança apenas até `WORKDONE` (`Serviço Concluído`), sai imediatamente da fila ativa do técnico (`No Celular` / `Ativas`) e fica disponível na aba `Serv. Concl.` para validação/encerramento no IFS Desktop.
- **Substituição de `B.O.` por `Diagnóstico`:** Nomenclatura atualizada nos cards de pontos, painel de horários, modal de revisão, `Lançamento` e `Descrição da Falha` (`ErrDescrLo`).
- **Topo do App Limpo (`lib/main.dart`):** Removida a barra fixa inferior de pílulas do `AppBar`; a troca entre `Placas`, `OS Dispositivo Móvel` e `Medidas RDS` ocorre exclusivamente pelo menu ao tocar no título do topo (com badges de pendências).
- **Remoção de `Local / Regional`:** Removida a seleção `CGR / TLG / CRB` e a linha `Local:` da seção 0800, da validação e da `Descrição da Falha` (`ErrDescrLo`).
- **Redução de Poluição no `Lançamento`:** `sincronizarHorariosEConcluirNoIFS` agora verifica o estado real da execução/tarefa/OS antes de transicionar, evitando reaberturas redundantes (`Serviço Concluído -> Iniciado -> Serviço Concluído`).

## [2.4.0] - 2026-11-24
### Adicionado
- **Pontos de Campo 100% Locais, Editáveis e Reversíveis (`OsMovelCard` / `proximoPontoSequencial`):** Tocar nos 4 botões de horário (`1. Saída`, `2. Chegada`, `3. Início B.O.`, `4. Fim`) agora salva os horários exclusivamente no rascunho persistente do aparelho (`SharedPreferences`), sem disparar transições prematuras na aba `Lançamento` (`WorkOrderJournal`) do IFS10. O técnico pode bater os pontos na hora real, preencher depois, limpar (`Limpar`) ou ajustar livremente caso toque errado.
- **Painel Rápido "Horários da OS" (`_abrirPainelTodosHorarios`):** Permite preencher, revisar ou ajustar de uma só vez a `Data base`, `Hora da Chamada (0800)` e os 4 pontos de campo, com botões rápidos `-5m`, `+5m`, `Agora`, `Não tem`, `Limpar` e detecção automática de virada de meia-noite (`+1 dia`).
- **Gravação dos Horários Exatos Confirmados no IFS10 (`sincronizarHorariosEConcluirNoIFS` / `montarPatchDatasTarefa`):** Ao revisar e confirmar a conclusão da OS, grava os horários exatos em `JtTaskSet` (`FixedStart`, `ActualStart`, `ActualFinish`, `PlannedStart`, `PlannedFinish`, `WorkTypeId: ACOMP`, `WorkStageId`, `PriorityId: 2`) e executa `JtExecutionInstance_CustomTravel(AssignmentStart)`, `JtExecutionInstance_CustomStartWork(WorkStart, AssignmentStart)` e `JtExecutionInstance_CustomCompleteWork(WorkFinish)` no `MaintEngApp.svc`, seguidos pelo `ErrDescrLo` formatado e `WORKDONE`.
- **Redesign Visual "Field Ops Pro" (`main.dart`, `os_movel_screen.dart`, `os_movel_card.dart`, `abrir_os_form.dart`):**
  - Barra superior com pílulas rápidas em 1 toque (`📍 Placas` | `📱 OS Móvel` | `📊 Medidas RDS`) com indicadores de itens pendentes e abertura automática no último módulo utilizado;
  - Painel Hero do técnico e cards interativos de KPIs (`No Celular`, `Ativas`, `Concluídas`);
  - Seletores visuais em chips para `Tipo de Atendimento`, `Local` (`CGR`/`TLG`/`CRB`), `Estágio` (`Sem Dano` / `Com Dano`) e seletor com ícones para as **9 ocorrências oficiais do `0800`**;
  - Modal Final de Confirmação com resumo dos horários + botão `Ajustar horários` embutido + prévia do `ErrDescrLo` + indicador de progresso em tempo real (`1/4` a `4/4`).

### Corrigido
- **Fidelidade de Fuso Horário Local no IFS10 (`MSPRD10`):** Padronizado envio de `Edm.DateTimeOffset` com horário civil local (`YYYY-MM-DDTHH:mm:00Z`) em `criarNovaOsComTarefas`, `converterDataHoraLocalParaIsoIfs` e `resolverSequenciaCronologicaIso`, evitando deslocamento indevido de `+4h` no IFS Applications Desktop.

## [2.3.0] - 2026-11-24
### Adicionado
- **Validação Estrita antes de Finalizar OS (`validarFinalizacaoOsCampo`):** Impede concluir a OS (`WORKDONE`) se houver pontos/horários de campo, técnico, campos `0800`/`Acompanhamento` ou relato em branco sem `"Não tem"` marcado. Campos faltantes ficam destacados em vermelho e são listados em modal antes de prosseguir.
- **Seletores Nativos de Hora/Data + Botão `Agora`:** `Hora da Chamada` e os 4 pontos de campo usam `showTimePicker` (24h), botão rápido `Agora` e toggle `Não tem`, eliminando digitação inválida de horários.
- **Ocorrências Oficiais `0800` do Painel + Regra para `Outros`:** Dropdown com as 9 ocorrências oficiais (`Cheiro de Gás`, `Falta de Gás`, `Vazamento de Gás`, `Incêndio`, `Pressão alterada`, `Solic. Acompanhamento`, `Trote`, `Teste de comunicação`, `Outros`). Ao escolher `Outros`, o relato torna-se obrigatório e `"Não tem"` é bloqueado.
- **Modal de Revisão Final antes do `WORKDONE`:** Exibe prévia exata do texto que será gravado em `ErrDescrLo` antes de concluir no IFS.
- **Liberdade Operacional e UX Renovada em `OS Dispositivo Móvel`:** Persistência automática de rascunhos em `SharedPreferences`, barra de busca rápida, badges de status traduzidos para português, ações rápidas (`🗺️ Rota Maps`, `💾 Salvar Parcial`, `📋 Copiar`, `📷 Foto`), prévia em miniatura de fotos e botão `➕ Adicionar Tarefa Extra` (`JtTaskSet`).
- **Abertura Automática no Último Módulo Usado:** Persistência de `ultimo_modulo_ativo` em `SharedPreferences` ao trocar de módulo na `AppBar`.

### Corrigido
- **Quebra de Linha e Formatação de `ErrDescrLo` (`montarTextoFalhaCampo`):** Alterado para **1 informação por linha** com separador `\r\n` (CRLF), garantindo leitura limpa no IFS Applications Desktop (EE) e Aurena Web.
- **Rótulo Limpo na `AppBar`:** Renomeado `'Placas (Módulo Separado)'` para `'Placas'` e `'Medidas RDS (Estações)'` para `'Medidas RDS'`.
- **Ambiente de Build e Teste Legado:** Fixado `JAVA_HOME=C:\Program Files\Microsoft\jdk-17.0.21.102-hotspot` em `Executar-Compilar-Flutter.bat` e corrigido `test/widget_test.dart` para `'MSGÁS Placas'`.

## [2.2.0] - 2026-11-24
### Adicionado
- **Abertura de OS (`0800` e Genérica) na Barra Inferior do Módulo `OS Dispositivo Móvel`:** Adicionada barra inferior com abas `Minhas OS` e `Abrir OS` (`lib/features/os_movel/presentation/abrir_os_form.dart`), atalhos rápidos 0800, escolha de tipo de serviço (`WorkTypeId`), adição dinâmica de múltiplas Tarefas de Trabalho e envio automático para o celular do técnico logado (`criarNovaOsComTarefas`).
- **Novo Módulo Offline-First `Medidas RDS` (6 Estações Primordiais):** Adicionado módulo acessível no menu superior (`lib/features/medidas_rds/`) com aba `Coletar` (data/hora editáveis no topo, seletor das 6 estações `CGR1-ERP`, `CGR2-ERS4`, `CGR2-ERS1`, `CGR2-ERS2`, `CGR1-UO`, `CGR2-ERS3`, campos com botões rápidos de válvula/estado e checkbox `"Não tem"`, botão `Pré-salvar Offline`) e aba `Lançamentos` (`Editar`, `Excluir`, `Lançar no IFS` individual ou em lote, com retomada parcial sem duplicidade).

### Corrigido
- **Login e Operação de Técnicos de Campo (`SERGIO` / Perfil `MSG_TEC_AURENA`):** Atualizado `IfsClient.verificarSessaoDetalhada()` e semeadura XSRF para testar `MaintEngApp.svc/GetUserDefaults()` e `TechPortalTaskExecution.svc/GetUserDefaults()` antes de `ClientContext.svc`, além de conclusão automática no `IfsLoginWebView` mesmo quando o Aurena Web exibir `"No access"`. Atualizado `OsMovelService` com cascata de projeções liberadas para `MSG_TEC_AURENA`.

## [2.1.0] - 2026-11-18
### Adicionado
- **Câmera Ao Vivo Direto no Aplicativo (`_CameraAoVivoInAppScreen` / `abrirCameraAoVivoNoApp`):** Ao tocar em **📸 Tirar Foto**, abre o visor de câmera em tempo real dentro do próprio app (com inversão de lente frontal/traseira, botão obturador, prévia de confirmação e integração nativa Android `MediaStore.ACTION_IMAGE_CAPTURE` em `MainActivity.kt`), sem abrir a galeria.
- **Popup Passo a Passo em Tempo Real com Rollback (`_abrirModalExecucaoComRollback` / `abrirModalExecucaoComRollback`):** Exibe todas as etapas da operação (`⏸️` → `⏳` → `✅` / `❌`) com botão **🛑 Cancelar e Apagar o que foi feito até aqui** que interrompe os passos seguintes e desfaz/exclui no IFS tudo o que já havia sido gravado naquele serviço (`Objeto`, `Location`, `Endereço 3`, `MapPosition` ou `OS`).
- **Modal Visual de Ação Duplicada (`_abrirModalConfirmacaoDuplicidade` / `abrirModalConfirmacaoDuplicidade`):** Alerta visual quando o usuário tenta cadastrar uma placa em local/TAG já feito, abrir nova OS em placa que já possui OS aberta, reposicionar para a mesma coordenada ou salvar ponto offline duplicado.

### Corrigido
- **Abertura e Navegação da Aba `Problema (OS)`:** Substituído `IndexedStack` e `InAppWebView` embutido nos botões de foto por botões nativos Flutter e renderização direta da aba ativa, destravando completamente a aba `Problema`, adicionando busca direta por TAG/Coordenada na aba, mapa interativo de 200 m e opção dedicada **⚠️ Reportar Problema / Abrir OS** ao tocar numa placa no mapa.

## [2.0.0] - 2026-11-18
### Adicionado
- Gate de Login SSO Real + Modo Offline, Fila Offline com Pré-Processamento (`PONTO_PLACA` e `PROBLEMA_OS`), Mapa Interativo Google Maps (200 m), Busca Unificada (Coord/TAG), Aba Dedicada `Reposic.` com Tripla Confirmação (`1/3` -> `2/3` -> `3/3`), Aba `Problema` com diretriz `Placa torta` e Lixeira Separada com Restauração e Prazo Configurável.
