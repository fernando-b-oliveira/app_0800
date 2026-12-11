# SPEC — Plano Geral v3.2 (Fechamento RDS + Modo Otimista "No Bolso" + Usabilidade & Segurança)

Data: 01/12/2026 · Projeto: `C:\Projetos\Aplicativo_Operacao\Flutter` · Versão alvo: `3.2.0+23` · Diretriz vinculante: [`docs/ARQUITETURA_E_SEGURANCA.md`](ARQUITETURA_E_SEGURANCA.md)

---

## 1. Problema
1. **Lacunas finais no módulo RDS:**
   - Teclado numérico usa `signed: false`, impedindo digitação de potenciais negativos em pontos **SPC** (`PTMAX`, `PTMIN`, `PTPRE`, `PTCA`).
   - Editar lançamento **parcial** zera `enviadosCodigos`, causando risco de duplicação no IFS10 ao reenviar.
   - Aba `Coletar` exige 2 passos (Pré-salvar → ir em Lançamentos → Enviar) e roda fora do `SyncEngine` global.
   - Falta validação de sanidade não-bloqueante (acumulador menor que última leitura, negativo inesperado, discrepância de vírgula `5x`).
   - Falta filtro por `TestPointId` no RDS avulso e suporte de UI para `MeterId` obrigatório / `MeasurementNote` opcional.
   - `medidas_rds_screen.dart` está com **2.043 linhas** (no limite `2.060` da regra `ARQ-03`).
2. **Latência percebida em campo ("travado olhando pro spinner"):**
   - Ao **bater ponto** ou **criar uma OS**, o app ainda espera o HTTP síncrono do IFS10 antes de liberar o técnico. Em 3G/4G fraco na rua, o técnico fica esperando em vez de guardar o celular no bolso.
   - Se o técnico bloquear a tela logo após o toque, o Android (Doze mode) pode suspender a requisição em segundos se não houver persistência imediata + mecanismo de continuidade/retomada.
3. **Ergonomia em campo (sol forte, luvas) e endurecimento OWASP MASVS:**
   - Falta avanço automático de foco (`Next`) entre leituras numéricas, botão `✕` rápido nos inputs e alvos mínimos `>= 48dp` em todas as opções.
   - Falta proteção contra força bruta no PIN offline (cooldown após erros) e auto-trava por inatividade em segundo plano.

---

## 2. Objetivo
Entregar um aplicativo de campo com **resposta instantânea (< 50 ms) e zero perda de dados**: finalizar 100% do módulo **RDS/SPC/ODO**, tornar **Ponto** e **Criação de OS** otimistas (o técnico toca, vê na hora e pode colocar o celular no bolso enquanto o `SyncEngine` unificado processa em segundo plano), reforçar a **usabilidade sob sol e luvas** e elevar o **endurecimento de segurança (OWASP MASVS)** — tudo dentro do teto `ARQ-03` e sem novas dependências externas.

---

## 3. Entradas e Saídas
- **Entradas:**
  - Leituras RDS/SPC/ODO (números positivos/negativos, válvula/binário/odor, `"Não tem"`, `MeterId`, `MeasurementNote` opcional).
  - Ações de ponto (`Em Rota`, `Cheguei`, `Iniciar Serviço`, `Pausar`, `Retomar`) e criação rápida de OS (`AbrirOsForm`).
  - Estado de conectividade/sessão (`IfsClient().temCookies`, `modoOffline`) e eventos de ciclo de vida do app (`resumed`/`paused`).
- **Saídas:**
  - Atualização imediata e otimista da UI + persistência cifrada no `CofreDispositivoService` + enfileiramento no `SyncEngine` único global.
  - Drenagem automática em segundo plano (com `WakeLock` curto / `WorkManager` ou serviço nativo leve no Android quando houver fila pendente, além de auto-drenagem no retorno de rede/sessão).
  - Gravação idempotente no IFS10 (`NewMeasurement`, `WorkflowConfigId = 2`, `criarNovaOsComTarefas` com checagem anti-duplicidade).

---

## 4. Regras de Negócio

