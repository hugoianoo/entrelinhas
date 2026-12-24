import 'dart:math';

/// Áreas da vida usadas no mapa do mês.
const areasDaVida = [
  'Família', 'Relacionamento', 'Amizades', 'Trabalho', 'Estudos', 'Saúde',
  'Dinheiro', 'Autoestima', 'Lazer', 'Espiritualidade', 'Casa e rotina', //
];

final _sorte = Random.secure();
String novoId() => List.generate(16, (_) => _sorte.nextInt(256).toRadixString(16).padLeft(2, '0')).join();

typedef Json = Map<String, dynamic>;
List<String> _textos(dynamic v) => ((v as List?) ?? const []).cast<String>().toList();

class Analise {
  Analise({
    this.resumo = '',
    this.fortes = const [],
    this.fracos = const [],
    this.emocao = '',
    this.fragilidade = '',
    this.areas = const [],
    this.palavras = const [],
  });
  final String resumo, emocao, fragilidade;
  final List<String> fortes, fracos, areas, palavras;

  factory Analise.de(Json j) => Analise(
    resumo: j['resumo'] ?? '',
    fortes: _textos(j['fortes']),
    fracos: _textos(j['fracos']),
    emocao: j['emocao'] ?? '',
    fragilidade: j['fragilidade'] ?? '',
    areas: _textos(j['areas']),
    palavras: _textos(j['palavras']),
  );
  Json toJson() => {
    'resumo': resumo,
    'fortes': fortes,
    'fracos': fracos,
    'emocao': emocao,
    'fragilidade': fragilidade,
    'areas': areas,
    'palavras': palavras,
  };
}

class Registro {
  Registro({String? id, DateTime? data, this.texto = '', this.pergunta, this.audio, this.duracao = 0, this.transcrito = true, this.analise})
    : id = id ?? novoId(),
      data = data ?? DateTime.now();
  final String id;
  final DateTime data;
  String texto;
  final String? pergunta;
  final String? audio;
  final double duracao;
  bool transcrito;
  Analise? analise;

  String get titulo {
    final r = analise?.resumo ?? '';
    if (r.isNotEmpty) return r;
    final t = texto.trim();
    if (t.isEmpty) return 'Áudio sem texto';
    return t.length > 140 ? '${t.substring(0, 140)}…' : t;
  }

  factory Registro.de(Json j) => Registro(
    id: j['id'],
    data: DateTime.parse(j['data']),
    texto: j['texto'],
    pergunta: j['pergunta'],
    audio: j['audio'],
    duracao: (j['duracao'] as num).toDouble(),
    transcrito: j['transcrito'],
    analise: j['analise'] == null ? null : Analise.de(j['analise']),
  );
  Json toJson() => {
    'id': id,
    'data': data.toIso8601String(),
    'texto': texto,
    'pergunta': pergunta,
    'audio': audio,
    'duracao': duracao,
    'transcrito': transcrito,
    'analise': analise?.toJson(),
  };
}

class Dia {
  Dia({this.humor, this.emocao = '', this.sono, this.agua = 0, Map<String, bool>? habitos}) : habitos = habitos ?? {};
  int? humor;
  String emocao;
  double? sono;
  int agua;

  /// true = fez, false = não deu
  final Map<String, bool> habitos;

  factory Dia.de(Json j) => Dia(
    humor: j['humor'],
    emocao: j['emocao'],
    sono: (j['sono'] as num?)?.toDouble(),
    agua: j['agua'],
    habitos: (j['habitos'] as Map).cast<String, bool>(),
  );
  Json toJson() => {'humor': humor, 'emocao': emocao, 'sono': sono, 'agua': agua, 'habitos': habitos};
}

class Habito {
  Habito({String? id, required this.nome, this.arquivado = false}) : id = id ?? novoId();
  final String id, nome;
  bool arquivado;
  factory Habito.de(Json j) => Habito(id: j['id'], nome: j['nome'], arquivado: j['arquivado']);
  Json toJson() => {'id': id, 'nome': nome, 'arquivado': arquivado};
}

class Lembrete {
  Lembrete({this.texto = 'Como estou me sentindo hoje?', this.hora = 20, this.minuto = 0, Set<int>? dias, this.ativo = true})
    : dias = dias ?? {1, 2, 3, 4, 5, 6, 7};
  String texto;
  int hora, minuto;

  /// 1 = segunda … 7 = domingo (como no DateTime)
  final Set<int> dias;
  bool ativo;
  factory Lembrete.de(Json j) =>
      Lembrete(texto: j['texto'], hora: j['hora'], minuto: j['minuto'], dias: (j['dias'] as List).cast<int>().toSet(), ativo: j['ativo']);
  Json toJson() => {'texto': texto, 'hora': hora, 'minuto': minuto, 'dias': dias.toList(), 'ativo': ativo};
}

class Topico {
  Topico(this.texto, {this.incluir = true});
  String texto;
  bool incluir;
  factory Topico.de(Json j) => Topico(j['texto'], incluir: j['incluir']);
  Json toJson() => {'texto': texto, 'incluir': incluir};
}

class Sessao {
  Sessao({String? id, DateTime? data, List<Topico>? topicos, Set<String>? audios, this.depois = ''})
    : id = id ?? novoId(),
      data = data ?? DateTime.now(),
      topicos = topicos ?? [],
      audios = audios ?? {};
  final String id;
  DateTime data;
  final List<Topico> topicos;
  final Set<String> audios;
  String depois;
  factory Sessao.de(Json j) => Sessao(
    id: j['id'],
    data: DateTime.parse(j['data']),
    topicos: [for (final t in j['topicos']) Topico.de(t)],
    audios: (j['audios'] as List).cast<String>().toSet(),
    depois: j['depois'],
  );
  Json toJson() => {
    'id': id,
    'data': data.toIso8601String(),
    'topicos': [for (final t in topicos) t.toJson()],
    'audios': audios.toList(),
    'depois': depois,
  };
}

