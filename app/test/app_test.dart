import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';
import 'dart:ui' show ImageByteFormat;

import 'package:entrelinhas/baixador.dart';
import 'package:entrelinhas/cofre.dart';
import 'package:entrelinhas/copia.dart';
import 'package:entrelinhas/estado.dart';
import 'package:entrelinhas/ia.dart';
import 'package:entrelinhas/main.dart';
import 'package:entrelinhas/modelos.dart';
import 'package:entrelinhas/tela_calma.dart';
import 'package:entrelinhas/telas.dart';
import 'package:entrelinhas/tema.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

Uint8List wav(int segundos) {
  final n = segundos * 16000 * 2, b = ByteData(44 + n);
  void t(int i, String s) => ascii.encode(s).asMap().forEach((k, v) => b.setUint8(i + k, v));
  t(0, 'RIFF');
  b.setUint32(4, 36 + n, Endian.little);
  t(8, 'WAVEfmt ');
  b.setUint32(16, 16, Endian.little);
  b.setUint16(20, 1, Endian.little);
  b.setUint16(22, 1, Endian.little);
  b.setUint32(24, 16000, Endian.little);
  b.setUint32(28, 32000, Endian.little);
  b.setUint16(32, 2, Endian.little);
  b.setUint16(34, 16, Endian.little);
  t(36, 'data');
  b.setUint32(40, n, Endian.little);
  for (var i = 0; i < n ~/ 2; i++) {
    b.setInt16(44 + i * 2, (i * 37) % 2000 - 1000, Endian.little);
  }
  return b.buffer.asUint8List();
}