### Bloco A — Fechamento Definitivo do Módulo RDS
- **RN-A1 (SPC Negativo):** `StationMeasurementForm` habilita `signed: true` para `PTMAX`, `PTMIN`, `PTPRE`, `PTCA`, `TestPointId == 'PONTO DE TESTE'` ou parâmetros cuja `ultimaLeitura` seja negativa.
- **RN-A2 (Idempotência na Edição Parcial):** Ao editar um `LancamentoRdsOffline` parcial, preservar `enviadosCodigos` dos parâmetros não alterados, exibir badge `"Já enviado"` e impedir reenvio duplicado por padrão.
- **RN-A3 (Envio 1-Toque + `SyncEngine` Unificado):** `SyncEngine` único no `AppShell` compartilhado entre OS Móvel, OS de Rota e RDS Avulso (`SyncJobTipo.rdsAvulso`, prioridade `25`). Aba `Coletar` ganha botão primário **`Enviar para o IFS`** (online, com fallback automático para a fila) ou **`Salvar na Fila Offline`** (offline) + botão secundário **`Pré-salvar`**, além de `SyncStatusBar` no topo.
- **RN-A4 (Sanidade Não-Bloqueante):** `avaliarSanidadeMedidaRds` alerta inline (sem travar): acumulador decrescente (`V_COR`, `V_NCO`, `EN_EL`, `M_MED`, `21*`/`22*`), negativo inesperado e discrepância `>= 5x` em pressão/temperatura/bateria/nível. Confirmação rápida antes do envio se houver avisos ativos.
- **RN-A5 (`TestPointId`, `MeterId` e `MeasurementNote`):** Chips de filtro por `TestPointId` quando houver `>= 2` pontos na estação; campo `MeterId` quando `meterIdRequired == true` e vazio; observação opcional (`MeasurementNote: null` quando vazia).
- **RN-A6 (Modularização `ARQ-03`):** Extrair `rds_station_selector.dart`, `rds_lancamentos_list.dart` e `rds_dialogs.dart`, reduzindo `medidas_rds_screen.dart` de `2.043` para `< 900` linhas.
- **RN-A7 (Personalização de Ordem / Parâmetros Silenciados protegida por `CONFIRMAR`):**
  - Toda estação abre por padrão na ordem física oficial (`Bloco Principal` + `Corretor de Vazão (CV)` separado em 1..5).
  - Parâmetros extras/menos usados podem ser **silenciados** (ocultos do layout principal, ficando apenas em uma área discreta recolhida).
  - Qualquer alteração estrutural (reordenar parâmetros, silenciar/reativar, incluir parâmetro extra ou restaurar padrão) exige digitação explícita da palavra **`CONFIRMAR`**, evitando bagunça acidental no layout dos técnicos.

### Bloco B — Modo Otimista "No Bolso" (Ponto + Criação de OS + Auto-Sync)
- **RN-B1 (Ponto Otimista em 1 Toque):** Ao tocar em `Em Rota`, `Cheguei`, `Iniciar Serviço`, `Pausar` ou `Retomar` (tanto em `OsMovelCard` quanto em `OsRotaCard` / `OsRotaEstacaoScreen`):
  - Grava estado otimista localmente + enfileira `SyncJob` (`osMovelPonto` / `rotaPonto`) + libera UI imediatamente (`< 50 ms`) + registra evento no cofre.
  - O envio HTTP roda em segundo plano sem travar botão nem tela; se o IFS confirmar `200`, atualiza badge para confirmado; se falhar por rede/sessão, mantém na fila para o próximo ciclo; se falhar por regra `400`, exibe alerta claro no card e reverte/permite correção sem perder dados.
- **RN-B2 (Criação de OS Otimista + Resolução de Dependência):**
  - Ao tocar em **Criar OS**, se estiver online, o app pode criar imediatamente um card local otimista com `localSyncId` (`ENV_OS_<timestamp>`), badge `"Criando no IFS..."`, já permitindo ao técnico **bater ponto, editar descrição e anexar foto** na hora.
  - Job `SyncJobTipo.criarOs` (prioridade `1` — executa antes de todos os outros jobs daquela OS):
    - **Proteção anti-duplicidade:** antes de reenviar após timeout/queda de rede, consulta OSs recentes do técnico (`MchCode` + `ErrDescr` + janela de 5 min) no IFS10; se já existir, adota o `WoNo` e `TaskSeq` existentes.
    - Quando o `WoNo` e `TaskSeq` reais chegam, o `AppSyncRunner` atualiza o registro local e **injeta automaticamente `woNo`/`taskSeq` reais** nos jobs pendentes vinculados àquela OS (`osMovelPonto`, `fotoOs`, `osMovelConcluir`).
    - Se der erro `400` irrecuperável na criação, mantém a OS como rascunho/OS Offline recuperável com alerta vermelho (nunca apaga o trabalho do técnico).
- **RN-B3 (Continuidade no Bolso no Android + Auto-Drenagem):**
  - Sempre que o `SyncEngine` tiver jobs pendentes, acionar um canal nativo leve em `MainActivity.kt` (notificação de serviço em primeiro plano curta/WorkManager nativo do Android sem dependências externas) para manter a janela de rede ativa por alguns segundos mesmo se o técnico bloquear a tela e colocar no bolso, encerrando automaticamente ao zerar a fila.
  - Sempre que o `KeepAlive` / `IfsClient` confirmar sessão ativa online ou o app voltar para primeiro plano (`resumed`) com rede, drenar `SyncEngine.sincronizarPendentes()` automaticamente.

