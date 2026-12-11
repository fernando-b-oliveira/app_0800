import 'dart:async';
import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_inappwebview/flutter_inappwebview.dart';
import 'package:image_picker/image_picker.dart';
import '../../../core/focus/modo_foco_controller.dart';
import '../../../core/logging/app_logger.dart';
import '../../../core/network/ifs_error.dart';
import '../../../core/storage/cofre_dispositivo_service.dart';
import '../../../core/storage/media_local_store.dart';
import '../../../core/sync/sync_engine.dart';
import '../../../core/sync/sync_job.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/ui/field_components.dart';
import '../data/os_movel_service.dart';
import '../domain/formatar_falha_campo.dart';
import 'bloco_falha_tarefa_painel.dart';
import 'os_foco_fullscreen_screen.dart';
import 'widgets/os_movel_dialogs.dart';
import 'widgets/os_movel_fotos_widgets.dart';
import 'widgets/os_movel_horarios_sheet.dart';
import 'widgets/os_pdf_anexo_dialog.dart';

part 'widgets/os_movel_card_acoes_part.dart';
part 'widgets/os_movel_card_campos_part.dart';

class OsMovelCard extends StatelessWidget {
  final OrdemMovelItem item;
  final int index;
  final int total;
  final bool aberta;
  final bool criadaNoApp;
  final Map<String, dynamic> rascunho;
  final TecnicoMovel tecnico;
  final OsMovelService service;
  final SyncEngine? syncEngine;
  final VoidCallback onToggle;
  final ValueChanged<bool> onMover;
  final VoidCallback onChanged;
  final VoidCallback onRecarregarTarefas;
  final ValueChanged<String>? onDiretrizAlterada;
  final VoidCallback? onCancelada;
  final ValueChanged<String> onMsg;
  final VoidCallback onFinalizada;

  const OsMovelCard({
    super.key,
    required this.item,
    required this.index,
    required this.total,
    required this.aberta,
    this.criadaNoApp = false,
    required this.rascunho,
    required this.tecnico,
    required this.service,
    this.syncEngine,
    required this.onToggle,
    required this.onMover,
    required this.onChanged,
    required this.onRecarregarTarefas,
    this.onDiretrizAlterada,
    this.onCancelada,
    required this.onMsg,
    required this.onFinalizada,
  });

  static const List<(String, String, IconData, Color)> _metaPontos = [
    ('saida', '1. Saída', Icons.directions_car_filled_rounded, Color(0xFF0EA5E9)),
    ('chegada', '2. Chegada', Icons.place_rounded, Color(0xFF8B5CF6)),
    ('inicioBo', '3. Diagnóstico', Icons.handyman_rounded, Color(0xFFF59E0B)),
    ('fim', '4. Fim', Icons.flag_circle_rounded, Color(0xFF10B981)),
  ];

