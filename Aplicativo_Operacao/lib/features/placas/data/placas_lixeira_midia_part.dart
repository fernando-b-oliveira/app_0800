part of 'placas_service.dart';

extension PlacasLixeiraMidiaExt on PlacasService {
  Future<Map<String, dynamic>> obterSnapshotOsIfs(int woNo) async {
    Map<String, dynamic>? d;
    for (final ep in [
      'WorkOrderHandling.svc/WorkOrderSet(WoNo=$woNo)?\$select=WoNo,MchCode,Contract,ErrDescr,ErrDescrLo,OrgCode',
      'MaintEngApp.svc/ActiveSeparateSet(WoNo=$woNo)?\$select=WoNo,MchCode,Contract,ErrDescr,ErrDescrLo,OrgCode',
    ]) {
      final r = await _ifs.httpIfs('GET', ep);
      if (r['ok'] == true && r['json'] is Map) {
        d = Map<String, dynamic>.from(r['json'] as Map);
        break;
      }
    }
    return {
      'tipo': 'OS',
      'woNo': woNo,
      'tag': d?['MchCode']?.toString() ?? 'OS #$woNo',
      'site': d?['Contract']?.toString() ?? 'CGR',
      'errDescr': d?['ErrDescr']?.toString() ?? 'OS #$woNo restaurada',
      'errDescrLo': d?['ErrDescrLo']?.toString() ?? '',
      'orgCode': d?['OrgCode']?.toString() ?? 'NAV',
    };
  }

