import 'dart:convert';
import 'dart:io';
import 'dart:isolate';
import 'dart:math';
import 'dart:typed_data';

import 'package:llamadart/llamadart.dart';
import 'package:sherpa_onnx/sherpa_onnx.dart' as sherpa;

import 'modelos.dart';

/// Transcrição: roda no próprio aparelho, em outra linha de execução para não travar a tela.
Future<String> transcreverWav(String wav, String pastaFala, {String? biblioteca}) => Isolate.run(() {
  sherpa.initBindings(biblioteca);
  final rec = sherpa.OfflineRecognizer(
    sherpa.OfflineRecognizerConfig(
      model: sherpa.OfflineModelConfig(
        transducer: sherpa.OfflineTransducerModelConfig(
          encoder: '$pastaFala/encoder.int8.onnx',
          decoder: '$pastaFala/decoder.int8.onnx',
          joiner: '$pastaFala/joiner.int8.onnx',
        ),
        tokens: '$pastaFala/tokens.txt',
        modelType: 'nemo_transducer',
        numThreads: min(4, max(1, Platform.numberOfProcessors ~/ 2)),
        debug: false,
      ),
    ),
  );
  try {
    final (som, taxa) = lerWav(File(wav).readAsBytesSync());
    final partes = <String>[];
    for (final (a, b) in cortarNoSilencio(som, taxa)) {
      final s = rec.createStream();
      s.acceptWaveform(samples: Float32List.sublistView(som, a, b), sampleRate: taxa);
      rec.decode(s);
      final t = rec.getResult(s).text.trim();
      if (t.isNotEmpty) partes.add(t);
      s.free();
    }
    return partes.join(' ');
  } finally {
    rec.free();
  }
});

/// Lê um WAV PCM de 16 bits. Aceita cabeçalho incompleto (gravação interrompida).
(Float32List, int) lerWav(Uint8List b) {
  final d = ByteData.sublistView(b);
  if (b.length < 44 || ascii.decode(b.sublist(0, 4), allowInvalid: true) != 'RIFF') throw const FormatException('Áudio inválido');
  var taxa = 16000, canais = 1, i = 12;
  while (i + 8 <= b.length) {
    final nome = ascii.decode(b.sublist(i, i + 4), allowInvalid: true);
    var n = d.getUint32(i + 4, Endian.little);
    i += 8;
    if (nome == 'fmt ') {
      canais = d.getUint16(i + 2, Endian.little);
      taxa = d.getUint32(i + 4, Endian.little);
    } else if (nome == 'data') {
      if (n == 0 || i + n > b.length) n = b.length - i;
      final q = n ~/ (2 * canais);
      final s = Float32List(q);
      for (var k = 0; k < q; k++) {
        s[k] = d.getInt16(i + k * 2 * canais, Endian.little) / 32768;
      }
      return (s, taxa);
    }
    i += n + (n & 1);
  }
  throw const FormatException('Áudio sem som');
}

/// Pedaços de até 25 s, cortados no ponto mais quieto dos últimos 8 s.
List<(int, int)> cortarNoSilencio(Float32List som, int taxa) {
  final maximo = 25 * taxa, volta = 8 * taxa, janela = taxa ~/ 5;
  final saida = <(int, int)>[];
  var a = 0;
  while (som.length - a > maximo) {
    var melhor = a + maximo, menor = double.infinity;
    for (var j = a + maximo - volta; j + janela <= a + maximo; j += janela ~/ 2) {
      var e = 0.0;
      for (var k = j; k < j + janela; k++) {
        e += som[k] * som[k];
      }
      if (e < menor) {
        menor = e;
        melhor = j + janela ~/ 2;
      }
    }
    saida.add((a, melhor));
    a = melhor;
  }
  if (som.length - a > taxa ~/ 10) saida.add((a, som.length));
  return saida;
}

/// IA de texto: um modelo aberto (Qwen) que roda no aparelho. Nada é enviado para a internet.
class Leitora {
  Leitora(this.arquivo);
  final String arquivo;
  LlamaEngine? _motor;

  static const _papel =
      'Você ajuda uma mulher a reler o próprio diário. Escreva em português do Brasil, com linguagem simples e acolhedora, '
      'falando com ela por "você" e no feminino. Use só o que está escrito; não invente fatos. '
      'Não dê diagnóstico, nome de transtorno, conselho médico nem julgamento.';

