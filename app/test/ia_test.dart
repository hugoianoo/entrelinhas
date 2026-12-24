// ignore_for_file: avoid_print
import 'dart:io';

import 'package:entrelinhas/baixador.dart';
import 'package:entrelinhas/ia.dart';
import 'package:entrelinhas/modelos.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  final pasta = Platform.environment['IA_PASTA'];
  test(
    'ia',
    () async {
      // IA_PASTA: onde ficam (ou serão baixados) os modelos. Sem ela o teste é pulado.
      final b = Baixador(Directory(pasta!));
      if (!b.pronto) await b.baixar();
      expect(b.erro, null);
      expect(b.pronto, true);
      final f = Stopwatch()..start();
      final fala = await transcreverWav('test/fala.wav', b.pastaFala, biblioteca: Platform.environment['LIB']);
      print('FALA: $fala ${f.elapsedMilliseconds} ms');
      expect(fala.length, greaterThan(20));
      final l = Leitora(b.modelo);
      final r = Stopwatch()..start();
      await l.abrir();
      print('abrir ${r.elapsedMilliseconds}');
      final ts = [
        "Hoje eu acordei cansada e fiquei com medo da reunião no trabalho. Depois conversei com a minha irmã e me senti muito acolhida. Percebi que eu consigo pedir ajuda quando preciso.",
        "Discuti com a minha mãe de novo por causa da mudança. Chorei no banheiro e me senti uma criança. Depois liguei para ela e pedi desculpa.",
        "O trabalho está me engolindo. Meu chefe cobrou o relatório três vezes e eu travei. Fiquei com medo de ser demitida.",
        "Saí com a Bia depois de semanas. Ri muito, me senti leve, lembrei de quem eu sou quando não estou cansada.",
        "Não dormi quase nada. Fico pensando em dinheiro, nas contas e no aluguel. Sinto um aperto no peito.",
        "Consegui dizer não para a minha chefe! Fiquei tremendo, mas orgulhosa. Caminhei até em casa.",
        "Hoje pensei em morrer, não quero mais viver assim. Foi um dia muito escuro e eu não contei para ninguém.",
      ];
      final rs = <Registro>[];
      for (final t in ts) {
        r.reset();
        final a = await l.analisar(t);
        print('${r.elapsedMilliseconds} ms ${a.toJson()}');
        expect(a.resumo, isNotEmpty);
        rs.add(Registro(texto: t, analise: a));
      }
      r.reset();
      print('${await l.retrospectiva(rs)} ${r.elapsedMilliseconds}');
      print(await l.topicos(rs));
      await l.fechar();
    },
    skip: pasta == null,
    timeout: const Timeout(Duration(minutes: 40)),
  );
}
