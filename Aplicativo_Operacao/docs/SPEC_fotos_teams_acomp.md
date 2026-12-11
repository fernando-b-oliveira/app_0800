# SPEC — Fotos Exclusivas na OS (`MSG_TEC_AURENA`), Envio para Microsoft Teams e Acompanhamento Emergencial

Data: 27/11/2026 · Projeto: `C:\Projetos\Aplicativo_Operacao\Flutter`

---

## 1. Problema
1. **Anexo de fotos falhando no perfil técnico (`MSG_TEC_AURENA`):** O fluxo anterior em `enviarFotoParaOsETarefa` tentava consultar/subir `MediaItemSet` em `MaintEngApp.svc` (HTTP `500`) e `MediaPanel.svc` (HTTP `403 Insufficient privileges`), além de criar vínculo secundário na tarefa (`JtTask`). Para o perfil do técnico (`ADEMIR`), fotos devem ser vinculadas exclusivamente à **Ordem de Serviço (`WorkOrder`, `WO_NO=<woNo>^`)**.
2. **Compartilhamento manual no Microsoft Teams:** Após finalizar um atendimento `0800` ou de `Acompanhamento`, o técnico precisa copiar o relato gerado e anexar cada foto manualmente no Teams.
3. **Abertura rápida de Acompanhamento Emergencial e limpeza de TAG:** A tela `Abrir OS` ainda mostra o campo `ID do Objeto / TAG (opcional)` (desnecessário para campo rápido) e não possui seletor superior dedicado ao modo **Acompanhamento Emergencial**.

---

## 2. Objetivo
Permitir ao técnico (`MSG_TEC_AURENA` / `ADEMIR`) anexar fotos diretamente na **Ordem de Serviço (`WorkOrder`)**, abrir novas OS em modo **`Acomp. Emergencial`** (sem campo TAG e já pré-configuradas como Acompanhamento em `Minhas OS`) e enviar a descrição idêntica da OS acompanhada de todas as fotos anexadas para o **Microsoft Teams** imediatamente após concluir ou na aba `Serv. Concl.`.

---

## 3. Entradas e Saídas
- **Entradas:**
  - Fotos selecionadas pela câmera ou galeria (`ImagePicker`).
  - Formulário `Abrir OS` (`0800 Emergência`, `Acomp. Emergencial` ou `OS Genérica`).
  - Atendimento preenchido em campo no `OsMovelCard` e resumo gerado por `montarTextoFalhaCampo(...)`.
- **Saídas:**
  - Registro `MediaItem` criado via `CreateAndConnectMedia` / `AssistantCreateAndConnectMedia` (`LogicalUnitName: 'WorkOrder'`, `KeyRef: 'WO_NO=<woNo>^'`) e binário enviado via `TechPortalTaskExecution.svc` / `WorkTaskHandling.svc` / `ReportInWorkOrderHandling.svc` / `WorkTaskExecutionHandling.svc`.
  - Cópia permanente da foto em `filesDir/fotos_os/OS_<woNo>_foto_<itemId>.jpg` para miniaturas e envio ao Teams.
  - Intent nativo Android direcionado para `com.microsoft.teams` (`ACTION_SEND` / `ACTION_SEND_MULTIPLE` via `FileProvider`) + texto copiado automaticamente para a área de transferência.

---

## 4. Regras de Negócio
1. **Anexo Exclusivo na Ordem de Serviço (`WorkOrder`):**
   - Criar e conectar mídia usando somente `LogicalUnitName = 'WorkOrder'` (ou `LuName = 'WorkOrder'`) e `KeyRef = 'WO_NO=<woNo>^'`.
   - **Proibido** vincular foto em `JtTask` (`TASK_SEQ=...`).
   - Priorizar endpoints válidos no perfil `MSG_TEC_AURENA` (`TechPortalTaskExecution.svc/CreateAndConnectMedia`, `WorkTaskHandling.svc/AssistantCreateAndConnectMedia`, `ReportInWorkOrderHandling.svc/AssistantCreateAndConnectMedia`, fallback `MaintEngApp.svc/CreateAndConnectMedia`) e upload binário cru (`Uint8List`) em `PATCH <svc>/MediaItemSet(ItemId=<id>)/MediaObject` (fallback `PUT`) com `Content-Type: application/octet-stream`, `Content-Length`, `If-Match: <etag>`, **`X-IFS-Content-Disposition: filename=<base64url com padding '='>`** e tokens XSRF/CSRF da sessão (`TechPortalTaskExecution.svc` -> `WorkTaskHandling.svc` -> `ReportInWorkOrderHandling.svc` -> `WorkTaskExecutionHandling.svc`).
   - Proibido usar fallback JSON em `PATCH MediaItemSet(ItemId=...)` com `MediaObject` em Base64 (que retornava HTTP 200 gravando apenas metadados e deixando `MediaObject` e `MediaThumb` nulos no banco).
   - Verificação obrigatória pós-upload no servidor (`GET .../MediaThumb` ou `GET .../MediaObject/$value` com HTTP `200` e tamanho `> 16` bytes) antes de confirmar sucesso ao técnico.
   - Nomeação limpa para arquivos temporários do picker (`scaled_*` / `image_picker*` / `CAP*` -> `OS_<woNo>_<AAAAMMDD>_<HHmmss>.<ext>`, exibição `OS_<woNo>_<HH>h<mm>m<ss>`).
   - Salvar cópia permanente local em `filesDir/fotos_os/`.
