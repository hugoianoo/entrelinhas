import 'dart:async';
import 'dart:io';
import 'dart:math';
import 'dart:ui' show AppExitResponse;

import 'package:audioplayers/audioplayers.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:local_auth/local_auth.dart';
import 'package:path_provider/path_provider.dart';
import 'package:record/record.dart';

import 'atualizador.dart';
import 'baixador.dart';
import 'cofre.dart';
import 'ia.dart';
import 'lembretes.dart';
import 'modelos.dart';

const _nativo = MethodChannel('entrelinhas/tela');

/// Tudo o que o app sabe. Uma instância só.
class Estado extends ChangeNotifier with WidgetsBindingObserver {
  Estado._();
  static final Estado i = Estado._();

  late Cofre cofre;
  late Baixador baixador;
  late Directory temporaria;
  Caderno caderno = Caderno();
  bool carregado = false, trancado = true;
  String? erroFatal, erroBloqueio;

  /// Mensagem rápida e aviso de apoio, mostrados pela tela principal.
  final aviso = ValueNotifier<String?>(null);
  final apoio = ValueNotifier<int>(0);

  final transcrevendo = <String>{}, analisando = <String>{};
  bool _teste = false;

  Future<void> iniciar({Directory? pastaDeTeste, Directory? pastaIA}) async {
    _teste = pastaDeTeste != null;
    try {
      final base = pastaDeTeste ?? await getApplicationSupportDirectory();
      temporaria = Directory('${_teste ? base.path : (await getTemporaryDirectory()).path}/entrelinhas-tmp');
      if (temporaria.existsSync()) temporaria.deleteSync(recursive: true);
      temporaria.createSync(recursive: true);
      // Cópias que o Android faz ao compartilhar com o terapeuta.
      final copias = Directory('${temporaria.parent.path}/share_plus');
      if (!_teste && copias.existsSync()) copias.deleteSync(recursive: true);
      cofre = await Cofre.abrir(Directory('${base.path}/diario'), chaveDeTeste: _teste ? List.filled(32, 7) : null);
      baixador = Baixador(pastaIA ?? Directory('${base.path}/ia'))..addListener(_baixadorMudou);
      caderno = await cofre.ler();
      carregado = true;
    } catch (e) {
      erroFatal = e is ErroCofre ? e.texto : 'Não consegui abrir o diário. Nada foi apagado.';
      notifyListeners();
      return;
    }
    if (_teste) {
      trancado = false;
    } else {
      WidgetsBinding.instance.addObserver(this);
      unawaited(Atualizador.i.verificar());
      unawaited(_agendar());
    }
    await _recuperarGravacoes();
    notifyListeners();
    _processar();
  }

  // ---------- salvar ----------

  Timer? _espera;

  /// Muda o diário, atualiza a tela e salva em seguida.
  void mudar(void Function() f) {
    f();
    notifyListeners();
    _espera?.cancel();
    _espera = Timer(const Duration(milliseconds: 500), salvar);
  }

  Future<void> salvar() async {
    _espera?.cancel();
    if (!carregado) return;
    try {
      await cofre.gravar(caderno);
    } catch (_) {
      aviso.value = 'Não consegui salvar. Confira o espaço livre no aparelho.';
    }
  }

  // ---------- bloqueio: sempre ligado ----------

  final _auth = LocalAuthentication();
  bool _autenticando = false;
  DateTime? _saiu;
  Timer? _timerTrancar;
  static Duration get _tolerancia => Platform.isAndroid ? const Duration(seconds: 30) : const Duration(minutes: 5);

  Future<void> destrancar() async {
    if (!trancado || _autenticando || !carregado) return;
    _autenticando = true;
    erroBloqueio = null;
    notifyListeners();
    try {
      if (!await _auth.isDeviceSupported()) {
        erroBloqueio = Platform.isWindows
            ? 'Para proteger o diário, crie um PIN em Configurações > Contas > Opções de entrada do Windows.'
            : 'Para proteger o diário, crie uma senha ou digital nas configurações do celular.';
      } else if (await _auth.authenticate(localizedReason: 'Abra o seu diário', persistAcrossBackgrounding: true)) {
        trancado = false;
        unawaited(Atualizador.i.verificar());
      }
    } catch (_) {
      erroBloqueio = 'Não consegui confirmar que é você. Tente de novo.';
    } finally {
      _autenticando = false;
      _saiu = null;
      notifyListeners();
    }
  }

