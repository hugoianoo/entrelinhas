import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:flutter/foundation.dart';

class _Peca {
  const _Peca(this.nome, this.link, this.tamanho, this.sha);
  final String nome, link, sha;
  final int tamanho;
}

/// Baixa uma vez os arquivos da IA. Depois disso ela funciona sem internet.
class Baixador extends ChangeNotifier {
  Baixador(this.pasta);
  final Directory pasta;

  static const pecas = <_Peca>[
    // Fala: NVIDIA Parakeet TDT 0.6B v3 (CC-BY-4.0). Texto: Qwen3.5 4B (Apache 2.0).
    _Peca(
      'fala/tokens.txt',
      'https://huggingface.co/csukuangfj/sherpa-onnx-nemo-parakeet-tdt-0.6b-v3-int8/resolve/47ae16ffe8296c615b38407145d645adf5f9e8c0/tokens.txt',
      93939,
      'd58544679ea4bc6ac563d1f545eb7d474bd6cfa467f0a6e2c1dc1c7d37e3c35d',
    ),
    _Peca(
      'fala/joiner.int8.onnx',
      'https://huggingface.co/csukuangfj/sherpa-onnx-nemo-parakeet-tdt-0.6b-v3-int8/resolve/47ae16ffe8296c615b38407145d645adf5f9e8c0/joiner.int8.onnx',
      6355277,
      'cbd02f3696e9944970111fb439d9c3fd365a80374565f13f2b9c7007d253fc98',
    ),
    _Peca(
      'fala/decoder.int8.onnx',
      'https://huggingface.co/csukuangfj/sherpa-onnx-nemo-parakeet-tdt-0.6b-v3-int8/resolve/47ae16ffe8296c615b38407145d645adf5f9e8c0/decoder.int8.onnx',
      11845274,
      '0222a86147299d4dee90edf95b6d13827edb42ad8b7c9cf0b2582f030937c0b5',
    ),
    _Peca(
      'fala/encoder.int8.onnx',
      'https://huggingface.co/csukuangfj/sherpa-onnx-nemo-parakeet-tdt-0.6b-v3-int8/resolve/47ae16ffe8296c615b38407145d645adf5f9e8c0/encoder.int8.onnx',
      653312901,
      '269c3819b33395c9a85b68afa6378d76cb52ccb2f38cb9e657285c23e0a1ebe8',
    ),
    _Peca(
      'leitora.gguf',
      'https://huggingface.co/unsloth/Qwen3.5-4B-GGUF/resolve/e87f176479d0855a907a41277aca2f8ee7a09523/Qwen3.5-4B-Q4_K_M.gguf',
      2740937888,
      '00fe7986ff5f6b463e62455821146049db6f9313603938a70800d1fb69ef11a4',
    ),
  ];

  static int get total => pecas.fold(0, (s, p) => s + p.tamanho);
  static String get tamanhoTexto => '${(total / 1e9).toStringAsFixed(1).replaceAll('.', ',')} GB';

  bool baixando = false, conferindo = false;
  int _feito = 0;
  String? erro;
  double get progresso => _feito / total;

  String get pastaFala => '${pasta.path}/fala';
  String get modelo => '${pasta.path}/leitora.gguf';
  File _f(_Peca p) => File('${pasta.path}/${p.nome}');

  /// O arquivo só recebe o nome final depois de conferido.
  bool get pronto => pecas.every((p) => _f(p).existsSync() && _f(p).lengthSync() == p.tamanho);

  Future<void> baixar() async {
    if (baixando) return;
    baixando = true;
    erro = null;
    _feito = 0;
    notifyListeners();
    final c = HttpClient()..connectionTimeout = const Duration(seconds: 20);
    try {
      for (final p in pecas) {
        final f = _f(p);
        if (f.existsSync() && f.lengthSync() == p.tamanho) {
          _feito += p.tamanho;
          continue;
        }
        f.parent.createSync(recursive: true);
        final parte = File('${f.path}.parte');
        var ja = parte.existsSync() ? parte.lengthSync() : 0;
        if (ja > p.tamanho) {
          parte.deleteSync();
          ja = 0;
        }
        if (ja < p.tamanho) {
          final req = await c.getUrl(Uri.parse(p.link));
          if (ja > 0) req.headers.set('Range', 'bytes=$ja-');
          final res = await req.close();
          if (res.statusCode != 200 && res.statusCode != 206) throw HttpException('${res.statusCode}');
          if (res.statusCode == 200) ja = 0;
          _feito += ja;
          final saida = parte.openWrite(mode: ja > 0 ? FileMode.append : FileMode.write);
          var aviso = DateTime.now();
          try {
            await saida.addStream(
              res.timeout(const Duration(seconds: 40)).map((b) {
                _feito += b.length;
                if (DateTime.now().difference(aviso).inMilliseconds > 300) {
                  aviso = DateTime.now();
                  notifyListeners();
                }
                return b;
              }),
            );
          } finally {
            await saida.close();
          }
        } else {
          _feito += ja;
        }
        conferindo = true;
        notifyListeners();
        final caminho = parte.path;
        final sha = await compute((String x) async => (await sha256.bind(File(x).openRead()).first).toString(), caminho);
        conferindo = false;
        if (sha != p.sha) {
          parte.deleteSync();
          throw const FormatException('arquivo incompleto');
        }
        parte.renameSync(f.path);
      }
    } on FileSystemException {
      erro = 'Não consegui salvar. Confira se há $tamanhoTexto livres no aparelho.';
    } catch (_) {
      erro = 'O download parou. Toque em baixar para continuar de onde estava.';
    } finally {
      c.close(force: true);
      baixando = conferindo = false;
      notifyListeners();
    }
  }
}
