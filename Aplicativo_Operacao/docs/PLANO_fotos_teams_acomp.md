# PLANO — Fotos Exclusivas na OS, Envio ao Teams e Acompanhamento Emergencial (`v2.10.0+18`)

## Arquitetura da Solução
1. **Camada Nativa Android (`AndroidManifest.xml`, `MainActivity.kt` e `CofreDispositivoService`):**
   - Declarar `<package android:name="com.microsoft.teams" />` e intents `SEND` / `SEND_MULTIPLE` em `<queries>` para compatibilidade Android 11+.
   - Expor `salvarFotoLocalOs` (persistência permanente em `filesDir/fotos_os/OS_<woNo>_foto_<itemId>.<ext>`) e `compartilharParaTeams` (cópia do texto em `ClipboardManager`, geração de URIs seguros com `FileProvider` e dispatch para `com.microsoft.teams` com fallback chooser).
2. **Camada de Domínio (`formatar_falha_campo.dart`):**
   - Enum `ModoAberturaOs` (`chamado0800`, `acompEmergencial`, `generica`).
   - Parâmetro opcional `modoAcompEmergencial` em `formatarDiretrizNovaOs`, `validarDiretrizOs` e builders de payload.
   - Função pura `detectarTipoAtendimentoInicial` eliminando falso positivo de `"emerg"` quando a OS é de Acompanhamento sem `"0800"`.
3. **Camada de Serviço IFS10 (`os_movel_service.dart`):**
   - `enviarFotoParaOsETarefa` reescrita para operar nas projeções válidas em `MSG_TEC_AURENA` (`TechPortalTaskExecution.svc`, `WorkTaskHandling.svc`, `ReportInWorkOrderHandling.svc`, `WorkTaskExecutionHandling.svc`), vinculando **somente em `WorkOrder` (`WO_NO=...^`)**, com fallback JSON `base64url` para `MediaObject` e persistência local da foto.
   - `criarNovaOsComTarefas` e `_criarOsViaTechPortal` com suporte a `modoAcompEmergencial` e `priorityId`.
4. **Camada de Apresentação (`abrir_os_form.dart`, `os_movel_screen.dart`, `os_movel_card.dart`):**
   - Remoção completa do campo `ID do Objeto / TAG (opcional)` em `AbrirOsForm` e adição do 3º modo superior **`Acomp. Emergencial`** com atalhos e callback rico (`onOsCriadaComContexto`).
   - Pré-configuração imediata do rascunho de Acompanhamento ao criar a OS em `OsMovelScreen`.
   - Persistência de `ultimoTextoEnviado`, ampliação de miniatura das fotos, modal pós-conclusão com CTA **`Enviar para o Teams`** e botão fixo **`Enviar Teams`** na barra de ações na aba `Serv. Concl.` em `OsMovelCard`.

## Riscos e Mitigações
- **Teams ignorar `EXTRA_TEXT` em `ACTION_SEND_MULTIPLE`:** cópia automática do texto para a área de transferência antes do `startActivity`, avisando o técnico.
- **Remoção de imagens do cache temporário do Android:** cópia imediata da foto selecionada para `filesDir/fotos_os/`.
- **Diferença de upload binário vs OData `Edm.Binary`:** tentativa stream `application/octet-stream` seguida de fallback JSON `base64url` em `MediaItemSet(ItemId=...)`.