  static IconData _iconeOcorrencia(String oc) {
    switch (oc) {
      case 'Cheiro de Gás':
        return Icons.air_rounded;
      case 'Falta de Gás':
        return Icons.block_rounded;
      case 'Vazamento de Gás':
        return Icons.warning_amber_rounded;
      case 'Incêndio':
        return Icons.local_fire_department_rounded;
      case 'Pressão alterada':
        return Icons.speed_rounded;
      case 'Solic. Acompanhamento':
        return Icons.construction_rounded;
      case 'Trote':
        return Icons.phone_disabled_rounded;
      case 'Teste de comunicação':
        return Icons.cell_tower_rounded;
      default:
        return Icons.edit_note_rounded;
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = FieldOpsColors.of(context);
    final prox = proximoPontoSequencial(_pontos, item.objstate, pontosNaoTem: _pontosNaoTem);
    final is0800 = rascunho['is0800'] == true;
    final isAcomp = rascunho['isAcomp'] == true;
    final tecNome = (rascunho['tecnicoNome'] ?? tecnico.resourceId).toString();
    final tarefas = item.tarefas;
    final tarSelSeq = rascunho['tarefaSel'] as int? ??
        (tarefas != null && tarefas.isNotEmpty ? tarefas.first.taskSeq : item.taskSeq);

    final rot = rotuloEstadoExec(item.objstate);
    final corStatus = Color(rot.corHex);
    final pontosFeitos = ['saida', 'chegada', 'inicioBo', 'fim']
        .where((k) => (_pontos[k] ?? '').trim().isNotEmpty || _pontosNaoTem[k] == true)
        .length;

    final ocorAtual = (_d0800['ocorrencia'] ?? '').toString();
    final ocorOutros = is0800 &&
        _d0800['semOcorrencia'] != true &&
        ocorAtual.trim().toLowerCase() == 'outros';

    final estagioAcomp = {'S_DANO', 'C_DANO'}.contains((_dAcomp['estagio'] ?? 'S_DANO').toString())
        ? (_dAcomp['estagio'] ?? 'S_DANO').toString()
        : 'S_DANO';
    final osAtiva = !kEstadosOsConcluidos.contains(item.woObjstate.toUpperCase());

    return Card(
      margin: const EdgeInsets.only(bottom: 11),
      color: c.surface,
      elevation: aberta ? 4 : 1,
      clipBehavior: Clip.antiAlias,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: BorderSide(
          color: aberta ? c.accent : c.border,
          width: aberta ? 1.3 : 1,
        ),
      ),
      child: Container(
        decoration: BoxDecoration(
          border: Border(left: BorderSide(color: corStatus, width: 4.5)),
        ),
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // Cabeçalho compacto da OS
              InkWell(
                onTap: onToggle,
                borderRadius: BorderRadius.circular(10),
                child: Row(
                  children: [
                    Column(
                      children: [
                        InkWell(
                          onTap: index == 0 ? null : () => onMover(true),
                          child: Icon(Icons.keyboard_arrow_up_rounded, size: 20, color: index == 0 ? c.borderSubtle : c.textSecondary),
                        ),
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1),
                          decoration: BoxDecoration(
                            color: c.chipBg,
                            borderRadius: BorderRadius.circular(6),
                          ),
                          child: Text(
                            '${index + 1}º',
                            style: TextStyle(fontSize: 9.5, fontWeight: FontWeight.w800, color: c.textSecondary),
                          ),
                        ),
                        InkWell(
                          onTap: index == total - 1 ? null : () => onMover(false),
                          child: Icon(Icons.keyboard_arrow_down_rounded, size: 20, color: index == total - 1 ? c.borderSubtle : c.textSecondary),
                        ),
                      ],
                    ),
                    const SizedBox(width: 9),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Text(
                                'OS #${item.woNo}',
                                style: TextStyle(fontWeight: FontWeight.w900, fontSize: 14.5, color: c.textPrimary),
                              ),
                              const SizedBox(width: 6),
                              if (is0800)
                                _microBadge('0800', c.danger, c.danger),
                              if (isAcomp) ...[
                                const SizedBox(width: 4),
                                _microBadge('ACOMP', c.success, c.success),
                              ],
                              if (criadaNoApp) ...[
                                const SizedBox(width: 4),
                                _microBadge('APP', c.accent, c.accent),
                              ],
                              const Spacer(),
                              Container(
                                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2.5),
                                decoration: BoxDecoration(
                                  color: corStatus.withOpacity(0.18),
                                  borderRadius: BorderRadius.circular(99),
                                  border: Border.all(color: corStatus.withOpacity(0.85)),
                                ),
                                child: Text(
                                  rot.texto,
                                  style: TextStyle(fontSize: 10, fontWeight: FontWeight.w800, color: c.isDark ? Colors.white : corStatus),
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 4),
                          Text(
                            item.titulo,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(fontSize: 13, color: c.textSecondary, fontWeight: FontWeight.w600),
                          ),
                          const SizedBox(height: 5),
                          Row(
                            children: [
                              Icon(Icons.place_outlined, size: 13, color: c.accent),
                              const SizedBox(width: 3),
                              Expanded(
                                child: Text(
                                  item.mchDesc.isNotEmpty
                                      ? item.mchDesc
                                      : (item.mchCode.isNotEmpty ? item.mchCode : 'Site ${item.site}'),
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(fontSize: 11, color: c.textMuted),
                                ),
                              ),
                              Row(
                                children: [
                                  for (var p = 0; p < 4; p++)
                                    Container(
                                      width: 6,
                                      height: 6,
                                      margin: const EdgeInsets.only(right: 2.5),
                                      decoration: BoxDecoration(
                                        shape: BoxShape.circle,
                                        color: p < pontosFeitos ? c.success : c.border,
                                      ),
                                    ),
                                  const SizedBox(width: 3),
                                  Text(
                                    '$pontosFeitos/4',
                                    style: TextStyle(fontSize: 10.5, color: c.accentSoft, fontWeight: FontWeight.w800),
                                  ),
                                  if (_fotos.isNotEmpty) ...[
                                    const SizedBox(width: 6),
                                    Text(
                                      '📷 ${_fotos.length}',
                                      style: TextStyle(fontSize: 10.5, color: c.warning, fontWeight: FontWeight.w800),
                                    ),
                                  ],
                                ],
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 4),
                    Icon(aberta ? Icons.keyboard_arrow_up_rounded : Icons.keyboard_arrow_down_rounded, color: c.textMuted),
                  ],
                ),
              ),

              if (aberta) ...[
                Divider(color: c.border, height: 18),
                FieldTechnicalDetailsTile(
                  items: {
                    'OS': '#${item.woNo}',
                    if (item.taskSeq > 0) 'TaskSeq': '${item.taskSeq}',
                    if (item.executionInstanceSeq > 0) 'ExecSeq': '${item.executionInstanceSeq}',
                    'Site/Org': '${item.site}/${item.orgCode}',
                    if (item.mchCode.isNotEmpty) 'MchCode': item.mchCode,
                  },
                ),
                const SizedBox(height: 8),
                if (!osAtiva)
                  Container(
                    margin: const EdgeInsets.only(bottom: 10),
                    padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 8),
                    decoration: BoxDecoration(
                      color: c.success.withOpacity(0.14),
                      borderRadius: BorderRadius.circular(11),
                      border: Border.all(color: c.success.withOpacity(0.6)),
                    ),
                    child: Row(
                      children: [
                        Icon(Icons.visibility_rounded, size: 16, color: c.success),
                        const SizedBox(width: 7),
                        Expanded(
                          child: Text(
                            'OS finalizada em campo — exibindo os campos preenchidos em modo consulta.',
                            style: TextStyle(fontSize: 11.5, color: c.success, fontWeight: FontWeight.w700),
                          ),
                        ),
                      ],
                    ),
                  ),
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: [
                    if (osAtiva)
                      _btnAcaoRapida(
                        c,
                        icon: Icons.edit_calendar_rounded,
                        label: 'Horários',
                        destaque: true,
                        onTap: () => _abrirPainelTodosHorarios(context),
                      ),
                    _btnAcaoRapida(
                      c,
                      icon: Icons.map_outlined,
                      label: 'Rota Maps',
                      onTap: _abrirRotaMaps,
                    ),
                    if (osAtiva)
                      _btnAcaoRapida(
                        c,
                        icon: Icons.cloud_upload_outlined,
                        label: 'Salvar Parcial',
                        onTap: () async {
                          final txt = montarTextoFalhaCampo(
                            falhaOriginal: item.falhaOriginal,
                            tecnicoNome: tecNome,
                            pontos: _pontos,
                            pontosNaoTem: _pontosNaoTem,
                            pontosBatidos: _pontosBatidos,
                            pontosEditadosManual: _pontosEditadosManual,
                            is0800: is0800,
                            isAcomp: isAcomp,
                            dados0800: _d0800,
                            dadosAcomp: _dAcomp,
                            relatoCampo: (rascunho['relatoCampo'] ?? '').toString(),
                            semRelato: rascunho['semRelato'] == true,
                          );
                          final patchDatas = montarPatchDatasTarefa(
                            is0800: is0800,
                            isAcomp: isAcomp,
                            dados0800: _d0800,
                            dadosAcomp: _dAcomp,
                            pontos: _pontos,
                            pontosNaoTem: _pontosNaoTem,
                          );
                          try {
                            await service.salvarRascunhoParcialNoIFS(
                              item.woNo,
                              txt,
                              taskSeq: item.taskSeq,
                              patchDatas: patchDatas,
                            );
                            await CofreDispositivoService().registrarEvento(
                              modulo: 'os_movel',
                              tipo: 'OS_SALVA_PARCIAL',
                              titulo: 'Salvo parcial · ${item.titulo}',
                              subtitulo: 'Texto e datas parciais gravados no IFS10',
                              status: 'pendente',
                              referencia: 'OS #${item.woNo}',
                              usuarioOverride: tecNome.isNotEmpty ? tecNome : tecnico.resourceId,
                              detalhes: _detalhesHistoricoOs(descricaoEnviada: txt),
                            );
                            await HapticFeedback.mediumImpact();
                            onMsg('💾 Texto e datas parciais salvos na OS ${item.woNo} (sem travar pontos)!');
                          } catch (e) {
                            onMsg('Erro ao salvar parcial: ${limparPrefixoException(e.toString())}');
                          }
                        },
                      ),
                    _btnAcaoRapida(
                      c,
                      icon: Icons.copy_rounded,
                      label: 'Copiar',
                      onTap: () async {
                        final txt = montarTextoFalhaCampo(
                          falhaOriginal: item.falhaOriginal,
                          tecnicoNome: tecNome,
                          pontos: _pontos,
                          pontosNaoTem: _pontosNaoTem,
                          pontosBatidos: _pontosBatidos,
                          pontosEditadosManual: _pontosEditadosManual,
                          is0800: is0800,
                          isAcomp: isAcomp,
                          dados0800: _d0800,
                          dadosAcomp: _dAcomp,
                          relatoCampo: (rascunho['relatoCampo'] ?? '').toString(),
                          semRelato: rascunho['semRelato'] == true,
                        );
                        await Clipboard.setData(ClipboardData(text: txt));
                        onMsg('📋 Resumo da OS ${item.woNo} copiado!');
                      },
                    ),
                    if (!osAtiva)
                      _btnAcaoRapida(
                        c,
                        icon: Icons.send_rounded,
                        label: _fotos.isNotEmpty ? 'Enviar Teams (${_fotos.length})' : 'Enviar Teams',
                        destaque: true,
                        onTap: () => _compartilharNoTeams(context),
                      ),
                    _btnAcaoRapida(
                      c,
                      icon: Icons.camera_alt_outlined,
                      label: 'Foto (${_fotos.length})',
                      onTap: () => _tirarOuEscolherFoto(context),
                    ),
                    _btnAcaoRapida(
                      c,
                      icon: Icons.picture_as_pdf_rounded,
                      label: (is0800 || isAcomp) ? 'Anexar PDF ★' : 'Anexar PDF',
                      destaque: is0800 || isAcomp,
                      onTap: () => _anexarPdf(context),
                    ),
                    if (criadaNoApp && osAtiva)
                      _btnAcaoRapida(
                        c,
                        icon: Icons.edit_rounded,
                        label: 'Editar Diretriz',
                        onTap: () => _abrirDialogEditarDiretriz(context),
                      ),
                    if (osAtiva)
                      _btnAcaoRapida(
                        c,
                        icon: Icons.cancel_outlined,
                        label: 'Cancelar OS',
                        perigo: true,
                        onTap: () => _confirmarECancelarOs(context),
                      ),
                  ],
                ),
                const SizedBox(height: 11),

                AbsorbPointer(
                  absorbing: !osAtiva,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      // Bloco Estrela: Pontos em tempo real (editáveis)
                Container(
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: c.surfaceAlt,
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(color: c.border),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Row(
                        children: [
                          Icon(Icons.bolt_rounded, size: 14, color: c.success),
                          const SizedBox(width: 5),
                          Expanded(
                            child: Text(
                              'PONTOS DE HORÁRIO · BATE NO IFS EM TEMPO REAL (EDITÁVEIS)',
                              style: TextStyle(fontSize: 9.8, fontWeight: FontWeight.w800, color: c.success),
                            ),
                          ),
                          InkWell(
                            onTap: () => _abrirPainelTodosHorarios(context),
                            child: Text(
                              'Editar todos',
                              style: TextStyle(fontSize: 11, fontWeight: FontWeight.w800, color: c.accent),
                            ),
                          ),
                        ],
                      ),
                      if (listarPontosEditadosManualmente(
                        pontos: _pontos,
                        pontosBatidos: _pontosBatidos,
                        pontosEditadosManual: _pontosEditadosManual,
                        pontosNaoTem: _pontosNaoTem,
                      ).isNotEmpty) ...[
                        const SizedBox(height: 6),
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 6),
                          decoration: BoxDecoration(
                            color: c.warning.withOpacity(0.14),
                            borderRadius: BorderRadius.circular(9),
                            border: Border.all(color: c.warning.withOpacity(0.6)),
                          ),
                          child: Row(
                            children: [
                              Icon(Icons.info_outline_rounded, size: 14, color: c.warning),
                              const SizedBox(width: 6),
                              Expanded(
                                child: Text(
                                  'Horário ajustado manualmente: será incluído aviso na Descrição para considerar os horários da descrição e não os do Lançamento.',
                                  style: TextStyle(fontSize: 10.5, color: c.warning, fontWeight: FontWeight.w600),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                      const SizedBox(height: 8),
                      Row(
                        children: [
                          for (final (campo, titulo, icone, cor) in _metaPontos)
                            _stepBox(
                              context,
                              titulo: titulo,
                              campo: campo,
                              icone: icone,
                              corTema: cor,
                            ),
                        ],
                      ),
                      const SizedBox(height: 9),
                      if (prox != null)
                        ElevatedButton.icon(
                          style: ElevatedButton.styleFrom(
                            backgroundColor: Color(prox.corHex),
                            foregroundColor: Colors.white,
                            padding: const EdgeInsets.symmetric(vertical: 12),
                            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                          ),
                          icon: const Icon(Icons.touch_app_rounded, size: 19),
                          label: Text(
                            '${prox.rotulo} (Agora: ${_horaAgora()})',
                            style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 12.5),
                          ),
                          onPressed: () => _executarPassoPonto(context, prox.id),
                        )
                      else
                        Container(
                          padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 10),
                          decoration: BoxDecoration(
                            color: c.success.withOpacity(0.14),
                            borderRadius: BorderRadius.circular(10),
                            border: Border.all(color: c.success.withOpacity(0.6)),
                          ),
                          child: Row(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              Icon(Icons.check_circle_rounded, size: 16, color: c.success),
                              const SizedBox(width: 6),
                              Expanded(
                                child: Text(
                                  '4/4 horários preenchidos! Revise se precisar antes de concluir.',
                                  style: TextStyle(color: c.success, fontWeight: FontWeight.w700, fontSize: 11.5),
                                ),
                              ),
                              InkWell(
                                onTap: () => _abrirPainelTodosHorarios(context),
                                child: Text(
                                  'Revisar',
                                  style: TextStyle(color: c.textPrimary, fontWeight: FontWeight.w900, fontSize: 11.5),
                                ),
                              ),
                            ],
                          ),
                        ),
                      OsAtalhosPontoRapido(
                        estadoAtual: item.objstate,
                        temChegada: (_pontos['chegada'] ?? '').trim().isNotEmpty || _pontosNaoTem['chegada'] == true,
                        temInicio: (_pontos['inicioBo'] ?? '').trim().isNotEmpty || _pontosNaoTem['inicioBo'] == true,
                        onAcionarPasso: (passo) => _executarPassoPonto(context, passo),
                      ),
                    ],
                  ),
                ),

                const SizedBox(height: 10),
                Row(
                  children: [
                    _chipTipoAtendimento(
                      c,
                      ativo: is0800,
                      icone: Icons.emergency_rounded,
                      rotulo: 'Atendimento 0800',
                      cor: const Color(0xFF0891B2),
                      onTap: () {
                        HapticFeedback.selectionClick();
                        rascunho['is0800'] = !is0800;
                        onChanged();
                      },
                    ),
                    const SizedBox(width: 8),
                    _chipTipoAtendimento(
                      c,
                      ativo: isAcomp,
                      icone: Icons.engineering_rounded,
                      rotulo: 'Acompanhamento',
                      cor: const Color(0xFF059669),
                      onTap: () {
                        HapticFeedback.selectionClick();
                        rascunho['isAcomp'] = !isAcomp;
                        onChanged();
                      },
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                TextFormField(
                  initialValue: tecNome,
                  style: TextStyle(fontSize: 13, color: c.textPrimary),
                  decoration: InputDecoration(
                    labelText: 'Técnico responsável *',
                    prefixIcon: Icon(Icons.badge_outlined, size: 18, color: c.accent),
                    isDense: true,
                    filled: true,
                    fillColor: c.inputBg,
                    enabledBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(11),
                      borderSide: BorderSide(
                        color: _temErro('tecnicoNome') ? c.danger : c.borderSubtle,
                      ),
                    ),
                    border: OutlineInputBorder(borderRadius: BorderRadius.circular(11)),
                  ),
                  onChanged: (v) {
                    rascunho['tecnicoNome'] = v;
                    _limparErro('tecnicoNome');
                    onChanged();
                  },
                ),

                if (is0800) ...[
                  const SizedBox(height: 11),
                  Container(
                    padding: const EdgeInsets.all(11),
                    decoration: BoxDecoration(
                      color: c.surfaceAlt,
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(color: const Color(0xFF0891B2).withOpacity(0.75)),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Icon(Icons.phone_callback_rounded, size: 15, color: c.accent),
                            const SizedBox(width: 6),
                            Text(
                              'DADOS DO CHAMADO 0800',
                              style: TextStyle(fontSize: 11, fontWeight: FontWeight.w800, color: c.accent, letterSpacing: 0.3),
                            ),
                          ],
                        ),
                        const SizedBox(height: 9),
                        Row(
                          crossAxisAlignment: CrossAxisAlignment.end,
                          children: [
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text('Data *', style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w700, color: c.textSecondary)),
                                  const SizedBox(height: 3),
                                  InkWell(
                                    onTap: () => _selecionarDataPicker(context, _d0800, 'data', '0800_data'),
                                    borderRadius: BorderRadius.circular(11),
                                    child: Container(
                                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 10),
                                      decoration: BoxDecoration(
                                        color: c.inputBg,
                                        borderRadius: BorderRadius.circular(11),
                                        border: Border.all(
                                          color: _temErro('0800_data') ? c.danger : c.borderSubtle,
                                        ),
                                      ),
                                      child: Row(
                                        children: [
                                          Icon(Icons.calendar_today_rounded, size: 15, color: c.accent),
                                          const SizedBox(width: 6),
                                          Text(_fmtDataBr(_d0800['data']?.toString()), style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w800, color: c.textPrimary)),
                                        ],
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            const SizedBox(width: 8),
                            Expanded(
                              flex: 2,
                              child: _campoHoraComPicker(
                                context,
                                label: 'Hora da Chamada *',
                                map: _d0800,
                                keyVal: 'horaChamada',
                                keySem: 'semHoraChamada',
                                chaveErro: '0800_horaChamada',
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 9),
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Text(
                              'Ocorrência (Opções do Painel) *',
                              style: TextStyle(
                                fontSize: 11.5,
                                fontWeight: FontWeight.w700,
                                color: _temErro('0800_ocorrencia') ? c.danger : c.textSecondary,
                              ),
                            ),
                            GestureDetector(
                              onTap: () {
                                final nt = _d0800['semOcorrencia'] == true;
                                _d0800['semOcorrencia'] = !nt;
                                if (!nt) _d0800['ocorrencia'] = '';
                                _limparErro('0800_ocorrencia');
                                onChanged();
                              },
                              child: Row(
                                children: [
                                  SizedBox(
                                    width: 20,
                                    height: 20,
                                    child: Checkbox(
                                      value: _d0800['semOcorrencia'] == true,
                                      onChanged: (v) {
                                        _d0800['semOcorrencia'] = v == true;
                                        if (v == true) _d0800['ocorrencia'] = '';
                                        _limparErro('0800_ocorrencia');
                                        onChanged();
                                      },
                                    ),
                                  ),
                                  Text('Não tem', style: TextStyle(fontSize: 11, color: c.textSecondary)),
                                ],
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 3),
                        InkWell(
                          onTap: _d0800['semOcorrencia'] == true
                              ? null
                              : () => _selecionarOcorrencia0800Sheet(context),
                          borderRadius: BorderRadius.circular(11),
                          child: Container(
                            padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 11),
                            decoration: BoxDecoration(
                              color: _d0800['semOcorrencia'] == true ? c.surfaceAlt : c.inputBg,
                              borderRadius: BorderRadius.circular(11),
                              border: Border.all(
                                color: _temErro('0800_ocorrencia')
                                    ? c.danger
                                    : (ocorAtual.isNotEmpty ? c.accent : c.borderSubtle),
                                width: _temErro('0800_ocorrencia') ? 1.6 : 1,
                              ),
                            ),
                            child: Row(
                              children: [
                                Icon(
                                  ocorAtual.isNotEmpty ? _iconeOcorrencia(ocorAtual) : Icons.list_alt_rounded,
                                  size: 18,
                                  color: _d0800['semOcorrencia'] == true ? c.textMuted : c.accent,
                                ),
                                const SizedBox(width: 8),
                                Expanded(
                                  child: Text(
                                    _d0800['semOcorrencia'] == true
                                        ? 'Não tem'
                                        : (ocorAtual.isNotEmpty ? ocorAtual : 'Toque para escolher a ocorrência...'),
                                    style: TextStyle(
                                      fontSize: 13,
                                      fontWeight: ocorAtual.isNotEmpty ? FontWeight.w800 : FontWeight.w400,
                                      color: _d0800['semOcorrencia'] == true
                                          ? c.textMuted
                                          : (ocorAtual.isNotEmpty ? c.textPrimary : c.textMuted),
                                    ),
                                  ),
                                ),
                                Icon(Icons.expand_more_rounded, size: 19, color: c.textMuted),
                              ],
                            ),
                          ),
                        ),
                        const SizedBox(height: 9),
                        _campoComNaoTem(context, 'Nome do Cliente *', _d0800, 'cliente', 'semCliente', chaveErro: '0800_cliente'),
                        const SizedBox(height: 8),
                        Row(
                          children: [
                            Expanded(
                              child: _campoComNaoTem(context, 'Autor do Chamado *', _d0800, 'autor', 'semAutor', chaveErro: '0800_autor'),
                            ),
                            const SizedBox(width: 8),
                            Expanded(
                              child: _campoComNaoTem(
                                context,
                                'Tel. Autor *',
                                _d0800,
                                'telAutor',
                                'semTelAutor',
                                chaveErro: '0800_telAutor',
                                keyboardType: TextInputType.phone,
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                ],

                if (isAcomp) ...[
                  const SizedBox(height: 11),
                  Container(
                    padding: const EdgeInsets.all(11),
                    decoration: BoxDecoration(
                      color: c.surfaceAlt,
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(color: c.success.withOpacity(0.8)),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Icon(Icons.construction_rounded, size: 15, color: c.success),
                            const SizedBox(width: 6),
                            Text(
                              'DADOS DE ACOMPANHAMENTO DE OBRA',
                              style: TextStyle(fontSize: 11, fontWeight: FontWeight.w800, color: c.success, letterSpacing: 0.3),
                            ),
                          ],
                        ),
                        const SizedBox(height: 9),
                        InkWell(
                          onTap: () => _selecionarDataPicker(context, _dAcomp, 'data', 'acomp_data'),
                          borderRadius: BorderRadius.circular(11),
                          child: Container(
                            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 10),
                            decoration: BoxDecoration(
                              color: c.inputBg,
                              borderRadius: BorderRadius.circular(11),
                              border: Border.all(
                                color: _temErro('acomp_data') ? c.danger : c.borderSubtle,
                              ),
                            ),
                            child: Row(
                              children: [
                                Icon(Icons.calendar_today_rounded, size: 15, color: c.success),
                                const SizedBox(width: 6),
                                Text('Data: ${_fmtDataBr(_dAcomp['data']?.toString())}', style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w800, color: c.textPrimary)),
                              ],
                            ),
                          ),
                        ),
                        const SizedBox(height: 8),
                        _campoComNaoTem(context, 'Empresa Responsável *', _dAcomp, 'empresa', 'semEmpresa', chaveErro: 'acomp_empresa'),
                        const SizedBox(height: 8),
                        _campoComNaoTem(context, 'Endereço / Trecho *', _dAcomp, 'endereco', 'semEndereco', chaveErro: 'acomp_endereco'),
                        const SizedBox(height: 8),
                        DropdownButtonFormField<String>(
                          value: kSituacoesAcomp.contains((_dAcomp['situacao'] ?? 'Acompanhamento').toString())
                              ? (_dAcomp['situacao'] ?? 'Acompanhamento').toString()
                              : kSituacoesAcomp.first,
                          isExpanded: true,
                          isDense: true,
                          dropdownColor: c.surface,
                          style: TextStyle(fontSize: 12.5, color: c.textPrimary),
                          decoration: InputDecoration(
                            labelText: 'Situação Encontrada',
                            filled: true,
                            fillColor: c.inputBg,
                            border: OutlineInputBorder(borderRadius: BorderRadius.circular(11)),
                          ),
                          items: kSituacoesAcomp
                              .map((s) => DropdownMenuItem(value: s, child: Text(s, style: const TextStyle(fontSize: 12.5))))
                              .toList(),
                          onChanged: (v) {
                            _dAcomp['situacao'] = v ?? 'Acompanhamento';
                            _limparErro('acomp_situacao');
                            onChanged();
                          },
                        ),
                        const SizedBox(height: 9),
                        Text('Estágio do Serviço *', style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w700, color: c.textSecondary)),
                        const SizedBox(height: 4),
                        Row(
                          children: [
                            Expanded(
                              child: _chipEstagioAcomp(
                                c,
                                ativo: estagioAcomp == 'S_DANO',
                                rotulo: '🟢 Sem Dano (S_DANO)',
                                cor: c.success,
                                onTap: () {
                                  HapticFeedback.selectionClick();
                                  _dAcomp['estagio'] = 'S_DANO';
                                  _limparErro('acomp_estagio');
                                  onChanged();
                                },
                              ),
                            ),
                            const SizedBox(width: 8),
                            Expanded(
                              child: _chipEstagioAcomp(
                                c,
                                ativo: estagioAcomp == 'C_DANO',
                                rotulo: '🔴 Com Dano (C_DANO)',
                                cor: c.danger,
                                onTap: () {
                                  HapticFeedback.selectionClick();
                                  _dAcomp['estagio'] = 'C_DANO';
                                  _limparErro('acomp_estagio');
                                  onChanged();
                                },
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                ],

                const SizedBox(height: 11),
                if (ocorOutros)
                  Container(
                    margin: const EdgeInsets.only(bottom: 7),
                    padding: const EdgeInsets.all(9),
                    decoration: BoxDecoration(
                      color: c.warning.withOpacity(0.16),
                      borderRadius: BorderRadius.circular(11),
                      border: Border.all(color: c.warning),
                    ),
                    child: Row(
                      children: [
                        Icon(Icons.info_outline_rounded, size: 17, color: c.warning),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            'Ocorrência "Outros" selecionada: descreva obrigatoriamente o problema encontrado abaixo.',
                            style: TextStyle(fontSize: 11.5, color: c.warning, fontWeight: FontWeight.w700),
                          ),
                        ),
                      ],
                    ),
                  ),
                _campoComNaoTem(
                  context,
                  ocorOutros ? 'Descrição do Problema / Relato *' : 'Relato / Serviço Realizado *',
                  rascunho,
                  'relatoCampo',
                  'semRelato',
                  chaveErro: 'relatoCampo',
                  hint: ocorOutros ? 'Descreva detalhadamente o problema encontrado...' : 'Descreva o atendimento realizado em campo...',
                  maxLines: 3,
                  bloquearNaoTem: ocorOutros,
                ),

                if (osAtiva) ...[
                  const SizedBox(height: 8),
                  OutlinedButton.icon(
                    style: OutlinedButton.styleFrom(
                      foregroundColor: c.accentSoft,
                      side: BorderSide(color: c.accent.withOpacity(0.55)),
                      padding: const EdgeInsets.symmetric(vertical: 10),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(11)),
                    ),
                    icon: const Icon(Icons.add_a_photo_rounded, size: 17),
                    label: Text(
                      _fotos.isNotEmpty
                          ? 'Anexar Foto na OS (${_fotos.length} anexada(s))'
                          : 'Anexar Foto na OS',
                      style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w800),
                    ),
                    onPressed: () => _tirarOuEscolherFoto(context),
                  ),
                ],
                if (_fotos.isNotEmpty) ...[
                  const SizedBox(height: 9),
                  SizedBox(
                    height: 62,
                    child: ListView.separated(
                      scrollDirection: Axis.horizontal,
                      itemCount: _fotos.length,
                      separatorBuilder: (_, __) => const SizedBox(width: 7),
                      itemBuilder: (_, idx) {
                        final f = _fotos[idx];
                        if (f.localPath != null && File(f.localPath!).existsSync()) {
                          return GestureDetector(
                            onTap: () => _abrirPreviewFoto(context, f),
                            child: ClipRRect(
                              borderRadius: BorderRadius.circular(10),
                              child: Stack(
                                alignment: Alignment.bottomCenter,
                                children: [
                                  Image.file(File(f.localPath!), width: 62, height: 62, fit: BoxFit.cover),
                                  Container(
                                    width: 62,
                                    color: Colors.black54,
                                    padding: const EdgeInsets.symmetric(vertical: 1.5),
                                    child: Text('#${f.itemId}', textAlign: TextAlign.center, style: const TextStyle(fontSize: 9.5, color: Colors.white, fontWeight: FontWeight.w700)),
                                  ),
                                ],
                              ),
                            ),
                          );
                        }
                        return Chip(
                          label: Text('Foto #${f.itemId}', style: const TextStyle(fontSize: 11)),
                          visualDensity: VisualDensity.compact,
                        );
                      },
                    ),
                  ),
                ],

                ExpansionTile(
                  tilePadding: EdgeInsets.zero,
                  title: Text(
                    '🛠️ Tarefas da OS (${tarefas?.length ?? 0}) & Reportar Falha Extra',
                    style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700, color: c.warning),
                  ),
                  children: [
                    Align(
                      alignment: Alignment.centerRight,
                      child: TextButton.icon(
                        onPressed: () => _abrirDialogNovaTarefa(context),
                        icon: const Icon(Icons.add_circle_outline, size: 17),
                        label: const Text('Adicionar Tarefa Extra'),
                      ),
                    ),
                    if (tarefas == null && item.taskSeq <= 0)
                      const Padding(padding: EdgeInsets.all(8), child: Text('Carregando tarefas...', style: TextStyle(fontSize: 11.5)))
                    else ...[
                      Builder(
                        builder: (_) {
                          final listaTarefas = <TarefaMovel>[
                            if (tarefas != null) ...tarefas,
                            if ((tarefas == null || tarefas.isEmpty) && item.taskSeq > 0)
                              TarefaMovel(
                                taskSeq: item.taskSeq,
                                orderNo: 10,
                                description: item.titulo,
                                objstate: '',
                                actualObjectId: item.mchCode,
                                actualObjectDescription: item.mchDesc,
                                organizationId: item.orgCode,
                                organizationSite: item.site,
                                remark: '',
                              ),
                          ];
                          if (listaTarefas.isEmpty) {
                            return const Padding(
                              padding: EdgeInsets.all(8),
                              child: Text('Nenhuma tarefa encontrada.', style: TextStyle(fontSize: 11.5)),
                            );
                          }
                          final tar = listaTarefas.firstWhere(
                            (t) => t.taskSeq == tarSelSeq,
                            orElse: () => listaTarefas.first,
                          );
                          final falhasMap = (rascunho['falhasTarefas'] is Map)
                              ? Map<String, dynamic>.from(rascunho['falhasTarefas'] as Map)
                              : <String, dynamic>{};
                          final keyTar = '${tar.taskSeq}';
                          final rawFalhas = falhasMap[keyTar];
                          final falhasTar = rawFalhas is List
                              ? rawFalhas.map((e) => e.toString()).where((e) => e.trim().isNotEmpty).toList()
                              : extrairLinhasFalhaNotaInspecao(tar.inspectionNote);

                          final fotosMap = (rascunho['fotosTarefas'] is Map)
                              ? Map<String, dynamic>.from(rascunho['fotosTarefas'] as Map)
                              : <String, dynamic>{};
                          final rawFotos = fotosMap[keyTar];
                          final fotosTar = <FotoMovelAnexada>[
                            if (rawFotos is List)
                              for (final f in rawFotos)
                                if (f is FotoMovelAnexada)
                                  f
                                else if (f is Map)
                                  FotoMovelAnexada.fromJson(Map<String, dynamic>.from(f)),
                          ];

                          return Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              DropdownButtonFormField<int>(
                                value: tar.taskSeq,
                                isExpanded: true,
                                dropdownColor: c.surface,
                                items: listaTarefas
                                    .map((t) => DropdownMenuItem(
                                          value: t.taskSeq,
                                          child: Text(
                                            'Tar. #${t.orderNo} (${t.taskSeq}) · ${t.description}',
                                            overflow: TextOverflow.ellipsis,
                                            style: const TextStyle(fontSize: 12),
                                          ),
                                        ))
                                    .toList(),
                                onChanged: (v) {
                                  rascunho['tarefaSel'] = v;
                                  onChanged();
                                },
                              ),
                              const SizedBox(height: 8),
                              BlocoFalhaTarefaPainel(
                                key: ValueKey('falha_tar_${item.woNo}_${tar.taskSeq}'),
                                woNo: item.woNo,
                                taskSeq: tar.taskSeq,
                                estacaoTag: tar.actualObjectId.isNotEmpty
                                    ? tar.actualObjectId
                                    : (tar.actualObjectDescription.isNotEmpty ? tar.actualObjectDescription : tar.description),
                                habilitado: true,
                                falhas: falhasTar,
                                fotos: fotosTar,
                                service: service,
                                tecnicoNome: tecNome,
                                syncEngine: syncEngine,
                                onFalhasAlteradas: (novas) {
                                  final atual = <String, List<String>>{};
                                  if (rascunho['falhasTarefas'] is Map) {
                                    (rascunho['falhasTarefas'] as Map).forEach((fk, fv) {
                                      if (fv is List) {
                                        atual[fk.toString()] = fv.map((e) => e.toString()).toList();
                                      }
                                    });
                                  }
                                  atual[keyTar] = novas;
                                  rascunho['falhasTarefas'] = atual;
                                  onChanged();
                                },
                                onFotoAnexada: (foto) {
                                  final atualFotos = <String, List<FotoMovelAnexada>>{};
                                  if (rascunho['fotosTarefas'] is Map) {
                                    (rascunho['fotosTarefas'] as Map).forEach((fk, fv) {
                                      if (fv is List) {
                                        atualFotos[fk.toString()] = [
                                          for (final f in fv)
                                            if (f is FotoMovelAnexada)
                                              f
                                            else if (f is Map)
                                              FotoMovelAnexada.fromJson(Map<String, dynamic>.from(f)),
                                        ];
                                      }
                                    });
                                  }
                                  final lista = List<FotoMovelAnexada>.from(atualFotos[keyTar] ?? const []);
                                  lista.add(foto);
                                  atualFotos[keyTar] = lista;
                                  rascunho['fotosTarefas'] = atualFotos;
                                  onChanged();
                                },
                                onMsg: onMsg,
                              ),
                              const SizedBox(height: 6),
                              Row(
                                children: [
                                  Expanded(
                                    child: OutlinedButton.icon(
                                      icon: const Icon(Icons.add_a_photo_outlined, size: 15),
                                      label: const Text('Foto na OS', style: TextStyle(fontSize: 11)),
                                      onPressed: () => _tirarOuEscolherFoto(context),
                                    ),
                                  ),
                                  const SizedBox(width: 6),
                                  Expanded(
                                    child: OutlinedButton.icon(
                                      style: OutlinedButton.styleFrom(foregroundColor: c.danger),
                                      icon: const Icon(Icons.warning_amber_rounded, size: 15),
                                      label: const Text('Abrir OS Falha Direta', style: TextStyle(fontSize: 11)),
                                      onPressed: () async {
                                        final nota = formatarNotaInspecaoPainel(falhasTar).trim();
                                        final d = nota.isNotEmpty ? nota : (rascunho['falhaDescr'] ?? '').toString().trim();
                                        if (d.isEmpty) {
                                          onMsg('Adicione ao menos 1 falha acima antes de abrir OS direta.');
                                          return;
                                        }
                                        final fotosUso = fotosTar.isNotEmpty ? fotosTar : _fotos;
                                        try {
                                          final nova = await service.abrirOsDeFalha(
                                            origemWoNo: item.woNo,
                                            origemTaskSeq: tar.taskSeq,
                                            site: tar.organizationSite.isNotEmpty ? tar.organizationSite : item.site,
                                            orgCode: tar.organizationId.isNotEmpty ? tar.organizationId : item.orgCode,
                                            mchCode: tar.actualObjectId.isNotEmpty ? tar.actualObjectId : item.mchCode,
                                            errDescr: d,
                                            errSymptom: 'FFU',
                                            priorityId: '2',
                                            reportedBy: tecNome,
                                            mediaItemIds: fotosUso.map((f) => f.itemId).toList(),
                                          );
                                          onMsg('✅ Nova OS #$nova aberta para a tarefa ${tar.taskSeq}!');
                                        } catch (e) {
                                          onMsg('Erro ao abrir OS: ${limparPrefixoException(e.toString())}');
                                        }
                                      },
                                    ),
                                  ),
                                ],
                              ),
                            ],
                          );
                        },
                      ),
                    ],
                  ],
                ),

                if (osAtiva) ...[
                  const SizedBox(height: 8),
                  ElevatedButton.icon(
                    style: ElevatedButton.styleFrom(
                      backgroundColor: c.success,
                      foregroundColor: Colors.white,
                      elevation: 3,
                      padding: const EdgeInsets.symmetric(vertical: 14),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(13)),
                    ),
                    icon: const Icon(Icons.fact_check_rounded),
                    label: const Text(
                      'Revisar Horários e Marcar Serviço Concluído',
                      style: TextStyle(fontWeight: FontWeight.w800, fontSize: 13.5),
                    ),
                    onPressed: () => _finalizarComValidacao(context),
                  ),
                ],
                    ],
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }

}
