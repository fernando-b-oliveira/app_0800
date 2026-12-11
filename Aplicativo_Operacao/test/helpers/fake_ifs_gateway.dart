import 'dart:typed_data';
import 'package:app_ifs_flutter/core/network/ifs_error.dart';
import 'package:app_ifs_flutter/core/network/ifs_gateway.dart';
import 'package:app_ifs_flutter/core/network/ifs_result.dart';

class RecordedHttpCall {
  final String metodo;
  final String endpoint;
  final dynamic corpo;
  final Map<String, String>? extraHeaders;

  const RecordedHttpCall(this.metodo, this.endpoint, this.corpo, this.extraHeaders);
}

/// Implementação simulada de [IfsGateway] para testar regras reais sem rede.
class FakeIfsGateway implements IfsGateway {
  @override
  String usuarioSessao;

  @override
  String sessaoIdAtual;

  @override
  bool temCookies;

  final List<RecordedHttpCall> chamadas = [];
  final List<({String endpoint, int bytes, String metodo})> chamadasBinarias = [];
  final Map<String, dynamic> Function(String metodo, String endpoint, dynamic corpo)? onHttp;
  final Map<String, dynamic> Function(String endpoint, Uint8List bytes, String metodo)? onBinario;
  final Future<Map<String, dynamic>> Function()? onSessao;

  FakeIfsGateway({
    this.usuarioSessao = 'ADEMIR',
    this.sessaoIdAtual = 'fake_sess_1',
    this.temCookies = true,
    this.onHttp,
    this.onBinario,
    this.onSessao,
  });

  @override
  Future<Result<IfsResponse<Map<String, dynamic>>>> requestTipado(
    String metodo,
    String endpoint, {
    dynamic corpo,
    Map<String, String>? extraHeaders,
  }) async {
    final r = await httpIfs(
      metodo,
      endpoint,
      corpo: corpo,
      extraHeaders: extraHeaders,
    );
    final st = r['status'] as int? ?? 0;
    final ms = r['ms'] as int? ?? 5;
    final json = r['json'] is Map<String, dynamic>
        ? r['json'] as Map<String, dynamic>
        : (r['json'] is Map ? Map<String, dynamic>.from(r['json'] as Map) : null);
    final ok = r['ok'] == true && st >= 200 && st < 400;
    if (ok) {
      return Ok(
        IfsResponse<Map<String, dynamic>>(
          statusCode: st,
          data: json ?? const <String, dynamic>{},
          json: json,
          elapsedMs: ms,
          endpoint: endpoint,
        ),
      );
    }
    final err = classificarErroIfs(
      status: st,
      erro: (r['erro'] ?? '').toString(),
      contentType: (r['contentType'] ?? '').toString(),
      endpoint: endpoint,
    );
    return Err(err);
  }

