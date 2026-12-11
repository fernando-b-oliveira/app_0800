import 'dart:convert';
import 'dart:math';
import 'package:flutter/services.dart';
import '../logging/app_logger.dart';

/// Contrato de armazenamento seguro + autenticação biométrica/dispositivo para [AppLockService].
abstract class AppLockBridge {
  Future<bool> salvarSegredo(String chave, String valor);
  Future<String?> lerSegredo(String chave);
  Future<bool> removerSegredo(String chave);
  Future<bool> biometriaDisponivel();
  Future<bool> autenticarDispositivo({required String titulo, required String subtitulo});
}

class MethodChannelAppLockBridge implements AppLockBridge {
  static const MethodChannel _ch = MethodChannel('br.com.msgas.placas/cofre_dispositivo');

  const MethodChannelAppLockBridge();

  @override
  Future<bool> salvarSegredo(String chave, String valor) async {
    try {
      final ok = await _ch.invokeMethod<bool>('salvarSegredoCifrado', {
        'chave': chave,
        'valor': valor,
      });
      return ok == true;
    } on Object catch (e) {
      AppLogger.i.warn('AppLockBridge', 'Falha ao salvar segredo cifrado', erro: e);
      return false;
    }
  }

  @override
  Future<String?> lerSegredo(String chave) async {
    try {
      return await _ch.invokeMethod<String>('lerSegredoCifrado', {'chave': chave});
    } on Object catch (e) {
      AppLogger.i.warn('AppLockBridge', 'Falha ao ler segredo cifrado', erro: e);
      return null;
    }
  }

  @override
  Future<bool> removerSegredo(String chave) async {
    try {
      final ok = await _ch.invokeMethod<bool>('removerSegredoCifrado', {'chave': chave});
      return ok == true;
    } on Object catch (e) {
      AppLogger.i.warn('AppLockBridge', 'Falha ao remover segredo cifrado', erro: e);
      return false;
    }
  }

  @override
  Future<bool> biometriaDisponivel() async {
    try {
      final ok = await _ch.invokeMethod<bool>('biometriaDisponivel');
      return ok == true;
    } on Object catch (e) {
      AppLogger.i.debug('AppLockBridge', 'Biometria indisponível na plataforma atual', erro: e);
      return false;
    }
  }

  @override
  Future<bool> autenticarDispositivo({required String titulo, required String subtitulo}) async {
    try {
      final ok = await _ch.invokeMethod<bool>('autenticarDispositivo', {
        'titulo': titulo,
        'subtitulo': subtitulo,
      });
      return ok == true;
    } on Object catch (e) {
      AppLogger.i.warn('AppLockBridge', 'Falha na autenticação nativa do dispositivo', erro: e);
      return false;
    }
  }
}

class AppLockConfig {
  final String usuario;
  final String pinHash;
  final String pinSalt;
  final bool biometriaAtiva;
  final int tentativasFalhas;
  final bool bloqueado;
  final String atualizadoEmIso;

  const AppLockConfig({
    required this.usuario,
    required this.pinHash,
    required this.pinSalt,
    required this.biometriaAtiva,
    this.tentativasFalhas = 0,
    this.bloqueado = false,
    required this.atualizadoEmIso,
  });

  bool get temPin => pinHash.isNotEmpty && pinSalt.isNotEmpty;
  bool get ativo => usuario.trim().isNotEmpty && (temPin || biometriaAtiva);

  AppLockConfig copyWith({
    String? usuario,
    String? pinHash,
    String? pinSalt,
    bool? biometriaAtiva,
    int? tentativasFalhas,
    bool? bloqueado,
    String? atualizadoEmIso,
  }) =>
      AppLockConfig(
        usuario: usuario ?? this.usuario,
        pinHash: pinHash ?? this.pinHash,
        pinSalt: pinSalt ?? this.pinSalt,
        biometriaAtiva: biometriaAtiva ?? this.biometriaAtiva,
        tentativasFalhas: tentativasFalhas ?? this.tentativasFalhas,
        bloqueado: bloqueado ?? this.bloqueado,
        atualizadoEmIso: atualizadoEmIso ?? this.atualizadoEmIso,
      );

  Map<String, dynamic> toJson() => {
        'usuario': usuario,
        'pinHash': pinHash,
        'pinSalt': pinSalt,
        'biometriaAtiva': biometriaAtiva,
        'tentativasFalhas': tentativasFalhas,
        'bloqueado': bloqueado,
        'atualizadoEmIso': atualizadoEmIso,
      };

