# SPEC — Modo Foco e Prioridade em Tarefa Iniciada (Tela Cheia, PiP Android e Pop-up Flutuante)

## 1. Problema
Quando o técnico marca uma tarefa/OS como **Serviço Iniciado (`WORKSTARTED`)** e precisa guardar o celular no bolso ou alternar para outro aplicativo (WhatsApp, Maps, câmera):
1. A tarefa fica misturada na lista normal de OSs, sem destaque prioritário nem modo tela cheia focado na execução.
2. Ao sair do app, o Android pode suspender ou encerrar a atividade em segundo plano e rascunhos não salvos podem se perder se não houver persistência contínua e proteção de processo.
3. Não há um atalho visual persistente (pop-up interno arrastável com duplo clique nem Picture-in-Picture automático estilo YouTube ao sair do app) para o técnico acompanhar e retornar imediatamente à tarefa iniciada.

## 2. Objetivo
Dado que o técnico marque uma tarefa ou OS como `Serviço Iniciado` (`WORKSTARTED`) com o Modo Foco ativado (padrão ligado, configurável em `Configurações > Segundo Plano, Bateria & Notificações`), abrir a tarefa em tela cheia prioritária, proteger dados e processo em segundo plano via `SyncForegroundService`, exibir pop-up interno minimizável (duplo clique expande) e acionar Picture-in-Picture (PiP) automático ao sair do app sem perder o foco caso o PiP seja fechado no `X`.

## 3. Entradas e Saídas
- **Entradas:**
  - Preferência persistida em `CofreDispositivoService` / `SharedPreferences`: `modoFocoAtivo` (bool, padrão `true`) e sub-opções (`modoFocoPipAutomatico`, padrão `true`).
  - Transição de qualquer tarefa (OS de Rota em `os_rota_card.dart` ou OS Avulsa/0800 em `os_movel_card.dart`) para `WORKSTARTED` (`Serviço Iniciado`).
  - Eventos de ciclo de vida do app (`AppLifecycleState`, `onUserLeaveHint` e `onPictureInPictureModeChanged` no Android).
- **Saídas:**
  - Tela cheia focada da tarefa iniciada (com barra superior para sair/minimizar e indicador de proteção ativa).
  - Mini-card flutuante ("pop-it") dentro do app ao minimizar da tela cheia (arrastável, **duplo clique** reabre em tela cheia, botão `X` apenas oculta o pop-up visual mantendo o foco/proteção ativos).
  - Modo Picture-in-Picture (PiP) nativo no Android ao sair do app com Modo Foco ativo, exibindo card compacto da tarefa; ao fechar no `X`, continua ativo em segundo plano.
  - Serviço nativo `SyncForegroundService` em modo foco prioritário + auto-save contínuo de rascunhos/medidas/fotos ao pausar ou ir para segundo plano.

## 4. Regras de Negócio
1. **Local nas Configurações:**
   - Deve ficar exclusivamente dentro da seção **`SEGUNDO PLANO, BATERIA & NOTIFICAÇÕES`** de `ConfiguracoesScreen` (`lib/features/configuracoes/presentation/configuracoes_screen.dart`), agrupado de forma coerente com a proteção em segundo plano:
     - Switch principal: **Modo Foco em Tarefa Iniciada** (padrão: **ativado**).
     - Switch secundário (habilitado quando o principal estiver ativo): **Picture-in-Picture automático ao sair do app** (padrão: **ativado**).
2. **Disparo automático do Modo Foco:**
   - Quando `modoFocoAtivo == true` e o técnico acionar **Iniciar Serviço** (`WORKSTARTED`) em uma OS de Rota ou OS Avulsa/0800:
     - Registrar a tarefa como **tarefa priorizada ativa** (`ModoFocoController`).
     - Abrir imediatamente a tela cheia da tarefa (`OsRotaEstacaoScreen` para rota, ou tela focada dedicada para OS avulsa).
     - Acionar o `SyncForegroundService` com notificação contínua da tarefa em execução ("Em foco: OS #..."), protegendo o processo contra destruição em segundo plano sem travar a tela acesa no bolso.
