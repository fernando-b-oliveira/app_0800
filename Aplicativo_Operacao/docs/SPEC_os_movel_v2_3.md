# SPEC — Evolução do Módulo `os_movel`, Validação Estrita e Formatação 1 Linha por Informação (v2.3.0)

Data: 24/11/2026 · Projeto: `C:\Projetos\Aplicativo_Operacao\Flutter`

---

## 1. Problema
1. **Finalização permitida sem preenchimento obrigatório:** Ao finalizar uma OS no módulo `OS Dispositivo Móvel`, o aplicativo permite concluir (`WORKDONE`) mesmo com campos obrigatórios vazios ou sem marcar `"Não tem"`, além de aceitar entrada livre/inválida nos campos de hora (`Hora da Chamada` e pontos de campo).
2. **Formatação quebrada no IFS Desktop (`ErrDescrLo` / `Descr. da Falha`):** A descrição gravada junta múltiplos campos na mesma linha com `|` e usa apenas `\n` (LF), fazendo o cliente Desktop do IFS Applications (Enterprise Explorer) colar todas as linhas juntas em um único bloco ilegível.
3. **Ocorrência `0800` sem lista oficial do painel e sem regra para `Outros`:** O campo `Ocorrência` do `0800` atualmente é texto livre, não trazendo as 9 opções oficiais do módulo do painel da extensão (`Extensao_IFS2/modulos/os/funcoes/painel/montar_blocos.js`), nem exigindo que o técnico descreva o problema no relato quando seleciona `Outros`.
4. **Rótulo e módulo inicial na AppBar:** O menu de módulos exibe `"Placas (Módulo Separado)"` (rótulo poluído) e sempre inicia no módulo `'placas'` após login/abertura, em vez de retomar o último módulo utilizado pelo técnico.
5. **Usabilidade e liberdade operacional em campo:** Rascunhos em preenchimento somem se o app fechar, os badges de status aparecem em inglês (`ASSIGNED`, `WAITINGATLOCATION`, `WORKSTARTED`), faltam atalhos práticos para o técnico em campo (busca rápida, rota no Google Maps, salvar parcial no IFS, copiar resumo, adicionar tarefa extra, prévia de fotos e tela de revisão final antes de concluir).

---

## 2. Objetivo
Aprimorar a usabilidade, visual, liberdade operacional em campo, validação estrita antes da conclusão (`WORKDONE`), abertura automática no último módulo utilizado e formatação legível de 1 informação por linha (`\r\n` CRLF) no `ErrDescrLo` do módulo `OS Dispositivo Móvel` (`app_ifs_flutter` v2.3.0), mantendo 100% de compatibilidade com os perfis `MSG_TEC_AURENA` e `FND_ADMIN`, IFS Applications Desktop/Aurena e o painel de finalização da extensão.

---

## 3. Entradas e Saídas
- **Entradas:**
  - Preferências locais persistidas em `SharedPreferences` (`ultimo_modulo_ativo`, `os_movel_rascunhos_<resourceId>`).
  - Interações do técnico em campo: seletores nativos de hora/data (`showTimePicker` / `showDatePicker`), botão rápido `Agora`, dropdown/chips de ocorrências `0800`, checkboxes `"Não tem"`, captura/seleção de fotos, campos de Acompanhamento e criação de tarefa extra.
- **Saídas:**
  - Campo `ErrDescrLo` (`Descr. da Falha`) gravado via API com **1 informação por linha** e quebra `\r\n` (CRLF).
  - Transição da OS para `WORKDONE` (Serviço Concluído) somente após aprovação completa na validação obrigatória e confirmação na prévia de revisão, deixando-a pronta para fechamento pelo painel.
  - Tarefas adicionais criadas em `JtTaskSet` quando solicitadas em campo e rascunhos locais sincronizados com `SharedPreferences`.

---

## 4. Regras de Negócio
1. **Rótulos limpos na AppBar:**
   - Exibir exatamente `'Placas'` (removendo `'(Módulo Separado)'`), `'OS Dispositivo Móvel'` e `'Medidas RDS'` (removendo `'(Estações)'`).
2. **Abertura no último módulo usado:**
   - Persistir a chave `ultimo_modulo_ativo` (`'placas' | 'os_movel' | 'medidas_rds'`) em `SharedPreferences` sempre que o técnico trocar de módulo e restaurá-la automaticamente ao inicializar/logar no app.