class Retrospectiva {
  Retrospectiva(this.partes, this.quantidade);

  /// título → texto
  final Map<String, String> partes;
  final int quantidade;
  factory Retrospectiva.de(Json j) => Retrospectiva((j['partes'] as Map).cast<String, String>(), j['quantidade']);
  Json toJson() => {'partes': partes, 'quantidade': quantidade};
}

class Caderno {
  List<Registro> registros = [];
  Map<String, Dia> dias = {};
  List<Habito> habitos = [];
  List<Lembrete> lembretes = [];
  List<Sessao> sessoes = [];
  Map<String, Retrospectiva> retrospectivas = {};
  bool discreto = false;
  String aparencia = 'auto', contatoNome = '', contatoTelefone = '';

  Caderno();
  factory Caderno.de(Json j) => Caderno()
    ..registros = [for (final r in j['registros']) Registro.de(r)]
    ..dias = (j['dias'] as Map).map((k, v) => MapEntry(k as String, Dia.de(v)))
    ..habitos = [for (final h in j['habitos']) Habito.de(h)]
    ..lembretes = [for (final l in j['lembretes']) Lembrete.de(l)]
    ..sessoes = [for (final s in j['sessoes']) Sessao.de(s)]
    ..retrospectivas = (j['retrospectivas'] as Map).map((k, v) => MapEntry(k as String, Retrospectiva.de(v)))
    ..discreto = j['discreto']
    ..aparencia = j['aparencia']
    ..contatoNome = j['contatoNome']
    ..contatoTelefone = j['contatoTelefone'];
  Json toJson() => {
    'registros': [for (final r in registros) r.toJson()],
    'dias': dias.map((k, v) => MapEntry(k, v.toJson())),
    'habitos': [for (final h in habitos) h.toJson()],
    'lembretes': [for (final l in lembretes) l.toJson()],
    'sessoes': [for (final s in sessoes) s.toJson()],
    'retrospectivas': retrospectivas.map((k, v) => MapEntry(k, v.toJson())),
    'discreto': discreto,
    'aparencia': aparencia,
    'contatoNome': contatoNome,
    'contatoTelefone': contatoTelefone,
  };
}

const humores = [('😣', 'Muito mal'), ('😕', 'Mal'), ('😐', 'Mais ou menos'), ('🙂', 'Bem'), ('😄', 'Muito bem')];

const perguntasGuia = [
  'O que te deixou ansiosa hoje?',
  'Qual foi o momento mais leve do dia?',
  'O que você queria ter dito e não disse?',
  'Que sentimento apareceu mais de uma vez hoje?',
  'Do que você sentiu falta hoje?',
  'O que o seu corpo está tentando te contar?',
  'Que cobrança você fez a si mesma, e ela é justa?',
  'Quem ocupou os seus pensamentos hoje?',
  'O que você evitou hoje?',
  'O que você fez hoje que merece reconhecimento?',
  'Se hoje tivesse um título, qual seria?',
  'O que você gostaria de levar para a próxima sessão?',
];

const _semana = ['Segunda-feira', 'Terça-feira', 'Quarta-feira', 'Quinta-feira', 'Sexta-feira', 'Sábado', 'Domingo'];
const _meses = [
  'janeiro', 'fevereiro', 'março', 'abril', 'maio', 'junho', 'julho', 'agosto', 'setembro', 'outubro', 'novembro', 'dezembro', //
];
String dois(int n) => n.toString().padLeft(2, '0');
String chaveDia(DateTime d) => '${d.year}-${dois(d.month)}-${dois(d.day)}';
String chaveMes(DateTime d) => '${d.year}-${dois(d.month)}';
String dataLonga(DateTime d) => '${_semana[d.weekday - 1]}, ${d.day} de ${_meses[d.month - 1]}';
String dataCurta(DateTime d) => '${dois(d.day)}/${dois(d.month)}/${d.year}';
String horaDe(DateTime d) => '${dois(d.hour)}:${dois(d.minute)}';
String nomeMes(DateTime d) => '${_meses[d.month - 1][0].toUpperCase()}${_meses[d.month - 1].substring(1)} de ${d.year}';
String tempo(num s) => '${s.toInt() ~/ 60}:${dois(s.toInt() % 60)}';

/// Sem acento, sem pontuação e em minúsculas, para comparar textos.
String simples(String s) {
  const de = 'áàâãäéèêëíìîïóòôõöúùûüçñ', para = 'aaaaaeeeeiiiiooooouuuucn';
  final b = StringBuffer();
  for (final c in s.toLowerCase().split('')) {
    final i = de.indexOf(c);
    b.write(i < 0 ? c : para[i]);
  }
  return b.toString().replaceAll(RegExp('[^a-z0-9]+'), ' ').trim();
}

/// Frases de risco: o app mostra o CVV na hora, sem depender da IA.
bool sinalDeRisco(String texto) {
  final t = ' ${simples(texto)} ';
  return const [
    'suicid', ' me matar ', ' tirar minha vida ', ' tirar a minha vida ', ' acabar com a minha vida ', ' acabar com minha vida ',
    ' nao quero mais viver ', ' queria morrer ', ' quero morrer ', ' vontade de morrer ', ' pensei em morrer ', ' me cortar ', ' me machucar ', //
  ].any(t.contains);
}
