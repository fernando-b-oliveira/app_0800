# Backlog de Melhorias — App de Campo (base: Auditoria v3.10.5)

> Objetivo: sair de **7,4 → 8,5+**. Cada item: **o que**, **por que**, **como fazer** (passo a passo), **pronto quando**.
> Regras que valem para todos: SDD (SPEC → PLANO aprovado → TAREFAS), `AGENTS.md` (1 bug = 1 teste), gate 100% verde antes de APK, nada de `pip`/`venv` fora do Anaconda.

---

## 🔴 FASE 1 — Urgente (semana 1)

### 1. Commit e tag de todas as versões pendentes
- **Por que:** 3.8.0 → 3.10.5 só existem no working tree. Sem commit não há rollback Forward-Fix (G7).
- **Como:**
  1. `git status` na raiz; conferir que **não entram** `android/key.properties`, `*.jks`, `releases/`, `dist/` (devem estar no `.gitignore`).
  2. Commitar em blocos lógicos, na ordem: lacres (3.8–3.9) → devolução/foco (3.10.0) → placas GPS (3.10.1) → refatoração (3.10.2) → correções (3.10.3–3.10.5). Se não der para separar, um commit único `feat(flutter): v3.8.0..v3.10.5`.
  3. `git tag flutter-v3.10.5` no último.
  4. Alterar `Executar-Compilar-Flutter.bat`: depois do `[OK] Arquivado`, rodar `git tag flutter-v<versao>` (falha se houver alteração não commitada → obriga commit antes do build).
- **Pronto quando:** `git status` limpo e `git tag` lista a versão do APK em campo.

### 2. Monitoramento remoto de erros (crash report)
- **Por que:** hoje erro em campo só chega por print.
- **Como (opção A — Sentry, recomendada):**
  1. Criar projeto Sentry (plano grátis ou self-hosted) — pedir aprovação de TI/LGPD.
  2. Adicionar `sentry_flutter` no `pubspec.yaml`.
  3. Em `lib/app/bootstrap.dart`, envolver o `runZonedGuarded` com `SentryFlutter.init` (DSN em `--dart-define`, nunca no código).
  4. Ligar o `AppLogger` existente como *breadcrumbs* (ele já sanitiza — manter: sem cookie, senha, token, CPF).
  5. Tag por evento: versão, usuário técnico (ID, não nome), módulo, `IfsErrorKind`.
- **Opção B (sem serviço externo):** endpoint próprio (ex.: planilha/SharePoint/servidor interno) recebendo o `TerminalDiagnosticoSheet` exportado ao abrir o app com fila de erros.
- **Teste:** guardrail novo `SEC-09` garantindo que nenhum payload enviado contém `Cookie`, `XSRF`, `password`.
- **Pronto quando:** um erro forçado em aparelho aparece no painel em < 1 min, sem dado sensível.

### 3. Liberações IFS do perfil técnico (lacres)
- **Por que:** sem elas a troca de lacre para em "Aguardando escritório".
- **Como:**
  1. Enviar `docs/PERMISSOES_LACRE_TECNICO.html` para quem administra o IFS (permission set `MSG_TEC_AURENA`): ManualIssueAssistantHandling, emissão do local RAFAEL, SetOk, SetOutofOperationSerial, MoveInventoryPart, PartSerialHandling (leitura).
  2. Após liberado: logar como **técnico** no navegador, repetir o teste ao vivo na OS 38475 (sair 99990001, entrar Âncora 99990004) e conferir cada etapa com releitura.
  3. Atualizar a tabela da Regra #3 do `AGENTS.md` com o resultado.
- **Pronto quando:** troca de lacre concluída 100% pelo técnico, sem escritório.

### 4. Compilar e distribuir a versão atual
- **Como:** gate (`Executar-Validar-Projeto.bat`) → `Executar-Compilar-Flutter.bat --nopause` → APK para os técnicos → registrar no CHANGELOG quem recebeu.

---

## 🟠 FASE 2 — Importante (semanas 2–4)

### 5. CI (validação automática a cada push)
- **Como:**
  1. Se o repo estiver no GitHub/Azure DevOps: criar workflow `flutter-ci.yml` com `subosito/flutter-action` (mesma versão do SDK de `C:\Automacao\Ferramentas\flutter`).
  2. Passos: `flutter pub get` → `flutter analyze lib test` → `flutter test`.
  3. Build de release **não** vai para o CI (chave `.jks` fica só na máquina) — CI só valida.
  4. Proteger `main`: merge só com CI verde.
- **Se não houver remoto:** *hook* `pre-push`/`pre-commit` local chamando `Executar-Validar-Projeto.bat`.
- **Pronto quando:** commit que quebra teste é bloqueado automaticamente.

### 6. Distribuição e atualização automática do APK
- **Como (em ordem de preferência):**
  1. **Intune/MDM da empresa**: publicar como app de linha de negócio, atualização forçada.
  2. **Google Play privada (Managed Google Play)**: conta de desenvolvedor da MSGÁS, publicar como app privado da organização.
  3. **Mínimo viável**: no app, ao abrir, consultar um arquivo `versao.json` (SharePoint/servidor interno) e, se houver versão maior, mostrar "Atualização obrigatória" com link do APK.