  Future<Map<String, dynamic>> obterSnapshotPlacaIfs(String tag, String site) async {
    final encSite = Uri.encodeComponent(site);
    final encTag = Uri.encodeComponent(tag);
    Map<String, dynamic>? obj;
    for (final ep in [
      "MaintEngApp.svc/EquipmentObjectSet(Contract='$encSite',MchCode='$encTag')?\$select=MchCode,MchName,SupMchCode,ObjLevel",
      "FunctionalObjectHandling.svc/EquipmentFunctionalSet(Contract='$encSite',MchCode='$encTag')?\$select=MchCode,MchName,SupMchCode,ObjLevel",
    ]) {
      final rObj = await _ifs.httpIfs('GET', ep);
      if (rObj['ok'] == true && rObj['json'] is Map) {
        obj = Map<String, dynamic>.from(rObj['json'] as Map);
        break;
      }
    }

    final keyRef = PlacasService.keyRefDaPlaca(site, tag);
    final encFiltroPos = Uri.encodeComponent("KeyRef eq '${keyRef.replaceAll("'", "''")}'");
    List posList = const [];
    for (final ep in [
      'MaintEngApp.svc/MapPositionSet?\$filter=$encFiltroPos&\$select=Latitude,Longitude&\$top=5',
      'MapPositionsHandling.svc/MapPositionSet?\$filter=$encFiltroPos&\$select=Latitude,Longitude,DefaultPosition&\$top=5',
    ]) {
      final rPos = await _ifs.httpIfs('GET', ep);
      if (rPos['ok'] == true) {
        posList = (rPos['json']?['value'] as List?) ?? const [];
        break;
      }
    }
    final pos = posList.isNotEmpty && posList.first is Map ? posList.first as Map : null;
    final regObj = regiaoDaTag(tag);

    return {
      'tipo': 'PLACA',
      'tag': tag,
      'site': site,
      'nome': obj?['MchName']?.toString() ?? 'Placa $tag',
      'pai': obj?['SupMchCode']?.toString() ?? (regObj?.pai ?? 'CGR-PROSA'),
      'nivel': obj?['ObjLevel']?.toString() ?? kNivelPlaca,
      'lat': (pos?['Latitude'] as num?)?.toDouble(),
      'lon': (pos?['Longitude'] as num?)?.toDouble(),
    };
  }

  Future<bool> excluirOsIfs(int woNo) async {
    // 1. ReportInWorkOrderHandling (GET SEM $select por SEC-08!)
    final gRep = await _ifs.httpIfs('GET', 'ReportInWorkOrderHandling.svc/ActiveSeparateSet(WoNo=$woNo)');
    if (gRep['status'] == 404) return true;
    if (gRep['ok'] == true) {
      final etagRep = gRep['json']?['@odata.etag']?.toString() ?? '*';
      final dRep = await _ifs.httpIfs(
        'DELETE',
        'ReportInWorkOrderHandling.svc/ActiveSeparateSet(WoNo=$woNo)',
        extraHeaders: {'If-Match': etagRep},
      );
      if (dRep['ok'] == true || dRep['status'] == 404) return true;
    }

    // 2. MaintEngApp Cancel
    final gMaint = await _ifs.httpIfs('GET', 'MaintEngApp.svc/ActiveSeparateSet(WoNo=$woNo)?\$select=WoNo');
    if (gMaint['status'] == 404) return true;
    if (gMaint['ok'] == true) {
      final etagMaint = gMaint['json']?['@odata.etag']?.toString() ?? '*';
      final rCancel = await _ifs.httpIfs(
        'POST',
        'MaintEngApp.svc/ActiveSeparateSet(WoNo=$woNo)/IfsApp.MaintEngApp.ActiveSeparate_Cancel',
        corpo: const <String, dynamic>{},
        extraHeaders: {'If-Match': etagMaint},
      );
      if (rCancel['ok'] == true || rCancel['status'] == 404) return true;
    }

    // 3. Fallbacks supervisor (MSG_FULL)
    var r = await _ifs.httpIfs(
      'DELETE',
      'FaultReportHandling.svc/ActiveSeparateSet(WoNo=$woNo)',
      extraHeaders: {'If-Match': '*'},
    );
    if (r['ok'] == true || r['status'] == 404) return true;
    r = await _ifs.httpIfs(
      'DELETE',
      'PrepareWorkOrderHandling.svc/ActiveSeparateSet(WoNo=$woNo)',
      extraHeaders: {'If-Match': '*'},
    );
    return r['ok'] == true || r['status'] == 404;
  }

  Future<int> excluirMidiasObjetoIfs(String site, String tag) async {
    final siteEsc = site.trim().toUpperCase().replaceAll("'", "''");
    final tagEsc = tag.trim().toUpperCase().replaceAll("'", "''");
    final keyRef = PlacasService.keyRefDaPlaca(siteEsc, tagEsc);
    final encFiltroLib = Uri.encodeComponent(
      "LuName eq 'EquipmentObject' and KeyRef eq '${keyRef.replaceAll("'", "''")}'",
    );

    final libs = <Map<String, dynamic>>[];
    for (final svc in const [
      'MediaPanel.svc',
      'MediaLibraryManagerHandling.svc',
      'TechPortalTaskExecution.svc',
    ]) {
      final rLib = await _ifs.httpIfs('GET', '$svc/MediaLibrarySet?\$filter=$encFiltroLib');
      if (rLib['ok'] == true && rLib['json'] is Map) {
        final vals = (rLib['json']['value'] as List?) ?? const [];
        for (final v in vals) {
          if (v is Map && v['LibraryId'] != null) {
            libs.add(Map<String, dynamic>.from(v));
          }
        }
        if (libs.isNotEmpty) break;
      }
    }

    var removidos = 0;
    for (final lib in libs) {
      final libId = lib['LibraryId'].toString().trim();
      if (libId.isEmpty) continue;
      final encLibId = Uri.encodeComponent(libId);
      final encFiltroItem = Uri.encodeComponent("LibraryId eq '${libId.replaceAll("'", "''")}'");

      final rItemsPanel = await _ifs.httpIfs(
        'GET',
        'MediaPanel.svc/MediaLibraryItemSet?\$filter=$encFiltroItem',
      );
      final itensPanel = rItemsPanel['ok'] == true
          ? ((rItemsPanel['json']?['value'] as List?) ?? const []).whereType<Map>().toList()
          : <Map>[];

      if (itensPanel.isNotEmpty) {
        for (final it in itensPanel) {
          final libItemId = it['LibraryItemId'];
          final itemId = it['ItemId'];
          final etagIt = (it['@odata.etag'] ?? '*').toString();
          if (libItemId != null) {
            final dIt = await _ifs.httpIfs(
              'DELETE',
              "MediaPanel.svc/MediaLibraryItemSet(LibraryId='$encLibId',LibraryItemId=$libItemId)",
              extraHeaders: {'If-Match': etagIt},
            );
            if (dIt['ok'] == true) removidos++;
          }
          if (itemId != null) {
            for (final svcItem in const ['MediaPanel.svc', 'TechPortalTaskExecution.svc']) {
              final dMed = await _ifs.httpIfs(
                'DELETE',
                '$svcItem/MediaItemSet(ItemId=$itemId)',
                extraHeaders: {'If-Match': '*'},
              );
              if (dMed['ok'] == true) {
                removidos++;
                break;
              }
            }
          }
        }
      } else {
        final rMgr = await _ifs.httpIfs(
          'GET',
          "MediaLibraryManagerHandling.svc/MediaLibrarySet(LibraryId='$encLibId')/LibraryItemDetailsArray",
        );
        final itensMgr = rMgr['ok'] == true
            ? ((rMgr['json']?['value'] as List?) ?? const []).whereType<Map>().toList()
            : <Map>[];
        for (final it in itensMgr) {
          final libItemId = it['LibraryItemId'];
          final itemId = it['ItemId'];
          final etagIt = (it['@odata.etag'] ?? '*').toString();
          if (libItemId != null && itemId != null) {
            final dIt = await _ifs.httpIfs(
              'DELETE',
              "MediaLibraryManagerHandling.svc/MediaLibrarySet(LibraryId='$encLibId')/LibraryItemDetailsArray(LibraryItemId='$libItemId',ItemId='$itemId',LibraryId='$encLibId')",
              extraHeaders: {'If-Match': etagIt},
            );
            if (dIt['ok'] == true) removidos++;
          }
          if (itemId != null) {
            final dMed = await _ifs.httpIfs(
              'DELETE',
              'MediaLibraryManagerHandling.svc/MediaItemSet(ItemId=$itemId)',
              extraHeaders: {'If-Match': '*'},
            );
            if (dMed['ok'] == true) removidos++;
          }
        }
      }

      final etagLib = (lib['@odata.etag'] ?? '*').toString();
      for (final svcDel in const ['TechPortalTaskExecution.svc', 'MediaPanel.svc']) {
        final dLib = await _ifs.httpIfs(
          'DELETE',
          "$svcDel/MediaLibrarySet(LibraryId='$encLibId')",
          extraHeaders: {'If-Match': etagLib},
        );
        if (dLib['ok'] == true || dLib['status'] == 404) {
          if (dLib['ok'] == true) removidos++;
          break;
        }
      }
    }
    return removidos;
  }

  Future<Map<String, dynamic>> excluirPlacaCompletaIfs(String tag, String site) async {
    final osList = await buscarOsDaPlaca(tag);
    for (final o in osList) {
      final wn = o['WoNo'];
      if (wn is int) await excluirOsIfs(wn);
    }

    await excluirMidiasObjetoIfs(site, tag);

    final keyRef = PlacasService.keyRefDaPlaca(site, tag);
    final encFiltroPos = Uri.encodeComponent("KeyRef eq '${keyRef.replaceAll("'", "''")}'");
    List listaPos = const [];
    for (final ep in [
      'MapPositionsHandling.svc/MapPositionSet?\$filter=$encFiltroPos&\$select=PositionId',
      'MaintEngApp.svc/MapPositionSet?\$filter=$encFiltroPos&\$select=PositionId',
    ]) {
      final rPos = await _ifs.httpIfs('GET', ep);
      if (rPos['ok'] == true) {
        listaPos = (rPos['json']?['value'] as List?) ?? const [];
        break;
      }
    }
    for (final p in listaPos) {
      if (p is Map && p['PositionId'] != null) {
        final pid = p['PositionId'];
        final dPos = await _ifs.httpIfs(
          'DELETE',
          'MapPositionsHandling.svc/MapPositionSet(PositionId=$pid)',
          extraHeaders: {'If-Match': '*'},
        );
        if (dPos['ok'] != true && dPos['status'] != 404) {
          await _ifs.httpIfs(
            'DELETE',
            'MaintEngApp.svc/MapPositionSet(PositionId=$pid)',
            extraHeaders: {'If-Match': '*'},
          );
        }
      }
    }

    await _ifs.httpIfs(
      'PATCH',
      "FunctionalObjectHandling.svc/EquipmentFunctionalSet(Contract='${Uri.encodeComponent(site)}',MchCode='${Uri.encodeComponent(tag)}')",
      corpo: {'LocationId': null},
      extraHeaders: {'If-Match': '*'},
    );
    final rDelObj = await _ifs.httpIfs(
      'DELETE',
      "FunctionalObjectHandling.svc/EquipmentFunctionalSet(Contract='${Uri.encodeComponent(site)}',MchCode='${Uri.encodeComponent(tag)}')",
      extraHeaders: {'If-Match': '*'},
    );

    final filtroAddr = "LocationId eq '${tag.replaceAll("'", "''")}'";
    final rAddr = await _ifs.httpIfs(
      'GET',
      'LocationHandling.svc/LocationPartyAddressSet?\$filter=${Uri.encodeComponent(filtroAddr)}&\$select=AddressInfoId',
    );
    final listaAddr = (rAddr['json']?['value'] as List?) ?? [];
    for (final a in listaAddr) {
      if (a is Map && a['AddressInfoId'] != null) {
        await _ifs.httpIfs(
          'DELETE',
          "LocationHandling.svc/LocationPartyAddressSet(LocationId='${Uri.encodeComponent(tag)}',AddressInfoId=${a['AddressInfoId']})",
          extraHeaders: {'If-Match': '*'},
        );
      }
    }
    final rDelLoc = await _ifs.httpIfs(
      'DELETE',
      "LocationHandling.svc/LocationSet(LocationId='${Uri.encodeComponent(tag)}')",
      extraHeaders: {'If-Match': '*'},
    );

    return {
      'ok': (rDelObj['ok'] == true || rDelObj['status'] == 404) &&
          (rDelLoc['ok'] == true || rDelLoc['status'] == 404),
      'permissaoNegada': PlacasService._ehErroPermissao(rDelObj) || PlacasService._ehErroPermissao(rDelLoc),
      'erro': '${rDelObj['erro']} ${rDelLoc['erro']}'.trim(),
    };
  }

  Future<bool> restaurarItemLixeiraIfs(Map<String, dynamic> snap) async {
    if (snap['tipo'] == 'OS') {
      final res = await abrirOsPlaca(
        tag: snap['tag']?.toString() ?? '',
        site: snap['site']?.toString() ?? 'CGR',
        servico: snap['errDescr']?.toString().split(' - ').first ?? 'Reforma de placa',
        obs: snap['errDescrLo']?.toString() ?? '',
      );
      return res['ok'] == true;
    } else {
      final tag = snap['tag']?.toString() ?? '';
      final site = snap['site']?.toString() ?? 'CGR';
      final nome = snap['nome']?.toString() ?? 'Placa $tag';
      final pai = snap['pai']?.toString() ?? 'CGR-PROSA';
      final lat = (snap['lat'] as num?)?.toDouble();
      final lon = (snap['lon'] as num?)?.toDouble();

      final r1 = await _ifs.httpIfs(
        'POST',
        'FunctionalObjectHandling.svc/EquipmentFunctionalSet',
        corpo: {
          'Contract': site,
          'MchCode': tag,
          'MchName': nome,
          'SupMchCode': pai,
          'SupContract': site,
          'ObjLevel': kNivelPlaca,
        },
      );
      if (r1['ok'] != true && r1['status'] != 409) return false;

      if (lat != null && lon != null) {
        await renovarLocalizacaoIfs(
          tag: tag,
          site: site,
          novaCoord: CoordenadaLida(lat: lat, lon: lon, formato: 'restaurada', casas: 6),
        );
      }
      return true;
    }
  }
}