2. **Abertura `Acomp. Emergencial` e Remoção de TAG:**
   - Campo `ID do Objeto / TAG (opcional)` removido de `AbrirOsForm` (envio sempre sem TAG).
   - Seletor superior com 3 modos: `0800 Emerg.` | `Acomp. Emerg.` | `Genérica`.
   - Modo `Acomp. Emergencial`: prefixo automático `"Acomp. Emergencial - "` (máx. 60 chars, bloqueia `"teste"`), `WorkTypeId = 'ACOMP'`, `PriorityId = '2'`, atalhos de situação (`Acompanhamento`, `Ligação de Água`, `Reparo de rede de água`, `Obra de terceiros`) e pré-marcação automática como **`isAcomp = true` e `is0800 = false`** em `Minhas OS`.
   - Mantém integralmente a governança `criadaNoApp` (`Editar Diretriz`, `Cancelar OS`, `Anexar Foto`).
3. **Compartilhamento no Microsoft Teams:**
   - Utiliza exatamente o mesmo texto enviado em `ErrDescrLo` (`ultimoTextoEnviado` ou `montarTextoFalhaCampo`).
   - Copia o texto automaticamente para o `Clipboard` e dispara Intent Android nativo com `com.microsoft.teams` e todas as fotos locais existentes via `FileProvider` (fallback chooser caso Teams não esteja instalado).
   - O botão **Enviar para o Teams** aparece:
     1. No diálogo exibido **logo após concluir a OS** (`Serviço Concluído`);
     2. Como ação fixa **`Enviar Teams`** no topo do card dentro da aba **`Serv. Concl.`**.

---

## 5. Casos de Aceite
| Caso | Entrada | Saída Esperada |
|---|---|---|
| CA01 | Anexar foto na OS em campo como `ADEMIR` (`MSG_TEC_AURENA`) | Cria `MediaItem` vinculado somente a `WorkOrder` (`WO_NO=<woNo>^`), envia binário via `TechPortalTaskExecution`/`WorkTaskHandling`/`ReportInWorkOrderHandling`, sem vínculo em `JtTask`, salvando cópia local em `filesDir/fotos_os/` |
| CA02 | Tela `Abrir OS` | Campo `ID do Objeto / TAG (opcional)` não existe; seletor exibe `0800 Emerg.`, `Acomp. Emerg.` e `Genérica` |
| CA03 | Modo `Acomp. Emergencial` com diretriz `"Obra Rua Bahia"` | Diretriz formatada como `"Acomp. Emergencial - Obra Rua Bahia"` (`<= 60` chars), `WorkTypeId = 'ACOMP'`, `PriorityId = '2'`, bloqueia `"teste"` |
| CA04 | Card com título `"Acomp. Emergencial - Obra Rua Bahia"` em `Minhas OS` | `detectarTipoAtendimentoInicial` marca `isAcomp = true` e `is0800 = false` (sem falso positivo por `Emergencial`), liberando `Editar Diretriz` / `Cancelar OS` / `Foto` |
| CA05 | Concluir OS (`0800` / `Acomp. Emergencial`) com 2 fotos anexadas | Exibe modal de conclusão com botão `Enviar para o Teams`; ao tocar, copia texto idêntico ao `ErrDescrLo` e abre `com.microsoft.teams` via `ACTION_SEND_MULTIPLE` com os 2 arquivos |
| CA06 | Visualizar OS na aba `Serv. Concl.` | Exibe botão `Enviar Teams` na barra superior do card reenviando texto idêntico + fotos preservadas |
| CA07 | Suíte estática e testes unitários `v2.10.0` | `flutter analyze` com 0 errors/warnings e 100% dos testes passando |
| CA08 | Anexar foto da câmera/galeria (`scaled_*.jpg`) na OS como `ADEMIR` e concluir (`OS #38307` / `ItemId=42876`) | Envia bytes crus (`Uint8List`) com `X-IFS-Content-Disposition` (Base64URL com padding `=`), `Content-Length`, `If-Match` e valida `MediaThumb`/`MediaObject/$value` no IFS10; foto abre normalmente no IFS Enterprise Explorer com miniatura e "Visualizar Imagem" habilitado |

---

## 6. Fora de Escopo
- Envio automático via Webhook HTTP / Power Automate de canal fixo.
- Redesign da OS de Rota e Medidas RDS embutido (`OS #38184`).

---

## 7. Ambiente
- Flutter SDK (`C:\Automacao\Ferramentas\flutter\bin\flutter.bat`, `--no-pub`), Android SDK e JDK 17 sem novas dependências externas no `pubspec.yaml`.
