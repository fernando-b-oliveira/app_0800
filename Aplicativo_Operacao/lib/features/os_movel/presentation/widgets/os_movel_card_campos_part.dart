part of '../os_movel_card.dart';

extension OsMovelCardCamposExt on OsMovelCard {
  Widget _campoComNaoTem(
    BuildContext context,
    String label,
    Map<String, dynamic> map,
    String keyVal,
    String keySem, {
    required String chaveErro,
    String hint = '',
    int maxLines = 1,
    bool bloquearNaoTem = false,
    TextInputType keyboardType = TextInputType.text,
  }) {
    final c = FieldOpsColors.of(context);
    final desabilitado = !bloquearNaoTem && map[keySem] == true;
    final erro = _temErro(chaveErro);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Flexible(
              child: Text(
                label,
                style: TextStyle(
                  fontSize: 11.5,
                  fontWeight: FontWeight.w700,
                  color: erro ? c.danger : c.textSecondary,
                ),
                overflow: TextOverflow.ellipsis,
              ),
            ),
            if (!bloquearNaoTem)
              GestureDetector(
                onTap: () {
                  map[keySem] = !desabilitado;
                  _limparErro(chaveErro);
                  onChanged();
                },
                child: Row(
                  children: [
                    SizedBox(
                      width: 22,
                      height: 22,
                      child: Checkbox(
                        value: desabilitado,
                        onChanged: (v) {
                          map[keySem] = v == true;
                          _limparErro(chaveErro);
                          onChanged();
                        },
                      ),
                    ),
                    Text('Não tem', style: TextStyle(fontSize: 11, color: c.textSecondary)),
                  ],
                ),
              )
            else
              Text(
                'Obrigatório',
                style: TextStyle(fontSize: 10.5, fontWeight: FontWeight.w800, color: c.warning),
              ),
          ],
        ),
        const SizedBox(height: 3),
        TextFormField(
          key: ValueKey('${item.chave}_${keyVal}_$desabilitado'),
          initialValue: (map[keyVal] ?? '').toString(),
          enabled: !desabilitado,
          maxLines: maxLines,
          keyboardType: keyboardType,
          style: TextStyle(fontSize: 13, color: c.textPrimary),
          decoration: InputDecoration(
            isDense: true,
            filled: true,
            fillColor: desabilitado ? c.surfaceAlt : c.inputBg,
            hintText: desabilitado ? 'Não tem' : hint,
            hintStyle: TextStyle(color: c.textMuted),
            contentPadding: const EdgeInsets.symmetric(horizontal: 11, vertical: 10),
            enabledBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(11),
              borderSide: BorderSide(
                color: erro ? c.danger : c.borderSubtle,
                width: erro ? 1.6 : 1,
              ),
            ),
            border: OutlineInputBorder(borderRadius: BorderRadius.circular(11)),
          ),
          onChanged: (v) {
            map[keyVal] = v;
            _limparErro(chaveErro);
            onChanged();
          },
        ),
      ],
    );
  }

  Widget _campoHoraComPicker(
    BuildContext context, {
    required String label,
    required Map<String, dynamic> map,
    required String keyVal,
    required String keySem,
    required String chaveErro,
  }) {
    final c = FieldOpsColors.of(context);
    final naoTem = map[keySem] == true;
    final val = (map[keyVal] ?? '').toString().trim();
    final erro = _temErro(chaveErro);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Flexible(
              child: Text(
                label,
                style: TextStyle(
                  fontSize: 11.5,
                  fontWeight: FontWeight.w700,
                  color: erro ? c.danger : c.textSecondary,
                ),
                overflow: TextOverflow.ellipsis,
              ),
            ),
            GestureDetector(
              onTap: () {
                map[keySem] = !naoTem;
                if (!naoTem) map[keyVal] = '';
                _limparErro(chaveErro);
                onChanged();
              },
              child: Row(
                children: [
                  SizedBox(
                    width: 22,
                    height: 22,
                    child: Checkbox(
                      value: naoTem,
                      onChanged: (v) {
                        map[keySem] = v == true;
                        if (v == true) map[keyVal] = '';
                        _limparErro(chaveErro);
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
        Row(
          children: [
            Expanded(
              child: InkWell(
                onTap: naoTem
                    ? null
                    : () => _selecionarHoraPicker(
                          context,
                          valorAtual: val,
                          aoEscolher: (hm) {
                            map[keyVal] = hm;
                            map[keySem] = false;
                            _limparErro(chaveErro);
                            onChanged();
                          },
                        ),
                borderRadius: BorderRadius.circular(11),
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 10),
                  decoration: BoxDecoration(
                    color: naoTem ? c.surfaceAlt : c.inputBg,
                    borderRadius: BorderRadius.circular(11),
                    border: Border.all(
                      color: erro ? c.danger : c.borderSubtle,
                      width: erro ? 1.6 : 1,
                    ),
                  ),
                  child: Row(
                    children: [
                      Icon(
                        Icons.access_time_rounded,
                        size: 16,
                        color: naoTem ? c.textMuted : c.accent,
                      ),
                      const SizedBox(width: 6),
                      Text(
                        naoTem ? 'Não tem' : (val.isNotEmpty ? val : 'Selecionar'),
                        style: TextStyle(
                          fontSize: 13,
                          fontWeight: val.isNotEmpty ? FontWeight.w800 : FontWeight.w400,
                          color: naoTem
                              ? c.textMuted
                              : (val.isNotEmpty ? c.textPrimary : c.textMuted),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
            if (!naoTem) ...[
              const SizedBox(width: 5),
              InkWell(
                onTap: () {
                  HapticFeedback.lightImpact();
                  map[keyVal] = _horaAgora();
                  map[keySem] = false;
                  _limparErro(chaveErro);
                  onChanged();
                },
                borderRadius: BorderRadius.circular(9),
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 10),
                  decoration: BoxDecoration(
                    color: c.accent.withOpacity(0.18),
                    borderRadius: BorderRadius.circular(9),
                    border: Border.all(color: c.accent),
                  ),
                  child: Text(
                    'Agora',
                    style: TextStyle(fontSize: 11, fontWeight: FontWeight.w800, color: c.accentSoft),
                  ),
                ),
              ),
            ],
          ],
        ),
      ],
    );
  }

  Widget _stepBox(
    BuildContext context, {
    required String titulo,
    required String campo,
    required IconData icone,
    required Color corTema,
  }) {
    final c = FieldOpsColors.of(context);
    final val = _pontos[campo];
    final naoTem = _pontosNaoTem[campo] == true;
    final temHora = val != null && val.trim().isNotEmpty && !naoTem;
    final ok = temHora || naoTem;
    final erro = _temErro('ponto_$campo');

    final Color bg = erro
        ? c.danger.withOpacity(c.isDark ? 0.30 : 0.14)
        : (naoTem
            ? c.warning.withOpacity(c.isDark ? 0.25 : 0.14)
            : (temHora ? corTema.withOpacity(c.isDark ? 0.18 : 0.12) : c.inputBg));
    final Color bd = erro
        ? c.danger
        : (naoTem
            ? c.warning
            : (temHora ? corTema : c.borderSubtle));

    return Expanded(
      child: InkWell(
        onTap: () => _editarPontoDialog(context, titulo, campo),
        borderRadius: BorderRadius.circular(12),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 160),
          margin: const EdgeInsets.symmetric(horizontal: 2.5),
          padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 4),
          decoration: BoxDecoration(
            color: bg,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: bd, width: (erro || ok) ? 1.4 : 1),
          ),
          child: Column(
            children: [
              Icon(
                icone,
                size: 15,
                color: erro
                    ? c.danger
                    : (naoTem ? c.warning : (temHora ? corTema : c.textMuted)),
              ),
              const SizedBox(height: 3),
              Text(
                titulo,
                textAlign: TextAlign.center,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 9.5,
                  color: erro ? c.danger : c.textSecondary,
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: 2),
              Text(
                naoTem ? 'Não tem' : (temHora ? val : '--:--'),
                style: TextStyle(
                  fontSize: naoTem ? 10 : 12.5,
                  color: naoTem ? c.warning : (temHora ? c.textPrimary : c.textMuted),
                  fontWeight: FontWeight.w900,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }


  Widget _microBadge(String txt, Color bg, Color fg) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
      decoration: BoxDecoration(
        color: bg.withOpacity(0.18),
        borderRadius: BorderRadius.circular(6),
        border: Border.all(color: bg.withOpacity(0.6)),
      ),
      child: Text(txt, style: TextStyle(fontSize: 9.5, fontWeight: FontWeight.w800, color: fg)),
    );
  }

  Widget _chipTipoAtendimento(
    FieldOpsColors c, {
    required bool ativo,
    required IconData icone,
    required String rotulo,
    required Color cor,
    required VoidCallback onTap,
  }) {
    return Expanded(
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(11),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 160),
          padding: const EdgeInsets.symmetric(vertical: 9, horizontal: 8),
          decoration: BoxDecoration(
            color: ativo ? cor.withOpacity(c.isDark ? 0.24 : 0.14) : c.inputBg,
            borderRadius: BorderRadius.circular(11),
            border: Border.all(color: ativo ? cor : c.borderSubtle, width: ativo ? 1.4 : 1),
          ),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(icone, size: 15, color: ativo ? (c.isDark ? Colors.white : cor) : c.textMuted),
              const SizedBox(width: 5),
              Flexible(
                child: Text(
                  rotulo,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 11.5,
                    fontWeight: ativo ? FontWeight.w800 : FontWeight.w600,
                    color: ativo ? (c.isDark ? Colors.white : cor) : c.textSecondary,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _chipEstagioAcomp(
    FieldOpsColors c, {
    required bool ativo,
    required String rotulo,
    required Color cor,
    required VoidCallback onTap,
  }) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(10),
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 9, horizontal: 8),
        decoration: BoxDecoration(
          color: ativo ? cor.withOpacity(c.isDark ? 0.25 : 0.14) : c.inputBg,
          borderRadius: BorderRadius.circular(10),
          border: Border.all(color: ativo ? cor : c.borderSubtle, width: ativo ? 1.4 : 1),
        ),
        alignment: Alignment.center,
        child: Text(
          rotulo,
          style: TextStyle(
            fontSize: 11.5,
            fontWeight: ativo ? FontWeight.w800 : FontWeight.w600,
            color: ativo ? (c.isDark ? Colors.white : cor) : c.textSecondary,
          ),
        ),
      ),
    );
  }

  Widget _btnAcaoRapida(
    FieldOpsColors c, {
    required IconData icon,
    required String label,
    required VoidCallback onTap,
    bool destaque = false,
    bool perigo = false,
  }) {
    final bg = perigo
        ? c.danger.withOpacity(0.16)
        : (destaque ? c.accent.withOpacity(0.18) : c.surfaceAlt);
    final bd = perigo ? c.danger : (destaque ? c.accent : c.borderSubtle);
    final icColor = perigo ? c.danger : (destaque ? c.accent : c.accentSoft);
    final txtColor = perigo ? c.danger : (destaque ? (c.isDark ? Colors.white : c.accent) : c.textPrimary);

    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(10),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6.5),
        decoration: BoxDecoration(
          color: bg,
          borderRadius: BorderRadius.circular(10),
          border: Border.all(color: bd),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 14, color: icColor),
            const SizedBox(width: 4),
            Text(
              label,
              style: TextStyle(
                fontSize: 11,
                fontWeight: FontWeight.w800,
                color: txtColor,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
