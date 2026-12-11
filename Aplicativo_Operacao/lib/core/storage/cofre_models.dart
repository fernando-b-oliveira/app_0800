const int kMaxEventosHistorico = 3000;

class IconeAppOption {
  final String id;
  final String titulo;
  final String subtitulo;
  final String assetPath;
  final int corHex;

  const IconeAppOption({
    required this.id,
    required this.titulo,
    required this.subtitulo,
    required this.assetPath,
    required this.corHex,
  });
}

const List<IconeAppOption> kIconesAppDisponiveis = [
  IconeAppOption(
    id: 'msgas_chama',
    titulo: 'MSGÁS Chama',
    subtitulo: 'Padrão corporativo',
    assetPath: 'assets/icones/msgas_chama.png',
    corHex: 0xFF0E3259,
  ),
  IconeAppOption(
    id: 'msgas_branco',
    titulo: 'MSGÁS Claro',
    subtitulo: 'Fundo branco clean',
    assetPath: 'assets/icones/msgas_branco.png',
    corHex: 0xFF003B6F,
  ),
  IconeAppOption(
    id: 'ifs_roxo',
    titulo: 'IFS Roxo',
    subtitulo: 'Aurena Enterprise',
    assetPath: 'assets/icones/ifs_roxo.png',
    corHex: 0xFF7C3AED,
  ),
  IconeAppOption(
    id: 'ifs_msgas',
    titulo: 'MSGÁS + IFS',
    subtitulo: 'Escudo híbrido',
    assetPath: 'assets/icones/ifs_msgas.png',
    corHex: 0xFF5B21B6,
  ),
  IconeAppOption(
    id: 'campo_radar',
    titulo: 'Campo Radar',
    subtitulo: 'GPS & Placas neon',
    assetPath: 'assets/icones/campo_radar.png',
    corHex: 0xFF0284C7,
  ),
  IconeAppOption(
    id: 'rds_manometro',
    titulo: 'Manômetro RDS',
    subtitulo: 'Pressão & Estações',
    assetPath: 'assets/icones/rds_manometro.png',
    corHex: 0xFF059669,
  ),
];

class PreferenciasApp {
  final String tema; // 'escuro' | 'claro' | 'sistema'
  final double escalaFonte; // 0.85 .. 1.40
  final String iconeApp;
  final String ultimoModulo; // 'placas' | 'os_movel' | 'medidas_rds'
  final String placasRegiao;
  final double placasRaio;
  final String placasRetencaoLixeira;
  final String atualizadoEmIso;

  const PreferenciasApp({
    this.tema = 'escuro',
    this.escalaFonte = 1.0,
    this.iconeApp = 'msgas_chama',
    this.ultimoModulo = 'placas',
    this.placasRegiao = 'AUTO',
    this.placasRaio = 12.0,
    this.placasRetencaoLixeira = '30',
    this.atualizadoEmIso = '',
  });

  PreferenciasApp copyWith({
    String? tema,
    double? escalaFonte,
    String? iconeApp,
    String? ultimoModulo,
    String? placasRegiao,
    double? placasRaio,
    String? placasRetencaoLixeira,
    String? atualizadoEmIso,
  }) {
    final esc = (escalaFonte ?? this.escalaFonte).clamp(0.85, 1.40).toDouble();
    return PreferenciasApp(
      tema: tema ?? this.tema,
      escalaFonte: esc,
      iconeApp: iconeApp ?? this.iconeApp,
      ultimoModulo: ultimoModulo ?? this.ultimoModulo,
      placasRegiao: placasRegiao ?? this.placasRegiao,
      placasRaio: placasRaio ?? this.placasRaio,
      placasRetencaoLixeira: placasRetencaoLixeira ?? this.placasRetencaoLixeira,
      atualizadoEmIso: atualizadoEmIso ?? this.atualizadoEmIso,
    );
  }

  Map<String, dynamic> toJson() => {
        'tema': tema,
        'escalaFonte': escalaFonte,
        'iconeApp': iconeApp,
        'ultimoModulo': ultimoModulo,
        'placasRegiao': placasRegiao,
        'placasRaio': placasRaio,
        'placasRetencaoLixeira': placasRetencaoLixeira,
        'atualizadoEmIso': atualizadoEmIso,
      };

