import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';
import '../../../core/geo/geo_utils.dart';
import '../../../core/geo/regioes.dart';
import '../../../core/logging/app_logger.dart';
import '../../../core/network/ifs_client.dart';
import '../../../core/network/ifs_gateway.dart';
import '../../../core/storage/cofre_dispositivo_service.dart';
import '../../../core/storage/media_local_store.dart';
import '../../os_movel/domain/formatar_falha_campo.dart';
part 'placas_os_part.dart';
part 'placas_lixeira_midia_part.dart';


class PlacaExistente {
  final String tag;
  final String site;
  final double lat;
  final double lon;
  final double distancia;
  final RegiaoPlaca? regiao;

  const PlacaExistente({
    required this.tag,
    required this.site,
    required this.lat,
    required this.lon,
    required this.distancia,
    required this.regiao,
  });
}

class DeteccaoRegiao {
  final RegiaoPlaca regiao;
  final PlacaExistente base;
  final String confianca;

  const DeteccaoRegiao({
    required this.regiao,
    required this.base,
    required this.confianca,
  });
}

/// Serviço de domínio/API para cadastro, busca geográfica, upload de foto,
/// OS e restauração de Placas de Sinalização no IFS10.
class PlacasService {
  final IfsGateway _ifs;

  PlacasService({IfsGateway? ifs}) : _ifs = ifs ?? IfsClient();

  static Map<String, String>? tagDaKeyRef(String? keyRef) {
    if (keyRef == null) return null;
    final m = RegExp(r'CONTRACT=([^^]+)\^MCH_CODE=([^^]+)\^').firstMatch(keyRef);
    if (m == null) return null;
    return {'site': m.group(1)!, 'tag': m.group(2)!};
  }

  static String keyRefDaPlaca(String site, String tag) =>
      'CONTRACT=$site^MCH_CODE=$tag^';

  static int proximoNumero(List<String> tags, RegiaoPlaca regiao) {
    int maior = 0;
    for (final t in tags) {
      final s = t.toUpperCase().trim();
      if (!s.startsWith(regiao.prefixo)) continue;
      final resto = s.substring(regiao.prefixo.length);
      final n = int.tryParse(resto);
      if (n != null && n > maior) maior = n;
    }
    return maior + 1;
  }

  static String tagDaPlaca(RegiaoPlaca regiao, int numero) =>
      '${regiao.prefixo}${numero.toString().padLeft(4, '0')}';

  static DeteccaoRegiao? regiaoPelasVizinhas(List<PlacaExistente> placas) {
    final comRegiao = placas.where((p) => p.regiao != null).toList()
      ..sort((a, b) => a.distancia.compareTo(b.distancia));
    final top5 = comRegiao.take(5).toList();
    if (top5.isEmpty) return null;

    final peso = <String, double>{};
    double total = 0;
    for (final p in top5) {
      final w = 1.0 / (p.distancia + 10.0);
      total += w;
      final id = p.regiao!.id;
      peso[id] = (peso[id] ?? 0.0) + w;
    }
    final entradas = peso.entries.toList()
      ..sort((a, b) => b.value.compareTo(a.value));
    final melhorId = entradas.first.key;
    final parte = entradas.first.value / total;
    final reg = regiaoPorId(melhorId)!;
    final base = top5.firstWhere((p) => p.regiao!.id == melhorId);
    final confianca = parte >= 0.8 ? 'alta' : (parte >= 0.6 ? 'media' : 'baixa');
    return DeteccaoRegiao(regiao: reg, base: base, confianca: confianca);
  }

  static bool _ehErroPermissao(Map<String, dynamic> r) {
    final st = r['status'] as int? ?? 0;
    if (st == 403) return true;
    final err = (r['erro'] ?? '').toString().toLowerCase();
    return err.contains('insufficient privileges') ||
        err.contains('privilégios insuficientes') ||
        err.contains('privilegios insuficientes') ||
        err.contains('se_unauthorized');
  }