  void trancar() {
    if (_teste || trancado) return;
    pararSom();
    unawaited(salvar());
    trancado = true;
    notifyListeners();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (_autenticando) return;
    final s = state;
    if (s == AppLifecycleState.resumed) {
      _timerTrancar?.cancel();
      final saiu = _saiu;
      _saiu = null;
      if (saiu != null && DateTime.now().difference(saiu) >= _tolerancia) trancar();
      return;
    }
    // Celular em segundo plano perde o microfone: guarda o que já foi gravado.
    if (Platform.isAndroid && s == AppLifecycleState.paused && gravando) unawaited(terminarGravacao());
    if (Platform.isAndroid && s == AppLifecycleState.inactive) return;
    if (_saiu == null) {
      _saiu = DateTime.now();
      unawaited(salvar());
      _timerTrancar?.cancel();
      _timerTrancar = Timer(_tolerancia, trancar);
    }
  }

  /// Guarda tudo antes de fechar (ou de instalar uma versão nova).
  Future<void> prepararSaida() async {
    if (gravando) await terminarGravacao();
    await salvar();
  }

  @override
  Future<AppExitResponse> didRequestAppExit() async {
    await prepararSaida();
    await _leitora?.fechar();
    return AppExitResponse.exit;
  }

  Future<void> _telaAcesa(bool v) async {
    if (Platform.isAndroid) await _nativo.invokeMethod('acesa', v).catchError((_) {});
  }

  void _baixadorMudou() {
    notifyListeners();
    _telaAcesa(baixador.baixando || gravando);
    if (!baixador.baixando && baixador.pronto) _processar();
  }

  // ---------- gravação ----------

  AudioRecorder? _rec;
  String? _arquivoGravando, _perguntaGravando;
  bool gravando = false, pausado = false;
  final segundos = ValueNotifier<double>(0), nivel = ValueNotifier<double>(0);
  final _relogio = Stopwatch();
  Timer? _tique;

  String? get perguntaGravando => _perguntaGravando;

  Future<void> comecarGravacao({String? pergunta}) async {
    if (gravando) return;
    pararSom();
    final r = _rec ??= AudioRecorder();
    try {
      if (!await r.hasPermission()) {
        aviso.value = 'O microfone está bloqueado. Libere nas configurações do aparelho, em Entrelinhas.';
        return;
      }
      final f = '${cofre.gravando.path}/${novoId()}.wav';
      await r.start(const RecordConfig(encoder: AudioEncoder.wav, sampleRate: 16000, numChannels: 1), path: f);
      _arquivoGravando = f;
      _perguntaGravando = pergunta;
      gravando = true;
      pausado = false;
      _relogio
        ..reset()
        ..start();
      _tique = Timer.periodic(const Duration(milliseconds: 150), (_) async {
        segundos.value = _relogio.elapsedMilliseconds / 1000;
        if (pausado) return;
        final a = await r.getAmplitude();
        nivel.value = max(0, min(1, (a.current + 50) / 50));
      });
      unawaited(_telaAcesa(true));
      notifyListeners();
    } catch (_) {
      aviso.value = 'Não consegui começar a gravar. Confira o microfone.';
    }
  }

  Future<void> pausarGravacao() async {
    pausado ? await _rec?.resume() : await _rec?.pause();
    pausado = !pausado;
    pausado ? _relogio.stop() : _relogio.start();
    nivel.value = 0;
    notifyListeners();
  }

  Future<String?> _pararGravacao() async {
    if (!gravando) return null;
    gravando = false;
    _tique?.cancel();
    _relogio.stop();
    final f = _arquivoGravando;
    try {
      await _rec?.stop();
    } catch (_) {}
    segundos.value = nivel.value = 0;
    unawaited(_telaAcesa(baixador.baixando));
    notifyListeners();
    return f;
  }

  Future<void> terminarGravacao() async {
    final f = await _pararGravacao();
    if (f == null) return;
    await guardarGravacao(f, pergunta: _perguntaGravando);
    _processar();
  }

  Future<void> descartarGravacao() async {
    final f = await _pararGravacao();
    if (f != null && File(f).existsSync()) File(f).deleteSync();
  }

