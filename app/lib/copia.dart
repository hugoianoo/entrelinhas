import 'dart:convert';
import 'dart:io';
import 'dart:isolate';
import 'dart:math';
import 'dart:typed_data';

import 'package:crypto/crypto.dart' as resumo;
import 'package:cryptography/cryptography.dart';

import 'cofre.dart';
import 'modelos.dart';

// Formato do arquivo: marca (8) + sal (16) + blocos.
// Bloco: tamanho (4) + AES-GCM(tipo (1) + conteúdo). O número do bloco entra na conferência,
// então ninguém consegue tirar, repetir ou trocar blocos de lugar sem que apareça.
const _marca = 'ENTRELI1';
const _caderno = 1, _audio = 2, _fim = 3;

/// A senha vira a chave da cópia (Argon2id). A senha em si não é guardada em lugar nenhum.
Future<List<int>> chaveDaSenha(String senha, List<int> sal) => Isolate.run(
  () async => (await Argon2id(
    parallelism: 1,
    memory: 19456,
    iterations: 2,
    hashLength: 32,
  ).deriveKey(secretKey: SecretKey(utf8.encode(senha.trim())), nonce: sal)).extractBytes(),
);

List<int> novoSal() => List.generate(16, (_) => Random.secure().nextInt(256));

Uint8List _numero(int n) => (ByteData(4)..setUint32(0, n)).buffer.asUint8List();

/// Escreve a cópia inteira em [destino] e devolve o SHA-256 dela.
Future<String> escreverCopia({
  required String caderno,
  required List<String> audios,
  required String pastaAudios,
  required List<int> chaveLocal,
  required List<int> chave,
  required List<int> sal,
  required String destino,
}) => Isolate.run(() async {
  final f = File(destino).openSync(mode: FileMode.write);
  final aes = AesGcm.with256bits();
  var n = 0;
  Future<void> bloco(int tipo, List<int> dados) async {
    final b = await aes.encrypt(
      Uint8List(dados.length + 1)
        ..[0] = tipo
        ..setAll(1, dados),
      secretKey: SecretKey(chave),
      aad: _numero(n++),
    );
    final c = b.concatenation();
    f
      ..writeFromSync(_numero(c.length))
      ..writeFromSync(c);
  }

  try {
    f
      ..writeFromSync(ascii.encode(_marca))
      ..writeFromSync(sal);
    await bloco(_caderno, utf8.encode(caderno));
    for (final a in audios) {
      final origem = File('$pastaAudios/$a');
      if (!origem.existsSync()) continue; // apagado enquanto a cópia era feita
      final som = await abrirDados(origem.readAsBytesSync(), chaveLocal);
      final nome = utf8.encode(a);
      await bloco(
        _audio,
        Uint8List(1 + nome.length + som.length)
          ..[0] = nome.length
          ..setAll(1, nome)
          ..setAll(1 + nome.length, som),
      );
    }
    await bloco(_fim, const []);
    f.flushSync();
  } finally {
    f.closeSync();
  }
  return (await resumo.sha256.bind(File(destino).openRead()).first).toString();
});

/// Lê uma cópia. Os áudios que ainda não existem aqui entram já fechados com a chave deste aparelho.
/// Devolve o diário, os áudios novos e se a cópia estava inteira.
Future<(Caderno, List<String>, bool)> lerCopia(String origem, String senha, {required String pastaAudios, required List<int> chaveLocal}) async {
  final cabeca = await File(origem).openRead(0, 24).fold(<int>[], (a, b) => a..addAll(b));
  if (cabeca.length < 24 || latin1.decode(cabeca.sublist(0, 8)) != _marca) throw ErroCofre('Este arquivo não é uma cópia do Entrelinhas.');
  final chave = await chaveDaSenha(senha, cabeca.sublist(8));
  final (texto, novos, inteira) = await Isolate.run(() async {
    final f = File(origem).openSync()..setPositionSync(24);
    final total = f.lengthSync(), aes = AesGcm.with256bits(), novos = <String>[];
    String? texto;
    var n = 0, inteira = false;
    try {
      while (f.positionSync() + 4 <= total) {
        final tam = ByteData.sublistView(f.readSync(4)).getUint32(0);
        if (tam < 29 || f.positionSync() + tam > total) break;
        final List<int> d;
        try {
          d = await aes.decrypt(
            SecretBox.fromConcatenation(f.readSync(tam), nonceLength: 12, macLength: 16),
            secretKey: SecretKey(chave),
            aad: _numero(n++),
          );
        } on SecretBoxAuthenticationError {
          break;
        }
        if (d[0] == _caderno) {
          texto = utf8.decode(d.sublist(1));
        } else if (d[0] == _audio) {
          final nome = utf8.decode(d.sublist(2, 2 + d[1]));
          if (!RegExp(r'^[0-9a-f]+\.enc$').hasMatch(nome)) break;
          final destino = File('$pastaAudios/$nome');
          if (destino.existsSync()) continue;
          novos.add(nome);
          destino.writeAsBytesSync(await fecharDados(d.sublist(2 + d[1]), chaveLocal), flush: true);
        } else if (d[0] == _fim) {
          inteira = true;
          break;
        }
      }
    } catch (_) {
      for (final a in novos) {
        final x = File('$pastaAudios/$a');
        if (x.existsSync()) x.deleteSync();
      }
      rethrow;
    } finally {
      f.closeSync();
    }
    return (texto, novos, inteira);
  });
  if (texto == null) throw ErroCofre('Senha errada, ou o arquivo está estragado. Nada mudou no diário.');
  return (Caderno.de(jsonDecode(texto)), novos, inteira);
}