3. **Lista oficial de Ocorrências `0800` (idêntica ao módulo do painel):**
   - Opções fixas:
     1. `Cheiro de Gás`
     2. `Falta de Gás`
     3. `Vazamento de Gás`
     4. `Incêndio`
     5. `Pressão alterada`
     6. `Solic. Acompanhamento`
     7. `Trote`
     8. `Teste de comunicação`
     9. `Outros`
   - Quando o técnico selecionar **`Outros`**, exibir alerta visual destacando o campo **Descrição / Relato do Atendimento** e **exigir preenchimento obrigatório** do relato (bloqueando o checkbox `"Não tem"` no relato nesse cenário).
4. **Validação estrita antes de finalizar OS (`WORKDONE`):**
   - Fica **proibido finalizar** a OS se houver qualquer campo obrigatório em branco sem `"Não tem"` marcado:
     - **Pontos / Horários de Campo:** os 4 pontos (`Saída da MSGÁS`, `Chegada no Local`, `Início do Atendimento (B.O.)`, `Saída do Local / Fim`) devem possuir horário válido `HH:mm` (`00:00` a `23:59`) ou estar explicitamente marcados como `"Não tem"`; especificamente para `Chegada` e `Fim`, exigir horário válido ou marcação explícita de `"Não tem"`.
     - **Técnico:** obrigatório (não pode ficar vazio).
     - **Se `0800` marcado:** `Data` (válida), `Hora da Chamada` (`HH:mm` válido ou `"Não tem"`), `Nome do Cliente` (ou `"Não tem"`), `Autor do Chamado` (ou `"Não tem"`), `Telefone do Autor` (ou `"Não tem"`), `Local` (`CGR` / `TLG` / `CRB`) e `Ocorrência` (uma das 9 opções oficiais ou `"Não tem"`).
     - **Se `Acompanhamento` marcado:** `Data` (válida), `Empresa` (ou `"Não tem"`), `Endereço` (ou `"Não tem"`), `Situação` (`Acompanhamento`, `Ligação de Água`, `Reparo de rede de água`, `Obra de terceiros`, `Outros`) e `Estágio do Serviço` (`S_DANO` / `C_DANO`).
     - **Descrição / Relato do Atendimento:** obrigatório (ou `"Não tem"`, **exceto** quando `Ocorrência == "Outros"`, onde `"Não tem"` é bloqueado e a descrição torna-se estritamente obrigatória).
     - **Serviço Normal (nem `0800` nem `Acompanhamento`):** exigir pontos validados + Descrição / Relato preenchido (ou `"Não tem"` explícito).
   - Todos os campos de hora usam seletor nativo (`showTimePicker`) + botão rápido **`Agora`** + toggle **`Não tem`**, impedindo digitação de horários inválidos.
   - Ao tentar finalizar com pendências, destacar todos os campos faltantes com borda laranja/vermelha e exibir modal listando exatamente o que precisa ser preenchido/marcado.
   - Estando 100% válido, abrir um **Modal de Revisão Final** com a prévia exata do texto formatado antes da confirmação definitiva de **`Serviço Concluído (WORKDONE)`**.
5. **Formatação caprichada do `ErrDescrLo` (1 informação por linha + `\r\n` CRLF):**
   - Separador de linhas estritamente `\r\n` para compatibilidade com IFS Applications Desktop (EE) e Aurena Web.
   - Preservar a descrição original da OS antes do bloco gerado pelo app, removendo com idempotência tanto o marcador legado `=== REGISTRO DE CAMPO (DISPOSITIVO MÓVEL) ===` quanto o novo `REGISTRO DE CAMPO (DISPOSITIVO MÓVEL)`.
   - Estrutura de 1 informação por linha:
     ```text
     REGISTRO DE CAMPO (DISPOSITIVO MÓVEL)
     ----------------------------------------
     Técnico: <nome>
     Data: <dd/MM/yyyy>
     Tipo de Atendimento: <0800 | Acompanhamento | 0800 + Acompanhamento | Serviço Normal>

     HORÁRIOS DE CAMPO
     Saída da MSGÁS: <HH:mm | Não tem>
     Chegada no Local: <HH:mm | Não tem>
     Início do Atendimento (B.O.): <HH:mm | Não tem>
     Finalização / Saída do Local: <HH:mm | Não tem>

     DADOS DO 0800
     Hora da Chamada: <HH:mm | Não tem>
     Nome do Cliente: <valor | Não tem>
     Autor do Chamado: <valor | Não tem>
     Telefone do Autor: <valor | Não tem>
     Local: <CGR | TLG | CRB>
     Ocorrência: <opção oficial | Não tem>

     DADOS DO ACOMPANHAMENTO
     Empresa: <valor | Não tem>
     Endereço: <valor | Não tem>
     Situação: <valor>
     Tipo de Manutenção: <ACOMP>
     Estágio do Serviço: <S_DANO | C_DANO>
     Prioridade: <2>

     DESCRIÇÃO / RELATO DO ATENDIMENTO
     <relato | Não tem>
     ```
