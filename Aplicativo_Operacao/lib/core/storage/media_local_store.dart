import 'dart:io';
import 'package:flutter/services.dart';
import '../logging/app_logger.dart';

class FotoLocalSalva {
  final String caminhoPermanente;
  final String nomeArquivo;
  final String hashDeterministico;
  final int tamanhoBytes;

  const FotoLocalSalva({
    required this.caminhoPermanente,
    required this.nomeArquivo,
    required this.hashDeterministico,
    required this.tamanhoBytes,
  });
}

/// Gerencia armazenamento permanente local de fotos capturadas offline e cálculo
/// determinístico de assinatura para evitar uploads duplicados em retomadas.
class MediaLocalStore {
  static const MethodChannel _channel = MethodChannel('br.com.msgas.placas/cofre_dispositivo');

  /// Lê a tag EXIF `Orientation` (0x0112) de um JPEG. Retorna `1` (normal) quando
  /// não é JPEG ou não há orientação rotacionada.
  static int lerOrientacaoExifJpeg(List<int> bytes) {
    if (bytes.length < 12 || bytes[0] != 0xFF || bytes[1] != 0xD8) return 1;
    var pos = 2;
    while (pos + 4 <= bytes.length) {
      while (pos < bytes.length && bytes[pos] == 0xFF) {
        pos++;
      }
      if (pos >= bytes.length) break;
      final marker = bytes[pos++];
      if (marker == 0xD9 || marker == 0xDA) break;
      if (marker == 0x01 || (marker >= 0xD0 && marker <= 0xD7)) continue;
      if (pos + 2 > bytes.length) break;
      final segLen = (bytes[pos] << 8) | bytes[pos + 1];
      if (segLen < 2 || pos + segLen > bytes.length) break;

      if (marker == 0xE1 &&
          segLen >= 16 &&
          bytes[pos + 2] == 0x45 &&
          bytes[pos + 3] == 0x78 &&
          bytes[pos + 4] == 0x69 &&
          bytes[pos + 5] == 0x66 &&
          bytes[pos + 6] == 0x00 &&
          bytes[pos + 7] == 0x00) {
        final tiff = pos + 8;
        final segEnd = pos + segLen;
        if (tiff + 8 > segEnd) break;
        final little = bytes[tiff] == 0x49 && bytes[tiff + 1] == 0x49;
        final big = bytes[tiff] == 0x4D && bytes[tiff + 1] == 0x4D;
        if (!little && !big) break;

        int u16(int off) {
          if (off + 2 > segEnd) return 0;
          return little
              ? (bytes[off] | (bytes[off + 1] << 8))
              : ((bytes[off] << 8) | bytes[off + 1]);
        }

        int u32(int off) {
          if (off + 4 > segEnd) return 0;
          return little
              ? (bytes[off] | (bytes[off + 1] << 8) | (bytes[off + 2] << 16) | (bytes[off + 3] << 24))
              : ((bytes[off] << 24) | (bytes[off + 1] << 16) | (bytes[off + 2] << 8) | bytes[off + 3]);
        }

        final ifd0 = tiff + u32(tiff + 4);
        if (ifd0 < tiff || ifd0 + 2 > segEnd) break;
        final count = u16(ifd0);
        for (var i = 0; i < count; i++) {
          final entry = ifd0 + 2 + i * 12;
          if (entry + 12 > segEnd) break;
          if (u16(entry) == 0x0112) {
            final orient = u16(entry + 8);
            return (orient >= 1 && orient <= 8) ? orient : 1;
          }
        }
      }
      pos += segLen;
    }
    return 1;
  }

  /// Corrige fisicamente os pixels quando o JPEG traz EXIF `Orientation != 1`,
  /// evitando fotos em pé chegarem deitadas no visualizador do IFS10.
  Future<File> normalizarOrientacaoSeNecessario(File arquivo) async {
    try {
      if (!await arquivo.exists()) return arquivo;
      final bytes = await arquivo.readAsBytes();
      if (lerOrientacaoExifJpeg(bytes) <= 1) return arquivo;
      final normPath = await _channel.invokeMethod<String>('normalizarFotoExifLocal', {
        'caminhoOrigem': arquivo.path,
      });
      if (normPath != null && normPath.trim().isNotEmpty && normPath != arquivo.path) {
        final normFile = File(normPath);
        if (await normFile.exists() && await normFile.length() > 0) {
          return normFile;
        }
      }
    } on MissingPluginException {
      return arquivo;
    } on Object catch (e) {
      AppLogger.i.debug('MediaLocalStore', 'Normalização EXIF opcional ignorada', erro: e);
    }
    return arquivo;
  }

  /// Calcula FNV-1a 64-bit duplo (128 bits hex) + tamanho sem depender de pacotes externos.
  static String calcularAssinaturaBytes(List<int> bytes) {
    var h1 = BigInt.parse('cbf29ce484222325', radix: 16);
    var h2 = BigInt.parse('84222325cbf29ce4', radix: 16);
    final prime = BigInt.parse('100000001b3', radix: 16);
    final mask64 = BigInt.parse('ffffffffffffffff', radix: 16);

    for (var i = 0; i < bytes.length; i++) {
      final b = BigInt.from(bytes[i] & 0xff);
      h1 = ((h1 ^ b) * prime) & mask64;
      h2 = ((h2 ^ BigInt.from((bytes[i] ^ (i & 0xff)) & 0xff)) * prime) & mask64;
    }
    final hex1 = h1.toRadixString(16).padLeft(16, '0');
    final hex2 = h2.toRadixString(16).padLeft(16, '0');
    return '$hex1${hex2}_${bytes.length}';
  }