  Future<Registro?> guardarGravacao(String f, {String? pergunta, DateTime? data}) async {
    try {
      final (som, taxa) = lerWav(File(f).readAsBytesSync());
      final dur = som.length / taxa;
      if (dur < 0.4) throw const FormatException('vazio');
      final r = Registro(data: data, pergunta: pergunta, audio: await cofre.guardarAudio(f), duracao: dur, transcrito: false);
      caderno.registros.add(r);
      await cofre.gravar(caderno);
      File(f).deleteSync();
      notifyListeners();
      return r;
    } on FormatException {
      if (File(f).existsSync()) File(f).deleteSync();
      aviso.value = 'O áudio ficou vazio e não foi guardado.';
    } catch (_) {
      aviso.value = 'Não consegui guardar o áudio. Vou tentar de novo na próxima vez que o app abrir.';
    }
    return null;
  }

  Future<void> _recuperarGravacoes() async {
    for (final f in cofre.gravando.listSync().whereType<File>()) {
      await guardarGravacao(f.path, data: f.lastModifiedSync());
    }
  }

  // ---------- ouvir ----------

  AudioPlayer? _som;
  String? tocando;
  final posicao = ValueNotifier<double>(0);

  Future<void> alternarSom(Registro r) async {
    if (tocando == r.id) return pararSom();
    pararSom();
    try {
      final f = '${temporaria.path}/ouvir.wav';
      tocando = r.id;
      notifyListeners();
      await cofre.abrirAudio(r.audio!, f);
      if (tocando != r.id) return;
      final p = AudioPlayer();
      _som = p;
      p.onPositionChanged.listen((d) => posicao.value = d.inMilliseconds / 1000);
      p.onPlayerComplete.listen((_) => pararSom());
      await p.play(DeviceFileSource(f));
    } catch (_) {
      pararSom();
      aviso.value = 'Não consegui abrir este áudio.';
    }
  }

  void pararSom() {
    final p = _som;
    _som = null;
    tocando = null;
    posicao.value = 0;
    notifyListeners();
    unawaited(
      () async {
        await p?.dispose();
        final f = File('${temporaria.path}/ouvir.wav');
        if (tocando == null && f.existsSync()) f.deleteSync();
      }().catchError((_) {}),
    );
  }

  // ---------- registros e IA ----------

  Registro? registro(String? id) => caderno.registros.where((r) => r.id == id).firstOrNull;

  void _conferirRisco(String t) {
    if (sinalDeRisco(t)) apoio.value++;
  }

  void salvarTexto(String texto, {String? pergunta}) {
    final t = texto.trim();
    if (t.isEmpty) return;
    mudar(() => caderno.registros.add(Registro(texto: t, pergunta: pergunta)));
    unawaited(salvar());
    _conferirRisco(t);
    _processar();
  }

  void corrigir(Registro r, String texto) {
    if (r.texto == texto.trim()) return;
    mudar(() {
      r.texto = texto.trim();
      r.transcrito = true;
      r.analise = null;
    });
    _falhou.remove(r.id);
    _conferirRisco(r.texto);
    _processar();
  }

  void apagar(Registro r) {
    if (tocando == r.id) pararSom();
    mudar(() {
      caderno.registros.remove(r);
      for (final s in caderno.sessoes) {
        s.audios.remove(r.id);
      }
    });
    unawaited(salvar().then((_) => r.audio == null ? null : cofre.apagarAudio(r.audio!)));
  }

  void tentarDeNovo(Registro r) {
    _falhou.remove(r.id);
    if (r.texto.isEmpty) r.transcrito = false;
    _processar();
  }

  Leitora? _leitora;
  Timer? _soltar;
  final _falhou = <String>{};
  Future<void> _filaIA = Future.value();
  bool _processando = false;

  /// Uma tarefa de IA por vez; libera a memória depois de um minuto sem uso.
  Future<T> _comIA<T>(Future<T> Function(Leitora) f) {
    final c = Completer<T>();
    _filaIA = _filaIA.then((_) async {
      _soltar?.cancel();
      try {
        c.complete(await f(_leitora ??= Leitora(baixador.modelo)));
      } catch (e, s) {
        c.completeError(e, s);
      }
      _soltar = Timer(const Duration(minutes: 1), () {
        _filaIA = _filaIA.then((_) async {
          await _leitora?.fechar();
          _leitora = null;
        });
      });
    });
    return c.future;
  }