### Bloco C — Usabilidade de Campo & Segurança (OWASP MASVS)
- **RN-C1 (Ergonomia de Campo — Sol & Luvas):**
  - `TextInputAction.next` encadeado entre os campos numéricos do `StationMeasurementForm` (avança do campo atual para o próximo sem precisar tocar na tela com luva).
  - Botão `✕` de limpeza rápida dentro do campo numérico quando preenchido.
  - Alvos táteis `>= 48dp` nos botões de opção (`Aberta`/`Fechada`, `Sim`/`Não`, `Fraco`/`Mod`/`Forte`) e reforço de contraste em bordas e rótulos `Últ: ...`.
- **RN-C2 (Endurecimento OWASP MASVS-AUTH):**
  - **Cooldown anti-força bruta no PIN offline:** após `5` tentativas erradas consecutivas, bloquear novas tentativas de PIN por `30s` (persistido em memória/cofre, liberando biometria se configurada).
  - **Auto-trava em segundo plano:** se o app ficar minimizado/bloqueado por mais de `5 minutos` (configurável), exigir desbloqueio por Biometria ou PIN ao retornar (`AppLockScreen`), sem perder rascunhos ou fila de sync.
  - *(Decisão confirmada)* **`FLAG_SECURE` no Android:** **não** bloquear capturas de tela (prints liberados para suporte em campo).
- **RN-C3 (Terminal Discreto no Topo + Notificações Curtas):**
  - Ícone discreto de **Terminal (`>_`)** no topo (`AppShell`), com indicador sutil caso haja erro recente, abrindo o log completo sanitizado (`AppLogger`) com sucessos, falhas e botão **Copiar** para diagnóstico completo.
  - Mensagens/SnackBars aos técnicos passam a ser **curtas e diretas** (ex.: `"OS aberta"`, `"OS enviada"`, `"Ponto registrado"`, `"Erro ao enviar OS · ver terminal"`), sem textos longos na tela.

---

## 5. Casos de Aceite

| Caso | Entrada | Saída Esperada |
|---|---|---|
| **CA01** | Estação SPC (`PTMAX`, `PTMIN`, `PTPRE`) com valor `-1250,5` | Teclado `signed: true`, `normalizarValorMedida('-1250,5') == -1250.5`, salva e envia normalmente |
| **CA02** | Editar lançamento RDS `parcial` (`P_ENT` enviado, `PSAI` pendente) alterando só `PSAI` | `P_ENT` mantido em `enviadosCodigos`, `itensProntosParaEnvio` retorna **apenas `PSAI`** (zero duplicidade) |
| **CA03** | Tocar em `Enviar para o IFS` na aba `Coletar` (online e com queda de rede simulada) | Online envia direto em 1 toque; se rede cair, enfileira `SyncJobTipo.rdsAvulso` no `SyncEngine` unificado |
| **CA04** | Lançar RDS offline (`Salvar na Fila Offline`) e reconectar | Persiste cifrado, aparece na `SyncStatusBar` e sincroniza automaticamente ao recuperar sessão/rede |
| **CA05** | Digitar acumulador menor (`V_COR = 900` vs `Últ: 1250`) ou discrepância `5x` (`P_ENT = 180` vs `18.5`) | Exibe alerta inline de sanidade; permite confirmar e enviar sem travar |
| **CA06** | Estação com `>= 2` `TestPointId` + parâmetro com `meterIdRequired == true` + observação | Chips de filtro preservam valores; envia `MeterId` informado e `MeasurementNote: null` se observação vazia |
| **CA07** | Tocar em `Em Rota` / `Iniciar Serviço` na OS ou Rota e simular lentidão/offline | UI muda para o novo estado em `< 50 ms` sem travar tela; job `rotaPonto`/`osMovelPonto` enviado em background |
| **CA08** | Criar OS no modo otimista e bater ponto/anexar foto antes do retorno do IFS | Card aparece imediatamente; `criarOs` executa primeiro (com checagem anti-duplicidade), resolve `WoNo`/`TaskSeq` reais e propaga para os jobs dependentes |
| **CA09** | Errar PIN offline 5 vezes e minimizar app > 5 min | Ativa cooldown de `30s` no PIN; ao retornar após > 5 min exige Biometria/PIN mantendo rascunhos intactos |
| **CA10** | Renderizar `StationMeasurementForm` e `MedidasRdsScreen` em `360x640` a `1.3x` + `Executar-Validar-Projeto.bat` | Zero overflow; `flutter analyze --no-pub lib test` com **0 issues**; 100% dos testes passando; `medidas_rds_screen.dart < 900` linhas |

---

## 6. Fora de Escopo
- Compilação do APK (`flutter build apk` segue pausado até autorização expressa do usuário).
- Adição de pacotes externos no `pubspec.yaml`.
- Alterações no painel desktop `Extensao_IFS2`.
- Troca de medidor (`MeterChange` / `MeterRollOver` no IFS10).

---

## 7. Ambiente
- Flutter SDK (`C:\Automacao\Ferramentas\flutter\bin\flutter.bat`, `--no-pub`), Kotlin nativo Android (`MainActivity.kt`) e validação via `Executar-Validar-Projeto.bat`.
