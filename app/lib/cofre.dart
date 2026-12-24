import 'dart:convert';
import 'dart:io';
import 'dart:isolate';
import 'dart:typed_data';

import 'package:cryptography/cryptography.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

import 'modelos.dart';

class ErroCofre implements Exception {
  ErroCofre(this.texto);
  final String texto;
  @override
  String toString() => texto;
}

Future<Uint8List> fecharDados(List<int> dados, List<int> chave) async =>
    Uint8List.fromList((await AesGcm.with256bits().encrypt(dados, secretKey: SecretKey(chave))).concatenation());

Future<Uint8List> abrirDados(List<int> dados, List<int> chave) async => Uint8List.fromList(
  await AesGcm.with256bits().decrypt(SecretBox.fromConcatenation(dados, nonceLength: 12, macLength: 16), secretKey: SecretKey(chave)),
);

/// Guarda tudo criptografado (AES-GCM). A chave fica no cofre do próprio sistema
/// (Keystore no Android, credenciais do usuário no Windows) e nunca sai do aparelho.
class Cofre {
  Cofre._(this.pasta, this._chave);
  final Directory pasta;
  final List<int> _chave;

  File get _arquivo => File('${pasta.path}/caderno.enc');
  Directory get audios => Directory('${pasta.path}/audios');

  /// Gravação em andamento. Se o app fechar no meio, é recuperada na próxima abertura.
  Directory get gravando => Directory('${pasta.path}/gravando');

  static Future<Cofre> abrir(Directory pasta, {List<int>? chaveDeTeste}) async {
    final c = Cofre._(pasta, chaveDeTeste ?? await _buscarChave(File('${pasta.path}/caderno.enc').existsSync()));
    for (final d in [pasta, c.audios, c.gravando]) {
      d.createSync(recursive: true);
    }
    return c;
  }

  static Future<List<int>> _buscarChave(bool temDados) async {
    // resetOnError desligado: um erro de leitura nunca pode apagar a chave.
    const guarda = _guarda;
    const nome = 'chave-do-caderno';
    final String? atual;
    try {
      atual = await guarda.read(key: nome);
    } catch (_) {
      throw ErroCofre('Não consegui pegar a chave do diário neste aparelho. Nada foi apagado. Feche o app e abra de novo.');
    }
    if (atual != null) return base64Decode(atual);
    if (temDados) throw ErroCofre('O diário existe, mas a chave dele não está neste aparelho. Nada foi apagado.');
    final nova = await (await AesGcm.with256bits().newSecretKey()).extractBytes();
    await guarda.write(key: nome, value: base64Encode(nova));
    if (await guarda.read(key: nome) != base64Encode(nova)) throw ErroCofre('Não consegui guardar a chave do diário neste aparelho.');
    return nova;
  }

  /// Só para a cópia de segurança, que precisa abrir e fechar os áudios.
  List<int> get chave => _chave;

  // Ajustes da cópia de segurança, junto da chave no cofre do sistema.
  static const _guarda = FlutterSecureStorage(aOptions: AndroidOptions(resetOnError: false));
  static Future<String?> lerAjuste(String nome) => _guarda.read(key: nome);
  static Future<void> gravarAjuste(String nome, String valor) => _guarda.write(key: nome, value: valor);

  Future<Caderno> ler() async {
    if (!_arquivo.existsSync()) return Caderno();
    try {
      return Caderno.de(jsonDecode(utf8.decode(await abrirDados(await _arquivo.readAsBytes(), _chave))));
    } catch (_) {
      throw ErroCofre('O diário existe, mas não consegui abrir. Nada foi apagado.');
    }
  }

  Future<void>? _fila;

  /// Uma gravação por vez, sempre em arquivo novo que só depois troca de nome.
  Future<void> gravar(Caderno c) {
    final texto = jsonEncode(c);
    return _fila = (_fila ?? Future.value()).catchError((_) {}).then((_) async {
      final novo = File('${_arquivo.path}.novo');
      await novo.writeAsBytes(await fecharDados(utf8.encode(texto), _chave), flush: true);
      if (_arquivo.existsSync()) await _arquivo.copy('${pasta.path}/caderno-anterior.enc');
      await novo.rename(_arquivo.path);
    });
  }

  Future<String> guardarAudio(String origem) async {
    final nome = '${novoId()}.enc', destino = '${audios.path}/$nome', chave = _chave;
    await Isolate.run(() async => File(destino).writeAsBytesSync(await fecharDados(File(origem).readAsBytesSync(), chave), flush: true));
    return nome;
  }

  /// Copia o áudio aberto para um arquivo temporário. Quem chama apaga depois.
  Future<void> abrirAudio(String nome, String destino) {
    final origem = '${audios.path}/$nome', chave = _chave;
    return Isolate.run(() async => File(destino).writeAsBytesSync(await abrirDados(File(origem).readAsBytesSync(), chave), flush: true));
  }

  void apagarAudio(String nome) {
    final f = File('${audios.path}/$nome');
    if (f.existsSync()) f.deleteSync();
  }
}