/// Junta a cópia com o diário daqui. Nada do que já existe aqui é apagado nem trocado.
/// Devolve quantos registros entraram.
int juntar(Caderno aqui, Caderno copia, bool Function(String) temAudio) {
  final ids = {for (final r in aqui.registros) r.id};
  final novos = copia.registros.where((r) => !ids.contains(r.id)).toList();
  for (final r in novos) {
    final semSom = r.audio != null && !temAudio(r.audio!);
    aqui.registros.add(semSom ? Registro(id: r.id, data: r.data, texto: r.texto, pergunta: r.pergunta, duracao: 0, analise: r.analise) : r);
  }
  // O mesmo hábito pode ter nascido separado em cada aparelho.
  final troca = <String, String>{};
  for (final h in copia.habitos) {
    final igual = aqui.habitos.where((x) => x.id == h.id || simples(x.nome) == simples(h.nome)).firstOrNull;
    if (igual == null) aqui.habitos.add(h);
    troca[h.id] = igual?.id ?? h.id;
  }
  for (final e in copia.dias.entries) {
    aqui.dias.putIfAbsent(
      e.key,
      () => Dia(
        humor: e.value.humor,
        emocao: e.value.emocao,
        sono: e.value.sono,
        agua: e.value.agua,
        habitos: e.value.habitos.map((k, v) => MapEntry(troca[k] ?? k, v)),
      ),
    );
  }
  final sessoes = {for (final s in aqui.sessoes) s.id};
  final comSom = {
    for (final r in aqui.registros)
      if (r.audio != null) r.id,
  };
  for (final s in copia.sessoes.where((s) => !sessoes.contains(s.id))) {
    s.audios.removeWhere((a) => !comSom.contains(a));
    aqui.sessoes.add(s);
  }
  copia.retrospectivas.forEach((k, v) => aqui.retrospectivas.putIfAbsent(k, () => v));
  if (aqui.lembretes.isEmpty) aqui.lembretes.addAll(copia.lembretes);
  if (aqui.contatoNome.isEmpty && aqui.contatoTelefone.isEmpty) {
    aqui.contatoNome = copia.contatoNome;
    aqui.contatoTelefone = copia.contatoTelefone;
  }
  return novos.length;
}

/// O que o app lembra sobre a cópia. Fica no cofre do sistema, porque inclui a chave.
class AjusteCopia {
  AjusteCopia({
    required this.chave,
    required this.sal,
    required this.onde,
    required this.nome,
    this.audios = true,
    this.quando,
    this.feita = '',
    this.falhou = false,
  });
  final List<int> chave, sal;

  /// Android: endereço do documento. Windows: caminho do arquivo.
  final String onde, nome;
  bool audios, falhou;
  DateTime? quando;

  /// Impressão digital do diário na última cópia, para não copiar sem mudança.
  String feita;

  factory AjusteCopia.de(Json j) => AjusteCopia(
    chave: base64Decode(j['chave']),
    sal: base64Decode(j['sal']),
    onde: j['onde'],
    nome: j['nome'],
    audios: j['audios'],
    quando: j['quando'] == null ? null : DateTime.parse(j['quando']),
    feita: j['feita'],
    falhou: j['falhou'],
  );
  Json toJson() => {
    'chave': base64Encode(chave),
    'sal': base64Encode(sal),
    'onde': onde,
    'nome': nome,
    'audios': audios,
    'quando': quando?.toIso8601String(),
    'feita': feita,
    'falhou': falhou,
  };
}
