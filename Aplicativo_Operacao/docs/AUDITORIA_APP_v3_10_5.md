# Auditoria — MSGÁS Serviço de Campo (Flutter) v3.10.5+47

> Data: 09/12/2026 · Base: leitura do código (`lib/`, `test/`, `android/`), docs de governança (`AGENTS.md`, `ARQUITETURA_E_SEGURANCA.md`), CHANGELOG e testes ao vivo no IFS10 feitos nas sessões de 01–04/12.
> Comparação **qualitativa** com apps comerciais de mesma função (FSM/EAM móvel): **IFS MWO Service (app oficial)**, **SAP Field Service Management / Asset Manager**, **Salesforce Field Service**, **Microsoft Dynamics 365 Field Service** e **ServiceNow FSM Mobile**. Nota dos comerciais = referência de mercado, não medição.

---

## 1. Números do app

| Métrica | Valor |
|---|---|
| Código de produção | **108 arquivos Dart · ~45.400 linhas** + 5 arquivos Kotlin (~1.900 linhas) |
| Testes | **24 arquivos · ~11.400 linhas · 252 casos** (relação teste/código ≈ 25%) |
| Módulos (`features/`) | os_movel 18.000 · medidas_rds 6.300 · placas 5.400 · metas 2.200 · lacres 1.200 · configurações 1.050 |
| Núcleo (`core/`) | focus, geo, logging, network, platform, security, storage, sync, theme, ui, widgets |
| Dependências externas | **só 7** (dio, cookies, inappwebview, geolocator, image_picker, shared_preferences, icons) |
| Documentação | 60 docs (SPEC/PLANO/TAREFAS por versão, handoffs, constituição) |
| Versões | 3.0 → 3.10.5 em ~10 dias de dezembro (ritmo muito alto) |
| Git | **12 commits no app** — várias versões (3.8 a 3.10.5) ainda **sem commit** |

---

## 2. Notas por vertente (0–10)

| # | Vertente | Nota | Média dos comerciais | Resumo |
|---|---|:-:|:-:|---|
| 1 | **Aderência ao processo MSGÁS** | **9,5** | 6 | Feito sob medida: OS de Rota, 0800, RDS/SPC, Placas, Lacres, Metas, devolução MWO. Comerciais exigem customização cara para chegar perto |
| 2 | **Offline-first / Sincronização** | **8,5** | 8,5 | Outbox transacional com prioridade por dependência, idempotência, backoff, DLQ, reconciliação pós-crash, "Aguardando escritório". Nível de app comercial |
| 3 | **Integração IFS10** | **8,5** | 9 (IFS MWO) / 6 (demais) | Mapeou e contornou na mão as travas reais (ORA-20110, perfil MSG_TEC_AURENA, Custom*, Notas Livres). Perde só para o app oficial, que tem acesso nativo |
| 4 | **Segurança (OWASP MASVS)** | **8** | 8,5 | AES-256-GCM via AndroidKeyStore, biometria+PIN, auto-trava, allowBackup=false, R8/ofuscação, cleartext bloqueado, keystore fora do repo, guardrails SEC-01..08. Falta MDM/certificate pinning/revogação remota |
| 5 | **Qualidade e testes** | **7,5** | 8 | 252 casos, regra "1 bug = 1 teste", guardrails estáticos (mojibake, paridade Kotlin, camadas), fakes do IFS com releitura. Faltam testes de widget/integração/E2E em aparelho |
| 6 | **Arquitetura de código** | **6,5** | 8 | Camadas claras (core × features, data × presentation com guardrail ARQ-08), DI do gateway. Mas: arquivos de 40–60 KB, ~290 `setState`, sem gerência de estado (Provider/Riverpod/Bloc), lógica ainda em widgets grandes |
| 7 | **Confiabilidade em campo** | **7** | 8,5 | Muito endurecido por testes ao vivo (BUG-001..027+), mas ainda com idas e vindas: hotfixes 3.8.2/3.8.3, Pausar = 204 sem efeito, permissões técnicas pendentes (baixa/SetOk/Move) |
| 8 | **UX / Usabilidade em campo** | **7** | 8 | Fluxos curtos (Trocar lacre, ponto no bolso, Modo Foco/PiP, checklists por etapa). Sem design system formal; telas densas; textos e diálogos variam de padrão |
| 9 | **Acessibilidade** | **2** | 7 | Zero `Semantics`, sem teste de leitor de tela/contraste/tamanho de fonte. Comerciais seguem WCAG |
| 10 | **Observabilidade** | **5** | 8,5 | Logger local sanitizado + Terminal de diagnóstico + cofre de eventos. Falta telemetria/crash report remoto (Crashlytics/Sentry), painel de saúde da frota |
| 11 | **Release / DevOps** | **5,5** | 9 | Build reprodutível com gate, trava G7 de versionCode, arquivo de releases com SHA-256. Mas: sem CI, sem commit/tag por versão, distribuição manual de APK, sem atualização automática (MDM/Play privada) |
| 12 | **Documentação & governança** | **9** | 7 | SDD completo (SPEC/PLANO/TAREFAS/CHANGELOG), constituição AGENTS.md, catálogo de bugs, handoffs. Acima da média de mercado |
| 13 | **Manutenibilidade / risco de dono único** | **5** | 8 | Um desenvolvedor + IAs, conhecimento IFS concentrado, trabalho não commitado. Comerciais têm equipe e suporte |
| 14 | **Plataforma** | **5** | 9 | Só Android. Comerciais: Android + iOS + Web + tablet |
| 15 | **Custo / ROI** | **10** | 4 | Custo de licença zero; comerciais cobram por usuário/mês + implantação |

