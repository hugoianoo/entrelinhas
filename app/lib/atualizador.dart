import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:open_filex/open_filex.dart';
import 'package:path_provider/path_provider.dart';

/// Procura versões novas no GitHub (gerado automaticamente a cada mudança)
/// e instala no Android (arquivo .apk) e no Windows (instalador .exe).
class Atualizador extends ChangeNotifier {
  Atualizador._();
  static final Atualizador i = Atualizador._();

  static const repositorio = 'hugoianoo/entrelinhas';

  /// Número desta versão. O GitHub coloca esse número na hora de gerar o app;
  /// no computador de desenvolvimento ele fica 0.
  static const versao = int.fromEnvironment('VERSAO');

  int? novaVersao;
  String? _link;
  bool baixando = false;
  double progresso = 0;
  String? erro;

  static bool get suportado => !kIsWeb && (defaultTargetPlatform == TargetPlatform.android || defaultTargetPlatform == TargetPlatform.windows);

  bool get temNova => novaVersao != null && _link != null;

  /// Pergunta ao GitHub qual é a última versão. Devolve true se houver uma mais nova
  /// e null se não deu para perguntar (sem internet, por exemplo).
  Future<bool?> verificar() async {
    if (!suportado) return false;
    try {
      final c = HttpClient()..connectionTimeout = const Duration(seconds: 10);
      final req = await c.getUrl(Uri.parse('https://api.github.com/repos/$repositorio/releases/latest'));
      req.headers.set('Accept', 'application/vnd.github+json');
      req.headers.set('User-Agent', 'entrelinhas-app');
      final res = await req.close();
      if (res.statusCode != 200) return null;
      final j = jsonDecode(await res.transform(utf8.decoder).join()) as Map<String, dynamic>;
      final n = int.tryParse(j['tag_name'].toString().replaceAll(RegExp(r'\D'), '')) ?? 0;
      final nome = defaultTargetPlatform == TargetPlatform.android ? 'Entrelinhas.apk' : 'Entrelinhas-Setup.exe';
      final assets = (j['assets'] as List).cast<Map<String, dynamic>>();
      final a = assets.where((e) => e['name'] == nome).firstOrNull;
      if (a == null || n <= versao) {
        novaVersao = null;
        _link = null;
      } else {
        novaVersao = n;
        _link = a['browser_download_url'] as String;
      }
      notifyListeners();
      return temNova;
    } catch (_) {
      return null;
    }
  }

  /// Baixa e abre o instalador da versão nova. [antes] salva o diário antes de fechar o app.
  Future<void> instalar(Future<void> Function() antes) async {
    if (!temNova || baixando) return;
    baixando = true;
    progresso = 0;
    erro = null;
    notifyListeners();
    try {
      final android = defaultTargetPlatform == TargetPlatform.android;
      final pasta = await getTemporaryDirectory();
      final arquivo = File('${pasta.path}/${android ? 'Entrelinhas.apk' : 'Entrelinhas-Setup.exe'}');
      final c = HttpClient();
      final res = await (await c.getUrl(Uri.parse(_link!))).close();
      if (res.statusCode != 200) throw 'download ${res.statusCode}';
      final total = res.contentLength;
      var recebido = 0;
      final saida = arquivo.openWrite();
      await for (final parte in res) {
        saida.add(parte);
        recebido += parte.length;
        if (total > 0) {
          progresso = recebido / total;
          notifyListeners();
        }
      }
      await saida.close();

      await antes();
      if (android) {
        // Abre o instalador do Android (ele pede para confirmar).
        final r = await OpenFilex.open(arquivo.path, type: 'application/vnd.android.package-archive');
        if (r.type != ResultType.done) throw r.message;
      } else {
        // Windows: roda o instalador em silêncio, fecha o app; o instalador abre a versão nova.
        await Process.start(arquivo.path, ['/VERYSILENT', '/SUPPRESSMSGBOXES', '/NORESTART'], mode: ProcessStartMode.detached);
        exit(0);
      }
    } catch (e) {
      erro = 'Não consegui atualizar. Tente de novo.';
    } finally {
      baixando = false;
      notifyListeners();
    }
  }
}