  factory AppLockConfig.fromJson(Map<String, dynamic> j) => AppLockConfig(
        usuario: (j['usuario'] ?? '').toString().trim().toUpperCase(),
        pinHash: (j['pinHash'] ?? '').toString(),
        pinSalt: (j['pinSalt'] ?? '').toString(),
        biometriaAtiva: j['biometriaAtiva'] == true,
        tentativasFalhas: int.tryParse('${j['tentativasFalhas'] ?? 0}') ?? 0,
        bloqueado: j['bloqueado'] == true,
        atualizadoEmIso: (j['atualizadoEmIso'] ?? '').toString(),
      );
}

enum ResultadoVerificacaoPin { ok, invalido, bloqueado, naoConfigurado }

/// Serviço de Acesso Rápido (Biometria/Credencial do Celular + PIN/Senha livre)
/// vinculado a **1 único usuário por vez** e 100% funcional sem internet (`AUTH-01`..`AUTH-03`).
class AppLockService {
  static const String _chaveCofre = 'app_lock_config_v1';
  static const int minPinLength = 4;
  static const int maxTentativasFalhas = 5;
  static const Duration duracaoCooldownPin = Duration(seconds: 30);

  final AppLockBridge _bridge;
  AppLockConfig? _cache;
  DateTime? _cooldownAte;

  int get segundosRestantesCooldown {
    final ate = _cooldownAte;
    if (ate == null) return 0;
    final diff = ate.difference(DateTime.now()).inSeconds;
    return diff > 0 ? diff : 0;
  }

  AppLockService({AppLockBridge? bridge}) : _bridge = bridge ?? const MethodChannelAppLockBridge();

  Future<AppLockConfig?> carregar() async {
    final raw = await _bridge.lerSegredo(_chaveCofre);
    if (raw == null || raw.trim().isEmpty) {
      _cache = null;
      return null;
    }
    try {
      final decoded = jsonDecode(raw);
      if (decoded is Map) {
        _cache = AppLockConfig.fromJson(Map<String, dynamic>.from(decoded));
        return _cache;
      }
    } on Object catch (e) {
      AppLogger.i.warn('AppLockService', 'Configuração de bloqueio inválida; limpando', erro: e);
    }
    _cache = null;
    return null;
  }

  AppLockConfig? get atualEmMemoria => _cache;

  Future<bool> biometriaDisponivel() => _bridge.biometriaDisponivel();

  /// Valida formato do PIN livre (qualquer caractere, mínimo 4 caracteres).
  static String? validarNovoPin(String pin) {
    final limpo = pin.trim();
    if (limpo.length < minPinLength) {
      return 'Digite pelo menos $minPinLength caracteres para seu PIN/senha rápida.';
    }
    return null;
  }

  /// Configura (ou atualiza) o acesso rápido exclusivamente para [usuario].
  /// Substitui integralmente qualquer vínculo anterior (`AUTH-01`).
  Future<AppLockConfig> configurar({
    required String usuario,
    String? pinLivre,
    required bool biometriaAtiva,
  }) async {
    final userNorm = usuario.trim().toUpperCase();
    if (userNorm.isEmpty) {
      throw ArgumentError('Usuário inválido para vínculo de acesso rápido.');
    }
    var hash = '';
    var salt = '';
    if (pinLivre != null && pinLivre.trim().isNotEmpty) {
      final err = validarNovoPin(pinLivre);
      if (err != null) throw ArgumentError(err);
      salt = _gerarSaltAleatorio();
      hash = sha256Hex('$salt:$userNorm:${pinLivre.trim()}');
    } else if (_cache != null && _cache!.usuario == userNorm && _cache!.temPin) {
      hash = _cache!.pinHash;
      salt = _cache!.pinSalt;
    }
    if (hash.isEmpty && !biometriaAtiva) {
      throw ArgumentError('Ative a biometria do celular ou defina um PIN/senha rápida.');
    }

    final novo = AppLockConfig(
      usuario: userNorm,
      pinHash: hash,
      pinSalt: salt,
      biometriaAtiva: biometriaAtiva,
      tentativasFalhas: 0,
      bloqueado: false,
      atualizadoEmIso: DateTime.now().toIso8601String(),
    );
    await _persistir(novo);
    AppLogger.i.info('AppLockService', 'Acesso rápido configurado para $userNorm (biometria=$biometriaAtiva, pin=${novo.temPin})');
    return novo;
  }

