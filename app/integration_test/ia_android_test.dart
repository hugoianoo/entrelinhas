// ignore_for_file: avoid_print
import 'dart:io';

import 'package:entrelinhas/baixador.dart';
import 'package:entrelinhas/ia.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:path_provider/path_provider.dart';

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  test('a IA funciona dentro do Android', () async {
    final b = Baixador(Directory('${(await getApplicationSupportDirectory()).path}/ia'));
    for (var i = 0; i < 5 && !b.pronto; i++) {
      await b.baixar();
      if (b.erro != null) print(b.erro);
    }
    expect(b.pronto, true);
    final r = Stopwatch()..start();
    final fala = await transcreverWav('/data/local/tmp/fala.wav', b.pastaFala);
    print('FALA: $fala ${r.elapsedMilliseconds} ms');
    expect(fala.toLowerCase(), contains('reunião'));
    final l = Leitora(b.modelo);
    r.reset();
    await l.abrir();
    print('ABRIR: ${r.elapsedMilliseconds} ms');
    r.reset();
    final a = await l.analisar(fala);
    print('ANÁLISE: ${a.toJson()} ${r.elapsedMilliseconds} ms');
    expect(a.resumo, isNotEmpty);
    await l.fechar();
  }, timeout: const Timeout(Duration(minutes: 40)));
}