  factory PreferenciasApp.fromJson(Map<String, dynamic> j) {
    final temaRaw = (j['tema'] ?? 'escuro').toString();
    final modRaw = (j['ultimoModulo'] ?? 'placas').toString();
    final iconeRaw = (j['iconeApp'] ?? 'msgas_chama').toString();
    final esc = ((j['escalaFonte'] is num
                ? (j['escalaFonte'] as num).toDouble()
                : double.tryParse('${j['escalaFonte'] ?? ''}')) ??
            1.0)
        .clamp(0.85, 1.40)
        .toDouble();
    final raio = ((j['placasRaio'] is num
                ? (j['placasRaio'] as num).toDouble()
                : double.tryParse('${j['placasRaio'] ?? ''}')) ??
            12.0)
        .clamp(3.0, 200.0)
        .toDouble();
    return PreferenciasApp(
      tema: {'escuro', 'claro', 'sistema'}.contains(temaRaw) ? temaRaw : 'escuro',
      escalaFonte: esc,
      iconeApp: kIconesAppDisponiveis.any((i) => i.id == iconeRaw) ? iconeRaw : 'msgas_chama',
      ultimoModulo: {'placas', 'os_movel', 'medidas_rds'}.contains(modRaw) ? modRaw : 'placas',
      placasRegiao: (j['placasRegiao'] ?? 'AUTO').toString(),
      placasRaio: raio,
      placasRetencaoLixeira: (j['placasRetencaoLixeira'] ?? '30').toString(),
      atualizadoEmIso: (j['atualizadoEmIso'] ?? '').toString(),
    );
  }
}

class EventoHistoricoDispositivo {
  final String id;
  final String modulo; // 'os_movel' | 'medidas_rds' | 'placas'
  final String tipo;
  final String titulo;
  final String subtitulo;
  final String status; // 'ok' | 'pendente' | 'parcial' | 'erro' | 'cancelado'
  final String em;
  final String usuario;
  final String dispositivo;
  final String referencia;
  final Map<String, dynamic> detalhes;

  const EventoHistoricoDispositivo({
    required this.id,
    required this.modulo,
    required this.tipo,
    required this.titulo,
    this.subtitulo = '',
    this.status = 'ok',
    required this.em,
    required this.usuario,
    required this.dispositivo,
    this.referencia = '',
    this.detalhes = const {},
  });

  Map<String, dynamic> toJson() => {
        'id': id,
        'modulo': modulo,
        'tipo': tipo,
        'titulo': titulo,
        'subtitulo': subtitulo,
        'status': status,
        'em': em,
        'usuario': usuario,
        'dispositivo': dispositivo,
        'referencia': referencia,
        'detalhes': detalhes,
      };

  factory EventoHistoricoDispositivo.fromJson(Map<String, dynamic> j) {
    final detRaw = j['detalhes'];
    final det = detRaw is Map ? Map<String, dynamic>.from(detRaw) : <String, dynamic>{};
    return EventoHistoricoDispositivo(
      id: (j['id'] ?? '').toString(),
      modulo: (j['modulo'] ?? 'placas').toString(),
      tipo: (j['tipo'] ?? '').toString(),
      titulo: (j['titulo'] ?? '').toString(),
      subtitulo: (j['subtitulo'] ?? '').toString(),
      status: (j['status'] ?? 'ok').toString(),
      em: (j['em'] ?? '').toString(),
      usuario: (j['usuario'] ?? 'Dispositivo Local').toString(),
      dispositivo: (j['dispositivo'] ?? 'Android').toString(),
      referencia: (j['referencia'] ?? '').toString(),
      detalhes: det,
    );
  }
}

class InfoCofreDispositivo {
  final String modelo;
  final int sdkInt;
  final bool temPermissaoArmazenamento;
  final String caminhoCofre;
  final int tamanhoBytesInterno;
  final int tamanhoBytesExterno;
  final String iconeAtivo;
  final int totalEventos;
  final int totalOsMovel;
  final int totalMedidasRds;
  final int totalPlacas;

  const InfoCofreDispositivo({
    this.modelo = 'Android',
    this.sdkInt = 0,
    this.temPermissaoArmazenamento = false,
    this.caminhoCofre = '',
    this.tamanhoBytesInterno = 0,
    this.tamanhoBytesExterno = 0,
    this.iconeAtivo = 'msgas_chama',
    this.totalEventos = 0,
    this.totalOsMovel = 0,
    this.totalMedidasRds = 0,
    this.totalPlacas = 0,
  });
}
