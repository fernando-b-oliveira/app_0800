import 'package:flutter_test/flutter_test.dart';

import 'package:app_ifs_flutter/features/lacres/data/lacres_ifs_service.dart';
import 'package:app_ifs_flutter/features/lacres/domain/lacre_regras.dart';
import 'package:app_ifs_flutter/features/lacres/presentation/lacre_gate.dart';

import 'helpers/fake_ifs_gateway.dart';

void main() {
  group('Regressão CA-80 — Lacre obrigatório somente em caixa pequena', () {
    test('ehCaixaValvulaPequena reconhece 15/20/30 cm, Tampa 15/20/30 e caixa pequena', () {
      expect(ehCaixaValvulaPequena(descricao: 'R. X (Tampa 15 cm)'), isTrue);
      expect(ehCaixaValvulaPequena(descricao: 'R. X (Tampa 20cm)'), isTrue);
      expect(ehCaixaValvulaPequena(descricao: 'R. X (110 mm / Tampa 30 cm)'), isTrue);
      expect(ehCaixaValvulaPequena(descricao: 'R. X ø 30 cm'), isTrue);
      expect(ehCaixaValvulaPequena(descricao: 'Caixa pequena com válvula'), isTrue);

      expect(ehCaixaValvulaPequena(descricao: 'R. X (Tampa 60 cm)'), isFalse);
      expect(ehCaixaValvulaPequena(descricao: 'R. X (Tampa 110cm)'), isFalse);
      expect(ehCaixaValvulaPequena(descricao: 'AV. ALBERTO ARAUJO ARRADA (110 MM S/VENT)'), isFalse);
      expect(ehCaixaValvulaPequena(descricao: 'R. Y (C/VENT)'), isFalse);
    });

    test('caixaValvulaExigeLacre libera caixas grandes/S-VENT mesmo com lacre ativo', () {
      expect(
        caixaValvulaExigeLacre(
          mchType: 'VAL-ENT',
          descricao: 'AV. ALBERTO ARAÚJO ARRADA próx. R. Simão Abraão (110 MM S/VENT)',
          possuiLacreAtivo: true,
        ),
        isFalse,
      );
      expect(
        caixaValvulaExigeLacre(
          mchType: 'VAL-REG',
          descricao: 'Caixa com Tampa 60 cm',
          possuiLacreAtivo: true,
        ),
        isFalse,
      );
      expect(
        caixaValvulaExigeLacre(
          mchType: 'VAL-CAL',
          descricao: 'Caixa Tampa 30 cm sem lacre',
          possuiLacreAtivo: false,
        ),
        isFalse,
      );
      expect(
        caixaValvulaExigeLacre(
          mchType: 'VAL-ENT',
          descricao: 'R. X (Tampa 30 cm)',
          possuiLacreAtivo: false,
        ),
        isTrue,
      );
    });

    test('LacreGate.tarefaExigeLacre via FakeIfsGateway respeita caixa pequena vs S/VENT', () async {
      final fake = FakeIfsGateway(
        onHttp: (metodo, ep, corpo) {
          final dec = Uri.decodeComponent(ep);
          if (dec.contains("MchCode eq 'RAAR-058-02'")) {
            return {
              'ok': true,
              'status': 200,
              'json': {
                'value': [
                  {
                    'MchCode': 'RAAR-058-02',
                    'MchName': 'AV. ALBERTO ARAÚJO ARRADA próx. R. Simão Abraão (110 MM S/VENT)',
                    'MchType': 'VAL-ENT',
                  },
                ],
              },
            };
          }
          if (dec.contains("MchCode eq 'CX-PEQ-01'")) {
            return {
              'ok': true,
              'status': 200,
              'json': {
                'value': [
                  {
                    'MchCode': 'CX-PEQ-01',
                    'MchName': 'R. TESTE (Tampa 30 cm)',
                    'MchType': 'VAL-ENT',
                  },
                ],
              },
            };
          }
          return {'ok': true, 'status': 200, 'json': {'value': []}};
        },
      );
      final gate = LacreGate(service: LacresIfsService(ifs: fake));
      expect(await gate.tarefaExigeLacre(objeto: 'RAAR-058-02', descricao: ''), isFalse);
      expect(await gate.tarefaExigeLacre(objeto: 'CX-PEQ-01', descricao: ''), isTrue);
    });
  });

  group('Regressão CA-81 — Não conformidade no lacre em Nota Livre', () {
    test('Formata linha de tarefa e Nota Livre sem duplicação', () {
      final linha = linhaNotaNaoConformidadeLacre('CX-PEQ-01', 'Cap/duto não perfurado');
      expect(linha, 'LACRE NÃO TROCADO CX-PEQ-01 — MOTIVO: Cap/duto não perfurado (foto anexada)');
      final notaMesclada = mesclarLinhasLacreNaNota('Inspeção realizada.', [linha, linha]);
      expect(notaMesclada.split(linha).length - 1, 1);

      final livre = textoNotaLivreNaoConformidadeLacre(
        objeto: 'CX-PEQ-01',
        taskSeq: 215100,
        motivo: 'Caixa inundada',
        usuario: 'tecnico1',
        criadoEmIso: '2026-12-11T08:00:00',
      );
      expect(livre, contains('Não houve troca de lacre em CX-PEQ-01'));
      expect(livre, contains('Caixa inundada'));
      expect(livre, contains('tarefa 215100'));
      expect(livre, contains('TECNICO1'));
    });
  });
}
