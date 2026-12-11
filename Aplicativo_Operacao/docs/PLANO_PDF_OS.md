# Plano de Implementação — Upload Opcional de PDF com Renomeação (`CA-79` / `v3.10.7`)

## 1. Objetivo
Permitir anexar arquivos `.pdf` **opcionais** em **qualquer OS** (com destaque visual em **0800** e **Acompanhamento Emergencial**), exibindo o tamanho do arquivo com recomendação de até **15 MB** e permitindo **renomear** o documento antes de enviar ao Docman do IFS10 (`DocumentHome.svc`, `DocClass = 'PDF'`).

## 2. Arquitetura e Arquivos
1. **Nativo Android (`MainActivity.kt`):**
   - Adicionar método `escolherPdfNativo` no canal `br.com.msgas.placas/camera` usando `Intent.ACTION_OPEN_DOCUMENT` (`application/pdf`), copiando o stream para cache temporário e retornando `{path, nomeOriginal, tamanhoBytes}`, com `suprimirPipPorIntentExterno = true`.
   - Zero novas dependências no `pubspec.yaml`.
2. **Domínio & Storage (`sync_job.dart`, `media_local_store.dart`, `os_movel_models.dart`):**
   - Adicionar `SyncJobTipo.pdfOs` (prioridade `42`, estratégia `idempotentePorEtapaOuNota`).
   - Preservar cópia local do PDF em `MediaLocalStore` para envio offline resiliente.
3. **Camada IFS10 (`os_document_repository.dart` + `os_movel_service.dart` + `app_sync_runner.dart`):**
   - Criar `lib/features/os_movel/data/os_document_repository.dart` (~160 linhas) executando o fluxo oficial `DocumentHome.svc`:
     1. `CreateAndConnect` (`DocClass: 'PDF'`, `LuName: 'ActiveSeparate'` ou `'JtTask'`, `KeyRef: 'WO_NO=<wo>^'`, `DocTitle: <nomeRenomeado>`, `CreateFileRef: 'TRUE'`, `LanguageCode: 'bp'`).
     2. Upload binário (`FileData`) para `EdmFileReferenceArray(..., DocType='ORIGINAL', FileNo=1)/FileData`.
     3. `SetUserFileName` gravando `<nomeRenomeado>.pdf`.
     4. Tratamento explícito de 403 (sem `DocumentHome`) e erros recuperáveis offline (enfileiramento em `SyncJobTipo.pdfOs`).
4. **UI (`os_pdf_anexo_dialog.dart`, `os_movel_card.dart`, `os_movel_card_acoes_part.dart`, `os_rota_card.dart`):**
   - Criar diálogo de pré-envio com: nome atual, campo editável **`Nome do PDF no IFS10 *`** (até 250 chars, preservando acentos/espaços), badge com tamanho (`MB`) e aviso amarelo se `> 15 MB` (*"Recomendado até 15 MB no 4G — deseja enviar mesmo assim?"*), mantendo o envio sempre **opcional**.
   - Botão **`Anexar PDF`** disponível em todas as OS (`OsMovelCard` e `OsRotaCard`), **destacado visualmente** (borda/cor e selo `Recomendado`) quando `is0800` ou `isAcomp`.
5. **Testes (`hotfix_pdf_os_v3_10_7_test.dart`, `arquitetura_seguranca_guard_test.dart`):**
   - Testes unitários de `CreateAndConnect` + `FileData` + `SetUserFileName` + fallback offline `SyncJobTipo.pdfOs` + validação de renomeação e alerta `> 15 MB`.

## 3. Riscos & Dependências
- **Permissão `DocumentHome`:** hoje `MSG_TEC_AURENA` não possui `DocumentHome` (apenas `MSG_FULL` possui). Sem essa concessão na role `MSG_TEC_AURENA`, usuários padrão receberão `403` ao enviar PDF via `DocumentHome.svc` (o app tratará com mensagem clara sem perder o arquivo).
- **Trava G7:** incremento de versão para `3.10.7+49` na compilação após validação.
