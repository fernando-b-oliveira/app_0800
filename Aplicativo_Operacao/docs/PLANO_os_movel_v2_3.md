# PLANO — Evolução do Módulo `os_movel`, Validação Estrita e Formatação CRLF (v2.3.0)

Data: 24/11/2026 · Base: [SPEC_os_movel_v2_3.md](file:///C:/Projetos/Aplicativo_Operacao/Flutter/docs/SPEC_os_movel_v2_3.md)

---

## 1. Política de Segurança / Backups
Como `C:\Projetos\Aplicativo_Operacao\Flutter` não utiliza Git, antes de alterar qualquer arquivo existente na Fase 4 será copiado o estado original para `backup/<arquivo>_2026-11-24_v2_3_os_movel.<ext>`.

---

## 2. Arquitetura e Arquivos Envolvidos

### A serem modificados (somente após aprovação explícita do usuário)
1. **`lib/features/os_movel/domain/formatar_falha_campo.dart`**
   - Definir `kOcorrencias0800` (as 9 opções exatas do módulo do painel), `kSituacoesAcomp` e `kRotulosEstadoExecPt` (tradução PT-BR dos status de execução + cor/rótulo).
   - Implementar `ehHoraValida(String? h)` validando rigorosamente `HH:mm` (`00:00`–`23:59`).
   - Implementar `ResultadoValidacaoCampo` + `validarFinalizacaoOsCampo(...)` retornando `{ bool valido, Set<String> chavesFaltantes, List<String> mensagens }`, cobrindo: pontos/horários (`HH:mm` ou `"Não tem"`), técnico obrigatório, campos `0800`, campos `Acompanhamento`, relato obrigatório e bloqueio de `"Não tem"` no relato quando `Ocorrência == "Outros"`.
   - Reescrever `montarTextoFalhaCampo(...)` usando `\r\n` (CRLF), **1 informação por linha** em seções organizadas, e limpando com idempotência tanto `=== REGISTRO DE CAMPO (DISPOSITIVO MÓVEL) ===` quanto `REGISTRO DE CAMPO (DISPOSITIVO MÓVEL)`.

2. **`lib/features/os_movel/data/os_movel_service.dart`**
   - Adicionar `adicionarTarefaExtraNaOs(...)` usando `_reqCascata` (`WorkTaskHandling.svc/JtTaskSet` -> `MaintEngApp.svc/JtTaskSet`), permitindo ao técnico incluir tarefas adicionais em campo.
   - Adicionar `salvarRascunhoParcialNoIFS(...)` para persistir `ErrDescrLo` em andamento via `PATCH` sem concluir a OS ainda.

3. **`lib/features/os_movel/presentation/os_movel_screen.dart`**
   - Persistir e restaurar automaticamente os rascunhos de preenchimento em `SharedPreferences` (`os_movel_rascunhos_<resourceId>`), evitando perda de dados ao fechar o app.
   - Adicionar barra de busca rápida no topo da aba `Minhas OS` (filtra por nº OS, título ou local).
   - Aprimorar layout das sub-abas `Celular / Todas / Fim` com contadores claros e pull-to-refresh.

4. **`lib/features/os_movel/presentation/os_movel_card.dart`**
   - **Redesign visual e intuitivo:**
     - Card com borda lateral colorida indicativa de status/tipo, badge de status em português (`Atribuído`, `Em Rota`, `No Local`, `Em Atendimento`, `Concluído`), indicadores rápidos (`X/4 pontos`, `📷 N`) e setas `▲`/`▼` de priorização.
     - Barra de ações rápidas em 1 toque no card aberto: `🗺️ Rota no Maps`, `💾 Salvar Parcial`, `📋 Copiar Resumo` e `📷 Foto`.
     - Timeline visual dos 4 pontos com `showTimePicker`, botão rápido `Agora` e opção `Não tem` por ponto, além de botão único destacado do próximo passo.
     - Bloco `0800` com `showDatePicker`, `showTimePicker` (`Hora da Chamada` + `Agora` + `Não tem`), `Local` (`CGR`/`TLG`/`CRB`) e seletor oficial das 9 `kOcorrencias0800` com aviso e obrigatoriedade automática no relato quando `Outros` for escolhido.
     - Bloco `Acompanhamento` com `Data`, `Empresa`, `Endereço`, `Situação` e `Estágio do Serviço` (`S_DANO` / `C_DANO`).
     - Destaque visual (`borda vermelha/âmbar`) em cada campo pendente retornado por `validarFinalizacaoOsCampo(...)`, bloqueio com modal de pendências caso falte algum dado e **Modal de Revisão Final** com prévia do texto formatado antes da confirmação do `WORKDONE`.
     - Bloco `Tarefas da OS` com botão **`➕ Adicionar Tarefa Extra`**, prévia em miniatura das fotos anexadas, sinalização de falha e abertura de OS derivada.

5. **`lib/features/os_movel/presentation/abrir_os_form.dart`**
   - Alinhar os atalhos rápidos do `0800` com as ocorrências oficiais do módulo do painel.

6. **`lib/main.dart`**
   - Renomear no menu da `AppBar` `'Placas (Módulo Separado)'` para `'Placas'` e `'Medidas RDS (Estações)'` para `'Medidas RDS'`.
   - Persistir `ultimo_modulo_ativo` em `SharedPreferences` ao trocar de módulo e restaurá-lo automaticamente ao abrir/autenticar no app.

7. **`Executar-Compilar-Flutter.bat`**
   - Definir `JAVA_HOME=C:\Program Files\Microsoft\jdk-17.0.21.102-hotspot` e incluir `%JAVA_HOME%\bin` no `PATH` antes de invocar o Flutter build.

8. **`test/os_movel_test.dart` e `test/widget_test.dart`**
   - Expandir `os_movel_test.dart` para cobrir `\r\n`, 1 informação por linha, validação estrita (campos vazios, horas inválidas, `"Não tem"`, `"Outros"` exigindo relato) e catálogo das 9 ocorrências.
   - Corrigir `test/widget_test.dart` para validar `'MSGÁS Placas'`.

9. **`CHANGELOG.md` e `docs/TAREFAS_os_movel_v2_3.md`**
   - Criar `TAREFAS_os_movel_v2_3.md` na Fase 3 (após aprovação deste plano) e atualizar `CHANGELOG.md` na v2.3.0.

---

## 3. Riscos e Mitigações
- **Restrições de permissão em `MSG_TEC_AURENA`:** todas as novas chamadas (`adicionarTarefaExtraNaOs` e `salvarRascunhoParcialNoIFS`) usarão `_reqCascata` priorizando projeções `Granted: true` (`WorkTaskHandling.svc`, `MaintEngApp.svc`), nunca projeções administrativas exclusivas como primeira tentativa.
- **Perda acidental de layout no IFS Desktop EE:** o uso de `\r\n` e ausência de agrupamentos com `|` na mesma linha garantem leitura limpa linha a linha tanto no Enterprise Explorer quanto no Aurena Web; será coberto por teste unitário dedicado.
- **Complexidade visual no celular:** manter ações secundárias/avançadas organizadas em blocos colapsáveis, preservando um fluxo principal linear (`Pontos` -> `Dados 0800/Acomp` -> `Relato/Foto` -> `Revisar e Finalizar`).
- **Regressão em telas/testes já validados:** manter `os_movel_test.dart` e `medidas_rds_test.dart` 100% compatíveis e atualizar testes que ainda esperam o marcador antigo apenas conforme especificado na `SPEC`.