  /// Transcreve e analisa o que estiver pendente, do mais novo para o mais antigo.
  Future<void> _processar() async {
    if (_processando || !carregado || !baixador.pronto) return;
    _processando = true;
    try {
      while (true) {
        final falta = caderno.registros
            .where((r) => !_falhou.contains(r.id) && ((r.audio != null && !r.transcrito) || (r.texto.isNotEmpty && r.analise == null)))
            .toList();
        if (falta.isEmpty) break;
        falta.sort((a, b) => b.data.compareTo(a.data));
        final r = falta.first;
        await (r.audio != null && !r.transcrito ? _transcrever(r) : _analisar(r));
      }
    } finally {
      _processando = false;
    }
  }

  Future<void> _transcrever(Registro r) async {
    transcrevendo.add(r.id);
    notifyListeners();
    final f = File('${temporaria.path}/${r.id}.wav');
    try {
      await cofre.abrirAudio(r.audio!, f.path);
      final t = await transcreverWav(f.path, baixador.pastaFala);
      mudar(() {
        r.texto = t;
        r.transcrito = true;
      });
      _conferirRisco(t);
    } catch (_) {
      _falhou.add(r.id);
      aviso.value = 'O áudio está guardado, mas a transcrição falhou. Abra o registro para tentar de novo.';
    } finally {
      if (f.existsSync()) f.deleteSync();
      transcrevendo.remove(r.id);
      notifyListeners();
    }
  }

  Future<void> _analisar(Registro r) async {
    final texto = r.texto;
    analisando.add(r.id);
    notifyListeners();
    try {
      final a = await _comIA((l) => l.analisar(texto));
      // Se o texto mudou enquanto a IA lia, esta análise não vale mais.
      if (r.texto == texto) mudar(() => r.analise = a);
    } catch (_) {
      _falhou.add(r.id);
      aviso.value = 'O registro está salvo, mas a análise falhou. Abra o registro para tentar de novo.';
    } finally {
      analisando.remove(r.id);
      notifyListeners();
    }
  }

  Future<void> esperarIA() async {
    while (_processando) {
      await Future.delayed(const Duration(milliseconds: 100));
    }
  }

  Future<void> fecharIA() async {
    _soltar?.cancel();
    await _filaIA;
    await _leitora?.fechar();
    _leitora = null;
  }

  // ---------- dia e mês ----------

  Dia dia(DateTime d) => caderno.dias[chaveDia(d)] ?? Dia();
  void mudarDia(DateTime d, void Function(Dia) f) => mudar(() => f(caderno.dias.putIfAbsent(chaveDia(d), Dia.new)));

  List<Registro> doMes(DateTime m) => caderno.registros.where((r) => chaveMes(r.data) == chaveMes(m)).toList();
  List<(int, Dia)> diasDoMes(DateTime m) => [
    for (final e in caderno.dias.entries)
      if (e.key.startsWith(chaveMes(m))) (int.parse(e.key.substring(8)), e.value),
  ]..sort((a, b) => a.$1.compareTo(b.$1));

  /// Comparações simples de humor. Só aparecem com pelo menos 3 dias de cada lado.
  List<String> ligacoes(DateTime m) {
    final ds = [
      for (final (_, d) in diasDoMes(m))
        if (d.humor != null) d,
    ];
    final saida = <String>[];
    double media(List<Dia> x) => x.fold(0, (s, d) => s + d.humor!) / x.length;
    String n(double d) => d.toStringAsFixed(1).replaceAll('.', ',');
    void comparar(Iterable<Dia> a, String nomeA, Iterable<Dia> b, String nomeB) {
      if (a.length < 3 || b.length < 3) return;
      final x = media(a.toList()), y = media(b.toList());
      if ((x - y).abs() >= 0.4) saida.add('$nomeA, o humor médio foi ${n(x)}. $nomeB, foi ${n(y)}.');
    }

    final s = ds.where((d) => d.sono != null);
    comparar(s.where((d) => d.sono! < 6), 'Nos dias com menos de 6 h de sono', s.where((d) => d.sono! >= 7), 'Com 7 h ou mais');
    for (final h in caderno.habitos) {
      comparar(
        ds.where((d) => d.habitos[h.id] == true),
        'Nos dias em que fez "${h.nome}"',
        ds.where((d) => d.habitos[h.id] == false),
        'Quando não deu',
      );
    }
    return saida;
  }

