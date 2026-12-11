# TAREFAS — Evolução do Módulo `os_movel` e UX Geral (v2.3.0)

Data: 24/11/2026 · Base: [PLANO_os_movel_v2_3.md](file:///C:/Projetos/Aplicativo_Operacao/Flutter/docs/PLANO_os_movel_v2_3.md)

---

- [ ] **T1 — Backups prévios:** Salvar cópia dos arquivos que serão modificados em `backup/*_2026-11-24_v2_3_os_movel.*`.
- [ ] **T2 — Domínio `formatar_falha_campo.dart`:**
  - [ ] Adicionar `kOcorrencias0800` (9 opções oficiais do painel), `kSituacoesAcomp` e `kRotulosEstadoExecPt`.
  - [ ] Implementar `ehHoraValida(String?)` e `validarFinalizacaoOsCampo(...)` bloqueando finalização com campos/pontos vazios sem `"Não tem"`, horas inválidas ou `"Outros"` sem relato.
  - [ ] Reescrever `montarTextoFalhaCampo(...)` com 1 informação por linha e separador `\r\n` (CRLF), mantendo idempotência com o marcador antigo e novo.
- [ ] **T3 — Serviço `os_movel_service.dart`:**
  - [ ] Adicionar `salvarRascunhoParcialNoIFS(...)` (`PATCH ErrDescrLo` em cascata).
  - [ ] Adicionar `adicionarTarefaExtraNaOs(...)` (`POST JtTaskSet` em cascata).
- [ ] **T4 — Tela `os_movel_screen.dart` e Formulário `abrir_os_form.dart`:**
  - [ ] Persistência automática de rascunhos em `SharedPreferences` (`os_movel_rascunhos_<resourceId>`).
  - [ ] Barra de busca rápida de OS na aba `Minhas OS`.
  - [ ] Alinhar atalhos rápidos de `abrir_os_form.dart` com `kOcorrencias0800`.
- [ ] **T5 — Card `os_movel_card.dart` (Redesign e Validação Estrita):**
  - [ ] Cabeçalho com barra lateral colorida, badge de status em PT-BR e indicadores (`X/4 pontos`, `📷 N`).
  - [ ] Ações rápidas: `🗺️ Rota no Maps`, `💾 Salvar Parcial`, `📋 Copiar Resumo` e `📷 Foto`.
  - [ ] Seletores nativos de hora (`showTimePicker` + botão `Agora` + `Não tem`) para os 4 pontos e `Hora da Chamada`.
  - [ ] Dropdown oficial `kOcorrencias0800` com destaque e obrigatoriedade no relato ao selecionar `Outros`.
  - [ ] Destaque de campos faltantes, bloqueio com modal de pendências e modal de revisão final antes do `WORKDONE`.
  - [ ] Seção de Tarefas com botão `➕ Adicionar Tarefa Extra` e prévia das fotos anexadas.
- [ ] **T6 — `main.dart`, `Executar-Compilar-Flutter.bat` e Testes:**
  - [ ] Renomear `'Placas (Módulo Separado)'` -> `'Placas'` e `'Medidas RDS (Estações)'` -> `'Medidas RDS'`.
  - [ ] Persistir e restaurar `ultimo_modulo_ativo` em `SharedPreferences`.
  - [ ] Atualizar `Executar-Compilar-Flutter.bat` com `JAVA_HOME=C:\Program Files\Microsoft\jdk-17.0.21.102-hotspot`.
  - [ ] Atualizar `test/widget_test.dart` e expandir `test/os_movel_test.dart`.
- [ ] **T7 — Validação, Build e Restauração da OS 38221:**
  - [ ] Rodar `flutter analyze` e `flutter test`.
  - [ ] Compilar APK Release em `dist\MSGAS_Placas_Flutter.apk`.
  - [ ] Restaurar a OS 38221 no IFS10 via API.
  - [ ] Atualizar `CHANGELOG.md` e marcar todas as tarefas como concluídas.