  Future<Map<String, dynamic>> buscarPlacasProximas(
    CoordenadaLida coord,
    double raioM,
  ) async {
    final c = GeoUtils.filtroCaixa(coord.lat, coord.lon, raioM * 1.5 + 5.0);
    final f = "Latitude ge ${c.latMin.toStringAsFixed(7)} and "
        "Latitude le ${c.latMax.toStringAsFixed(7)} and "
        "Longitude ge ${c.lonMin.toStringAsFixed(7)} and "
        "Longitude le ${c.lonMax.toStringAsFixed(7)} and "
        "contains(KeyRef,'MCH_CODE=')";
    final encodedF = Uri.encodeComponent(f);
    Map<String, dynamic> ultimo = const {'ok': false, 'erro': 'Sem resposta'};
    for (final ep in [
      'MaintEngApp.svc/MapPositionSet?\$filter=$encodedF&\$select=PositionId,KeyRef,Latitude,Longitude&\$top=300',
      'MapPositionsHandling.svc/MapPositionSet?\$filter=$encodedF&\$select=PositionId,KeyRef,Latitude,Longitude&\$top=300',
    ]) {
      final r = await _ifs.httpIfs('GET', ep);
      ultimo = r;
      if (r['ok'] == true) break;
    }
    if (ultimo['ok'] != true) {
      return {
        'ok': false,
        'status': ultimo['status'] ?? 0,
        'permissaoNegada': _ehErroPermissao(ultimo),
        'erro': ultimo['erro'],
        'placas': <PlacaExistente>[],
      };
    }

    final porTag = <String, PlacaExistente>{};
    final lista = (ultimo['json']?['value'] as List?) ?? [];
    for (final x in lista) {
      if (x is! Map) continue;
      final k = tagDaKeyRef(x['KeyRef']?.toString());
      if (k == null) continue;
      final lat = (x['Latitude'] as num?)?.toDouble();
      final lon = (x['Longitude'] as num?)?.toDouble();
      if (lat == null || lon == null) continue;
      final d = GeoUtils.calcularDistanciaMetros(coord.lat, coord.lon, lat, lon);
      final tag = k['tag']!;
      if (!ehTagDePlaca(tag)) continue;
      if (d <= raioM && (!porTag.containsKey(tag) || d < porTag[tag]!.distancia)) {
        porTag[tag] = PlacaExistente(
          tag: tag,
          site: k['site']!,
          lat: lat,
          lon: lon,
          distancia: d,
          regiao: regiaoDaTag(tag),
        );
      }
    }
    final ordenadas = porTag.values.toList()
      ..sort((a, b) => a.distancia.compareTo(b.distancia));
    return {'ok': true, 'placas': ordenadas};
  }