  /// Garante a regra de **1 único usuário por vez (`AUTH-01`)**:
  /// se um usuário diferente logou no IFS10, revoga o vínculo do usuário anterior.
  /// Retorna `true` se houve revogação de usuário anterior.
  Future<bool> garantirUsuarioUnico(String usuarioLogado) async {
    final userNorm = usuarioLogado.trim().toUpperCase();
    if (userNorm.isEmpty) return false;
    final atual = await carregar();
    if (atual == null || !atual.ativo) return false;
    if (atual.usuario != userNorm) {
      await desativar();
      AppLogger.i.info(
        'AppLockService',
        'Vínculo anterior (${atual.usuario}) revogado por troca de usuário para $userNorm',
      );
      return true;
    }
    if (atual.bloqueado || atual.tentativasFalhas > 0) {
      await _persistir(atual.copyWith(
        tentativasFalhas: 0,
        bloqueado: false,
        atualizadoEmIso: DateTime.now().toIso8601String(),
      ));
    }
    return false;
  }

  Future<ResultadoVerificacaoPin> verificarPin(String pinDigitado) async {
    var atual = _cache ?? await carregar();
    if (atual == null || !atual.temPin) {
      return ResultadoVerificacaoPin.naoConfigurado;
    }
    if (atual.bloqueado) {
      final ate = _cooldownAte;
      if (ate != null && DateTime.now().isAfter(ate)) {
        _cooldownAte = null;
        atual = atual.copyWith(tentativasFalhas: 0, bloqueado: false);
        await _persistir(atual);
      } else {
        return ResultadoVerificacaoPin.bloqueado;
      }
    }
    final esperado = atual.pinHash;
    final calculado = sha256Hex('${atual.pinSalt}:${atual.usuario}:${pinDigitado.trim()}');
    if (_igualTempoConstante(esperado, calculado)) {
      _cooldownAte = null;
      if (atual.tentativasFalhas > 0) {
        await _persistir(atual.copyWith(
          tentativasFalhas: 0,
          bloqueado: false,
          atualizadoEmIso: DateTime.now().toIso8601String(),
        ));
      }
      return ResultadoVerificacaoPin.ok;
    }

    final novasTentativas = atual.tentativasFalhas + 1;
    final travar = novasTentativas >= maxTentativasFalhas;
    if (travar) {
      _cooldownAte = DateTime.now().add(duracaoCooldownPin);
    }
    await _persistir(atual.copyWith(
      tentativasFalhas: novasTentativas,
      bloqueado: travar,
      atualizadoEmIso: DateTime.now().toIso8601String(),
    ));
    AppLogger.i.warn(
      'AppLockService',
      'PIN inválido ($novasTentativas/$maxTentativasFalhas) para ${atual.usuario}${travar ? ' — cooldown 30s' : ''}',
    );
    return travar ? ResultadoVerificacaoPin.bloqueado : ResultadoVerificacaoPin.invalido;
  }

  Future<bool> autenticarBiometria({String? subtitulo}) async {
    final atual = _cache ?? await carregar();
    if (atual == null || !atual.biometriaAtiva) return false;
    final ok = await _bridge.autenticarDispositivo(
      titulo: 'Desbloquear MSGÁS (${atual.usuario})',
      subtitulo: subtitulo ?? 'Confirme sua digital ou senha do celular',
    );
    if (ok && (atual.tentativasFalhas > 0 || atual.bloqueado)) {
      await _persistir(atual.copyWith(
        tentativasFalhas: 0,
        bloqueado: false,
        atualizadoEmIso: DateTime.now().toIso8601String(),
      ));
    }
    return ok;
  }

  Future<void> desativar() async {
    _cache = null;
    await _bridge.removerSegredo(_chaveCofre);
  }

  Future<void> _persistir(AppLockConfig cfg) async {
    _cache = cfg;
    await _bridge.salvarSegredo(_chaveCofre, jsonEncode(cfg.toJson()));
  }

  static String _gerarSaltAleatorio() {
    final rng = Random.secure();
    final bytes = List<int>.generate(16, (_) => rng.nextInt(256));
    return base64UrlEncode(bytes);
  }

  static bool _igualTempoConstante(String a, String b) {
    if (a.length != b.length) return false;
    var diff = 0;
    for (var i = 0; i < a.length; i++) {
      diff |= a.codeUnitAt(i) ^ b.codeUnitAt(i);
    }
    return diff == 0;
  }

