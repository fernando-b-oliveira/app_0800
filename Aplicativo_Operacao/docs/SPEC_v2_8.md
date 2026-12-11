# SPEC — MSGÁS Serviço de Campo v2.8.0+10

## 1. Problema
1. Os dados locais (rascunhos de OS, OS criadas no app, ordenação) estavam atrelados ao `resourceId` da conta logada; ao trocar de usuário no mesmo aparelho, o histórico/rascunho desaparecia ou era dividido.
2. Os registros ficavam apenas em `SharedPreferences`, sendo apagados caso o usuário desinstale e reinstale o aplicativo.
3. Os módulos `OS Dispositivo Móvel` e `Medidas RDS` não possuíam aba dedicada de Histórico do dispositivo, e o módulo `Placas` truncava em 100 registros com layout simples e sem autoria da sessão.
4. O formulário de coleta RDS não salvava rascunho contínuo ao digitar, não havia tema claro/escuro configurável globalmente nem controle de tamanho de letra, não havia exportação consolidada em `.xlsx` e não era possível personalizar o ícone do aplicativo.

## 2. Objetivo
Dado qualquer uso nos 3 módulos (OS Móvel, Medidas RDS e Placas), registrar e persistir de forma compacta em cofre vinculado ao dispositivo todo o histórico (com autoria da sessão), rascunhos contínuos, preferências de tema/fonte/ícone e exportação Excel (`.xlsx`), sobrevivendo a troca de conta, atualização do APK e desinstalação/reinstalação, além de oferecer aba de histórico minimizado/expansível em cada módulo.

## 3. Entradas e Saídas
- **Entradas:** eventos operacionais de `OS Móvel`, `Medidas RDS` e `Placas`; sessão do técnico logado; configurações de aparência/fonte/ícone; arquivos de backup/restauração.
- **Saídas:**
  - Cofre interno comprimido: `filesDir/cofre_dispositivo.json.gz`.
  - Cofre externo permanente comprimido (sobrevive à desinstalação): `/storage/emulated/0/Documents/MSGAS_Servico_Campo/cofre_dispositivo.json.gz` (+ `.bak.json.gz`).
  - Planilha Excel consolidada: `/storage/emulated/0/Documents/MSGAS_Servico_Campo/exports/Historico_MSGAS_YYYY-MM-DD_HHmm.xlsx` (abas `Resumo_Geral`, `OS_Movel`, `Medidas_RDS`, `Placas`).

## 4. Regras de Negócio
1. **Vínculo ao dispositivo + Autoria por evento:** todo histórico e trabalho em andamento pertence ao dispositivo (`Build.MODEL`), independente de troca de conta IFS; cada evento grava `usuario` ativo na sessão e timestamp local.
2. **Compactação e zero bloat:** base64 de fotos (`fotoBase64`, `data:image/...`, strings > 8000 chars) são substituídos por metadados (`temFoto: true`), e os arquivos do cofre usam GZIP com limite de 3.000 eventos.
3. **Merge sem perda:** ao iniciar o app, voltar de permissão (`AppLifecycleState.resumed`) ou importar backup manual, unir dados internos + externos + legado sem sobrescrever histórico nem trabalho em andamento.
4. **Histórico por módulo:** cards iniciam minimizados (1 linha com ícone, título, referência, data/hora, chip `👤 Usuário` e status) e expandem ao tocar com detalhes completos e busca/filtros (`Todos`, `Hoje`, `7 dias`, `30 dias`, status).
5. **Configurações Globais:** acessíveis pelo botão ⚙️ no `AppBar` em qualquer módulo e na aba `Ajustes` de `Placas`, com Tema (`Escuro` / `Claro` / `Sistema`), Escala de fonte (`85%`–`140%`), troca de ícone entre 6 variantes via `<activity-alias>` e exportação `.xlsx` nativa.

## 5. Casos de Aceite
| Caso | Entrada | Saída Esperada |
|---|---|---|
| CA01 | Payload com `fotoBase64` longo no evento/lixeira | Sanitizado para `temFoto: true` antes de persistir no cofre GZIP |
| CA02 | Troca de usuário/conta no mesmo aparelho | Rascunhos, OS criadas e histórico continuam visíveis com autoria preservada |
| CA03 | Atualização de APK por cima (`v2.7` -> `v2.8`) | Migração automática das chaves legadas sem perda de dados |
| CA04 | Desinstalação e reinstalação com permissão em `Documents` | Restauração automática de histórico, rascunhos RDS/OS e preferências via merge |
| CA05 | Acima de 3.000 eventos no histórico | Truncamento ordenado mantendo os 3.000 eventos mais recentes |
| CA06 | Cards de Histórico em `OS Móvel`, `Medidas RDS` e `Placas` | Exibem lista minimizada por padrão e expandem detalhes ao toque |
| CA07 | Exportação Excel em Configurações | Gera `.xlsx` real em ZIP OpenXML com 4 abas e caracteres XML escapados |
| CA08 | Alteração de tema (`Escuro`/`Claro`/`Sistema`) e tamanho de fonte | Reflete em tempo real em todo o app e persiste no cofre |
| CA09 | Troca de ícone entre os 6 estilos disponíveis | Habilita o `<activity-alias>` escolhido antes de desabilitar os demais |
| CA10 | Rascunho em digitação na aba `Coletar` (RDS) | Permanece restaurado após fechar/minimizar ou trocar de aba |

## 6. Fora de Escopo
- Sincronização em nuvem entre celulares diferentes (histórico é local/permanente por dispositivo).
- Replicação de imagens pesadas em Base64 dentro do cofre comprimido.

## 7. Ambiente
- Flutter SDK em `C:\Automacao\Ferramentas\flutter`, Java 17 Microsoft JDK, Android SDK (`minSdk 22`, `targetSdk 34`), Kotlin + Gradle sem dependências novas no `pubspec.yaml` (`--no-pub`).