  Future<void> fazerRetrospectiva(DateTime m) async {
    final rs = doMes(m).where((r) => r.texto.isNotEmpty).toList();
    final p = await _comIA((l) => l.retrospectiva(rs));
    mudar(() => caderno.retrospectivas[chaveMes(m)] = Retrospectiva(p, rs.length));
  }

  // ---------- terapia ----------

  /// Registros desde a sessão anterior ou, sem sessão anterior, dos últimos 30 dias.
  List<Registro> recentes(Sessao s) {
    final antes = caderno.sessoes.where((x) => x != s && x.data.isBefore(s.data)).map((x) => x.data).toList()..sort();
    final desde = antes.lastOrNull ?? s.data.subtract(const Duration(days: 30));
    return caderno.registros.where((r) => !r.data.isBefore(desde)).toList()..sort((a, b) => b.data.compareTo(a.data));
  }

  Future<int> sugerirTopicos(Sessao s) async {
    final ts = await _comIA((l) => l.topicos(recentes(s).where((r) => r.texto.isNotEmpty).toList()));
    final novos = ts.where((t) => !s.topicos.any((x) => simples(x.texto) == simples(t))).toList();
    // Sugestões entram desmarcadas: quem decide o que vai é ela.
    mudar(() => s.topicos.addAll([for (final t in novos) Topico(t, incluir: false)]));
    return novos.length;
  }

  List<Registro> _audios(Sessao s) =>
      caderno.registros.where((r) => s.audios.contains(r.id) && r.audio != null).toList()..sort((a, b) => a.data.compareTo(b.data));
  String _nomeAudio(int i, Registro r) => 'Áudio ${i + 1} de ${chaveDia(r.data)}.wav';

  String textoDaSessao(Sessao s) {
    final b = StringBuffer('ENTRELINHAS: tópicos para a sessão\nData: ${dataCurta(s.data)}\n\n');
    var n = 1;
    for (final t in s.topicos.where((t) => t.incluir && t.texto.trim().isNotEmpty)) {
      b.writeln('${n++}. ${t.texto.trim()}');
    }
    final a = _audios(s);
    if (a.isNotEmpty) {
      b.writeln('\nÁudios enviados junto:');
      for (final (i, r) in a.indexed) {
        b.writeln('- ${_nomeAudio(i, r)} (${tempo(r.duracao)})');
      }
    }
    b.writeln('\nConfidencial: conteúdo pessoal, compartilhado somente para uso na terapia. Não repassar sem autorização de quem escreveu.');
    return b.toString();
  }

  /// Cria a pasta da sessão dentro de [destino] e devolve os arquivos.
  Future<List<String>> exportar(Sessao s, String destino) async {
    final nome = 'Para a sessão de ${chaveDia(s.data)}';
    var p = Directory('$destino/$nome');
    for (var n = 2; p.existsSync(); n++) {
      p = Directory('$destino/$nome ($n)');
    }
    p.createSync(recursive: true);
    final saida = ['${p.path}/Tópicos.txt'];
    File(saida.first).writeAsStringSync('\uFEFF${textoDaSessao(s).replaceAll('\n', '\r\n')}');
    for (final (i, r) in _audios(s).indexed) {
      final f = '${p.path}/${_nomeAudio(i, r)}';
      await cofre.abrirAudio(r.audio!, f);
      saida.add(f);
    }
    return saida;
  }

  // ---------- lembretes ----------

  Future<void> _agendar() async {
    try {
      await Lembretes.agendar(caderno.lembretes, discreto: caderno.discreto);
    } catch (_) {
      if (caderno.lembretes.isNotEmpty) aviso.value = 'Não consegui marcar os lembretes neste aparelho.';
    }
  }

  Timer? _esperaLembrete;
  void mudarLembretes(void Function() f, {bool pedir = false}) {
    mudar(f);
    if (_teste) return;
    _esperaLembrete?.cancel();
    _esperaLembrete = Timer(const Duration(seconds: 1), () async {
      if (pedir && !await Lembretes.pedir()) aviso.value = 'As notificações estão bloqueadas. Libere nas configurações do aparelho.';
      await _agendar();
    });
  }
}
