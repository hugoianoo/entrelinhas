import 'dart:io';

import 'package:entrelinhas/estado.dart';
import 'package:entrelinhas/modelos.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';

/// Cópia de segurança pela janela de arquivos do próprio Android.
/// Quem toca nos botões dessa janela é o copia_android.sh.
void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  test('a cópia vai, se atualiza e volta', () async {
    final e = Estado.i;
    await e.iniciar();
    expect(e.erroFatal, null);
    final som = File('${e.temporaria.path}/s.wav')..writeAsBytesSync(File('/data/local/tmp/fala.wav').readAsBytesSync());
    await e.guardarGravacao(som.path);
    e.caderno.registros.add(Registro(texto: 'primeiro'));
    expect(await e.ligarCopia('senha da cópia'), true);
    e.caderno.registros.add(Registro(texto: 'segundo'));
    expect(await e.fazerCopia(), true);
    expect(e.copia!.falhou, false);

    // Como num aparelho novo.
    for (final r in [...e.caderno.registros]) {
      e.apagar(r);
    }
    await Future.delayed(const Duration(seconds: 2));
    expect(e.cofre.audios.listSync(), isEmpty);
    final f = (await e.escolherCopia())!;
    expect(await e.recuperar(f, 'senha da cópia'), 'Pronto: 3 registros voltaram para o diário.');
    final audio = e.caderno.registros.firstWhere((r) => r.audio != null).audio!;
    await e.cofre.abrirAudio(audio, '${e.temporaria.path}/v.wav');
    expect(File('${e.temporaria.path}/v.wav').readAsBytesSync(), File('/data/local/tmp/fala.wav').readAsBytesSync());
  }, timeout: const Timeout(Duration(minutes: 6)));
}
