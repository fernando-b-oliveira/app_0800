# PLANO — Modo Foco e Prioridade em Tarefa Iniciada (Tela Cheia, PiP e Pop-up Flutuante)

## 1. Arquitetura da Solução
Para manter o código limpo, modular e dentro dos limites de linhas (`ARQ-03`):

1. **Preferências e Estado (`lib/core/focus/`):**
   - `modo_foco_controller.dart`: `ChangeNotifier` singleton leve com:
     - Preferências persistidas (`modoFocoAtivo`, `modoFocoPipAtivo`) via `SharedPreferences` (padrão `true` para ambos).
     - Estado da tarefa em foco atual (`TarefaFocoAtiva`: `woNo`, `taskSeq`, `execSeq`, `titulo`, `subtitulo`, `ehRota`, `iniciadaEm`, `popUpOculto`).
     - Ações: `ativarFoco(...)`, `ocultarPopUpVisual()`, `reexibirPopUp()`, `encerrarFoco()`, `atualizarModoPipNativo(...)`.
     - Callback opcional registrado para reabrir a tela cheia ao dar duplo clique no pop-up ou voltar do PiP.
   - `modo_foco_bridge.dart`: comunicação com `MethodChannel('br.com.msgas.placas/cofre_dispositivo')` para:
     - `configurarModoFocoNativo(ativo, pipAtivo, titulo, subtitulo)`
     - `estaEmPictureInPicture()`
     - Listener de eventos nativos (`onPipChanged(bool emPip)`).

2. **Camada Android Nativa (`android/app/src/main/...`):**
   - `AndroidManifest.xml`: adicionar `android:supportsPictureInPicture="true"` na `<activity android:name=".MainActivity" ...>`.
   - `MainActivity.kt`:
     - Guardar flags `modoFocoArmado`, `modoFocoPipArmado`, `focoTitulo`, `focoSubtitulo`.
     - Implementar métodos de channel `configurarModoFoco` e `estaEmPip`.
     - Sobrescrever `onUserLeaveHint()`: se `modoFocoArmado && modoFocoPipArmado && Build.VERSION.SDK_INT >= Build.VERSION_CODES.O`, construir `PictureInPictureParams.Builder().setAspectRatio(Rational(16, 9)).build()` e chamar `enterPictureInPictureMode(...)`.
     - Sobrescrever `onPictureInPictureModeChanged(isInPictureInPictureMode, newConfig)`: enviar evento `pipMudou` ao Flutter para alternar entre a UI completa e a UI compacta de PiP.
     - No `onPause()`/`onStop()` com `modoFocoArmado == true`: garantir `SyncForegroundService` em modo foco prioritário (sem timeout curto de 90s quando em foco ativo, com ação para voltar à tela da tarefa e encerramento limpo quando desarmado).
   - `SyncForegroundService.kt`:
     - Suportar `EXTRA_MODO_FOCO`, `EXTRA_TITULO` e `EXTRA_SUBTITULO` mantendo notificação contínua da tarefa iniciada enquanto em foco (com botão/tap abrindo `MainActivity`), e voltando ao comportamento econômico normal assim que o foco encerrar.

3. **Configurações (`lib/features/configuracoes/presentation/configuracoes_screen.dart`):**
   - Inserir dentro da seção `SEGUNDO PLANO, BATERIA & NOTIFICAÇÕES` (sem misturar com outras seções):
     - `SwitchListTile` **"Modo Foco em Tarefa Iniciada"** (descrição objetiva: tela cheia automática + proteção máxima em segundo plano).
     - `SwitchListTile` **"Picture-in-Picture automático"** (subordinado ao switch principal, estilo vídeo ao sair do app).

4. **UI de Tela Cheia, Pop-up Flutuante e Modo PiP:**
   - `lib/core/focus/modo_foco_overlay.dart`:
     - Wrapper/overlay no topo do `AppShell` (ou `MaterialApp` builder/Stack):
       - Quando `emPip == true`: renderiza `ModoFocoPipView` ocupando a janelinha PiP com resumo nítido (`OS #...`, estação/título, status `Serviço Iniciado`, cronômetro ao vivo).
       - Quando `emPip == false`, `modoFocoAtivo == true`, `tarefaFoco != null` e `!popUpOculto` e **não** está na tela cheia: renderiza o **"pop-it" flutuante arrastável** no canto da tela com **GestureDetector(`onDoubleTap`)** para reabrir a tela cheia e botão **`X`** discreto para apenas ocultar o pop-up visual mantendo o foco ativo.
   - **OS de Rota (`os_rota_card.dart` + `os_rota_estacao_screen.dart`):**
     - Ao acionar `iniciar` / `iniciar_direto`, se `modoFocoAtivo`, arma o foco e abre `OsRotaEstacaoScreen` em tela cheia (com botão superior de minimizar/voltar que mantém o foco ativo).
   - **OS Avulsa / 0800 (`os_movel_card.dart` + novo widget `os_foco_fullscreen_screen.dart`):**
     - Como `os_movel_card.dart` está próximo do teto `ARQ-03` (2668/2700 linhas), a tela cheia dedicada da OS Avulsa será um arquivo novo enxuto `lib/features/os_movel/presentation/os_foco_fullscreen_screen.dart`, reutilizando o conteúdo/ações da OS sem inflar `os_movel_card.dart`.

5. **Testes (`test/modo_foco_test.dart` + contrato Android):**
   - Cobrir `CA-81` a `CA-87`, persistência de preferências, comportamento do pop-up `X` vs duplo clique, desarme ao concluir/incompletar, e verificação estática do contrato no `AndroidManifest.xml`, `MainActivity.kt` e `SyncForegroundService.kt`.

## 2. Riscos e Mitigações
- **Risco:** `os_movel_card.dart` (2668/2700 linhas) e `os_rota_card.dart` estourarem o teto `ARQ-03`.
  - **Mitigação:** Toda lógica e UI nova ficam em `lib/core/focus/` e `os_foco_fullscreen_screen.dart`, mantendo alterações mínimas (hooks de poucas linhas) em `os_movel_card.dart` e `os_rota_card.dart`.
- **Risco:** `SyncForegroundService` ficar preso ativo se o usuário fechar a tarefa ou desativar o Modo Foco.
  - **Mitigação:** Sempre enviar `stop` explícito ao encerrar o foco, concluir tarefa, marcar incompleta ou desmarcar a opção nas Configurações.
- **Risco:** Aparelho Android < 8.0 (API < 26) sem suporte a PiP.
  - **Mitigação:** Guard `Build.VERSION.SDK_INT >= Build.VERSION_CODES.O` + `packageManager.hasSystemFeature(PackageManager.FEATURE_PICTURE_IN_PICTURE)` em `MainActivity.kt`.
