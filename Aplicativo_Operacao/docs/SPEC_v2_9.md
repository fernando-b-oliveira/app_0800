# SPEC — MSGÁS Serviço de Campo v2.9.0+11

## 1. Problema
O módulo **Medidas RDS** possuía apenas as 6 estações primordiais em um seletor fixo (`DropdownButtonFormField`), impedindo o técnico de localizar e lançar medidas em campo de todas as demais estações operacionais, clientes, postos, shoppings, pontos catódicos (SPC) e ativos dinâmicos cadastrados no IFS10 em qualquer site (`CGR`, `TLG`, `CRB`, etc.).

## 2. Objetivo
Dado o módulo **Medidas RDS**, disponibilizar absolutamente todas as estações (72 estações/pontos já embutidos no catálogo offline + sincronização completa e busca ao vivo de qualquer objeto no IFS10 + fallback manual de TAG offline) com barra de pesquisa rápida e chips de categoria, permitindo coletar e enviar medições de qualquer estação no IFS10 sem dependência apenas das 6 iniciais.

## 3. Entradas e Saídas
- **Entradas:**
  - Termo de pesquisa do técnico (TAG, nome, descrição ou site), filtro de categoria (`todas`, `primordial`, `rds`, `spc`, `ifs`), TAG manual offline.
  - Projeções OData IFS10 (`EquipmentObjectParamSet`, `EquipmentFunctionalSet`, `EquipmentObjectListSet`, `MeasurementParameterSet`).
- **Saídas:**
  - Lista filtrada em tempo real no seletor de estações + resultados vivos do IFS10.
  - Formulário dinâmico com os parâmetros da estação selecionada (incluindo botão `+ Adicionar parâmetro`), rascunho contínuo e pré-salvo com `parametrosSnapshot` persistido no `CofreDispositivoService` (`rdsCatalogoIfs` + `rdsLancamentos`).
  - Gravação das medições no IFS10 via `NewMeasurement` / `EquipmentObjMeasDlgSet` / `EquipmentObjectParamSet` / `EquipmentObjectMeasSet`.

## 4. Regras de Negócio
1. Preservar `kEstacoesPrimordiais` com exatamente as 6 estações primordiais (`CGR1-ERP`, `CGR2-ERS4`, `CGR2-ERS1`, `CGR2-ERS2`, `CGR1-UO`, `CGR2-ERS3`) e prioridade no topo do catálogo.
2. Catálogo offline completo `kTodasEstacoesRdsBase` com 72 entradas: 6 primordiais + 21 RDS Central/Periférica + 45 pontos SPC (`CGR1-PT-01` a `CGR2-PT-45`).
3. Pesquisar por TAG, nome, descrição ou site de forma insensível a acentos e maiúsculas, suportando múltiplas palavras e ordenando por relevância (TAG exata > prefixo TAG > prefixo nome > contém).
4. Ao selecionar uma estação com sessão IFS10 ativa, buscar automaticamente parâmetros vivos em `consultarParametrosEstacaoIfs`, enriquecendo `TestPntSeq`, `TestPointId`, unidade e descrição sem apagar valores já preenchidos no aparelho.
5. Ao pré-salvar ou manter rascunho contínuo, gravar `parametrosSnapshot` para que qualquer estação dinâmica do IFS10 ou TAG manual continue editável e enviável mesmo offline.
6. Armazenar o catálogo sincronizado do IFS10 (`rdsCatalogoIfs`) no `CofreDispositivoService`, com merge por `chaveUnica` (`SITE::TAG`).

## 5. Casos de Aceite
| Caso | Entrada | Saída Esperada |
|---|---|---|
| CA01 | Abrir catálogo base offline | 6 primordiais preservadas e 72 estações/pontos no `kTodasEstacoesRdsBase` |
| CA02 | Buscar por `"alianca"`, `"yonamine"` ou `"dpji"` sem acento | Retorna `CGRE-EAL-001`, `CGR3-YN` e pontos SPC correspondentes |
| CA03 | Filtrar por categoria (`primordial`, `rds`, `spc`, `ifs`) | Exibe apenas as estações da categoria selecionada |
| CA04 | Mesclar catálogo offline com estação dinâmica `TLG-EST-01` do IFS10 | Estações base ganham parâmetros extras sem perder nome e `TLG-EST-01` entra ordenada |
| CA05 | Inferir tipo de campo por código (`XVTA`, `TELEM`, `ODOR`, `PTMAX`) | Classifica em `valvula`, `binario`, `odor` e `numero` com unidades corretas |
| CA06 | Calcular `itensProntosParaEnvio` em estação dinâmica offline com `parametrosSnapshot` | Retorna todos os parâmetros numéricos preenchidos prontos para envio |
| CA07 | Persistir e mesclar `rdsCatalogoIfs` no `CofreDispositivoService` | Catálogo sincronizado sobrevive ao reinício e mescla sem perda por `chaveUnica` |
| CA08 | Pesquisar termo com >= 2 caracteres no app / usar TAG manual | Exibe botão de busca ao vivo no IFS10 e opção de lançar com TAG manual offline |

## 6. Fora de Escopo
- Criação automática de novos `EquipmentFunctional` no IFS10 a partir da aba RDS (objetos novos continuam podendo ser lançados se já existirem no IFS10 ou pré-salvos como TAG manual).

## 7. Ambiente
- Flutter SDK `3.24.5` em `C:\Automacao\Ferramentas\flutter`, Microsoft JDK `17.0.21.102-hotspot`, Android SDK (`minSdk 22`, `targetSdk 34`), build offline `--no-pub`.