  @override
  Future<Map<String, dynamic>> httpIfs(
    String metodo,
    String endpoint, {
    dynamic corpo,
    Map<String, String>? extraHeaders,
  }) async {
    final m = metodo.toUpperCase();
    chamadas.add(RecordedHttpCall(m, endpoint, corpo, extraHeaders));
    final r = onHttp != null
        ? onHttp!(m, endpoint, corpo)
        : <String, dynamic>{'ok': true, 'status': 200, 'json': <String, dynamic>{}, 'erro': '', 'ms': 5};

    // BUG-027: modela o IFS10 real — NewMeasurement aceito (2xx) persiste uma linha que
    // passa a ser visível em EquipmentObjectMeasSet (read-after-write do app).
    if (simularPersistenciaMedicoes && m == 'POST' && endpoint.endsWith('/NewMeasurement') && r['ok'] == true && corpo is Map) {
      medicoesGravadas.add({
        'ValuesSeq': 900000 + medicoesGravadas.length,
        'Contract': corpo['Contract'],
        'MchCode': corpo['MchCode'],
        'ParameterCode': corpo['ParameterCode'],
        'MeasuredValue': corpo['NewReadValue'],
        'RecordedValue': corpo['NewReadValue'],
        'RegDate': corpo['NewReadDate'],
        'MeasurementType': 'RecordedReading',
        'TestPntSeq': corpo['TestPointSeq'],
        'TestPointId': corpo['TestPointId'],
      });
    }
    // v3.6.0 (CA-60): MarkAsIncorrect real (TechPortal) muda a linha; o do MaintEngApp é 204 sem efeito.
    if (simularPersistenciaMedicoes && m == 'POST' && endpoint == 'TechPortalMeasurementHandling.svc/MarkAsIncorrect' && r['ok'] == true && corpo is Map) {
      for (final l in medicoesGravadas.where((l) => l['ValuesSeq'] == corpo['ValuesSeq'])) {
        l['MeasurementType'] = 'IncorrectReading';
      }
    }
    if (m == 'GET' && endpoint.contains('EquipmentObjectMeasSet') && Uri.decodeComponent(endpoint).contains('ValuesSeq eq ')) {
      final seq = int.tryParse(RegExp(r'ValuesSeq eq (\d+)').firstMatch(Uri.decodeComponent(endpoint))?.group(1) ?? '');
      final linhas = medicoesGravadas.where((l) => l['ValuesSeq'] == seq).toList();
      if (linhas.isNotEmpty || simularPersistenciaMedicoes) {
        return {'ok': true, 'status': 200, 'json': {'value': linhas}, 'erro': '', 'ms': 5};
      }
    }
    if (simularPersistenciaMedicoes && m == 'GET' && endpoint.contains('EquipmentObjectMeasSet') && medicoesGravadas.isNotEmpty) {
      final dec = Uri.decodeComponent(endpoint);
      final linhas = medicoesGravadas
          .where((l) => dec.contains("ParameterCode eq '${l['ParameterCode']}'") && dec.contains("MchCode eq '${l['MchCode']}'"))
          .toList();
      if (linhas.isNotEmpty) {
        final existentes = (r['ok'] == true && r['json'] is Map && (r['json'] as Map)['value'] is List)
            ? List<dynamic>.from((r['json'] as Map)['value'] as List)
            : <dynamic>[];
        return {
          'ok': true,
          'status': 200,
          'json': {'value': [...linhas.reversed, ...existentes]},
          'erro': '',
          'ms': 5,
        };
      }
    }
    return r;
  }

  /// Quando `true` (padrão), POST NewMeasurement aceito fica visível em EquipmentObjectMeasSet.
  /// Use `false` para simular a recusa silenciosa (HTTP 204 sem gravar) do IFS10.
  bool simularPersistenciaMedicoes = true;
  final List<Map<String, dynamic>> medicoesGravadas = [];

  @override
  Future<Map<String, dynamic>> patchBinarioIfs(
    String endpoint,
    Uint8List bytes, {
    String metodo = 'PATCH',
    Map<String, String>? extraHeaders,
  }) async {
    chamadasBinarias.add((endpoint: endpoint, bytes: bytes.length, metodo: metodo));
    if (onBinario != null) {
      return onBinario!(endpoint, bytes, metodo);
    }
    return {'ok': true, 'status': 204, 'erro': ''};
  }

  @override
  Future<Map<String, dynamic>> verificarBinarioIfs(String endpoint) async {
    return {'ok': true, 'status': 200, 'tamanho': 1024};
  }

  @override
  Future<Map<String, dynamic>> verificarSessaoDetalhada() async {
    if (onSessao != null) return onSessao!();
    return {'estado': temCookies ? 'ok' : 'expirada', 'ms': 5, 'usuario': usuarioSessao};
  }

  @override
  Future<Map<String, dynamic>> loginDireto(String usuario, String senha) async {
    usuarioSessao = usuario.trim().toUpperCase();
    temCookies = true;
    sessaoIdAtual = '${usuarioSessao}_${DateTime.now().microsecondsSinceEpoch}';
    return {'ok': true};
  }

  @override
  Future<void> sincronizarCookies(List<Map<String, String>> cookiesWeb) async {
    temCookies = cookiesWeb.isNotEmpty;
    if (temCookies) {
      final u = usuarioSessao.trim().toUpperCase();
      sessaoIdAtual = '${u.isEmpty ? 'WEB' : u}_${DateTime.now().microsecondsSinceEpoch}';
    }
  }

  @override
  Future<void> limparSessao() async {
    temCookies = false;
    usuarioSessao = '';
    sessaoIdAtual = '';
  }
}
