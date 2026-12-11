# PLANO — Integração `os_movel` + Seletor de Módulos no App Flutter

Data: 23/11/2026

---

## 1. Arquitetura (Módulos Separados)
- **`lib/main.dart`:** adiciona seletor clicável na `AppBar` (título com ícone + seta `▾` abrindo menu/bottom-sheet entre **📍 Placas** e **📱 OS Dispositivo Móvel**), preservando o módulo `Placas` intacto e separado.
- **`lib/features/os_movel/data/os_movel_service.dart`:** serviço OData usando `IfsClient` (`dio` com cookies/XSRF + `If-Match`), incluindo leitura MWO, pontos sequenciais, `CreateAndConnectMedia` + `PATCH MediaObject`, `JtTaskSet`, criação de OS de falha, sinalização de `Remark` e conclusão `WORKDONE`.
- **`lib/features/os_movel/domain/formatar_falha_campo.dart`:** formatador puro do texto padrão `0800`/`Acompanhamento` com marcação `Não tem`.
- **`lib/features/os_movel/presentation/os_movel_screen.dart`:** interface nativa Flutter (abas, cards minimizados com setas `▲▼`, timeline dos 4 pontos editáveis, campos `0800`/`Acompanhamento`, câmera/fotos e `ExpansionTile` de Tarefas).
- **`pubspec.yaml`:** adicionar `image_picker: ^1.0.7` (câmera/galeria) + verificar permissão de câmera no `AndroidManifest.xml` (se já existir, manter).
- **Testes & Build:**
  - `test/os_movel_test.dart` (`flutter test`)
  - `Executar-Compilar-Flutter.bat` (`flutter build apk --release`) gerando o APK em `dist/`.