void main() {
  final tmp = Directory.systemTemp.createTempSync('entrelinhas');
  final fotos = Platform.environment['FOTOS'];
  final e = Estado.i;

  test('cofre: criptografa, relê e não estraga o anterior', () async {
    final c = await Cofre.abrir(Directory('${tmp.path}/c'), chaveDeTeste: List.filled(32, 1));
    final cad = Caderno()
      ..registros.add(
        Registro(
          texto: 'segredo do diário',
          analise: Analise(resumo: 'x', areas: ['Família']),
        ),
      )
      ..habitos.add(Habito(nome: 'Ler'))
      ..lembretes.add(Lembrete())
      ..sessoes.add(Sessao(topicos: [Topico('t')], audios: {'a'}))
      ..retrospectivas['2026-12'] = Retrospectiva({'a': 'b'}, 1)
      ..dias['2026-12-01'] = Dia(humor: 3, sono: 7, habitos: {'h': true});
    await Future.wait([c.gravar(cad), c.gravar(cad), c.gravar(cad)]);
    expect(jsonEncode(await c.ler()), jsonEncode(cad));
    for (final f in c.pasta.listSync(recursive: true).whereType<File>()) {
      expect(latin1.decode(f.readAsBytesSync()).contains('segredo'), false);
    }
    final outra = await Cofre.abrir(c.pasta, chaveDeTeste: List.filled(32, 2));
    await expectLater(outra.ler(), throwsA(isA<ErroCofre>()));
    expect(jsonEncode(await c.ler()), jsonEncode(cad));
  });

  test('áudio longo é cortado sem perder nada', () {
    final (s, taxa) = lerWav(wav(70));
    final p = cortarNoSilencio(s, taxa);
    expect(p.first.$1, 0);
    expect(p.last.$2, s.length);
    for (var i = 1; i < p.length; i++) {
      expect(p[i].$1, p[i - 1].$2);
    }
    expect(p.every((x) => x.$2 - x.$1 <= 25 * taxa), true);
  });

  test('aviso de apoio', () {
    expect(sinalDeRisco('Pensei em morrer hoje.'), true);
    expect(sinalDeRisco('Morri de rir com a Bia'), false);
  });

  test('estado: gravação interrompida volta, exporta só o marcado, apaga', () async {
    final p = Directory('${tmp.path}/e');
    Directory('${p.path}/diario/gravando').createSync(recursive: true);
    File('${p.path}/diario/gravando/x.wav').writeAsBytesSync(wav(3));
    await e.iniciar(pastaDeTeste: p, pastaIA: Directory('${tmp.path}/semia'));
    expect(e.erroFatal, null);
    expect(e.trancado, false);
    expect(e.caderno.registros.single.duracao, 3);
    expect(e.cofre.gravando.listSync(), isEmpty);
    final a = e.caderno.registros.single;
    final s = Sessao(topicos: [Topico('Falar da mudança'), Topico('SEGREDO', incluir: false)], audios: {a.id}, depois: 'PRIVADO');
    e.mudar(() => e.caderno.sessoes.add(s));
    final fs = await e.exportar(s, tmp.path);
    final t = File(fs.first).readAsStringSync();
    expect(t, allOf(contains('Falar da mudança'), isNot(contains('SEGREDO')), isNot(contains('PRIVADO'))));
    expect(File(fs[1]).readAsBytesSync(), wav(3));
    expect((await e.exportar(s, tmp.path)).first, isNot(fs.first));
    e.apagar(a);
    await Future.delayed(const Duration(milliseconds: 500));
    expect(e.cofre.audios.listSync(), isEmpty);
    expect(s.audios, isEmpty);
    e.caderno.sessoes.clear();
  });

  test('cópia: vai trancada, volta inteira em outro aparelho e não apaga nada', () async {
    final a = await Cofre.abrir(Directory('${tmp.path}/a'), chaveDeTeste: List.filled(32, 1));
    final b = await Cofre.abrir(Directory('${tmp.path}/b'), chaveDeTeste: List.filled(32, 2));
    final som = File('${tmp.path}/som.wav')..writeAsBytesSync(wav(3));
    final nome = await a.guardarAudio(som.path);
    final velho = Caderno()
      ..registros.addAll([Registro(id: 'r1', texto: 'segredo guardado', audio: nome, duracao: 3), Registro(id: 'r2', texto: 'só texto')])
      ..habitos.add(Habito(id: 'velho', nome: 'Ler'))
      ..sessoes.add(Sessao(audios: {'r1'}))
      ..dias['2026-12-01'] = Dia(humor: 4, habitos: {'velho': true});
    final sal = novoSal(), chave = await chaveDaSenha('senha da cópia', sal), arq = File('${tmp.path}/c.entrelinhas');
    await escreverCopia(
      caderno: jsonEncode(velho),
      audios: [nome],
      pastaAudios: a.audios.path,
      chaveLocal: a.chave,
      chave: chave,
      sal: sal,
      destino: arq.path,
    );
    final bytes = arq.readAsBytesSync();
    expect(latin1.decode(bytes).contains('segredo'), false);

    Future<(Caderno, List<String>, bool)> ler(File f, String s) => lerCopia(f.path, s, pastaAudios: b.audios.path, chaveLocal: b.chave);
    await expectLater(ler(arq, 'senha errada'), throwsA(isA<ErroCofre>()));
    await expectLater(ler(som, 'senha da cópia'), throwsA(isA<ErroCofre>()));
    expect(b.audios.listSync(), isEmpty);

    final (c, novos, inteira) = await ler(arq, ' senha da cópia ');
    expect((inteira, novos.length), (true, 1));
    final aqui = Caderno()
      ..registros.add(Registro(id: 'r2', texto: 'daqui'))
      ..habitos.add(Habito(id: 'novo', nome: 'ler'));
    bool tem(String x) => File('${b.audios.path}/$x').existsSync();
    expect(juntar(aqui, c, tem), 1);
    expect(aqui.registros.firstWhere((r) => r.id == 'r2').texto, 'daqui');
    expect(aqui.habitos.length, 1);
    expect(aqui.dias['2026-12-01']!.habitos, {'novo': true});
    await b.abrirAudio(nome, '${tmp.path}/volta.wav');
    expect(File('${tmp.path}/volta.wav').readAsBytesSync(), som.readAsBytesSync());
    expect(juntar(aqui, (await ler(arq, 'senha da cópia')).$1, tem), 0);

    // Cópia cortada no meio: o texto volta, sem o áudio.
    b.apagarAudio(nome);
    final cortada = File('${tmp.path}/cortada')..writeAsBytesSync(bytes.sublist(0, bytes.length - 5000));
    final (t, _, ok) = await ler(cortada, 'senha da cópia');
    expect(ok, false);
    final vazio = Caderno();
    expect(juntar(vazio, t, tem), 2);
    expect(vazio.registros.first.audio, null);
    expect(vazio.registros.first.texto, 'segredo guardado');
    expect(vazio.sessoes.single.audios, isEmpty);
  });

  test('tamanho do download', () => expect(Baixador.tamanhoTexto, '3,4 GB'));

  Future<void> encher() async {
    final hoje = DateTime.now();
    DateTime dia(int n) => DateTime(hoje.year, hoje.month, hoje.day - n, 20, 15);
    final a = Analise(
      resumo: 'Você discutiu com a sua mãe por causa da mudança, chorou e depois ligou para pedir desculpa.',
      fortes: ['Ligar para a mãe', 'Reconhecer o que sentiu'],
      fracos: ['Discussão com a mãe'],
      emocao: 'Chorei no banheiro e me senti uma criança.',
      fragilidade: 'Discuti com a minha mãe de novo.',
      areas: ['Família', 'Casa e rotina'],
      palavras: ['mudança', 'mãe', 'desculpa'],
    );
    e.caderno.registros = [
      Registro(
        data: dia(1),
        audio: 'x',
        duracao: 42,
        texto: 'Discuti com a minha mãe de novo. Chorei no banheiro e me senti uma criança. Depois liguei e pedi desculpa.',
        analise: a,
      ),
      Registro(
        data: dia(2),
        texto: 'Consegui dizer não para a minha chefe!',
        analise: Analise(resumo: 'Você conseguiu dizer não para a sua chefe.', areas: ['Trabalho'], palavras: ['chefe'], fortes: ['Dizer não']),
      ),
      Registro(data: dia(95), texto: 'Comecei a terapia hoje. Falei pouco, mas saí mais leve do que entrei.'),
    ];
    e.caderno.habitos = [Habito(id: 'h1', nome: 'Caminhar'), Habito(id: 'h2', nome: 'Ler antes de dormir')];
    for (var i = 0; i < 20; i++) {
      final bom = i % 3 != 0;
      e.caderno.dias[chaveDia(dia(i))] = Dia(humor: bom ? 4 + i % 2 : 2, sono: bom ? 7.5 : 5, agua: 4 + i % 4, habitos: {'h1': bom});
    }
    e.caderno.lembretes = [Lembrete()];
    e.caderno.sessoes = [
      Sessao(
        topicos: [Topico('A briga com a minha mãe'), Topico('Medo de ser demitida', incluir: false)],
        audios: {e.caderno.registros.first.id},
        depois: 'Respirar antes de responder.',
      ),
    ];
    e.caderno.retrospectivas[chaveMes(hoje)] = Retrospectiva({
      'O foco do mês': 'Você pensou muito na família e no trabalho.',
      'Para pensar': 'O que te deu leveza neste mês?',
    }, 2);
  }

  Future<void> foto(WidgetTester t, String nome) async {
    if (fotos == null) return;
    final b = t.allRenderObjects.whereType<RenderRepaintBoundary>().first;
    await t.runAsync(() async {
      final i = await b.toImage(pixelRatio: 1.5);
      final d = await i.toByteData(format: ImageByteFormat.png);
      File('$fotos/$nome.png').writeAsBytesSync(d!.buffer.asUint8List());
    });
  }

  for (final (aparelho, tam) in [('celular', const Size(384, 832)), ('pc', const Size(1200, 850))]) {
    for (final escuro in [false, true]) {
      testWidgets('telas $aparelho ${escuro ? 'escuro' : 'claro'}', (t) async {
        t.view.devicePixelRatio = 1;
        t.view.physicalSize = tam;
        addTearDown(t.view.reset);
        await encher();
        e.caderno.discreto = false;
        final base = fotos == null ? null : Platform.environment['FONTES'];
        if (base != null) {
          await t.runAsync(() async {
            for (final (f, arq) in [
              ('Roboto', 'Roboto-Regular.ttf'),
              ('serif', 'Roboto-Regular.ttf'),
              ('MaterialIcons', 'MaterialIcons-Regular.otf'),
            ]) {
              await (FontLoader(f)..addFont(Future.value(ByteData.sublistView(File('$base/$arq').readAsBytesSync())))).load();
            }
          });
        }
        Widget app(Widget w) => RepaintBoundary(
          key: UniqueKey(),
          child: MaterialApp(debugShowCheckedModeBanner: false, theme: tema(escuro ? Brightness.dark : Brightness.light), home: w),
        );
        final m = '$aparelho-${escuro ? 'escuro' : 'claro'}';
        for (var i = 0; i < 6; i++) {
          await t.pumpWidget(app(Principal(inicial: i)));
          await t.pump(const Duration(milliseconds: 400));
          await foto(t, '$m-$i');
          final l = find.byType(Scrollable).hitTestable();
          for (var k = 0; k < 4 && l.evaluate().isNotEmpty; k++) {
            await t.drag(find.byType(ListView).first, const Offset(0, -500));
            await t.pump(const Duration(milliseconds: 100));
          }
          await foto(t, '$m-$i-fim');
        }
        for (final (n, w) in [
          ('registro', TelaRegistro(e.caderno.registros.first.id)),
          ('sessao', TelaSessao(e.caderno.sessoes.first)),
          ('conferir', TelaConferir(e.caderno.sessoes.first)),
          ('escrever', const TelaEscrever(pergunta: 'Do que você sentiu falta hoje?')),
          ('calma', const TelaCalma()),
          (
            'copia',
            const Scaffold(
              body: Pagina(titulo: 'Proteger o diário', filhos: [CartaoCopia()]),
            ),
          ),
          ('senha', const Scaffold(body: PedirSenha(nova: true))),
        ]) {
          await t.pumpWidget(app(w));
          await t.pump(const Duration(milliseconds: 400));
          await foto(t, '$m-$n');
        }
        e.caderno.discreto = true;
        await t.pumpWidget(app(const Principal(inicial: 1)));
        await t.pump();
        await foto(t, '$m-discreto');
        e.caderno.discreto = false;
        await t.pumpWidget(const SizedBox());
      });
    }
  }

  testWidgets('trancado: nada do diário aparece', (t) async {
    await encher();
    e.trancado = true;
    await t.pumpWidget(const App());
    await t.pump();
    expect(find.text('Abrir com digital ou senha'), findsOneWidget);
    expect(find.text('Como foi o seu dia?'), findsNothing);
    await t.pumpWidget(const SizedBox());
    e.trancado = false;
  });
}