  Future<FotoLocalSalva> preservarFotoOffline({
    required File arquivoOrigem,
    required String chaveReferencia,
  }) async {
    if (!await arquivoOrigem.exists()) {
      throw Exception('Arquivo da foto não encontrado: ${arquivoOrigem.path}');
    }
    final arquivoPronto = await normalizarOrientacaoSeNecessario(arquivoOrigem);
    final bytes = await arquivoPronto.readAsBytes();
    if (bytes.isEmpty) {
      throw Exception('Foto selecionada está vazia.');
    }

    final hash = calcularAssinaturaBytes(bytes);
    final sep = Platform.pathSeparator;
    final nomeOrig = arquivoPronto.path.split(RegExp(r'[/\\]')).last;
    final extRaw = nomeOrig.contains('.') ? nomeOrig.split('.').last.toLowerCase() : 'jpg';
    final ext = {'jpg', 'jpeg', 'png', 'webp'}.contains(extRaw) ? extRaw : 'jpg';
    final stamp = DateTime.now().millisecondsSinceEpoch;
    final refNumerica = chaveReferencia.hashCode.abs();

    var caminhoFinal = arquivoPronto.path;
    try {
      final salvoNat = await _channel.invokeMethod<String>('salvarFotoLocalOs', {
        'caminhoOrigem': arquivoPronto.path,
        'woNo': refNumerica,
        'itemId': stamp,
      });
      if (salvoNat != null && salvoNat.trim().isNotEmpty && await File(salvoNat).exists()) {
        caminhoFinal = salvoNat;
      }
    } on MissingPluginException {
      // Testes fora do Android copiam para subdiretório temporário controlado caso exista
      try {
        final dir = Directory('${Directory.systemTemp.path}${sep}msgas_fotos_offline');
        if (!await dir.exists()) await dir.create(recursive: true);
        final destino = File('${dir.path}${sep}OFF_${refNumerica}_$stamp.$ext');
        await arquivoPronto.copy(destino.path);
        caminhoFinal = destino.path;
      } catch (e) {
        AppLogger.i.warn('MediaLocalStore', 'Cópia offline em temp falhou, mantendo caminho original', erro: e);
      }
    } catch (e) {
      AppLogger.i.warn('MediaLocalStore', 'Falha ao copiar foto via canal nativo', erro: e);
    }

    return FotoLocalSalva(
      caminhoPermanente: caminhoFinal,
      nomeArquivo: 'MSGAS_${chaveReferencia.replaceAll(RegExp(r'[^a-zA-Z0-9_-]'), '_')}_$stamp.$ext',
      hashDeterministico: hash,
      tamanhoBytes: bytes.length,
    );
  }

  /// Grava bytes em arquivo e delega para [preservarFotoOffline] sem manter Base64 na fila JSON.
  Future<FotoLocalSalva> preservarBytesFotoOffline({
    required Uint8List bytes,
    required String chaveReferencia,
    String extensao = 'jpg',
  }) async {
    if (bytes.isEmpty) {
      throw Exception('Foto selecionada está vazia.');
    }
    final ext = {'jpg', 'jpeg', 'png', 'webp'}.contains(extensao.toLowerCase())
        ? extensao.toLowerCase()
        : 'jpg';
    final sep = Platform.pathSeparator;
    final dirTemp = Directory('${Directory.systemTemp.path}${sep}msgas_fotos_offline_tmp');
    if (!await dirTemp.exists()) await dirTemp.create(recursive: true);
    final safeRef = chaveReferencia.replaceAll(RegExp(r'[^a-zA-Z0-9_-]'), '_');
    final arqTemp = File('${dirTemp.path}${sep}TMP_${safeRef}_${DateTime.now().millisecondsSinceEpoch}.$ext');
    await arqTemp.writeAsBytes(bytes, flush: true);
    final salvo = await preservarFotoOffline(
      arquivoOrigem: arqTemp,
      chaveReferencia: chaveReferencia,
    );
    if (salvo.caminhoPermanente != arqTemp.path) {
      try {
        if (await arqTemp.exists()) await arqTemp.delete();
      } on Object catch (e) {
        AppLogger.i.debug('MediaLocalStore', 'Limpeza de temporário ignorada', erro: e);
      }
    }
    return salvo;
  }

  /// Preserva cópia local de um arquivo PDF sem passar por normalização EXIF de imagem.
  Future<FotoLocalSalva> preservarPdfOffline({
    required File arquivoOrigem,
    required String chaveReferencia,
  }) async {
    if (!await arquivoOrigem.exists()) {
      throw Exception('Arquivo PDF não encontrado no dispositivo.');
    }
    final bytes = await arquivoOrigem.readAsBytes();
    if (bytes.isEmpty) {
      throw Exception('Arquivo PDF selecionado está vazio.');
    }
    final hash = calcularAssinaturaBytes(bytes);
    final sep = Platform.pathSeparator;
    final safeRef = chaveReferencia.replaceAll(RegExp(r'[^a-zA-Z0-9_-]'), '_');
    final stamp = DateTime.now().millisecondsSinceEpoch;
    var caminhoFinal = arquivoOrigem.path;
    try {
      final dir = Directory('${Directory.systemTemp.path}${sep}msgas_pdfs_offline');
      if (!await dir.exists()) await dir.create(recursive: true);
      final destino = File('${dir.path}${sep}PDF_${safeRef}_$stamp.pdf');
      await arquivoOrigem.copy(destino.path);
      caminhoFinal = destino.path;
    } catch (e) {
      AppLogger.i.warn('MediaLocalStore', 'Cópia offline do PDF falhou, mantendo caminho original', erro: e);
    }
    return FotoLocalSalva(
      caminhoPermanente: caminhoFinal,
      nomeArquivo: 'MSGAS_${safeRef}_$stamp.pdf',
      hashDeterministico: hash,
      tamanhoBytes: bytes.length,
    );
  }
}