6. **Liberdade operacional em campo e interface intuitiva:**
   - Persistência automática de rascunhos por OS e por técnico em `SharedPreferences` (`os_movel_rascunhos_<resourceId>`).
   - Tradução dos badges de status para português (`Atribuído`, `Aceito`, `Em Rota`, `No Local`, `Em Atendimento`, `Concluído`) com cores e indicador visual no card.
   - Barra de busca rápida no topo da aba `Minhas OS` (filtra por nº da OS, título ou local).
   - Ações rápidas em 1 toque no card expandido: **`🗺️ Rota no Maps`**, **`💾 Salvar Parcial no IFS`**, **`📋 Copiar Resumo`**, **`➕ Nova Tarefa na OS`** e prévia em miniatura das fotos anexadas.
   - Manutenção do ambiente: fixação de `JAVA_HOME="C:\Program Files\Microsoft\jdk-17.0.21.102-hotspot"` em `Executar-Compilar-Flutter.bat` e atualização de `test/widget_test.dart` para `'MSGÁS Placas'`.

---

## 5. Casos de Aceite

| Caso | Entrada | Saída Esperada |
| :--- | :--- | :--- |
| **CA01** | Dados preenchidos de uma OS `0800` com descrição original pré-existente | `montarTextoFalhaCampo` retorna texto com `\r\n`, 1 informação por linha (sem `\|` juntando campos), preservando a descrição original sem duplicar bloco |
| **CA02** | Tentativa de finalizar OS com ponto ou campo obrigatório vazio e sem `"Não tem"` | `validarFinalizacaoOsCampo` retorna inválido com as chaves e mensagens exatas dos campos faltantes, bloqueando o envio `WORKDONE` |
| **CA03** | Entrada de hora inválida (ex.: `"99:99"` ou `"abc"`) | `ehHoraValida` retorna `false` e `validarFinalizacaoOsCampo` rejeita o campo de hora inválido |
| **CA04** | Seleção de `Ocorrência = "Outros"` no `0800` com relato vazio ou `semRelato = true` | `validarFinalizacaoOsCampo` bloqueia finalização exigindo descrição preenchida no relato |
| **CA05** | Leitura do catálogo `kOcorrencias0800` | Contém exatamente as 9 ocorrências oficiais do módulo do painel (`Cheiro de Gás` ... `Outros`) |
| **CA06** | Menu de módulos da AppBar e abertura do aplicativo | Exibe `'Placas'` (sem `'(Módulo Separado)'`), persiste `ultimo_modulo_ativo` e restaura o último módulo ao abrir/logar |
| **CA07** | Operação de campo no `OsMovelCard` | Rascunho salvo automaticamente em `SharedPreferences`, ações rápidas (`Rota`, `Salvar Parcial`, `Copiar`, `Nova Tarefa`) e modal de revisão antes do `WORKDONE` |
| **CA08** | Verificação técnica pós-implementação | `flutter analyze` com 0 erros, `flutter test` 100% passando (incluindo `widget_test.dart`, `os_movel_test.dart`, `medidas_rds_test.dart`) e APK Release compilado em `dist\MSGAS_Placas_Flutter.apk` |

---

## 6. Fora de Escopo
- Alterações na extensão do navegador (`C:\Projetos\Extensao_IFS2`).
- Encerramento definitivo (`FINISHED`) pelo celular (o celular conclui como `WORKDONE` / Serviço Concluído para conferência e fechamento final pelo painel).

---

## 7. Ambiente
- Sistema Operacional: Windows.
- Flutter SDK: `C:\Automacao\Ferramentas\flutter\bin\flutter.bat`.
- JDK: `C:\Program Files\Microsoft\jdk-17.0.21.102-hotspot`.
- Android SDK: `C:\Automacao\Ferramentas\android-sdk`.
- Geração do APK Release: `flutter build apk --release --no-pub` -> `dist\MSGAS_Placas_Flutter.apk`.