  Future<void> abrir() async {
    if (_motor != null) return;
    _motor = await LlamaEngine.load(
      LlamaModel(ModelSource.path(arquivo)),
      // Só processador: funciona igual em qualquer celular e PC.
      params: ModelParams(
        contextSize: 6144,
        device: ComputeDevice.cpu,
        gpuLayers: 0,
        numberOfThreads: Platform.isAndroid ? 4 : max(2, Platform.numberOfProcessors ~/ 2),
      ),
    );
  }

  Future<void> fechar() async {
    final m = _motor;
    _motor = null;
    await m?.dispose();
  }

  Future<Json> _pedir(String texto, Json campos) async {
    await abrir();
    final r = await _motor!
        .create(
          [
            const LlamaChatMessage.fromText(role: LlamaChatRole.system, text: _papel),
            LlamaChatMessage.fromText(role: LlamaChatRole.user, text: texto),
          ],
          enableThinking: false,
          params: const GenerationParams(maxTokens: 900, temp: 0.2, topP: 0.9, seed: 7),
          responseFormat: {
            'type': 'json_schema',
            'json_schema': {
              'name': 'resposta',
              'strict': true,
              'schema': {'type': 'object', 'properties': campos, 'required': campos.keys.toList(), 'additionalProperties': false},
            },
          },
        )
        .text();
    return jsonDecode(r.substring(r.indexOf('{'), r.lastIndexOf('}') + 1)) as Json;
  }

  static const Json _texto = {'type': 'string'};
  static Json _lista(int n, [Json item = _texto]) => {'type': 'array', 'items': item, 'maxItems': n};

  static List<String> partes(String t, [int tamanho = 5000]) {
    final saida = <String>[];
    var atual = StringBuffer();
    for (final p in t.split(' ')) {
      if (atual.length + p.length > tamanho && atual.isNotEmpty) {
        saida.add(atual.toString());
        atual = StringBuffer();
      }
      if (atual.isNotEmpty) atual.write(' ');
      atual.write(p);
    }
    if (atual.isNotEmpty) saida.add(atual.toString());
    return saida;
  }

  static List<String> frases(String t) => t.split(RegExp(r'(?<=[.!?…])\s+|\n+')).map((e) => e.trim()).where((e) => e.length > 2).toList();

  static List<String> _limpos(dynamic l, int n) {
    final vistos = <String>{}, saida = <String>[];
    for (final x in (l as List).cast<String>()) {
      final t = x.trim().replaceAll(RegExp(r'[.;]+$'), '');
      if (simples(t).length > 1 && vistos.add(simples(t))) saida.add(t);
    }
    return saida.take(n).toList();
  }

  Future<Analise> analisar(String texto) async {
    final todas = <Analise>[];
    for (final p in partes(texto)) {
      final fs = frases(p);
      final j = await _pedir(
        'Leia o registro de diário abaixo, com as frases numeradas, e preencha:\n'
        '- resumo: uma ou duas frases curtas, começando com "Você"\n'
        '- fortes: até 3 atitudes boas ou conquistas dela (nunca medo, choro ou bloqueio). Lista vazia se não houver\n'
        '- fracos: até 3 dificuldades dela, em poucas palavras. Lista vazia se não houver\n'
        '- emocao: o número da frase com mais emoção (0 se nenhuma)\n'
        '- fragilidade: o número da frase em que ela parece mais frágil (0 se nenhuma)\n'
        '- areas: 1 ou 2 áreas de que o registro fala claramente, a principal primeiro. '
        'Família = pais, irmãos, filhos; Relacionamento = namoro ou casamento; Amizades = amigos; Trabalho = chefe, emprego; '
        'Dinheiro = contas, aluguel; Saúde = sono, corpo, sofrimento emocional; Autoestima = valor próprio, impor limites\n'
        '- palavras: 3 a 5 palavras-chave (substantivos)\n\n'
        '${[for (var i = 0; i < fs.length; i++) '${i + 1}. ${fs[i]}'].join('\n')}',
        {
          'resumo': _texto,
          'fortes': _lista(3),
          'fracos': _lista(3),
          'emocao': {'type': 'integer', 'minimum': 0, 'maximum': fs.length},
          'fragilidade': {'type': 'integer', 'minimum': 0, 'maximum': fs.length},
          'areas': _lista(2, {'type': 'string', 'enum': areasDaVida}),
          'palavras': _lista(5),
        },
      );
      String frase(dynamic n) => n is int && n > 0 && n <= fs.length ? fs[n - 1] : '';
      todas.add(
        Analise(
          resumo: (j['resumo'] as String).trim(),
          fortes: _limpos(j['fortes'], 3),
          fracos: _limpos(j['fracos'], 3),
          emocao: frase(j['emocao']),
          fragilidade: frase(j['fragilidade']),
          areas: _limpos(j['areas'], 2),
          palavras: _limpos(j['palavras'], 5).map((e) => e.toLowerCase()).toList(),
        ),
      );
    }
    if (todas.isEmpty) throw const FormatException('Sem texto');
    if (todas.length == 1) return todas.first;
    List<String> juntar(List<String> Function(Analise) f, int n) => _limpos(todas.expand(f).toList(), n);
    return Analise(
      resumo: await _resumir(todas.map((a) => a.resumo).join('\n')),
      fortes: juntar((a) => a.fortes, 4),
      fracos: juntar((a) => a.fracos, 4),
      emocao: todas.map((a) => a.emocao).firstWhere((e) => e.isNotEmpty, orElse: () => ''),
      fragilidade: todas.map((a) => a.fragilidade).firstWhere((e) => e.isNotEmpty, orElse: () => ''),
      areas: juntar((a) => a.areas, 3),
      palavras: juntar((a) => a.palavras, 8),
    );
  }