3. **Sair / Minimizar dentro do App ("pop-it"):**
   - A tela cheia exibe botão superior **"Minimizar / Sair do foco"**.
   - Ao sair da tela cheia mantendo a tarefa em `WORKSTARTED` (e `modoFocoAtivo == true`), exibe um **pop-up flutuante arrastável** sobre as abas do app com `OS #...`, estação/título e timer/status.
   - **Duplo clique** no pop-up reabre a tarefa em tela cheia.
   - Clicar no **`X`** do pop-up oculta apenas o pop-up visual na sessão, **sem encerrar** o Modo Foco nem a proteção em segundo plano; ao voltar na tarefa ou reabrir pelo card/notificação, continua priorizada.
4. **Picture-in-Picture (PiP) automático ao sair do App:**
   - Enquanto `modoFocoAtivo == true`, `modoFocoPipAutomatico == true` e houver uma tarefa em Modo Foco ativo:
     - O Android (`MainActivity.kt`) é notificado via `MethodChannel` que o PiP automático está armado (`atualizarModoFocoNativo(ativo: true, ...)`).
     - No `onUserLeaveHint()`, se armado e suportado (Android 8.0+ / API 26+), chama `enterPictureInPictureMode` com proporção compacta (ex.: 16:9).
     - Durante `isInPictureInPictureMode == true`, o app renderiza exclusivamente uma UI compacta de PiP da tarefa priorizada.
     - Se o técnico tocar para expandir o PiP, volta à tela cheia da tarefa. Se fechar o PiP no **`X`**, a tarefa **permanece** em Modo Foco ativo e protegida em segundo plano (nunca descarta nem conclui a tarefa).
5. **Encerramento do Modo Foco:**
   - O Modo Foco da tarefa só encerra automaticamente quando a tarefa for **Concluída**, marcada como **Incompleta**, **Pausada** (opcionalmente) ou quando o usuário desativar o Modo Foco nas Configurações.
6. **Salvamento máximo em segundo plano:**
   - Ao entrar em `AppLifecycleState.inactive` / `paused`, forçar flush imediato de rascunho/estado local pendente e manter `SyncForegroundService` ativo enquanto houver tarefa em Modo Foco ou fila pendente no `SyncEngine`.

## 5. Casos de Aceite
| Caso | Entrada | Saída Esperada |
|---|---|---|
| CA-81 | Instalação limpa / primeira abertura de `ConfiguracoesScreen` | `Modo Foco em Tarefa Iniciada` e `PiP automático` aparecem na seção `SEGUNDO PLANO, BATERIA & NOTIFICAÇÕES` ativados por padrão |
| CA-82 | Desativar `Modo Foco` nas Configurações e iniciar uma tarefa | Tarefa passa a `WORKSTARTED` sem abrir tela cheia automática nem armar PiP |
| CA-83 | `Modo Foco` ativo + iniciar tarefa de Rota ou OS Avulsa | Registra tarefa no `ModoFocoController`, abre tela cheia da tarefa e notifica canal nativo para armar PiP/ForegroundService |
| CA-84 | Minimizar da tela cheia mantendo tarefa `WORKSTARTED` | Exibe pop-up flutuante ("pop-it") interno; duplo clique reabre tela cheia |
| CA-85 | Clicar no `X` do pop-up interno | Oculta o pop-up visual, mas `ModoFocoController.ativo` continua `true` e proteção em segundo plano permanece ativa |
| CA-86 | Sair do app (`onUserLeaveHint` Android API 26+) com Modo Foco armado | `MainActivity` entra em Picture-in-Picture e Flutter exibe card compacto da tarefa; fechar PiP no `X` mantém estado ativo |
| CA-87 | Concluir ou marcar Incompleta a tarefa priorizada | Desarma Modo Foco/PiP dessa tarefa e atualiza serviço em segundo plano |

## 6. Fora de Escopo
- Sobreposição de janela fora do PiP usando `SYSTEM_ALERT_WINDOW` ("desenhar sobre outros apps"), por ser bloqueada por padrão em vários aparelhos Android modernos.
- Manter a tela do aparelho ligada à força no bolso (`SCREEN_BRIGHT_WAKE_LOCK`).

## 7. Ambiente
- Flutter / Dart + Android nativo (`MainActivity.kt`, `SyncForegroundService.kt`, `AndroidManifest.xml`).
- Validação com `flutter analyze`, `flutter test` e verificação do contrato Android nos testes.
