# TAREFAS — Modo Foco e Prioridade em Tarefa Iniciada

- [x] **T1:** Criar `ModoFocoController` e `ModoFocoBridge` em `lib/core/focus/` com persistência das configurações (padrão ativado) e estado da tarefa priorizada (`CA-81`, `CA-82`, `CA-85`, `CA-87`).
- [x] **T2:** Configurar suporte a PiP e Modo Foco prioritário no Android (`AndroidManifest.xml`, `MainActivity.kt` e `SyncForegroundService.kt`) (`CA-86`).
- [x] **T3:** Adicionar os controles do Modo Foco e PiP automático dentro da seção `SEGUNDO PLANO, BATERIA & NOTIFICAÇÕES` de `ConfiguracoesScreen` (`CA-81`, `CA-82`).
- [x] **T4:** Implementar `ModoFocoOverlay` (mini pop-up arrastável com duplo clique e botão `X` + view compacta de PiP) e tela cheia dedicada `OsFocoFullscreenScreen` para OS Avulsa (`CA-84`, `CA-85`, `CA-86`).
- [x] **T5:** Integrar disparo/encerramento automático do Modo Foco ao iniciar (`WORKSTARTED`) e concluir/incompletar em OS de Rota e OS Avulsa, além de flush de salvamento ao ir para segundo plano (`CA-83`, `CA-87`).
- [x] **T6:** Criar testes em `test/modo_foco_test.dart` (`CA-81..CA-87` + contrato Android) e validar com `Executar-Validar-Projeto.bat --nopause`.