### **Nota geral ponderada: 7,4 / 10**
(Pesos maiores para Processo, Offline, IFS, Segurança, Confiabilidade e Qualidade — o que pesa em campo.)

**Comparação geral:**

| App | Nota estimada para o caso MSGÁS |
|---|:-:|
| **MSGÁS Serviço de Campo** | **7,4** |
| IFS MWO Service (oficial) | 7,0 — integração nativa, mas genérico: sem RDS/Placas/Lacres/0800 do jeito MSGÁS, UX pesada |
| SAP FSM / Asset Manager | 6,5 — robusto, mas integração com IFS seria projeto à parte |
| Salesforce / Dynamics 365 FS | 6,5 — excelentes em UX/plataforma, fracos em aderência ao IFS e ao processo de gás |
| ServiceNow FSM | 6,0 — mesmo problema de integração e custo |

> Em **função e encaixe no processo** o app já está acima dos comerciais. Em **engenharia de produto** (CI, telemetria, acessibilidade, multiplataforma, equipe) está abaixo.

---

## 3. Funções (inventário)

| Módulo | Principais funções | Maturidade |
|---|---|:-:|
| **OS Móvel / Rota** | Meu Serviço, 0800, Acompanhamento, OS de Rota com estações, ponto (Em rota/Chegou/Iniciar/Concluir via Custom*), ponto automático no bolso, retorno à base, devolução automática MWO, Modo Foco/PiP, falhas p/ painel + fotos, OS offline vinculada | 8 |
| **Medidas RDS / SPC / Odorização** | 72 estações embarcadas, ordem física, aba CV, SPC negativo, alertas de sanidade, pendentes × enviados, cancelar no IFS | 8,5 |
| **Placas** | Radar GPS (filtro estrito), reposição, problemas, fila offline, cascata de permissões | 8 |
| **Lacres** | Troca com gate obrigatório em caixa de válvula, Notas Livres + nota da tarefa, posse/transferência, etapas com releitura | 7 (depende de liberações IFS) |
| **Metas** | Metas individuais, filtros De/Até, máscara de data | 7 |
| **Segurança / Sessão** | Login WebView IFS, cofre cifrado, biometria/PIN, keep-alive | 8,5 |

---

## 4. Pontos fortes (manter)
1. **Offline de verdade**: fila com dependência e idempotência — o que mais quebra apps de campo foi tratado.
2. **"Releitura obrigatória"** (nunca confiar em 204): evita os falsos sucessos do IFS.
3. **Regressão acumulativa** + guardrails executáveis: bug corrigido não volta.
4. **Mapa de permissões do perfil técnico** documentado e respeitado no código.
5. **Poucas dependências** → menos risco de supply chain e de quebra em update.

## 5. Riscos e lacunas (ordem de prioridade)

| Prio | Lacuna | Impacto | Ação recomendada |
|:-:|---|---|---|
| 🔴 1 | **Trabalho sem commit** (3.8 → 3.10.5) e sem tag por versão | Perda de código, rollback Forward-Fix (G7) impossível | Commit + tag `flutter-v<versão>` a cada APK; script já pode fazer isso |
| 🔴 2 | **Sem crash/telemetria remota** | Erro em campo só aparece se o técnico mandar print | Sentry/Crashlytics (ou endpoint próprio) com o logger sanitizado que já existe |
| 🔴 3 | **Liberações IFS pendentes** (baixa manual, SetOk, Move, PartSerial) | Lacre fica "Aguardando escritório" | Pedido já documentado em `docs/PERMISSOES_LACRE_TECNICO.html` |
| 🟠 4 | **Arquivos gigantes + setState** (os_movel_card 61 KB, screens 50 KB) | Bugs de estado, lentidão para evoluir | Continuar o fatiamento da 3.10.2; introduzir gerência de estado (Riverpod/ValueNotifier) por feature |
| 🟠 5 | **Sem CI** | Gate depende de rodar o .bat local | GitHub Actions/Azure: analyze + test + build a cada push |
| 🟠 6 | **Distribuição manual de APK** | Técnico fica em versão velha | Play Store privada / MDM (Intune) com atualização forçada |
| 🟡 7 | **Testes só unitários** | Fluxos de tela quebram sem teste pegar | Widget tests dos fluxos críticos (concluir estação, troca de lacre) + integration_test em emulador |
| 🟡 8 | **Acessibilidade 0** | Uso com luva/sol/fonte grande prejudicado | `Semantics`, alvos ≥48 dp, teste com fonte 1.3× e alto contraste |
| 🟡 9 | **Dono único** | Continuidade | Handoffs já ajudam; README de onboarding + 2º revisor humano |
| ⚪ 10 | Só Android; Pausar sem efeito | Limitado | iOS só se houver demanda; investigar Pause no MWO |

---

## 6. Plano para chegar a 8,5+
1. **Semana 1:** commit/tag de tudo; CI básico; Sentry.
2. **Semana 2–3:** liberações IFS; validar lacre ponta a ponta no perfil técnico; widget tests dos 3 fluxos críticos.
3. **Mês 2:** fatiar os 6 maiores arquivos + gerência de estado; acessibilidade mínima; distribuição via MDM/Play privada.
