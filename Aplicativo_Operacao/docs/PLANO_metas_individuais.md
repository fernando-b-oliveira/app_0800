# PLANO — Módulo "Minhas Metas" (Mobile-First)

## 1. Onde Colocar no App (Recomendação Arquitetural)
- **Recomendação:** Criar como um **4º módulo dedicado no seletor do topo (`AppShell`)** chamado **`Minhas Metas`** (ícone `Icons.insights_rounded` / cor roxo-índigo ou esmeralda), ao lado de *Placas*, *OS Dispositivo Móvel* e *Medidas RDS*.
- **Por quê:**
  1. Mantém o módulo *OS Dispositivo Móvel* focado no fluxo de campo (execução, ponto, RDS, lacre, conclusão) sem sobrecarregar as abas inferiores.
  2. Dá espaço de tela cheia para um dashboard visual limpo, moderno e pensado para toque no celular.

## 2. Arquitetura Modular Proposta
Seguir a mesma estrutura limpa em camadas do projeto (`domain / data / presentation`):
- `lib/features/metas/domain/metas_regras.dart`:
  - Constantes `kOrgsMeta`, `kSemViagemPalavras`, `kTarefasExcecaoMeta`, `kFaixasMeta`.
  - Modelos `ApontamentoMeta`, `IndicadoresMeta`, `ResumoMensalMeta`, `NivelMeta`.
  - Funções puras `analisarApontamentosMeta`, `calcularIndicadoresMeta`, `resumoPorMesMeta`, `intervaloPeriodoMeta`, `nivelMeta`.
- `lib/features/metas/data/metas_service.dart`:
  - Consulta paginada ao `WorkTaskClockingsHandling.svc/JtTaskClockingSet` filtrada estritamente pelo `EmployeeId` do técnico logado.
  - Fallback automático sem `$expand` se necessário.
  - Cache local isolado por `EmployeeId + ano` com timestamp de atualização.
- `lib/features/metas/presentation/metas_screen.dart` + `widgets/metas_graficos_widgets.dart`:
  - **Barra de Filtros Enxuta:** Seletor de **Ano** + Chips de **Período** (`Ano todo`, `Mês atual`, `Trimestre`, `Personalizado` com date picker `De`/`Até`) + botão `Atualizar`.
  - **Hero Gauge Circular (`CustomPainter`):** Anel de progresso do Alcance da Meta (`%`), selo da faixa (`Acima da meta` / `Meta alcançada` / `Meta mínima` / `Abaixo`) e marcador visual dos patamares `70% / 75% / 80%`.
  - **Grid 2x2 de KPIs:** `Viagens OK`, `Serviços OK`, `Dentro de 8h`, `Meses na Meta`.
  - **Diagnóstico em 2 Anéis:** `Serviços c/ viagem vs Sem viagem` e `Dentro de 8h vs > 8h`.
  - **Gráfico de Barras Mensal (Jan–Dez):** Barras coloridas por faixa de meta, linha pontilhada nos `75%`/`80%`, toque no mês para destacar/filtrar o mês.
  - **Lista de Pontos de Atenção (Erros do Período):** Card expansível mostrando apenas as tarefas do técnico que tiveram *"Serviço sem viagem"* ou *"Viagem/Serviço longo (> 8h)"* com data, `TaskSeq` e descrição.
- Integração mínima no `lib/app/app_shell.dart`:
  - Adicionar `'metas'` (`Minhas Metas`) no `PopupMenuButton` do topo, mantendo o módulo `AppShell` limpo.

## 3. Dependências e Riscos
- **Dependências:** Nenhuma biblioteca externa nova necessária (`CustomPainter` nativo do Flutter garante gráficos leves, animados e zero aumento de tamanho do APK).
- **Risco:** Consultas de ano inteiro com muitas páginas em 4G lento. **Mitigação:** `$filter` direto por `EmployeeId` reduz em ~90% o volume baixado (apenas os apontamentos do próprio técnico), paginação com feedback visual e cache local instantâneo.

## 4. Aprovação
Aguardando aprovação explícita do usuário sobre o local recomendado (**4º módulo no seletor do topo: `Minhas Metas`**) e o plano visual antes de iniciar a implementação.