  Future<String> _resumir(String t, [String como = 'em duas frases curtas']) async =>
      ((await _pedir('Resuma $como, falando com ela por "você":\n\n$t', {'resumo': _texto}))['resumo'] as String).trim();

  Future<String> _caber(List<Registro> rs) async {
    final ordem = [...rs]..sort((a, b) => a.data.compareTo(b.data));
    var t = ordem
        .map((r) {
          final a = r.analise;
          final base = a?.resumo ?? (r.texto.length > 300 ? r.texto.substring(0, 300) : r.texto);
          return '${dataCurta(r.data)}: $base${(a?.fracos ?? []).isEmpty ? '' : ' Dificuldades: ${a!.fracos.join(', ')}.'}';
        })
        .join('\n');
    for (var v = 0; v < 4 && t.length > 6000; v++) {
      t = [for (final p in partes(t)) await _resumir(p, 'em até 6 frases, mantendo os assuntos e as dificuldades')].join('\n');
    }
    return t.length > 6000 ? t.substring(0, 6000) : t;
  }

  Future<Map<String, String>> retrospectiva(List<Registro> rs) async {
    final j = await _pedir(
      'Estes são os registros de um mês do diário dela. Preencha uma retrospectiva, falando com ela por "você":\n'
      '- foco: uma ou duas frases sobre os assuntos que mais apareceram\n'
      '- pesou: uma ou duas frases sobre as dificuldades que mais apareceram\n'
      '- ajudou: uma ou duas frases sobre o que fez bem\n'
      '- pensar: uma pergunta aberta e gentil, ligada aos registros, para ela refletir\n\n${await _caber(rs)}',
      {'foco': _texto, 'pesou': _texto, 'ajudou': _texto, 'pensar': _texto},
    );
    var pensar = j['pensar'] as String;
    // A pergunta não cutuca assunto de risco: isso é conversa para a terapia.
    if (sinalDeRisco(pensar) || simples(pensar).contains('morrer')) {
      pensar = 'Do que você mais precisou neste mês, e com quem pode contar para isso?';
    }
    return {'O foco do mês': j['foco'], 'O que mais pesou': j['pesou'], 'O que ajudou': j['ajudou'], 'Para pensar': pensar};
  }

  Future<List<String>> topicos(List<Registro> rs) async {
    final j = await _pedir(
      'Ela vai a uma sessão de terapia. A partir dos registros abaixo, escreva de 3 a 6 tópicos curtos (até 12 palavras) '
      'sobre o que ela pode querer conversar, como se ela mesma tivesse anotado, em primeira pessoa. '
      'Use só assuntos que estão nos registros.\n\n${await _caber(rs)}',
      {'topicos': _lista(6)},
    );
    return _limpos(j['topicos'], 6);
  }
}
