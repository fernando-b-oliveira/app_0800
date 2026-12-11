import 'dart:typed_data';
import 'ifs_result.dart';

/// Contrato abstrato de acesso HTTP e autenticação ao IFS10, permitindo injeção e mocks em testes.
abstract class IfsGateway {
  String get usuarioSessao;
  set usuarioSessao(String value);

  String get sessaoIdAtual;

  bool get temCookies;

  Future<Result<IfsResponse<Map<String, dynamic>>>> requestTipado(
    String metodo,
    String endpoint, {
    dynamic corpo,
    Map<String, String>? extraHeaders,
  });

  Future<Map<String, dynamic>> httpIfs(
    String metodo,
    String endpoint, {
    dynamic corpo,
    Map<String, String>? extraHeaders,
  });

  Future<Map<String, dynamic>> patchBinarioIfs(
    String endpoint,
    Uint8List bytes, {
    String metodo = 'PATCH',
    Map<String, String>? extraHeaders,
  });

  Future<Map<String, dynamic>> verificarBinarioIfs(String endpoint);

  Future<Map<String, dynamic>> verificarSessaoDetalhada();

  Future<Map<String, dynamic>> loginDireto(String usuario, String senha);

  Future<void> sincronizarCookies(List<Map<String, String>> cookiesWeb);

  Future<void> limparSessao();
}
