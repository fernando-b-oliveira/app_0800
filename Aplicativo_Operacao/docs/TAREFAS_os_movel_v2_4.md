# TAREFAS — Pontos Locais Editáveis, Horários Exatos no IFS10 e Redesign Visual Pro (v2.4.0)

Data: 24/11/2026 · Referências: [SPEC_os_movel_v2_4.md](file:///C:/Projetos/Aplicativo_Operacao/Flutter/docs/SPEC_os_movel_v2_4.md) · [PLANO_os_movel_v2_4.md](file:///C:/Projetos/Aplicativo_Operacao/Flutter/docs/PLANO_os_movel_v2_4.md)

---

## Checklist Incremental

- [x] **T1 — Limpeza exclusiva das OS de teste móvel de `FERNANDOA.ESTAGIO` (`38235` e `38221`):** Dispensada por instrução explícita do usuário (*"nao apaga nada nao so faz a melhoras que eu te pedi no app"*); 100% das OS preservadas.
- [x] **T2 — Backups de segurança (`backup/`):** Preservar cópias datadas (`*_2026-11-24_v2_4.*`) de todos os arquivos que serão modificados.
- [x] **T3 — Domínio (`formatar_falha_campo.dart`):** Implementar `proximoPontoSequencial` 100% guiado por rascunho local, `converterDataHoraLocalParaIsoIfs`, `resolverSequenciaCronologicaIso` (com suporte a virada de meia-noite) e `montarPatchDatasTarefa` (`FixedStart`, `ActualStart`, `ActualFinish` e campos `ACOMP`).
- [x] **T4 — Serviço IFS (`os_movel_service.dart`):** Implementar `aplicarPatchDatasTarefaNoIFS` (com fallback por blocos) e `sincronizarHorariosEConcluirNoIFS` (`Accept` -> `CustomTravel` -> `CustomStartWork` -> `CustomCompleteWork` + `ErrDescrLo` CRLF + `WORKDONE`), além de atualizar `salvarRascunhoParcialNoIFS`.
- [x] **T5 — Redesign Visual "Field Ops Pro" (`main.dart`, `os_movel_screen.dart`, `os_movel_card.dart`, `abrir_os_form.dart`):**
  - Barra rápida de módulos em pílulas em 1 toque (`📍 Placas` | `📱 OS Móvel` | `📊 Medidas RDS`);
  - Batida de ponto 100% local/reversível com feedback tátil, botão limpar ponto (`✕`) e painel rápido **"⚡ Preencher / Revisar Todos os Horários"**;
  - Seletores visuais em chips (`Local`, `Estágio`, `Ocorrências 0800` com ícones) e cards de alto contraste;
  - Modal Final de Confirmação exibindo Linha do Tempo dos Horários (com botão de ajuste imediato) + Prévia exata do `ErrDescrLo` + progresso visual passo a passo ao gravar no IFS.
- [x] **T6 — Testes Automatizados e Análise Estática:** Expandir `test/os_movel_test.dart`, validar `flutter analyze --no-pub lib test` (0 erros) e `flutter test` (100% de aprovação).
- [x] **T7 — Build Release `v2.4.0` e Documentação:** Atualizar `pubspec.yaml` (`2.4.0+5`), `CHANGELOG.md`, compilar `flutter build apk --release --no-pub` com `JDK 17.0.21.102-hotspot` e publicar em `dist\MSGAS_Placas_Flutter.apk`.