  /// SHA-256 puro em Dart (FIPS 180-4) sem dependências externas.
  static String sha256Hex(String input) {
    const k = <int>[
      0x428a2f98, 0x71374491, 0xb5c0fbcf, 0xe9b5dba5, 0x3956c25b, 0x59f111f1, 0x923f82a4, 0xab1c5ed5,
      0xd807aa98, 0x12835b01, 0x243185be, 0x550c7dc3, 0x72be5d74, 0x80deb1fe, 0x9bdc06a7, 0xc19bf174,
      0xe49b69c1, 0xefbe4786, 0x0fc19dc6, 0x240ca1cc, 0x2de92c6f, 0x4a7484aa, 0x5cb0a9dc, 0x76f988da,
      0x983e5152, 0xa831c66d, 0xb00327c8, 0xbf597fc7, 0xc6e00bf3, 0xd5a79147, 0x06ca6351, 0x14292967,
      0x27b70a85, 0x2e1b2138, 0x4d2c6dfc, 0x53380d13, 0x650a7354, 0x766a0abb, 0x81c2c92e, 0x92722c85,
      0xa2bfe8a1, 0xa81a664b, 0xc24b8b70, 0xc76c51a3, 0xd192e819, 0xd6990624, 0xf40e3585, 0x106aa070,
      0x19a4c116, 0x1e376c08, 0x2748774c, 0x34b0bcb5, 0x391c0cb3, 0x4ed8aa4a, 0x5b9cca4f, 0x682e6ff3,
      0x748f82ee, 0x78a5636f, 0x84c87814, 0x8cc70208, 0x90befffa, 0xa4506ceb, 0xbef9a3f7, 0xc67178f2,
    ];

    final bytes = utf8.encode(input);
    final bitLen = bytes.length * 8;
    final msg = <int>[...bytes, 0x80];
    while ((msg.length % 64) != 56) {
      msg.add(0);
    }
    for (var i = 56; i >= 0; i -= 8) {
      msg.add((bitLen >> i) & 0xff);
    }

    var h0 = 0x6a09e667;
    var h1 = 0xbb67ae85;
    var h2 = 0x3c6ef372;
    var h3 = 0xa54ff53a;
    var h4 = 0x510e527f;
    var h5 = 0x9b05688c;
    var h6 = 0x1f83d9ab;
    var h7 = 0x5be0cd19;

    int rotr(int x, int n) => ((x & 0xffffffff) >>> n) | ((x << (32 - n)) & 0xffffffff);

    final w = List<int>.filled(64, 0);
    for (var offset = 0; offset < msg.length; offset += 64) {
      for (var i = 0; i < 16; i++) {
        w[i] = ((msg[offset + i * 4] << 24) |
                (msg[offset + i * 4 + 1] << 16) |
                (msg[offset + i * 4 + 2] << 8) |
                msg[offset + i * 4 + 3]) &
            0xffffffff;
      }
      for (var i = 16; i < 64; i++) {
        final s0 = rotr(w[i - 15], 7) ^ rotr(w[i - 15], 18) ^ (w[i - 15] >>> 3);
        final s1 = rotr(w[i - 2], 17) ^ rotr(w[i - 2], 19) ^ (w[i - 2] >>> 10);
        w[i] = (w[i - 16] + s0 + w[i - 7] + s1) & 0xffffffff;
      }

      var a = h0, b = h1, c = h2, d = h3, e = h4, f = h5, g = h6, h = h7;
      for (var i = 0; i < 64; i++) {
        final s1 = rotr(e, 6) ^ rotr(e, 11) ^ rotr(e, 25);
        final ch = (e & f) ^ ((~e & 0xffffffff) & g);
        final temp1 = (h + s1 + ch + k[i] + w[i]) & 0xffffffff;
        final s0 = rotr(a, 2) ^ rotr(a, 13) ^ rotr(a, 22);
        final maj = (a & b) ^ (a & c) ^ (b & c);
        final temp2 = (s0 + maj) & 0xffffffff;

        h = g;
        g = f;
        f = e;
        e = (d + temp1) & 0xffffffff;
        d = c;
        c = b;
        b = a;
        a = (temp1 + temp2) & 0xffffffff;
      }

      h0 = (h0 + a) & 0xffffffff;
      h1 = (h1 + b) & 0xffffffff;
      h2 = (h2 + c) & 0xffffffff;
      h3 = (h3 + d) & 0xffffffff;
      h4 = (h4 + e) & 0xffffffff;
      h5 = (h5 + f) & 0xffffffff;
      h6 = (h6 + g) & 0xffffffff;
      h7 = (h7 + h) & 0xffffffff;
    }

    String hex8(int v) => v.toRadixString(16).padLeft(8, '0');
    return '${hex8(h0)}${hex8(h1)}${hex8(h2)}${hex8(h3)}${hex8(h4)}${hex8(h5)}${hex8(h6)}${hex8(h7)}';
  }
}
