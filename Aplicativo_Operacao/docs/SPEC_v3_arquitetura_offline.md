# SPEC — MSGÁS Serviço de Campo `v3.0.0+21` (Blindagem Arquitetural, Modo Offline Total & OS Offline)

- **Projeto:** MSGÁS Serviço de Campo (`C:\Projetos\Aplicativo_Operacao\Flutter`)
- **Versão alvo:** `3.0.0+21`
- **Status:** Aguardando aprovação do plano para implementação (`Fase 3/4`)
- **Base anterior:** `v2.11.0+20` (`53/53` testes passando, `dist\MSGAS_Placas_Flutter.apk`)

---

## 1. Problema

Apesar dos avanços funcionais até a `v2.11.0+20`, o aplicativo acumulado ao longo de iterações rápidas apresenta fragilidades estruturais severas medidas diretamente no código atual (`26.620` linhas em `21` arquivos Dart em `lib/` + `930` linhas em `MainActivity.kt`):

1. **Monólitos e acoplamento cruzado:**
   - [main.dart](file:///C:/Projetos/Aplicativo_Operacao/Flutter/lib/main.dart) (`3.611` linhas) mistura inicialização, tema, sessão, monitoramento offline, navegação, toda a interface e regra de negócio de *Placas*, GPS e câmera.
   - [os_movel_card.dart](file:///C:/Projetos/Aplicativo_Operacao/Flutter/lib/features/os_movel/presentation/os_movel_card.dart) (`3.362` linhas), [os_movel_service.dart](file:///C:/Projetos/Aplicativo_Operacao/Flutter/lib/features/os_movel/data/os_movel_service.dart) (`2.784` linhas), [medidas_rds_screen.dart](file:///C:/Projetos/Aplicativo_Operacao/Flutter/lib/features/medidas_rds/presentation/medidas_rds_screen.dart) (`2.386` linhas) e [os_rota_card.dart](file:///C:/Projetos/Aplicativo_Operacao/Flutter/lib/features/os_movel/presentation/os_rota_card.dart) (`1.564` linhas) concentram UI, regras de domínio e chamadas HTTP no mesmo arquivo, inclusive duplicando formulários de medidas RDS entre tela avulsa e OS de Rota.
   - [ifs_client.dart](file:///C:/Projetos/Aplicativo_Operacao/Flutter/lib/core/network/ifs_client.dart) (`1.328` linhas) viola a camada `core/` ao importar `features/placas/domain/regioes.dart` e acoplar lógica de Placas dentro do cliente HTTP.
   - `232` chamadas `setState()` e `231` ocorrências de `Map<String, dynamic>` circulam rascunhos sem segurança de tipo em tempo de compilação.
2. **Silenciamento de falhas e ausência de proteção contra crash:**
   - Existem **`84` blocos `catch (_) {}` vazios** dentre `168` `catch` em `lib/`.
   - Não há `runZonedGuarded`, `FlutterError.onError`, `PlatformDispatcher.instance.onError` nem `ErrorWidget.builder`: erros não tratados encerram o app ou congelam telas sem registro diagnóstico.
3. **Sessão IFS10 volátil e trocas destrutivas de tela:**
   - `CookieJar()` vive apenas em RAM em `IfsClient`: quando o Android mata o processo em segundo plano (ao abrir câmera, GPS/Maps ou Teams), os cookies somem e o técnico perde a sessão.
   - `_buildBodyModuloAtivo()` em `main.dart` usa `if/else` sem `IndexedStack`, descartando árvores de widgets e recarregando listas do zero a cada troca entre módulos.
4. **Bloqueio total da aba OS quando o servidor cai ou o login falha (sem "OS Offline"):**
   - Hoje, se o servidor `erp.exemplo.com.br:48080` estiver fora do ar, sem VPN/4G ou se o login expirar/falhar, a tela [os_movel_screen.dart](file:///C:/Projetos/Aplicativo_Operacao/Flutter/lib/features/os_movel/presentation/os_movel_screen.dart) cai no card de erro (`_erro != null`), **impedindo consultar as últimas OS do técnico, continuar editando OS já baixadas, abrir uma nova OS offline ou anexar fotos/horários/falhas para envio posterior**.
   - Apenas *Placas* e *Medidas RDS* têm filas offline separadas; falta um motor transacional único para OS Móvel/Rota e para criação completa de **OS Offline** (`0800`, `Acompanhamento`, `Corretiva`, fotos, descrição, tarefas, falhas p/ painel, horários e conclusão) com sincronização em 1 clique ao voltar o sistema.
5. **Persistência lenta na UI thread e hardening Android pendente:**
   - [cofre_dispositivo_service.dart](file:///C:/Projetos/Aplicativo_Operacao/Flutter/lib/core/storage/cofre_dispositivo_service.dart) (`1.483` linhas) reserializa e comprime em GZIP o JSON inteiro do aplicativo (até `3.000` eventos + rascunhos + catálogo RDS) na thread principal do Android ([MainActivity.kt](file:///C:/Projetos/Aplicativo_Operacao/Flutter/android/app/src/main/kotlin/br/com/msgas/app_ifs_flutter/MainActivity.kt)) e espelha 7 chaves no `SharedPreferences`.
   - Câmera de Placas em `MainActivity.kt` desabilita `StrictMode` global usando `Uri.fromFile`, enquanto os demais módulos já usam `image_picker`/`FileProvider`.
   - `IfsClient` aceita qualquer certificado (`badCertificateCallback => true`), `AndroidManifest.xml` usa `usesCleartextTraffic="true"` + `MANAGE_EXTERNAL_STORAGE` e `build.gradle` assina APK `release` com `signingConfigs.debug` (impedindo atualização limpa se trocar a máquina de build).
6. **Divergências pontuais nas Medidas RDS frente ao aplicativo oficial (`MaintEngApp` / `ADEMIR`):**
   - `medidas_rds_service.dart` tenta primeiro `TechPortalMeasurementHandling.svc/NewMeasurement` em vez de `MaintEngApp.svc/NewMeasurement`, grava `Remark` duplicado em `MeasurementNote` (nos registros reais de campo, `MeasurementNote` fica `null` quando não há observação explícita), envia `MeterId: null` fixo mesmo em medidores acumulados e dispara até 36 tentativas em cascata quando ocorre rejeição de negócio.
7. **Testes acoplados a leitura de texto:**
   - `IfsClient` e `CofreDispositivoService` são singletons concretos sem interface (`abstract class`), fazendo testes checarem trechos de string nos arquivos `.dart` em vez de testar comportamento real com gateway HTTP simulado.

---

## 2. Objetivo

**Reestruturar o app MSGÁS Serviço de Campo com arquitetura rígida em camadas (`app/` -> `features/` -> `core/`), sessão cifrada persistente, persistência atômica não-bloqueante, UX limpa/funcional e motor offline-first completo capaz de manter o catálogo das últimas OS do técnico acessível na queda do servidor/login, permitir abertura e execução completa de "OS Offline" (com fotos, descrição, falhas e horários) e sincronizar tudo com o IFS10 em 1 toque (`Sincronizar OS`) de forma idempotente e sem novos pacotes externos (`--no-pub`).**

---

## 3. Entradas e Saídas

### Entradas
- **Sessão e Usuário IFS10:** credenciais OIDC ou WebView (`CookieJar` cifrado em `AndroidKeyStore`), perfil técnico (`TecnicoMovel`: `resourceId`, `resourceSeq`, `resourceGroupSeq`, `site`, `orgCode`, `company`).
- **Dados IFS10 (online):** OS móveis e rotas atribuídas (`MaintEngApp.svc/MobileWorkOrderSet`, `WorkTaskHandling.svc/JtExecutionInstanceSet`, `WorkOrderHandling.svc/WorkOrderSet`, `JtTaskSet`), parâmetros RDS (`MaintEngApp.svc/EquipmentObjectParamSet` com `TestPntSeq`, `MeterId`, `MeterIdRequired`, `LatestRecordValue`, `MeasurementParamType`), placas (`MapPositionsHandling.svc/MapPositionSet`).
- **Ações de Campo (online ou 100% offline):**
  - Abertura de OS Comum (`0800`, `ACOMP`, `CONP` / geral) online ou como **OS Offline (`OFF-...`)**.
  - Batida de pontos (OS comum 4 horários; OS de Rota `WorkflowConfigId = 2` + Incompleta + Checklists `JtTaskStep`), preenchimento de medidas RDS/CV, relato de campo, falhas p/ painel (`InspectionNote`), fotos locais (OS e `JtTask`), placa GPS.

### Saídas
- **Persistência Local Estruturada e Atômica (app private files + backup SAF sob demanda):**
  - `os_queue_cache.json`: snapshot completo das últimas OS vinculadas ao técnico + último `TecnicoMovel` autenticado + data/hora da última sincronização.
  - `os_offline_queue.json`: lista tipada de **OSs Offline** criadas sem rede/login + checkpoint de sincronização passo a passo + IDs remotos criados (`remoteWoNo`, `remoteTaskSeq`, `remoteExecSeq`, `remotePhotoIds`).
  - `sync_outbox.json`: fila idempotente de ações pendentes em OSs existentes (pontos, notas, falhas `InspectionNote`, fotos `JtTask`/`WorkOrder`, conclusões).
  - `rds_drafts.json` / `rds_lancamentos.json` / `rds_catalogo.json` / `placas_outbox.json` / `prefs.json` / `events.jsonl` / `app_diagnostics.log` (ring-buffer 500 linhas).
  - Cookies de sessão cifrados em AES-256-GCM via `AndroidKeyStore` (`MainActivity.kt` -> `MethodChannel`).
  - Fotos permanentes em diretório privado do app (`filesDir/fotos_campo/<chave_os_ou_off>/`) com hash SHA-256 para evitar upload duplicado.
- **Saídas no IFS10 ao sincronizar:** criação transacional de OS/Tarefas/Atribuições, upload binário de fotos (`MediaItemSet/MediaObject`), atualização de `ErrDescrLo` / `JtTask.InspectionNote`, lançamento de medições (`NewMeasurement`) e conclusão automática para `WORKDONE` (nunca estado definitivo).
- **Artefato de Entrega:** [MSGAS_Placas_Flutter.apk](file:///C:/Projetos/Aplicativo_Operacao/Flutter/dist/MSGAS_Placas_Flutter.apk) (`v3.0.0+21`) assinado com Keystore de release fixa local.

---

## 4. Regras de Negócio

### `RN01` — Arquitetura Rígida em Camadas e Zero Falhas Silenciosas
1. Direção única de dependências: `app/` -> `features/*/presentation` -> `features/*/application` -> `features/*/data` -> `features/*/domain` <- `core/`. **A camada `core/` nunca pode importar `features/`**.
2. Widgets em `presentation/` nunca instanciam `IfsClient()` nem executam HTTP diretamente; recebem `Controller`/`Service` por injeção ou parâmetro de construtor.
3. Toda comunicação externa passa pela interface abstrata `IfsGateway` (permitindo substituição por `FakeIfsGateway` em testes unitários).
4. **Zero `catch (_) {}`:** todo bloco `catch` deve registrar evento estruturado no `AppLogger` (ou justificar explicitamente interrupção esperada, como `MissingPluginException` em ambiente de teste desktop).
5. `main()` inicia dentro de `runZonedGuarded`, com `FlutterError.onError`, `PlatformDispatcher.instance.onError` e `ErrorWidget.builder` amigável que preserva dados locais e oferece botão de recuperação.

### `RN02` — Navegação Persistente e UX Simples, Funcional e Bonita
1. A troca entre módulos (`OS & Rotas`, `Medidas RDS`, `Placas`) usa `IndexedStack` mantendo formulário, rascunhos, posição de scroll e estado em memória sem recarregar do IFS a cada toque.
2. Design System central em `core/ui/`: botões primários com altura mínima `48–52dp`, paleta com contraste alto para uso sob sol (modo claro e escuro), remoção de IDs internos técnicos (`TaskSeq`, `ExecSeq`, `TestPntSeq`) da visão principal (ficando apenas em tooltip/detalhe expansível).
3. Na OS de Rota, ao tocar em uma estação abre **tela focada dedicada da estação** (fim de acordeões aninhados gigantes), exibindo: Ponto (1 botão principal da próxima etapa), Medições via widget compartilhado `StationMeasurementForm` (SIOP em cima + aba/cartão isolado de Corretor de Vazão CV), card opcional `BlocoFalhaTarefaPainel` (`InspectionNote` + foto na tarefa) e botão fixo `Salvar & Concluir Estação`.

### `RN03` — Sessão Resiliente, Hardening Android e Persistência em Background
1. Cookies OIDC e usuário da última sessão são persistidos cifrados via `AndroidKeyStore` (AES-256-GCM em Kotlin). Ao reabrir o app após o Android encerrar o processo, a sessão é restaurada automaticamente no `CookieJar` antes da primeira chamada.
2. Quando qualquer resposta devolver HTTP `401` ou HTML da tela OIDC (HTTP `200 text/html`), `SessionGuard` pausa a fila de sync automaticamente e exibe modal rápido de re-login sem fechar a tela nem apagar campos digitados.
3. **Hardening:** `badCertificateCallback` valida exclusivamente host `erp.exemplo.com.br`; remove `usesCleartextTraffic="true"`; remove câmera legada (`StrictMode`/`Uri.fromFile`) unificando em `image_picker` / `FileProvider`; escrita em disco roda fora da UI thread no Kotlin (`SingleThreadExecutor`) + serialização por mutex em Dart; assinatura de release usa keystore fixa local configurada por `android/key.properties` (listada no `.gitignore`, fora de código público).

### `RN04` — Medidas RDS Alinhadas ao App Oficial IFS (`MaintEngApp` / `MSG_TEC_AURENA`)
1. Escrita via `POST MaintEngApp.svc/NewMeasurement` primeiro e fallback único `POST TechPortalMeasurementHandling.svc/NewMeasurement`.
2. **Proibida** a cascata cega de 32 tentativas de `PATCH EquipmentObjectParamSet` e `POST EquipmentObjectMeasSet`. Erro HTTP `400` (regra de negócio IFS), `401`/`SessaoExpirada` ou `Offline` **interrompem imediatamente** sem retry cego; `412 ETag` renova 1 vez; apenas `404`/`403`/`500` de endpoint indisponível aciona o 2º endpoint oficial.
3. Payload grava `Remark: 'Criado por <USUARIO>'` e `MeasurementNote: null` (enviando texto em `MeasurementNote` apenas se o técnico digitar observação específica na leitura).
4. Sincronização do catálogo captura e persiste `MeterId`, `MeterIdRequired` e `MeasurementParamType` (`Limit` / `Accumulated`) quando presentes no IFS10, propagando `MeterId` automaticamente em parâmetros acumulados.

### `RN05` — Fallback Automático para Últimas OS Vinculadas ao Técnico (Offline / Servidor Caído)
1. Toda carga bem-sucedida da fila de OS (`listarAtribuicoesMoveis`) grava automaticamente em `os_queue_cache.json`: o último `TecnicoMovel`, a lista completa de `OrdemMovelItem` (com `atribuicoes` e `tarefas` já carregadas quando possível) e o timestamp `atualizadoEmIso`.
2. Ao abrir o app ou tocar em *OS Móvel* sem rede, com servidor fora do ar (`HTTP 5xx`/timeout) ou sem conseguir logar:
   - O app **não trava nem bloqueia a tela**.
   - Se o usuário estiver autenticado em modo offline ("Entrar offline" no login ou fallback automático na tela de OS), carrega imediatamente o último cache (`últimas OS vinculadas ao técnico`) + todas as **OS Offline** locais.
   - Exibe banner claro no topo: **`📶 Modo Offline / Servidor indisponível · Exibindo últimas OS de <USUARIO> (atualizadas em DD/MM HH:mm)`**, com botões `Tentar Reconectar` / `Fazer Login`.
   - Todas as ações nas OS em cache permanecem habilitadas offline (preenchimento 0800/Acomp/Rota, 4 horários, medidas RDS, falhas p/ painel, fotos locais, conclusão local), gerando jobs pendentes visíveis no card (`⏳ Pendente de envio`).

### `RN06` — "OS Offline" Completa (Abrir, Preencher, Fotografar e Finalizar sem IFS)
1. A aba **Abrir OS** (`AbrirOsForm`) continua 100% funcional mesmo sem sessão ativa ou com servidor caído:
   - Usa o `TecnicoMovel` em cache (ou fallback editável de `Site`/`OrgCode`/`Usuário` local se nunca logou no aparelho).
   - Exibe aviso explícito ao técnico: **"Sem conexão com o IFS10 — a OS será criada como OS OFFLINE no celular para sincronizar depois"**.
2. Ao confirmar, cria um registro local tipado `OsOfflineRegistro` com chave `OFF-AAAAMMDD-HHMMSS`:
   - Aparece imediatamente no topo de *Minhas OS* com selo visual destacado de alerta: **`⚡ OS OFFLINE · AGUARDANDO SINCRONIZAÇÃO`** e borda âmbar.
   - Suporta **tudo que uma OS normal faz no app**:
     - Modos `Chamado 0800`, `Acompanhamento Emergencial` e `OS Comum / Corretiva`;
     - Alterar diretriz/título e situação, preencher formulário completo (`dados0800`, `dadosAcomp`), editar relato de campo livre;
     - Bater ou ajustar manualmente os 4 horários reais (`Saída`, `Chegada`, `Início Atend.`, `Conclusão`);
     - Anexar múltiplas fotos locais (câmera/galeria) tanto na **OS principal (`WorkOrder`)** quanto em **tarefas específicas (`JtTask`)**;
     - Adicionar tarefas extras e apontar falhas limpas p/ painel (`BlocoFalhaTarefaPainel`);
     - Gerar texto padrão e compartilhar no **Microsoft Teams** mesmo ainda offline (anexando fotos locais);
     - Salvar rascunho contínuo ou marcar como **Concluída Offline** (pronta para subir e já ir para `WORKDONE` ao sincronizar).

### `RN07` — Botão `"🔄 Sincronizar OS"` (Pipeline Transacional e Idempotente com Checkpoint)
1. Assim que o app detectar servidor acessível + sessão autenticada (ou após o técnico reconectar/fazer login no modal `SessionGuard`), aparece um **banner/botão em destaque no topo de *Minhas OS*** e em cada card pendente/offline:
   - **`🔄 Sincronizar OS (N pendente(s))`** (mais botão individual por card offline/pendente).
2. Ao clicar, o `OsOfflineSyncOrchestrator` processa cada `OsOfflineRegistro` com **checkpoint persistido em disco ao final de cada etapa** (para nunca duplicar se a internet cair no meio):
   - **Etapa 1 — Criar OS + Tarefa 1 no IFS:** se `remoteWoNo == null`, chama `criarNovaOsComTarefas` -> salva imediatamente `remoteWoNo`, `remoteTaskSeq`, `remoteExecSeq` no registro local. *(Se cair depois deste ponto, a retomada pula a Etapa 1!)*
   - **Etapa 2 — Tarefas extras adicionadas offline:** cria cada tarefa extra ainda sem `remoteTaskSeq` e salva seu ID remoto.
   - **Etapa 3 — Upload de fotos locais (OS e Tarefas):** para cada foto local marcada como não enviada (`itemIdRemoto == null` / verificado por SHA-256), envia para `WorkOrder` (OS) ou `JtTask` (tarefa) e salva o `itemId` retornado. Fotos de origem inexistente são reportadas sem travar outras OS.
   - **Etapa 4 — Descrições (`ErrDescrLo`) e Falhas p/ Painel (`JtTask.InspectionNote`):** grava `montarTextoFalhaCampo(...)` na OS (`ErrDescrLo`) e grava falhas limpas de cada tarefa via `gravarNotaInspecaoNoIfs` (1 por linha, max `2000` chars).
   - **Etapa 5 — Medidas RDS (se houver):** envia medidas vinculadas respeitando `RN04`.
   - **Etapa 6 — Horários e Conclusão (`WORKDONE`):** se a OS Offline foi marcada como concluída offline, aplica os horários reais batidos (`Saída`, `Chegada`, `Início`, `Fim`) e conclui execução + `JtTask` + OS até `WORKDONE` (nunca definitivo).
   - **Etapa 7 — Promoção:** registra evento de auditoria no histórico, move fotos/referências para `#<remoteWoNo>`, promove para item normal da fila com selo `✅ Sincronizada (#WoNo)` e limpa da fila offline pendente.
3. Para OSs já existentes do IFS modificadas offline (Rota ou Comum), o mesmo botão/barra aciona o `SyncEngine` drenando os `SyncJob` pendentes em ordem de dependência (`Ponto -> Medidas -> Nota/Foto -> Concluir Estação -> WORKDONE OS`).

### `RN08` — Compatibilidade Obrigatória `--no-pub` e Preservação de Contratos
1. **Zero dependências externas novas** em [pubspec.yaml](file:///C:/Projetos/Aplicativo_Operacao/Flutter/pubspec.yaml) (`flutter analyze --no-pub`, `flutter test --no-pub`, `flutter build apk --release --no-pub`).
2. Preservar todos os contratos operacionais já validados em `v2.11.0+20`:
   - `WORKDONE` (nunca `Finished`), `CancelAssignment` com `MOB`, `ResourceGroupSeq`;
   - 0800 e Acompanhamento sem TAG obrigatória e com foto principal na `WorkOrder`;
   - OS de Rota com trava estrita `WORKSTARTED`, ordem física real, `SIOP` em cima e `Corretor de Vazão (CV)` separado;
   - `BlocoFalhaTarefaPainel` compatível com `Extensao_IFS2` (sem nunca modificar `Extensao_IFS2`).

---

## 5. Casos de Aceite (`CA01` a `CA15`)

| Caso | Entrada | Saída Esperada |
| :---: | :--- | :--- |
| **CA01** | `core/` analisado estaticamente vs `features/` | `0` imports de `features/` dentro de `core/`; `0` chamadas diretas a `IfsClient()` dentro de `presentation/` |
| **CA02** | Capturas de exceção (`catch`) em `lib/` + análise estática | `0` blocos `catch (_) {}` silenciosos; `empty_catches` zerado no `analysis_options.yaml` |
| **CA03** | Erro inesperado em widget ou future não tratada | Capturado por `FlutterError.onError` / `runZonedGuarded`, gravado no `AppLogger` e exibida tela segura de recuperação sem fechar o app |
| **CA04** | App minimizado -> aberto Câmera/Maps -> Android encerra processo -> reabre app | Cookies restaurados do `AndroidKeyStore`; ao vencer no servidor (`HTTP 200 text/html` / `401`), `SessionGuard` pausa sync e abre modal de re-login sem perder rascunho |
| **CA05** | Técnico alterna entre *OS Móvel*, *Medidas RDS* e *Placas* após preencher parte de formulário | `IndexedStack` preserva textos, scroll, filtros e expansão sem recriar widgets nem refazer fetch no IFS |
| **CA06** | Medida enviada para `CGR2-SM` (`P_ENT` com `Nota` vazia vs `M_MED` com observação) | 1ª tentativa vai em `MaintEngApp.svc/NewMeasurement` com `Remark: 'Criado por <USUARIO>'`, `MeasurementNote: null` (ou nota digitada) e `MeterId` preservado; erro `400` aborta na hora sem 32 fallbacks |
| **CA07** | Queda do servidor IFS (`502`/`Timeout`) ou falha de login ao abrir tela *Minhas OS* | Exibe banner offline + carrega automaticamente últimas OS em cache do técnico (`os_queue_cache.json`) permitindo trabalhar normalmente |
| **CA08** | Técnico abre nova OS `0800` sem rede / sem login (preenche diretriz, 2 fotos na OS, 4 horários, falha em tarefa extra e clica `Finalizar Offline`) | Cria `OFF-...` no topo de *Minhas OS* com selo **`⚡ OS OFFLINE · AGUARDANDO SINCRONIZAÇÃO`**, dados e fotos salvos em disco sobrevivendo a reinício do celular |
| **CA09** | Servidor/login volta -> aparece botão `🔄 Sincronizar OS` -> técnico clica para a OS Offline de `CA08` | Executa Etapas 1..7 em ordem: cria OS `#WoNo` no IFS, sobe 2 fotos locais na OS/tarefa, grava `ErrDescrLo` + `InspectionNote`, aplica os 4 horários e conclui para `WORKDONE`; promove card para `#WoNo` |
| **CA10** | Rede cai exatamente após Etapa 1 (OS criada `#39001`, antes do upload da 2ª foto) e técnico clica `🔄 Sincronizar OS` novamente | Retoma da foto faltante usando checkpoint (`remoteWoNo = 39001` e hashes das fotos já enviadas), **não cria OS duplicada nem reenvia foto 1** |
| **CA11** | Técnico faz uma OS de Rota inteira sem 4G (ponto `WORKSTARTED`, medidas RDS + CV, falha `InspectionNote`, foto `JtTask`, concluir 3 estações) -> sinal volta | Outbox drena `SyncJob`s na ordem correta (`Ponto -> Medidas -> Nota/Foto -> Concluir Estação -> WORKDONE`), sem violar máquina de estados do IFS10 |
| **CA12** | Troca de máquina / build futuro com Keystore fixa configurada | APK `release` não usa `signingConfigs.debug` nem `usesCleartextTraffic="true"` nem `StrictMode` bypass em `MainActivity.kt` |
| **CA13** | Escrita contínua de rascunho enquanto UI renderiza | Gravação em background no Kotlin + arquivos fatiados sem engasgo visual e sem corrupção de JSON mesmo com 2 chamadas concorrentes |
| **CA14** | Teste unitário da camada `data/` e `application/` | Testes usam `FakeIfsGateway` testando offline, `401 HTML`, `403`, `412 ETag`, idempotência da OS Offline e contrato de medidas (sem depender de rede real) |
| **CA15** | Validação offline completa após cada onda e na entrega `v3.0.0+21` | `flutter analyze --no-pub lib test` = 0 erros/warnings; 100% dos testes (anteriores + novos) passando; `MSGAS_Placas_Flutter.apk` compilado em `dist/` quando autorizado |
| **CA16** | Técnico com OSs antigas fechadas no IFS + OSs não transferidas (`SentDate == null`) + OS de rota reatribuída (`WoNo 36930`, `TaskSeq 210988..210999`, `SentDate != null`, `ASSIGNED`) | Consulta `listarAtribuicoesMoveis` filtra `SentDate ne null` e enum ativo MAIÚSCULO (`IfsApp.WorkTaskHandling.JtExecutionInstanceState'ASSIGNED'` etc.), valida estado real de linhas `Keep` no `MobileWorkOrderSet`, separa concluídas para `"Serv. Concl."` e exibe apenas atribuições ativas em `"No Celular"` (sem cortar a OS `36930` nem vazar OSs históricas) |

---

## 6. Fora de Escopo

- Alterar qualquer arquivo na extensão do navegador em `C:\Projetos\Extensao_IFS2\`.
- Adicionar novas dependências externas ao `pubspec.yaml` que exijam acesso à internet (`pub.dev`).
- Gerenciar credenciais de produção / certificados privados ou arquivos `.jks` em repositórios públicos (qualquer keystore local fica fora de versões públicas).
- Criar/habilitar login biométrico de sistema operacional além do armazenamento cifrado dos cookies de sessão já autenticados pelo usuário.

---

## 7. Ambiente e Modo de Execução

- **SO:** Windows (builds locais via PowerShell / `Executar-Compilar-Flutter.bat`) -> destino Android (`minSdk 22`, `targetSdk 34`).
- **Toolchain offline:** `C:\Automacao\Ferramentas\flutter\bin\flutter.bat` com flags `--no-pub`; JDK 17 (`C:\Program Files\Microsoft\jdk-17.0.21.102-hotspot`); Android SDK (`C:\Automacao\Ferramentas\android-sdk`).
- **Pacotes mantidos (já resolvidos em `pubspec.lock`):** `flutter_inappwebview`, `dio`, `dio_cookie_manager`, `cookie_jar`, `geolocator`, `image_picker`, `shared_preferences`, `cupertino_icons`, `crypto`, `flutter_lints`.