- **Pronto quando:** técnico em versão antiga é avisado/atualizado sem você mandar arquivo.

### 7. Quebrar os arquivos gigantes + gerência de estado
- **Por que:** arquivos de 40–60 KB e ~290 `setState` → bugs de estado e lentidão para evoluir.
- **Alvos (maiores primeiro):** `os_movel_card.dart` (61 KB), `medidas_rds_screen.dart`, `medidas_rds_service.dart`, `os_movel_screen.dart`, `configuracoes_screen.dart`, `abrir_os_form.dart`, `os_clock_repository.dart`.
- **Como (um arquivo por versão, nunca vários juntos):**
  1. **Antes**: escrever testes de caracterização do comportamento atual (widget test do card/tela).
  2. Extrair widgets visuais para arquivos próprios (`*_secao_*.dart`), sem mudar lógica.
  3. Extrair a lógica para um *controller* por feature (`ValueNotifier`/`ChangeNotifier` — sem lib nova; ou Riverpod se aprovado no PLANO).
  4. Rodar gate a cada extração; meta: nenhum arquivo > 25 KB.
  5. Guardrail novo `ARQ-10`: teste que falha se algum arquivo de `lib/` passar de 30 KB.
- **Pronto quando:** guardrail ARQ-10 verde e testes de caracterização intactos.

### 8. Testes de tela e de ponta a ponta
- **Como:**
  1. **Widget tests** dos 3 fluxos críticos: concluir estação de rota (com gate de lacre), troca de lacre (sheet completa), lançamento RDS → enviados.
  2. Usar o `FakeIfsGateway` já existente + `SharedPreferences.setMockInitialValues`.
  3. **integration_test** (pasta `integration_test/`) rodando em emulador Android: login simulado → abrir OS → ponto → concluir.
  4. Meta: relação teste/código de 25% → 35%.
- **Pronto quando:** os 3 fluxos têm teste de tela e 1 E2E roda em emulador.

### 9. Pausar/Continuar no MWO
- **Como:** repetir o método que resolveu o ponto: no navegador como técnico, ler `$metadata` de `MaintEngApp` procurando ações `Custom*Pause*`/`Suspend`; testar em OS de teste com releitura do `Objstate`; implementar com fallback; teste de regressão (BUG novo no catálogo).

---

## 🟡 FASE 3 — Evolução (mês 2)

### 10. Acessibilidade mínima (uso com luva/sol)
- **Como:**
  1. Botões principais com alvo ≥ 48 dp e `Semantics(label:)` em ícones sem texto.
  2. Testar com fonte do sistema em 1,3× e 1,5× (nada cortado/sobreposto).
  3. Contraste AA nos status (verde/amarelo/vermelho) — usar ícone + texto, nunca só cor.
  4. Widget test com `tester.binding.platformDispatcher.textScaleFactorTestValue = 1.5`.
- **Pronto quando:** fluxos críticos usáveis em fonte 1,5× e com TalkBack.

### 11. Design system interno
- **Como:** consolidar em `lib/core/ui/` os componentes repetidos (cartão de status, checklist de etapas, diálogo de confirmação, botão de ação de campo); trocar usos aos poucos; documentar no README.

### 12. Observabilidade de frota
- **Como:** com o item 2 pronto, painel com: versão por técnico, jobs na fila/DLQ por aparelho, taxa de erro por módulo. Pode alimentar o `Dashboard_Operacional_CGR` existente.

### 13. Reduzir risco de dono único
- **Como:** `docs/ONBOARDING.md` (como instalar SDK, rodar gate, compilar, onde estão chave e liberações IFS); manter handoffs por versão; ter um 2º revisor humano para PLANO.

### 14. Repertório "Template de App Flutter MSGÁS"
- **Como:** em `repertorios/template_flutter_msgas/`: `flutter create`, `.bat` de validar/compilar, assinatura, `core/` (network IFS, cofre, sync, logger), guardrails ARQ/SEC e AGENTS.md modelo.

### 15. Limpeza de dados de teste no IFS
- **Como (login escritório, com confirmação):** OS 38472 (tarefa 214913 — escritório decide reportar/finalizar), lacres 9999xxxx (sucatear após testes), medições de teste na RQJ-002.

---

## Ordem resumida

| # | Item | Fase | Esforço |
|:-:|---|:-:|:-:|
| 1 | Commit + tag | 🔴 | 1 h |
| 2 | Crash report | 🔴 | 1 dia |
| 3 | Liberações IFS lacre | 🔴 | depende da TI |
| 4 | Compilar/distribuir atual | 🔴 | 1 h |
| 5 | CI | 🟠 | ½ dia |
| 6 | Atualização automática | 🟠 | 1–3 dias |
| 7 | Fatiar arquivos + estado | 🟠 | 2–3 semanas (incremental) |
| 8 | Widget/E2E tests | 🟠 | 1 semana |
| 9 | Pausar MWO | 🟠 | 1 dia |
| 10 | Acessibilidade | 🟡 | 3 dias |
| 11 | Design system | 🟡 | contínuo |
| 12 | Painel de frota | 🟡 | 2 dias |
| 13 | Onboarding | 🟡 | ½ dia |
| 14 | Template repertório | 🟡 | 1 dia |
| 15 | Limpeza IFS | 🟡 | 1 h |