  Future<Map<String, dynamic>> consultarPlacaPorTag(String tagRaw) async {
    final tag = tagRaw.trim().toUpperCase();
    final site = tag.startsWith('CRB') ? 'CRB' : (tag.startsWith('TLG') ? 'TLG' : 'CGR');
    final encSite = Uri.encodeComponent(site);
    final encTag = Uri.encodeComponent(tag);
    final filtroMant = "Contract eq '${site.replaceAll("'", "''")}' and MchCode eq '${tag.replaceAll("'", "''")}'";

    Map<String, dynamic>? objEncontrado;
    Map<String, dynamic> ultimoObj = const {'ok': false, 'erro': 'Objeto não encontrado'};

    final rMaint = await _ifs.httpIfs(
      'GET',
      "MaintEngApp.svc/EquipmentObjectSet(Contract='$encSite',MchCode='$encTag')?\$select=MchCode,MchName,Contract,SupMchCode,ObjLevel",
    );
    ultimoObj = rMaint;
    if (rMaint['ok'] == true && rMaint['json'] is Map) {
      objEncontrado = Map<String, dynamic>.from(rMaint['json'] as Map);
    }

    if (objEncontrado == null) {
      final rTp = await _ifs.httpIfs(
        'GET',
        'TechPortalTaskExecution.svc/MaintenanceObjectSet?\$filter=${Uri.encodeComponent(filtroMant)}&\$select=MchCode,MchName,Contract,LocationId&\$top=1',
      );
      ultimoObj = rTp;
      final valTp = (rTp['json']?['value'] as List?) ?? const [];
      if (rTp['ok'] == true && valTp.isNotEmpty && valTp.first is Map) {
        objEncontrado = Map<String, dynamic>.from(valTp.first as Map);
      }
    }

    if (objEncontrado == null) {
      final rFunc = await _ifs.httpIfs(
        'GET',
        "FunctionalObjectHandling.svc/EquipmentFunctionalSet(Contract='$encSite',MchCode='$encTag')?\$select=MchCode,MchName,LocationId,Contract",
      );
      ultimoObj = rFunc;
      if (rFunc['ok'] == true && rFunc['json'] is Map) {
        objEncontrado = Map<String, dynamic>.from(rFunc['json'] as Map);
      }
    }

    if (objEncontrado == null) {
      return {
        'ok': false,
        'status': ultimoObj['status'] ?? 0,
        'permissaoNegada': _ehErroPermissao(ultimoObj),
        'erro': ultimoObj['erro'],
      };
    }

    final keyRef = keyRefDaPlaca(site, tag);
    final encFiltroPos = Uri.encodeComponent("KeyRef eq '${keyRef.replaceAll("'", "''")}'");
    List posList = const [];
    for (final ep in [
      'MaintEngApp.svc/MapPositionSet?\$filter=$encFiltroPos&\$select=PositionId,Latitude,Longitude&\$top=5',
      'MapPositionsHandling.svc/MapPositionSet?\$filter=$encFiltroPos&\$select=PositionId,Latitude,Longitude,DefaultPosition&\$top=5',
    ]) {
      final rPos = await _ifs.httpIfs('GET', ep);
      if (rPos['ok'] == true) {
        posList = (rPos['json']?['value'] as List?) ?? const [];
        break;
      }
    }

    Map? pos;
    for (final p in posList) {
      if (p is Map && p['DefaultPosition'] == true) {
        pos = p;
        break;
      }
    }
    pos ??= posList.isNotEmpty && posList.first is Map ? posList.first as Map : null;
    return {'ok': true, 'tag': tag, 'site': site, 'objeto': objEncontrado, 'pos': pos};
  }

  Future<List<String>> listarTagsDaRegiao(RegiaoPlaca regiao) async {
    final tags = <String>[];
    final pref = regiao.prefixo.replaceAll("'", "''");
    final encFiltro = Uri.encodeComponent("startswith(MchCode,'$pref')");

    Future<bool> carregarVia(String baseEp) async {
      bool obteve = false;
      for (int skip = 0; skip < 10000; skip += 2000) {
        final r = await _ifs.httpIfs(
          'GET',
          '$baseEp?\$filter=$encFiltro&\$select=MchCode&\$top=2000&\$skip=$skip',
        );
        if (r['ok'] != true) {
          return obteve;
        }
        obteve = true;
        final v = (r['json']?['value'] as List?) ?? [];
        for (final x in v) {
          if (x is Map && x['MchCode'] != null) {
            tags.add(x['MchCode'].toString());
          }
        }
        if (v.length < 2000) break;
      }
      return obteve;
    }

    final okMaint = await carregarVia('MaintEngApp.svc/EquipmentObjectSet');
    if (!okMaint) {
      await carregarVia('EquipmentObjectNavigatorHandling.svc/EquipmentObjectListSet');
    }
    return tags;
  }

  Future<bool> anexarFotoIfs({
    required String luName,
    required String keyRef,
    required String dataUrlOuBase64,
    required String nomeArquivo,
  }) async {
    try {
      final b64Limpo = dataUrlOuBase64.contains(',')
          ? dataUrlOuBase64.split(',').last
          : dataUrlOuBase64;
      final Uint8List bytes = base64Decode(b64Limpo);
      if (bytes.isEmpty) return false;
      final disp = 'filename=${base64Url.encode(utf8.encode(nomeArquivo))}';
      final nomeCurto = nomeArquivo.replaceAll(RegExp(r'\.[^.]+$'), '');
      final nomeFinal = nomeCurto.length > 60 ? nomeCurto.substring(0, 60) : nomeCurto;

      // 1. Cascata liberada para MSG_TEC_AURENA + fallback supervisor
      final criadores = <(String svc, String ep, Map<String, dynamic> body)>[
        (
          'TechPortalTaskExecution.svc',
          'TechPortalTaskExecution.svc/CreateAndConnectMedia',
          {'LogicalUnitName': luName, 'KeyRef': keyRef, 'Name': nomeFinal},
        ),
        (
          'WorkTaskHandling.svc',
          'WorkTaskHandling.svc/AssistantCreateAndConnectMedia',
          {'LogicalUnitName': luName, 'KeyRef': keyRef, 'Name': nomeFinal},
        ),
        (
          'ReportInWorkOrderHandling.svc',
          'ReportInWorkOrderHandling.svc/AssistantCreateAndConnectMedia',
          {'LogicalUnitName': luName, 'KeyRef': keyRef, 'Name': nomeFinal},
        ),
        (
          'MaintEngApp.svc',
          'MaintEngApp.svc/CreateAndConnectMedia',
          {'LuName': luName, 'KeyRef': keyRef, 'Name': nomeFinal},
        ),
      ];

      dynamic itemIdCriado;
      String svcCriador = '';
      for (final (svc, ep, body) in criadores) {
        try {
          final resItem = await _ifs.httpIfs('POST', ep, corpo: body);
          final id = resItem['json']?['ItemId'] ?? resItem['json']?['value'];
          if (resItem['ok'] == true && id != null) {
            itemIdCriado = id;
            svcCriador = svc;
            break;
          }
        } catch (e) {
          AppLogger.i.warn('PlacasService', 'Tentativa CreateAndConnectMedia falhou em $ep', erro: e);
        }
      }

      if (itemIdCriado != null) {
        final servicosUpload = <String>[
          if (svcCriador.isNotEmpty) svcCriador,
          for (final s in const [
            'TechPortalTaskExecution.svc',
            'WorkTaskHandling.svc',
            'ReportInWorkOrderHandling.svc',
            'MaintEngApp.svc',
          ])
            if (s != svcCriador) s,
        ];
        for (final svcUp in servicosUpload) {
          var etagItem = '*';
          try {
            final gItem = await _ifs.httpIfs(
              'GET',
              '$svcUp/MediaItemSet(ItemId=$itemIdCriado)?\$select=ItemId',
            );
            if (gItem['json']?['@odata.etag'] != null) {
              etagItem = gItem['json']['@odata.etag'].toString();
            }
          } catch (e) {
            AppLogger.i.warn('PlacasService', 'ETag indisponível para foto $itemIdCriado em $svcUp', erro: e);
          }
          for (final metodo in const ['PATCH', 'PUT']) {
            final rUp = await _ifs.patchBinarioIfs(
              '$svcUp/MediaItemSet(ItemId=$itemIdCriado)/MediaObject',
              bytes,
              metodo: metodo,
              extraHeaders: {
                'X-IFS-Content-Disposition': disp,
                'If-Match': etagItem,
              },
            );
            if (rUp['ok'] == true) return true;
          }
        }
      }

      // 2. Fallback via MediaPanel / MediaItemHandling (FND_ADMIN / MSG_FULL)
      String? libId;
      final filtro = "LuName eq '$luName' and KeyRef eq '${keyRef.replaceAll("'", "''")}'";
      final check = await _ifs.httpIfs(
        'GET',
        'MediaPanel.svc/MediaLibrarySet?\$filter=${Uri.encodeComponent(filtro)}',
      );
      final listaLib = (check['json']?['value'] as List?) ?? [];
      if (check['ok'] == true && listaLib.isNotEmpty && listaLib.first is Map) {
        libId = listaLib.first['LibraryId']?.toString();
      } else {
        final cr = await _ifs.httpIfs(
          'POST',
          'MediaPanel.svc/MediaLibrarySet',
          corpo: {'LuName': luName, 'KeyRef': keyRef},
        );
        if (cr['ok'] == true && cr['json'] is Map) {
          libId = cr['json']['LibraryId']?.toString();
        }
      }
      if (libId == null || libId.isEmpty) return false;

      final item = await _ifs.httpIfs(
        'POST',
        'MediaItemHandling.svc/MediaItemSet',
        corpo: {
          'Name': nomeFinal,
          'Description': nomeArquivo,
          'MediaItemType': 'Image',
        },
      );
      if (item['ok'] != true || item['json']?['ItemId'] == null) return false;
      final itemId = item['json']['ItemId'];
      final etag = item['json']['@odata.etag']?.toString() ?? '*';

      bool uploadOk = false;
      for (final metodo in ['PATCH', 'PUT']) {
        final rUp = await _ifs.patchBinarioIfs(
          'MediaItemHandling.svc/MediaItemSet(ItemId=$itemId)/MediaObject',
          bytes,
          metodo: metodo,
          extraHeaders: {
            'X-IFS-Content-Disposition': disp,
            'If-Match': etag,
          },
        );
        if (rUp['ok'] == true) {
          uploadOk = true;
          break;
        }
      }
      if (!uploadOk) return false;

      final link = await _ifs.httpIfs(
        'POST',
        'MediaPanel.svc/MediaLibraryItemSet',
        corpo: {
          'LibraryId': libId,
          'ItemId': itemId is int ? itemId : int.tryParse(itemId.toString()) ?? itemId,
          'MediaPrintOption': 'DoNotPrint',
        },
      );
      return link['ok'] == true;
    } catch (e) {
      AppLogger.i.warn('PlacasService', 'Falha ao anexar foto no IFS', erro: e);
      return false;
    }
  }

  Future<String?> _resolverFotoParaBase64({
    String? fotoBase64,
    String? fotoLocalPath,
  }) async {
    if (fotoBase64 != null && fotoBase64.trim().isNotEmpty) {
      return fotoBase64;
    }
    final path = fotoLocalPath?.trim() ?? '';
    if (path.isEmpty) return null;
    try {
      final arqOrig = File(path);
      if (await arqOrig.exists()) {
        final arq = await MediaLocalStore().normalizarOrientacaoSeNecessario(arqOrig);
        final bytes = await arq.readAsBytes();
        if (bytes.isNotEmpty) return base64Encode(bytes);
      }
    } on Object catch (e) {
      AppLogger.i.warn('PlacasService', 'Falha ao ler foto local da placa', erro: e);
    }
    return null;
  }

  Future<Map<String, dynamic>> criarPlacaCompleta({
    required RegiaoPlaca regiao,
    required CoordenadaLida coord,
    required double raioMesmaM,
    required String nota,
    required void Function(String) aoPasso,
    String? ruaOuReferencia,
    String? fotoBase64,
    String? fotoLocalPath,
    bool forcarCriar = false,
    String? tagPredefinida,
    String? nomePredefinido,
    int? numeroPredefinido,
    void Function(String id, String estado, String texto)? aoEtapa,
    bool Function()? isCancelado,
  }) async {
    bool cancelado() => isCancelado?.call() == true;

    String tag = tagPredefinida ?? '';
    int numero = numeroPredefinido ?? 1;
    String nome = nomePredefinido ?? '';

    if (tag.isEmpty) {
      aoPasso('Conferindo de novo se já existe placa aqui…');
      final v = await buscarPlacasProximas(coord, raioMesmaM);
      if (v['ok'] == true) {
        final pl = v['placas'] as List<PlacaExistente>;
        if (pl.isNotEmpty && !forcarCriar) {
          final p = pl.first;
          return {
            'ok': false,
            'etapa': 'revisao',
            'ja': p,
            'erro': 'Agora já existe a placa ${p.tag} a ${p.distancia.toStringAsFixed(1)} m.',
          };
        }
      }

      aoPasso('Lendo a numeração da região no IFS…');
      final tags = await listarTagsDaRegiao(regiao);
      numero = proximoNumero(tags, regiao);
      tag = tagDaPlaca(regiao, numero);
      nome = nomePredefinido ?? 'Placa ${regiao.nomePlaca} $numero';
    } else if (nome.isEmpty) {
      nome = 'Placa ${regiao.nomePlaca} $numero';
    }

    final String coordStr = '${coord.lat.toStringAsFixed(6)}, ${coord.lon.toStringAsFixed(6)}';
    final String keyRef = keyRefDaPlaca(regiao.site, tag);

    if (cancelado()) return {'ok': false, 'cancelado': true, 'tag': tag};
    aoPasso('1/5 Criando Objeto Funcional $tag…');
    aoEtapa?.call('st1', 'rodando', 'Criando Objeto Funcional $tag...');
    final corpoObj = {
      'Contract': regiao.site,
      'MchCode': tag,
      'MchName': nome,
      'SupMchCode': regiao.pai,
      'SupContract': regiao.site,
      'ObjLevel': kNivelPlaca,
    };
    final c = await _ifs.httpIfs('POST', 'FunctionalObjectHandling.svc/EquipmentFunctionalSet', corpo: corpoObj);
    if (c['ok'] != true) {
      final permNegada = _ehErroPermissao(c);
      final msgErro = permNegada
          ? 'Sem permissão no IFS (perfil MSG_TEC_AURENA) para criar Objeto Funcional ($tag). Salve na Fila Offline para um supervisor subir ou solicite à TI a projeção FunctionalObjectHandling.'
          : 'IFS recusou a criação de $tag: ${c['erro']}';
      aoEtapa?.call('st1', 'erro', msgErro);
      return {
        'ok': false,
        'permissaoNegada': permNegada,
        'etapa': 'objeto',
        'tag': tag,
        'erro': msgErro,
      };
    }
    aoEtapa?.call('st1', 'ok', 'Objeto Funcional $tag criado');

    bool locationCriada = false;
    bool locationVinculada = false;
    bool mapPositionCriada = false;

    if (cancelado()) {
      return {
        'ok': false,
        'cancelado': true,
        'tag': tag,
        'objetoCriado': true,
      };
    }
    aoPasso('2/5 Criando ID Local ($tag) e Endereço 3…');
    aoEtapa?.call('st2', 'rodando', 'Criando Location $tag...');
    final r2 = await _ifs.httpIfs(
      'POST',
      'LocationHandling.svc/LocationSet',
      corpo: {'LocationId': tag, 'Name': 'Location $tag'},
    );
    if (r2['ok'] == true || r2['status'] == 409) {
      locationCriada = true;
      aoEtapa?.call('st2', 'ok', 'Location $tag criada');
    } else {
      aoEtapa?.call('st2', 'erro', 'Falha em Location: ${r2['erro']}');
    }

    if (cancelado()) {
      return {
        'ok': false,
        'cancelado': true,
        'tag': tag,
        'objetoCriado': true,
        'locationCriada': locationCriada,
      };
    }
    aoEtapa?.call('st3', 'rodando', 'Gravando Endereço 3 ($coordStr)...');
    final r3 = await _ifs.httpIfs(
      'POST',
      "LocationHandling.svc/LocationSet(LocationId='${Uri.encodeComponent(tag)}')/LocationAddressArray",
      corpo: {
        'LocationId': tag,
        'PartyType': 'Company',
        'VisitAddress': true,
        'PositionAddress': true,
        'PrimaryAddress': true,
        'LocationSpecificAddress': true,
        'CountryCode': 'BR',
        'Address1': (ruaOuReferencia != null && ruaOuReferencia.trim().isNotEmpty)
            ? ruaOuReferencia.trim()
            : nome,
        'Address2': 'Campo Grande - MS',
        'Address3': coordStr,
      },
    );
    aoEtapa?.call(
      'st3',
      r3['ok'] == true ? 'ok' : 'erro',
      r3['ok'] == true ? 'Endereço 3 gravado ($coordStr)' : 'Falha no Endereço 3: ${r3['erro']}',
    );

    if (cancelado()) {
      return {
        'ok': false,
        'cancelado': true,
        'tag': tag,
        'objetoCriado': true,
        'locationCriada': locationCriada,
      };
    }
    aoPasso('3/5 Vinculando ID Local no Objeto…');
    aoEtapa?.call('st4', 'rodando', 'Vinculando ID Local $tag no Objeto...');
    final r4 = await _ifs.httpIfs(
      'PATCH',
      "FunctionalObjectHandling.svc/EquipmentFunctionalSet(Contract='${Uri.encodeComponent(regiao.site)}',MchCode='${Uri.encodeComponent(tag)}')",
      corpo: {'LocationId': tag},
      extraHeaders: {'If-Match': '*'},
    );
    if (r4['ok'] == true) {
      locationVinculada = true;
      aoEtapa?.call('st4', 'ok', 'ID Local $tag vinculado no Objeto');
    } else {
      aoEtapa?.call('st4', 'erro', 'Falha ao vincular ID Local: ${r4['erro']}');
    }

    if (cancelado()) {
      return {
        'ok': false,
        'cancelado': true,
        'tag': tag,
        'objetoCriado': true,
        'locationCriada': locationCriada,
        'locationVinculada': locationVinculada,
      };
    }
    aoPasso('4/5 Cadastrando Mapear Posições…');
    aoEtapa?.call('st5', 'rodando', 'Cadastrando Mapear Posições...');
    final corpoPosMin = {
      'LuName': 'EquipmentObject',
      'KeyRef': keyRef,
      'Latitude': coord.lat,
      'Longitude': coord.lon,
    };
    final corpoPosFull = {
      ...corpoPosMin,
      'DefaultPosition': true,
    };
    var rPos = await _ifs.httpIfs(
      'POST',
      'MapPositionsHandling.svc/MapPositionSet',
      corpo: {...corpoPosFull, 'Notes': nota.substring(0, math.min(200, nota.length))},
      extraHeaders: {'Prefer': 'return=representation'},
    );
    if (rPos['ok'] != true) {
      rPos = await _ifs.httpIfs(
        'POST',
        'MapPositionsHandling.svc/MapPositionSet',
        corpo: corpoPosFull,
        extraHeaders: {'Prefer': 'return=representation'},
      );
    }
    if (rPos['ok'] != true) {
      rPos = await _ifs.httpIfs(
        'POST',
        'MaintEngApp.svc/MapPositionSet',
        corpo: corpoPosMin,
      );
    }
    if (rPos['ok'] == true) {
      mapPositionCriada = true;
      aoEtapa?.call('st5', 'ok', 'Mapear Posições cadastrado');
    } else {
      aoEtapa?.call('st5', 'erro', 'Falha em Mapear Posições: ${rPos['erro']}');
    }

    bool fotoOk = false;
    if (!cancelado()) {
      final fotoResolvidaB64 = await _resolverFotoParaBase64(
        fotoBase64: fotoBase64,
        fotoLocalPath: fotoLocalPath,
      );
      if (fotoResolvidaB64 != null && fotoResolvidaB64.isNotEmpty) {
        aoPasso('5/5 Anexando Foto ao Objeto $tag…');
        aoEtapa?.call('st6', 'rodando', 'Enviando e anexando foto ao Objeto $tag...');
        fotoOk = await anexarFotoIfs(
          luName: 'EquipmentObject',
          keyRef: keyRef,
          dataUrlOuBase64: fotoResolvidaB64,
          nomeArquivo: '$tag.jpg',
        );
        aoEtapa?.call(
          'st6',
          fotoOk ? 'ok' : 'erro',
          fotoOk ? 'Foto anexada com sucesso ao Objeto' : 'Falha ao anexar foto no Objeto',
        );
      } else {
        aoEtapa?.call('st6', 'aviso', 'Sem foto selecionada');
      }
    }

    return {
      'ok': true,
      'tag': tag,
      'site': regiao.site,
      'nome': nome,
      'numero': numero,
      'fotoAnexada': fotoOk,
      'objetoCriado': true,
      'locationCriada': locationCriada,
      'locationVinculada': locationVinculada,
      'mapPositionCriada': mapPositionCriada,
    };
  }

  Future<bool> renovarLocalizacaoIfs({
    required String tag,
    required String site,
    required CoordenadaLida novaCoord,
  }) async {
    final keyRef = keyRefDaPlaca(site, tag);
    final coordStr = '${novaCoord.lat.toStringAsFixed(6)}, ${novaCoord.lon.toStringAsFixed(6)}';
    final encFiltroPos = Uri.encodeComponent("KeyRef eq '${keyRef.replaceAll("'", "''")}'");

    List listaPos = const [];
    for (final ep in [
      'MaintEngApp.svc/MapPositionSet?\$filter=$encFiltroPos&\$select=PositionId,Latitude,Longitude&\$top=5',
      'MapPositionsHandling.svc/MapPositionSet?\$filter=$encFiltroPos&\$select=PositionId,DefaultPosition&\$top=5',
    ]) {
      final rPos = await _ifs.httpIfs('GET', ep);
      if (rPos['ok'] == true) {
        listaPos = (rPos['json']?['value'] as List?) ?? const [];
        break;
      }
    }

    Map? posAlvo;
    for (final p in listaPos) {
      if (p is Map && p['DefaultPosition'] == true) {
        posAlvo = p;
        break;
      }
    }
    posAlvo ??= listaPos.isNotEmpty && listaPos.first is Map ? listaPos.first as Map : null;

    bool okPos = false;
    if (posAlvo != null && posAlvo['PositionId'] != null) {
      final pid = posAlvo['PositionId'];
      var etag = posAlvo['@odata.etag']?.toString() ?? '';
      if (etag.isEmpty) {
        try {
          final gPos = await _ifs.httpIfs('GET', 'MaintEngApp.svc/MapPositionSet(PositionId=$pid)?\$select=PositionId');
          etag = gPos['json']?['@odata.etag']?.toString() ?? '*';
        } catch (e) {
          AppLogger.i.debug('PlacasService', 'ETag MapPosition fallback $pid', erro: e);
          etag = '*';
        }
      }
      final rMaintPatch = await _ifs.httpIfs(
        'PATCH',
        'MaintEngApp.svc/MapPositionSet(PositionId=$pid)',
        corpo: {'Latitude': novaCoord.lat, 'Longitude': novaCoord.lon},
        extraHeaders: {'If-Match': etag.isNotEmpty ? etag : '*'},
      );
      okPos = rMaintPatch['ok'] == true;
      if (!okPos) {
        final rHandPatch = await _ifs.httpIfs(
          'PATCH',
          'MapPositionsHandling.svc/MapPositionSet(PositionId=$pid)',
          corpo: {'Latitude': novaCoord.lat, 'Longitude': novaCoord.lon},
          extraHeaders: {'If-Match': '*'},
        );
        okPos = rHandPatch['ok'] == true;
      }
    } else {
      final rMaintCreate = await _ifs.httpIfs(
        'POST',
        'MaintEngApp.svc/MapPositionSet',
        corpo: {
          'LuName': 'EquipmentObject',
          'KeyRef': keyRef,
          'Latitude': novaCoord.lat,
          'Longitude': novaCoord.lon,
        },
      );
      okPos = rMaintCreate['ok'] == true;
      if (!okPos) {
        final rHandCreate = await _ifs.httpIfs(
          'POST',
          'MapPositionsHandling.svc/MapPositionSet',
          corpo: {
            'LuName': 'EquipmentObject',
            'KeyRef': keyRef,
            'Latitude': novaCoord.lat,
            'Longitude': novaCoord.lon,
            'DefaultPosition': true,
          },
        );
        okPos = rHandCreate['ok'] == true;
      }
    }

    // LocationHandling / FunctionalObjectHandling são best-effort (retornam 403 em MSG_TEC_AURENA)
    try {
      final rLoc = await _ifs.httpIfs(
        'POST',
        'LocationHandling.svc/LocationSet',
        corpo: {'LocationId': tag, 'Name': 'Location $tag'},
      );
      if (rLoc['ok'] == true || rLoc['status'] == 409) {
        final filtroAddr = "LocationId eq '${tag.replaceAll("'", "''")}'";
        final rAddr = await _ifs.httpIfs(
          'GET',
          'LocationHandling.svc/LocationPartyAddressSet?\$filter=${Uri.encodeComponent(filtroAddr)}&\$select=AddressInfoId',
        );
        final listaAddr = (rAddr['json']?['value'] as List?) ?? [];
        if (listaAddr.isNotEmpty && listaAddr.first is Map) {
          final addrId = listaAddr.first['AddressInfoId'];
          await _ifs.httpIfs(
            'PATCH',
            "LocationHandling.svc/LocationPartyAddressSet(LocationId='${Uri.encodeComponent(tag)}',AddressInfoId=$addrId)",
            corpo: {'Address3': coordStr, 'PositionAddress': true, 'PrimaryAddress': true},
            extraHeaders: {'If-Match': '*'},
          );
        } else if (rAddr['ok'] == true) {
          await _ifs.httpIfs(
            'POST',
            "LocationHandling.svc/LocationSet(LocationId='${Uri.encodeComponent(tag)}')/LocationAddressArray",
            corpo: {
              'LocationId': tag,
              'PartyType': 'Company',
              'VisitAddress': true,
              'PositionAddress': true,
              'PrimaryAddress': true,
              'LocationSpecificAddress': true,
              'CountryCode': 'BR',
              'Address1': 'Placa $tag',
              'Address2': 'Campo Grande - MS',
              'Address3': coordStr,
            },
          );
        }
        await _ifs.httpIfs(
          'PATCH',
          "FunctionalObjectHandling.svc/EquipmentFunctionalSet(Contract='${Uri.encodeComponent(site)}',MchCode='${Uri.encodeComponent(tag)}')",
          corpo: {'LocationId': tag},
          extraHeaders: {'If-Match': '*'},
        );
      }
    } catch (e) {
      AppLogger.i.debug('PlacasService', 'Atualização opcional de Location ignorada ($tag)', erro: e);
    }
    return okPos;
  }

}
