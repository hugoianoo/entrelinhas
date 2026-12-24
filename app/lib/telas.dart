import 'dart:io';
import 'dart:math';

import 'package:file_selector/file_selector.dart';
import 'package:material_ui/material_ui.dart';
import 'package:share_plus/share_plus.dart';

import 'atualizador.dart';
import 'estado.dart';
import 'modelos.dart';
import 'tema.dart';

final _r = Random();
void _abrir(BuildContext c, Widget t) => Navigator.of(c).push(MaterialPageRoute(builder: (_) => t));

/// Página com botão de voltar que acompanha as mudanças do diário.
class _Interna extends StatelessWidget {
  const _Interna(this.corpo);
  final Widget Function(BuildContext) corpo;
  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(backgroundColor: Cores.of(context).fundo, scrolledUnderElevation: 0),
    body: SafeArea(
      top: false,
      child: ListenableBuilder(listenable: Estado.i, builder: (c, _) => corpo(c)),
    ),
  );
}

// ---------- Hoje ----------

class TelaHoje extends StatefulWidget {
  const TelaHoje({super.key});
  @override
  State<TelaHoje> createState() => _TelaHojeState();
}

class _TelaHojeState extends State<TelaHoje> {
  DateTime _data = DateTime.now();
  String _pergunta = perguntasGuia[_r.nextInt(perguntasGuia.length)];
  final _novo = TextEditingController();

  @override
  void dispose() {
    _novo.dispose();
    super.dispose();
  }

  void _adicionar() {
    final n = _novo.text.trim();
    if (n.isEmpty) return;
    final hs = Estado.i.caderno.habitos, igual = hs.where((h) => simples(h.nome) == simples(n)).firstOrNull;
    Estado.i.mudar(() => igual == null ? hs.add(Habito(nome: n)) : igual.arquivado = false);
    _novo.clear();
  }

  @override
  Widget build(BuildContext context) {
    final e = Estado.i, c = Cores.of(context), d = e.dia(_data), hoje = chaveDia(_data) == chaveDia(DateTime.now());
    void mudar(void Function(Dia) f) => e.mudarDia(_data, f);
    Widget passo(String t, VoidCallback? menos, VoidCallback mais) => Row(
      children: [
        Expanded(child: Text(t, style: const TextStyle(fontSize: 18))),
        IconButton.filledTonal(onPressed: menos, tooltip: 'Menos', icon: const Icon(Icons.remove)),
        const SizedBox(width: 6),
        IconButton.filledTonal(onPressed: mais, tooltip: 'Mais', icon: const Icon(Icons.add)),
      ],
    );
    final habitos = e.caderno.habitos.where((h) => !h.arquivado);
    return Pagina(
      titulo: 'Como foi o seu dia?',
      sub: dataLonga(DateTime.now()),
      filhos: [
        if (e.caderno.registros.isNotEmpty && (e.copia == null || e.copia!.falhou)) const _AvisoCopia(),
        if (e.caderno.registros.isEmpty)
          Cartao(
            titulo: 'Já tem um diário no Entrelinhas?',
            filhos: [
              const Fraco('Traga ele para cá com a cópia de segurança.'),
              Align(alignment: Alignment.centerLeft, child: Suave('Recuperar o meu diário', () => _abrir(context, const _PaginaCopia()))),
            ],
          ),
        Cartao(
          filhos: [
            Wrap(
              spacing: 10,
              runSpacing: 10,
              children: [
                Cheio('Escrever', () => _abrir(context, const TelaEscrever()), icone: Icons.edit_outlined),
                Cheio('Gravar áudio', e.gravando ? null : e.comecarGravacao, icone: Icons.mic_none, verde: true),
              ],
            ),
            const Divider(),
            const Fraco('Não sabe por onde começar?'),
            Text(_pergunta, style: serifa.copyWith(fontSize: 18)),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                Suave('Responder escrevendo', () => _abrir(context, TelaEscrever(pergunta: _pergunta))),
                Suave('Responder em áudio', e.gravando ? null : () => e.comecarGravacao(pergunta: _pergunta)),
                Suave('Outra pergunta', () {
                  final o = perguntasGuia.where((p) => p != _pergunta).toList();
                  setState(() => _pergunta = o[_r.nextInt(o.length)]);
                }, cor: c.salviaClara),
              ],
            ),
          ],
        ),
        Row(
          children: [
            const Expanded(
              child: Text('Registros rápidos', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w600)),
            ),
            Suave(hoje ? 'Hoje' : dataCurta(_data), () async {
              final n = await showDatePicker(context: context, initialDate: _data, firstDate: DateTime(2020), lastDate: DateTime.now());
              if (n != null) setState(() => _data = n);
            }, icone: Icons.calendar_today_outlined),
          ],
        ),
        Cartao(
          titulo: hoje ? 'Como estou me sentindo hoje?' : 'Como eu estava me sentindo?',
          filhos: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              spacing: 6,
              children: [
                for (final (i, (rosto, nome)) in humores.indexed)
                  Expanded(
                    child: Semantics(
                      selected: d.humor == i + 1,
                      button: true,
                      child: InkWell(
                        borderRadius: BorderRadius.circular(10),
                        onTap: () => mudar((x) => x.humor = x.humor == i + 1 ? null : i + 1),
                        child: Container(
                          height: 82,
                          padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 2),
                          decoration: BoxDecoration(
                            color: d.humor == i + 1 ? c.lilasClaro : c.fundo,
                            borderRadius: BorderRadius.circular(10),
                            border: Border.all(color: d.humor == i + 1 ? c.lilas : c.borda),
                          ),
                          child: Column(
                            children: [
                              Text(rosto, style: const TextStyle(fontSize: 26)),
                              Expanded(
                                child: Center(
                                  child: Text(nome, textAlign: TextAlign.center, maxLines: 2, style: const TextStyle(fontSize: 11, height: 1.1)),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),
              ],
            ),
            Campo(
              key: ValueKey('emocao${chaveDia(_data)}'),
              valor: d.emocao,
              dica: 'Se quiser, dê um nome ao que sente',
              aoMudar: (v) => mudar((x) => x.emocao = v),
            ),
          ],
        ),
        Dupla(
          Cartao(
            titulo: 'Sono',
            filhos: [
              passo(
                d.sono == null ? 'Quantas horas?' : '${d.sono!.toStringAsFixed(d.sono! % 1 == 0 ? 0 : 1).replaceAll('.', ',')} h',
                d.sono == null ? null : () => mudar((x) => x.sono = x.sono! <= 0 ? null : x.sono! - 0.5),
                () => mudar((x) => x.sono = x.sono == null ? 7 : min(16, x.sono! + 0.5)),
              ),
            ],
          ),
          Cartao(
            titulo: 'Água',
            filhos: [
              passo(
                d.agua == 1 ? '1 copo' : '${d.agua} copos',
                d.agua == 0 ? null : () => mudar((x) => x.agua--),
                () => mudar((x) => x.agua = min(30, x.agua + 1)),
              ),
            ],
          ),
        ),
        Cartao(
          titulo: 'Rotina e hábitos',
          filhos: [
            if (habitos.isEmpty) const Fraco('Adicione os hábitos que você quer acompanhar, como caminhar ou ler.'),
            for (final h in habitos)
              Row(
                spacing: 6,
                children: [
                  Expanded(child: Text(h.nome)),
                  for (final (nome, v) in [('Fiz', true), ('Não deu', false)])
                    ChoiceChip(
                      label: Text(nome),
                      selected: d.habitos[h.id] == v,
                      selectedColor: v ? c.salviaClara : c.lilasClaro,
                      onSelected: (s) => mudar((x) => s ? x.habitos[h.id] = v : x.habitos.remove(h.id)),
                    ),
                  IconButton(
                    tooltip: 'Tirar ${h.nome} da lista',
                    icon: const Icon(Icons.close, size: 18),
                    onPressed: () => e.mudar(() => h.arquivado = true),
                  ),
                ],
              ),
            Row(
              spacing: 8,
              children: [
                Expanded(
                  child: TextField(
                    controller: _novo,
                    onSubmitted: (_) => _adicionar(),
                    textCapitalization: TextCapitalization.sentences,
                    decoration: const InputDecoration(hintText: 'Novo hábito'),
                  ),
                ),
                Suave('Adicionar', _adicionar),
              ],
            ),
          ],
        ),
      ],
    );
  }
}

class TelaEscrever extends StatefulWidget {
  const TelaEscrever({super.key, this.pergunta, this.registro});
  final String? pergunta;

  /// Quando vem um registro, a tela corrige o texto dele.
  final Registro? registro;
  @override
  State<TelaEscrever> createState() => _TelaEscreverState();
}

class _TelaEscreverState extends State<TelaEscrever> {
  late final _t = TextEditingController(text: widget.registro?.texto)..addListener(() => setState(() {}));
  bool get _mudou => _t.text.trim() != (widget.registro?.texto ?? '').trim();
  @override
  void dispose() {
    _t.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => PopScope(
    canPop: !_mudou,
    onPopInvokedWithResult: (saiu, _) async {
      if (saiu) return;
      final nav = Navigator.of(context);
      if (await confirmar(context, 'Sair sem guardar?', 'O que você escreveu agora será perdido.', 'Sair sem guardar')) nav.pop();
    },
    child: Scaffold(
      appBar: AppBar(
        backgroundColor: Cores.of(context).fundo,
        scrolledUnderElevation: 0,
        actions: [
          Padding(
            padding: const EdgeInsets.only(right: 12),
            child: Cheio(
              'Guardar',
              _t.text.trim().isEmpty || !_mudou
                  ? null
                  : () {
                      final r = widget.registro, texto = _t.text;
                      Navigator.of(context).popUntil((x) => r != null ? x != ModalRoute.of(context) : x.isFirst);
                      r == null ? Estado.i.salvarTexto(texto, pergunta: widget.pergunta) : Estado.i.corrigir(r, texto);
                    },
            ),
          ),
        ],
      ),
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 760),
            child: Padding(
              padding: const EdgeInsets.fromLTRB(20, 4, 20, 16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                spacing: 12,
                children: [
                  Text(
                    widget.pergunta ?? dataLonga(widget.registro?.data ?? DateTime.now()),
                    style: serifa.copyWith(fontSize: 20, fontWeight: FontWeight.w600),
                  ),
                  Expanded(
                    child: TextField(
                      controller: _t,
                      autofocus: true,
                      expands: true,
                      maxLines: null,
                      textAlignVertical: TextAlignVertical.top,
                      textCapitalization: TextCapitalization.sentences,
                      style: serifa.copyWith(fontSize: 17),
                      decoration: const InputDecoration(hintText: 'Escreva como vier…'),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    ),
  );
}

// ---------- Diário ----------

class TelaDiario extends StatefulWidget {
  const TelaDiario({super.key});
  @override
  State<TelaDiario> createState() => _TelaDiarioState();
}

class _TelaDiarioState extends State<TelaDiario> {
  String _busca = '', _area = '';
  @override
  Widget build(BuildContext context) {
    final todos = Estado.i.caderno.registros, b = simples(_busca);
    final lista = todos.where((r) {
      final a = r.analise;
      return (_area.isEmpty || (a?.areas.contains(_area) ?? false)) &&
          (b.isEmpty || simples('${r.texto} ${a?.palavras.join(' ')} ${a?.areas.join(' ')}').contains(b));
    }).toList()..sort((a, b) => b.data.compareTo(a.data));
    return Pagina(
      titulo: 'Diário',
      sub: 'Tudo o que você escreveu e gravou, por data e por tema.',
      filhos: [
        Row(
          spacing: 8,
          children: [
            Expanded(
              child: Campo(valor: _busca, dica: 'Buscar por palavra', aoMudar: (v) => setState(() => _busca = v)),
            ),
            PopupMenuButton<String>(
              tooltip: 'Filtrar por tema',
              onSelected: (v) => setState(() => _area = v),
              itemBuilder: (_) => [
                const PopupMenuItem(value: '', child: Text('Todos os temas')),
                for (final a in areasDaVida) PopupMenuItem(value: a, child: Text(a)),
              ],
              child: Chip(label: Text(_area.isEmpty ? 'Tema' : _area), avatar: const Icon(Icons.filter_list, size: 18)),
            ),
          ],
        ),
        if (lista.isEmpty)
          Fraco(todos.isEmpty ? 'Seu diário começa aqui. Escreva ou grave o primeiro registro na aba Hoje.' : 'Nenhum registro com essa busca.'),
        for (final (i, r) in lista.indexed) ...[
          if (i == 0 || chaveDia(lista[i - 1].data) != chaveDia(r.data)) Fraco('${dataLonga(r.data)} de ${r.data.year}'),
          _Linha(r),
        ],
      ],
    );
  }
}

class _Linha extends StatelessWidget {
  const _Linha(this.r);
  final Registro r;
  @override
  Widget build(BuildContext context) {
    final a = r.analise;
    return Cartao(
      aoTocar: () => _abrir(context, TelaRegistro(r.id)),
      filhos: [
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          spacing: 12,
          children: [
            Icon(r.audio == null ? Icons.notes : Icons.graphic_eq, color: Cores.of(context).lilas, size: 20),
            Expanded(
              child: Estado.i.transcrevendo.contains(r.id)
                  ? const Fraco('Transcrevendo o áudio…')
                  : Pessoal(Text(r.titulo, maxLines: 3, overflow: TextOverflow.ellipsis)),
            ),
            Fraco(horaDe(r.data), pequeno: true),
          ],
        ),
        if (a != null && (a.areas.isNotEmpty || a.palavras.isNotEmpty)) Pessoal(Etiquetas(areas: a.areas, palavras: a.palavras.take(4).toList())),
      ],
    );
  }
}

class BotaoOuvir extends StatelessWidget {
  const BotaoOuvir(this.r, {super.key});
  final Registro r;
  @override
  Widget build(BuildContext context) {
    final e = Estado.i, toca = e.tocando == r.id;
    return ValueListenableBuilder(
      valueListenable: e.posicao,
      builder: (_, p, _) =>
          Suave(toca ? 'Parar ${tempo(p)}' : 'Ouvir ${tempo(r.duracao)}', () => e.alternarSom(r), icone: toca ? Icons.stop : Icons.play_arrow),
    );
  }
}

class TelaRegistro extends StatelessWidget {
  const TelaRegistro(this.id, {super.key});
  final String id;
  @override
  Widget build(BuildContext context) => _Interna((context) {
    final e = Estado.i, r = e.registro(id), c = Cores.of(context);
    if (r == null) return const SizedBox.shrink();
    final a = r.analise, transcrevendo = e.transcrevendo.contains(id), analisando = e.analisando.contains(id);
    Widget espera(String t) => Row(
      spacing: 10,
      children: [
        const SizedBox.square(dimension: 18, child: CircularProgressIndicator(strokeWidth: 2)),
        Flexible(child: Fraco(t)),
      ],
    );
    Widget lista(String t, List<String> l, IconData i, Color cor) => Cartao(
      titulo: t,
      filhos: [
        if (l.isEmpty) const Fraco('Nada apareceu neste registro.'),
        for (final x in l)
          Row(
            spacing: 8,
            children: [
              Icon(i, size: 18, color: cor),
              Expanded(child: Pessoal(Text(x))),
            ],
          ),
      ],
    );
    Widget trecho(String t, String s) => Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: 4,
      children: [
        Text(t, style: const TextStyle(fontWeight: FontWeight.w600)),
        Pessoal(Text('“$s”', style: serifa.copyWith(fontStyle: FontStyle.italic, fontSize: 16))),
      ],
    );
    return Pagina(
      titulo: dataLonga(r.data),
      sub: 'Às ${horaDe(r.data)}',
      filhos: [
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            if (r.audio != null) BotaoOuvir(r),
            Suave(
              'Corrigir texto',
              transcrevendo || analisando ? null : () => _abrir(context, TelaEscrever(registro: r)),
              icone: Icons.edit_outlined,
            ),
            Suave(
              'Apagar',
              transcrevendo || analisando
                  ? null
                  : () async {
                      final nav = Navigator.of(context);
                      if (await confirmar(context, 'Apagar para sempre?', 'O texto e o áudio não poderão ser recuperados.', 'Apagar')) {
                        nav.pop();
                        e.apagar(r);
                      }
                    },
              icone: Icons.delete_outline,
            ),
          ],
        ),
        Cartao(
          filhos: [
            if (r.pergunta != null) Text(r.pergunta!, style: serifa.copyWith(fontSize: 17, fontWeight: FontWeight.w600)),
            if (transcrevendo)
              espera('Transcrevendo o áudio…')
            else if (r.texto.isEmpty) ...[
              Fraco(r.transcrito ? 'Não encontrei fala neste áudio.' : 'Este áudio ainda não foi transcrito.'),
              if (e.baixador.pronto) Align(alignment: Alignment.centerLeft, child: Suave('Transcrever', () => e.tentarDeNovo(r))),
            ] else
              Pessoal(SelectableText(r.texto, style: serifa.copyWith(fontSize: 16))),
          ],
        ),
        if (analisando)
          espera('Lendo nas entrelinhas… pode levar um minuto ou mais.')
        else if (a != null) ...[
          Cartao(titulo: 'Resumo', filhos: [Pessoal(Text(a.resumo))]),
          Dupla(lista('Pontos fortes', a.fortes, Icons.spa_outlined, c.salvia), lista('Pontos fracos', a.fracos, Icons.cloud_outlined, c.lilas)),
          if (a.emocao.isNotEmpty || a.fragilidade.isNotEmpty)
            Cartao(
              filhos: a.emocao == a.fragilidade
                  ? [trecho('Onde apareceu mais emoção e fragilidade', a.emocao)]
                  : [
                      if (a.emocao.isNotEmpty) trecho('Onde apareceu mais emoção', a.emocao),
                      if (a.fragilidade.isNotEmpty) trecho('Onde apareceu mais fragilidade', a.fragilidade),
                    ],
            ),
          if (a.areas.isNotEmpty || a.palavras.isNotEmpty)
            Cartao(
              titulo: 'Temas e palavras-chave',
              filhos: [Pessoal(Etiquetas(areas: a.areas, palavras: a.palavras))],
            ),
          const Fraco('Análise feita pela IA dentro deste aparelho. Ela pode errar e não substitui um profissional.', pequeno: true),
        ] else if (r.texto.isNotEmpty && e.baixador.pronto)
          Align(alignment: Alignment.centerLeft, child: Cheio('Analisar', () => e.tentarDeNovo(r))),
      ],
    );
  });
}

// ---------- Meu mês ----------

class TelaMes extends StatefulWidget {
  const TelaMes({super.key});
  @override
  State<TelaMes> createState() => _TelaMesState();
}

class _TelaMesState extends State<TelaMes> {
  DateTime _mes = DateTime(DateTime.now().year, DateTime.now().month);
  bool _gerando = false;

  Map<String, (String, int)> _contar(Iterable<String> xs) {
    final m = <String, (String, int)>{};
    for (final x in xs) {
      m.update(simples(x), (v) => (v.$1, v.$2 + 1), ifAbsent: () => (x, 1));
    }
    return Map.fromEntries(m.entries.toList()..sort((a, b) => b.value.$2.compareTo(a.value.$2)));
  }

  @override
  Widget build(BuildContext context) {
    final e = Estado.i, c = Cores.of(context), rs = e.doMes(_mes), ds = e.diasDoMes(_mes), agora = DateTime.now();
    final com = rs.where((r) => r.texto.isNotEmpty).length, retro = e.caderno.retrospectivas[chaveMes(_mes)];
    final areas = _contar(rs.expand((r) => r.analise?.areas ?? const [])).values.toList();
    final dif = _contar(rs.expand((r) => r.analise?.fracos ?? const [])).values.take(5);
    final pal = _contar(rs.expand((r) => r.analise?.palavras ?? const [])).values.take(10);
    final humor = [
      for (final (n, d) in ds)
        if (d.humor != null) (n, d.humor!),
    ];
    final sono = [
          for (final (_, d) in ds)
            if (d.sono != null) d.sono!,
        ],
        agua = [
          for (final (_, d) in ds)
            if (d.agua > 0) d.agua,
        ];
    String n(num v) => v.toStringAsFixed(1).replaceAll('.', ',');
    Widget linha(String a, String b) => Row(
      children: [
        Expanded(child: Text(a)),
        Fraco(b),
      ],
    );
    final lig = e.ligacoes(_mes);
    return Pagina(
      titulo: 'Meu mês',
      sub: 'Pare um momento e veja o que ocupou você.',
      filhos: [
        Row(
          children: [
            IconButton(
              tooltip: 'Mês anterior',
              icon: const Icon(Icons.chevron_left),
              onPressed: () => setState(() => _mes = DateTime(_mes.year, _mes.month - 1)),
            ),
            Expanded(
              child: Text(
                nomeMes(_mes),
                textAlign: TextAlign.center,
                style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w600),
              ),
            ),
            IconButton(
              tooltip: 'Próximo mês',
              icon: const Icon(Icons.chevron_right),
              onPressed: chaveMes(_mes) == chaveMes(agora) ? null : () => setState(() => _mes = DateTime(_mes.year, _mes.month + 1)),
            ),
          ],
        ),
        Cartao(
          titulo: 'Retrospectiva',
          filhos: [
            if (retro != null)
              for (final p in retro.partes.entries)
                Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  spacing: 2,
                  children: [
                    Text(
                      p.key,
                      style: TextStyle(color: c.lilas, fontWeight: FontWeight.w600),
                    ),
                    Pessoal(Text(p.value, style: serifa.copyWith(fontSize: 16))),
                  ],
                ),
            if (com == 0)
              const Fraco('Escreva ou grave neste mês para ter uma retrospectiva.')
            else if (!e.baixador.pronto)
              const Fraco('Baixe a IA para fazer a retrospectiva.')
            else if (_gerando)
              const Fraco('Relendo o seu mês… pode levar um minuto ou mais.')
            else if (retro?.quantidade != com)
              Align(
                alignment: Alignment.centerLeft,
                child: Cheio(retro == null ? 'Fazer a retrospectiva' : 'Atualizar com os novos registros', () async {
                  setState(() => _gerando = true);
                  try {
                    await e.fazerRetrospectiva(_mes);
                  } catch (_) {
                    e.aviso.value = 'Não consegui fazer a retrospectiva agora. Tente de novo.';
                  }
                  if (mounted) setState(() => _gerando = false);
                }),
              ),
          ],
        ),
        Dupla(
          Cartao(
            titulo: 'Mapa das áreas da vida',
            filhos: [
              if (areas.isEmpty) const Fraco('As áreas aparecem aqui depois dos primeiros registros.'),
              for (final (nome, q) in areas)
                Row(
                  spacing: 8,
                  children: [
                    SizedBox(width: 108, child: Text(nome, style: const TextStyle(fontSize: 13))),
                    Expanded(
                      child: Align(
                        alignment: Alignment.centerLeft,
                        child: FractionallySizedBox(
                          widthFactor: q / areas.first.$2,
                          child: Container(
                            height: 14,
                            decoration: BoxDecoration(
                              color: c.lilas,
                              borderRadius: const BorderRadius.horizontal(right: Radius.circular(4)),
                            ),
                          ),
                        ),
                      ),
                    ),
                    Fraco('$q', pequeno: true),
                  ],
                ),
            ],
          ),
          Cartao(
            titulo: 'Dificuldades e assuntos',
            filhos: [
              if (dif.isEmpty && pal.isEmpty) const Fraco('Nada por aqui ainda.'),
              for (final (t, q) in dif)
                Row(
                  spacing: 8,
                  children: [
                    Icon(Icons.cloud_outlined, size: 18, color: c.lilas),
                    Expanded(child: Pessoal(Text(q > 1 ? '$t ($q×)' : t))),
                  ],
                ),
              if (pal.isNotEmpty) Pessoal(Etiquetas(palavras: [for (final (t, q) in pal) q > 1 ? '$t $q×' : t])),
            ],
          ),
        ),
        Cartao(
          titulo: 'Humor',
          filhos: [
            if (humor.isEmpty)
              const Fraco('Registre o humor na aba Hoje para ver o gráfico.')
            else
              Semantics(
                label: 'Gráfico de humor: ${[for (final (d, h) in humor) 'dia $d, ${humores[h - 1].$2}'].join('; ')}',
                child: SizedBox(height: 190, child: CustomPaint(painter: _GraficoHumor(humor, DateTime(_mes.year, _mes.month + 1, 0).day, c))),
              ),
          ],
        ),
        Dupla(
          Cartao(
            titulo: 'Médias',
            filhos: [
              linha('Sono', sono.isEmpty ? 'sem registro' : '${n(sono.reduce((a, b) => a + b) / sono.length)} h por noite'),
              linha('Água', agua.isEmpty ? 'sem registro' : '${n(agua.reduce((a, b) => a + b) / agua.length)} copos por dia'),
              for (final h in e.caderno.habitos)
                if (ds.any((x) => x.$2.habitos.containsKey(h.id)))
                  linha(
                    h.nome,
                    'fez ${ds.where((x) => x.$2.habitos[h.id] == true).length} de ${ds.where((x) => x.$2.habitos.containsKey(h.id)).length} dias',
                  ),
            ],
          ),
          Cartao(
            titulo: 'Humor, sono e hábitos',
            filhos: [
              if (lig.isEmpty) const Fraco('Ainda não há diferença clara. São precisos pelo menos 3 dias de cada lado para comparar.'),
              for (final l in lig) Text(l),
              if (lig.isNotEmpty) const Fraco('Isso mostra que andaram juntos, não que um causou o outro.', pequeno: true),
            ],
          ),
        ),
      ],
    );
  }
}

class _GraficoHumor extends CustomPainter {
  _GraficoHumor(this.pontos, this.dias, this.c);
  final List<(int, int)> pontos;
  final int dias;
  final Cores c;
  @override
  void paint(Canvas canvas, Size s) {
    const esq = 34.0, baixo = 20.0;
    double x(int d) => esq + 8 + (d - 1) / (dias - 1) * (s.width - esq - 16);
    double y(int h) => 12 + (5 - h) / 4 * (s.height - baixo - 24);
    void texto(String t, Offset o, double tam) {
      final p = TextPainter(
        text: TextSpan(
          text: t,
          style: TextStyle(color: c.fraca, fontSize: tam),
        ),
        textDirection: TextDirection.ltr,
      )..layout();
      p.paint(canvas, o - Offset(p.width / 2, p.height / 2));
    }

    for (var h = 1; h <= 5; h++) {
      canvas.drawLine(Offset(esq, y(h)), Offset(s.width, y(h)), Paint()..color = c.borda);
      texto(humores[h - 1].$1, Offset(14, y(h)), 16);
    }
    for (var d = 1; d <= dias; d += 5) {
      texto('$d', Offset(x(d), s.height - 8), 11);
    }
    final linha = Path()..moveTo(x(pontos.first.$1), y(pontos.first.$2));
    for (final (d, h) in pontos.skip(1)) {
      linha.lineTo(x(d), y(h));
    }
    canvas.drawPath(
      linha,
      Paint()
        ..color = c.lilas
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2,
    );
    for (final (d, h) in pontos) {
      canvas.drawCircle(Offset(x(d), y(h)), 4, Paint()..color = c.lilas);
    }
  }

  @override
  bool shouldRepaint(_GraficoHumor o) => true;
}

// ---------- Terapia ----------

class TelaTerapia extends StatelessWidget {
  const TelaTerapia({super.key});
  @override
  Widget build(BuildContext context) {
    final e = Estado.i, ss = [...e.caderno.sessoes]..sort((a, b) => b.data.compareTo(a.data));
    String q(int n, String um) => '$n ${n == 1 ? um : '${um}s'}';
    return Pagina(
      titulo: 'Terapia',
      sub: 'Escolha o que levar para a sessão. Só sai daqui o que você marcar.',
      filhos: [
        Align(
          alignment: Alignment.centerLeft,
          child: Cheio('Preparar uma sessão', () {
            final s = Sessao();
            e.mudar(() => e.caderno.sessoes.add(s));
            _abrir(context, TelaSessao(s));
          }, icone: Icons.add),
        ),
        if (ss.isEmpty) const Fraco('Nenhuma sessão ainda.'),
        for (final s in ss)
          Cartao(
            titulo: dataLonga(s.data),
            aoTocar: () => _abrir(context, TelaSessao(s)),
            filhos: [Fraco('${q(s.topicos.length, 'tópico')}, ${q(s.audios.length, 'áudio')}${s.depois.isEmpty ? '' : ', com anotações de depois'}')],
          ),
      ],
    );
  }
}

class TelaSessao extends StatefulWidget {
  const TelaSessao(this.s, {super.key});
  final Sessao s;
  @override
  State<TelaSessao> createState() => _TelaSessaoState();
}

class _TelaSessaoState extends State<TelaSessao> {
  final _novo = TextEditingController();
  bool _sugerindo = false;
  @override
  void dispose() {
    _novo.dispose();
    super.dispose();
  }

  void _adicionar() {
    final t = _novo.text.trim();
    if (t.isEmpty) return;
    Estado.i.mudar(() => widget.s.topicos.add(Topico(t)));
    _novo.clear();
  }

  @override
  Widget build(BuildContext context) => _Interna((context) {
    final e = Estado.i, s = widget.s, c = Cores.of(context), rec = e.recentes(s);
    final audios = e.caderno.registros.where((r) => r.audio != null && (s.audios.contains(r.id) || rec.contains(r))).toList()
      ..sort((a, b) => b.data.compareTo(a.data));
    return Pagina(
      titulo: 'Sessão',
      sub: dataLonga(s.data),
      filhos: [
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            Suave('Mudar o dia', () async {
              final n = await showDatePicker(context: context, initialDate: s.data, firstDate: DateTime(2020), lastDate: DateTime(2100));
              if (n != null) e.mudar(() => s.data = DateTime(n.year, n.month, n.day, 12));
            }, icone: Icons.calendar_today_outlined),
            Suave('Apagar', () async {
              final nav = Navigator.of(context);
              if (await confirmar(
                context,
                'Apagar esta sessão?',
                'Os tópicos e as anotações dela serão apagados. Os registros do diário continuam.',
                'Apagar',
              )) {
                nav.pop();
                e.mudar(() => e.caderno.sessoes.remove(s));
              }
            }, icone: Icons.delete_outline),
            Cheio(
              'Conferir e gerar arquivo',
              s.audios.isEmpty && !s.topicos.any((t) => t.incluir && t.texto.trim().isNotEmpty) ? null : () => _abrir(context, TelaConferir(s)),
            ),
          ],
        ),
        Cartao(
          titulo: 'Tópicos para conversar',
          filhos: [
            for (final t in s.topicos)
              Row(
                key: ObjectKey(t),
                children: [
                  Checkbox(value: t.incluir, onChanged: (v) => e.mudar(() => t.incluir = v!)),
                  Expanded(
                    child: Pessoal(Campo(valor: t.texto, aoMudar: (v) => e.mudar(() => t.texto = v))),
                  ),
                  IconButton(tooltip: 'Tirar tópico', icon: const Icon(Icons.close, size: 18), onPressed: () => e.mudar(() => s.topicos.remove(t))),
                ],
              ),
            Row(
              spacing: 8,
              children: [
                Expanded(
                  child: TextField(
                    controller: _novo,
                    onSubmitted: (_) => _adicionar(),
                    textCapitalization: TextCapitalization.sentences,
                    decoration: const InputDecoration(hintText: 'Quero falar sobre…'),
                  ),
                ),
                Suave('Adicionar', _adicionar),
              ],
            ),
            if (_sugerindo)
              const Fraco('Procurando os tópicos… pode levar um minuto ou mais.')
            else if (e.baixador.pronto && rec.any((r) => r.texto.isNotEmpty))
              Align(
                alignment: Alignment.centerLeft,
                child: Suave('Sugerir pelos registros recentes', () async {
                  setState(() => _sugerindo = true);
                  try {
                    if (await e.sugerirTopicos(s) == 0) e.aviso.value = 'A IA não achou tópicos novos desta vez.';
                  } catch (_) {
                    e.aviso.value = 'Não consegui sugerir tópicos agora. Tente de novo.';
                  }
                  if (mounted) setState(() => _sugerindo = false);
                }, cor: c.salviaClara),
              ),
          ],
        ),
        Cartao(
          titulo: 'Áudios para levar',
          filhos: [
            if (audios.isEmpty) const Fraco('Nenhum áudio neste período.'),
            for (final r in audios)
              Row(
                spacing: 6,
                children: [
                  Checkbox(value: s.audios.contains(r.id), onChanged: (v) => e.mudar(() => v! ? s.audios.add(r.id) : s.audios.remove(r.id))),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Pessoal(Text(r.titulo, maxLines: 2, overflow: TextOverflow.ellipsis)),
                        Fraco(dataCurta(r.data), pequeno: true),
                      ],
                    ),
                  ),
                  BotaoOuvir(r),
                ],
              ),
          ],
        ),
        Cartao(
          titulo: 'Depois da sessão',
          filhos: [
            const Fraco('O que você levou da terapia? Esta parte nunca entra no arquivo.'),
            Pessoal(Campo(valor: s.depois, linhas: 5, aoMudar: (v) => e.mudar(() => s.depois = v))),
          ],
        ),
      ],
    );
  });
}

class TelaConferir extends StatelessWidget {
  const TelaConferir(this.s, {super.key});
  final Sessao s;
  @override
  Widget build(BuildContext context) => _Interna(
    (context) => Pagina(
      titulo: 'É isto que vai',
      filhos: [
        Cartao(filhos: [SelectableText(Estado.i.textoDaSessao(s))]),
        const Fraco('Fora do app, esses arquivos não têm senha. Confira para quem você está mandando.'),
        Align(
          alignment: Alignment.centerLeft,
          child: Cheio(Platform.isAndroid ? 'Escolher para quem mandar' : 'Escolher onde salvar', () => _mandar(context)),
        ),
      ],
    ),
  );

  Future<void> _mandar(BuildContext context) async {
    final e = Estado.i;
    try {
      if (Platform.isAndroid) {
        final fs = await e.exportar(s, e.temporaria.path);
        await SharePlus.instance.share(ShareParams(files: [for (final f in fs) XFile(f)]));
      } else {
        final p = await getDirectoryPath(confirmButtonText: 'Salvar aqui');
        if (p == null) return;
        await e.exportar(s, p);
        e.aviso.value = 'Pasta da sessão salva.';
      }
    } catch (_) {
      e.aviso.value = 'Não consegui gerar os arquivos. Confira o espaço livre.';
    }
  }
}

// ---------- Cápsula do tempo ----------

class TelaCapsula extends StatefulWidget {
  const TelaCapsula({super.key});
  @override
  State<TelaCapsula> createState() => _TelaCapsulaState();
}

class _TelaCapsulaState extends State<TelaCapsula> {
  String? _id;
  @override
  Widget build(BuildContext context) {
    final e = Estado.i, limite = DateTime.now().subtract(const Duration(days: 30));
    final antigos = e.caderno.registros.where((r) => r.texto.isNotEmpty && r.data.isBefore(limite)).toList();
    final r = antigos.where((r) => r.id == _id).firstOrNull;
    void sortear() {
      final o = antigos.where((x) => x.id != _id).toList();
      if (o.isNotEmpty) setState(() => _id = o[_r.nextInt(o.length)].id);
    }

    final antes = r == null ? null : e.dia(r.data).humor, agora = e.dia(DateTime.now()).humor;
    return Pagina(
      titulo: 'Cápsula do tempo',
      sub: 'Um registro antigo volta para você ver o caminho que já fez.',
      filhos: [
        if (antigos.isEmpty)
          const Fraco('A cápsula abre quando você tiver um registro com mais de 30 dias.')
        else if (r == null)
          Align(alignment: Alignment.centerLeft, child: Cheio('Abrir a cápsula', sortear))
        else ...[
          Cartao(
            titulo: 'Há ${DateTime.now().difference(r.data).inDays} dias, em ${dataCurta(r.data)}',
            filhos: [
              Pessoal(Text(r.texto, style: serifa.copyWith(fontSize: 16))),
              if (r.audio != null) Align(alignment: Alignment.centerLeft, child: BotaoOuvir(r)),
            ],
          ),
          if (antes != null && agora != null)
            Cartao(
              titulo: 'Humor naquele dia e hoje',
              filhos: [
                Text(
                  '${humores[antes - 1].$1} ${humores[antes - 1].$2}   →   ${humores[agora - 1].$1} ${humores[agora - 1].$2}',
                  style: const TextStyle(fontSize: 17),
                ),
              ],
            ),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              Cheio('Escrever sobre o que mudou', () => _abrir(context, TelaEscrever(pergunta: 'O que mudou em mim desde ${dataCurta(r.data)}?'))),
              if (antigos.length > 1) Suave('Abrir outra', sortear),
            ],
          ),
        ],
      ],
    );
  }
}

// ---------- Ajustes ----------

class TelaAjustes extends StatelessWidget {
  const TelaAjustes({super.key});
  @override
  Widget build(BuildContext context) {
    final e = Estado.i, cad = e.caderno, c = Cores.of(context);
    return Pagina(
      titulo: 'Ajustes',
      filhos: [
        Cartao(
          titulo: 'Privacidade',
          filhos: [
            const Text('O app só abre com a digital ou a senha deste aparelho.'),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text('Modo discreto'),
              subtitle: const Text('Cobre os textos até você tocar neles'),
              value: cad.discreto,
              onChanged: (v) => e.mudarLembretes(() => cad.discreto = v),
            ),
            const Fraco(
              'Tudo fica criptografado aqui. Não existe conta nem servidor, e quem atualiza o app não vê os seus registros. Se o aparelho se perder ou o app for apagado, o diário só volta com a cópia de segurança.',
            ),
          ],
        ),
        const CartaoCopia(),
        Cartao(
          titulo: 'Lembretes',
          filhos: [
            for (final l in cad.lembretes)
              Column(
                key: ObjectKey(l),
                crossAxisAlignment: CrossAxisAlignment.stretch,
                spacing: 8,
                children: [
                  Campo(valor: l.texto, aoMudar: (v) => e.mudarLembretes(() => l.texto = v)),
                  Row(
                    children: [
                      Suave('${l.hora.toString().padLeft(2, '0')}:${l.minuto.toString().padLeft(2, '0')}', () async {
                        final t = await showTimePicker(
                          context: context,
                          initialTime: TimeOfDay(hour: l.hora, minute: l.minuto),
                        );
                        if (t != null) {
                          e.mudarLembretes(() {
                            l.hora = t.hour;
                            l.minuto = t.minute;
                          });
                        }
                      }, icone: Icons.schedule),
                      const Spacer(),
                      Switch(value: l.ativo, onChanged: (v) => e.mudarLembretes(() => l.ativo = v)),
                      IconButton(
                        tooltip: 'Apagar lembrete',
                        icon: const Icon(Icons.delete_outline),
                        onPressed: () => e.mudarLembretes(() => cad.lembretes.remove(l)),
                      ),
                    ],
                  ),
                  Wrap(
                    spacing: 5,
                    runSpacing: 5,
                    children: [
                      for (final (i, n) in ['seg', 'ter', 'qua', 'qui', 'sex', 'sáb', 'dom'].indexed)
                        FilterChip(
                          label: Text(n),
                          showCheckmark: false,
                          selectedColor: c.lilasClaro,
                          selected: l.dias.contains(i + 1),
                          onSelected: (v) => e.mudarLembretes(() => v ? l.dias.add(i + 1) : l.dias.remove(i + 1)),
                        ),
                    ],
                  ),
                  const Divider(),
                ],
              ),
            Align(
              alignment: Alignment.centerLeft,
              child: Suave('Novo lembrete', () => e.mudarLembretes(() => cad.lembretes.add(Lembrete()), pedir: true), icone: Icons.add),
            ),
          ],
        ),
        Cartao(
          titulo: 'Pessoa de confiança',
          filhos: [
            const Fraco('Aparece no botão de calma.'),
            Campo(valor: cad.contatoNome, dica: 'Nome', aoMudar: (v) => e.mudar(() => cad.contatoNome = v)),
            Campo(valor: cad.contatoTelefone, dica: 'Telefone', tipo: TextInputType.phone, aoMudar: (v) => e.mudar(() => cad.contatoTelefone = v)),
          ],
        ),
        Cartao(
          titulo: 'Aparência',
          filhos: [
            SegmentedButton<String>(
              showSelectedIcon: false,
              segments: const [
                ButtonSegment(value: 'auto', label: Text('Automática')),
                ButtonSegment(value: 'claro', label: Text('Clara')),
                ButtonSegment(value: 'escuro', label: Text('Escura')),
              ],
              selected: {cad.aparencia},
              onSelectionChanged: (v) => e.mudar(() => cad.aparencia = v.first),
            ),
          ],
        ),
        if (Atualizador.suportado)
          Cartao(
            titulo: 'Atualização',
            filhos: [
              Fraco(Atualizador.versao > 0 ? 'Versão ${Atualizador.versao}' : 'Versão de teste'),
              Align(
                alignment: Alignment.centerLeft,
                child: Suave('Procurar atualização', () async {
                  final nova = await Atualizador.i.verificar();
                  if (nova == null) {
                    e.aviso.value = 'Não consegui procurar agora. Confira a internet.';
                  } else if (!nova) {
                    e.aviso.value = 'Você já está com a versão mais nova.';
                  }
                }),
              ),
            ],
          ),
      ],
    );
  }
}

// ---------- cópia de segurança ----------

class _AvisoCopia extends StatefulWidget {
  const _AvisoCopia();
  @override
  State<_AvisoCopia> createState() => _AvisoCopiaState();
}

class _AvisoCopiaState extends State<_AvisoCopia> {
  static bool _depois = false;
  @override
  Widget build(BuildContext context) => _depois
      ? const SizedBox.shrink()
      : Cartao(
          titulo: Estado.i.copia == null ? 'Seu diário ainda não tem cópia' : 'A última cópia não deu certo',
          filhos: [
            const Fraco('Sem ela, perder ou trocar o aparelho é perder o diário.'),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                Cheio('Proteger o diário', () => _abrir(context, const _PaginaCopia())),
                Suave('Agora não', () => setState(() => _depois = true)),
              ],
            ),
          ],
        );
}

class _PaginaCopia extends StatelessWidget {
  const _PaginaCopia();
  @override
  Widget build(BuildContext context) => _Interna((_) => const Pagina(titulo: 'Proteger o diário', filhos: [CartaoCopia()]));
}

class CartaoCopia extends StatelessWidget {
  const CartaoCopia({super.key});

  Future<void> _ligar(BuildContext context) async {
    final senha = await showDialog<String>(context: context, barrierDismissible: false, builder: (_) => const PedirSenha(nova: true));
    if (senha == null) return;
    try {
      if (await Estado.i.ligarCopia(senha)) Estado.i.aviso.value = 'Pronto: a cópia está guardada e foi conferida.';
    } catch (_) {
      Estado.i.aviso.value = 'Não consegui guardar nesse lugar. Escolha outro.';
    }
  }

  Future<void> _recuperar(BuildContext context) async {
    final e = Estado.i;
    try {
      final f = await e.escolherCopia();
      if (f == null || !context.mounted) return;
      final senha = await showDialog<String>(context: context, barrierDismissible: false, builder: (_) => const PedirSenha(nova: false));
      if (senha != null) e.aviso.value = await e.recuperar(f, senha);
    } catch (_) {
      e.aviso.value = 'Não consegui abrir esse arquivo. Confira a internet.';
    }
  }

  @override
  Widget build(BuildContext context) {
    final e = Estado.i, k = e.copia, ocupado = e.copiando || e.recuperando;
    final mb = e.tamanhoAudios / 1e6;
    return Cartao(
      titulo: 'Cópia de segurança',
      filhos: [
        if (k == null)
          Text(
            Platform.isAndroid
                ? 'Guarde uma cópia no seu Google Drive. Ela vai trancada com uma senha que só você sabe.'
                : 'Guarde uma cópia numa pasta do OneDrive ou do Google Drive. Ela vai trancada com uma senha que só você sabe.',
          )
        else ...[
          Text(k.falhou ? 'A última tentativa não deu certo.' : 'Última cópia: ${dataCurta(k.quando!)}, às ${horaDe(k.quando!)}.'),
          const Fraco('Quando você usa o app, ela se atualiza sozinha uma vez por dia.'),
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: const Text('Incluir os áudios'),
            subtitle: Text(mb < 1 ? 'Sem eles, só os textos são guardados' : 'Cerca de ${mb.round()} MB a cada cópia'),
            value: k.audios,
            onChanged: ocupado ? null : e.incluirAudiosNaCopia,
          ),
        ],
        if (ocupado)
          Fraco(e.copiando ? 'Fazendo a cópia… deixe o app aberto.' : 'Recuperando o diário… deixe o app aberto.')
        else
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              if (k == null)
                Cheio('Criar a cópia', () => _ligar(context), icone: Icons.cloud_upload_outlined)
              else ...[
                Cheio('Fazer cópia agora', () async {
                  if (await e.fazerCopia()) e.aviso.value = 'Pronto: a cópia está guardada e foi conferida.';
                }, icone: Icons.cloud_upload_outlined),
                Suave('Trocar senha ou lugar', () => _ligar(context)),
              ],
              Suave('Recuperar uma cópia', () => _recuperar(context)),
            ],
          ),
      ],
    );
  }
}

class PedirSenha extends StatefulWidget {
  const PedirSenha({super.key, required this.nova});
  final bool nova;
  @override
  State<PedirSenha> createState() => _PedirSenhaState();
}

class _PedirSenhaState extends State<PedirSenha> {
  final _a = TextEditingController(), _b = TextEditingController();
  bool _ver = false;
  String? _erro;
  @override
  void dispose() {
    _a.dispose();
    _b.dispose();
    super.dispose();
  }

  void _pronto() {
    final s = _a.text.trim();
    if (widget.nova && s.length < 8) return setState(() => _erro = 'Use pelo menos 8 letras ou números.');
    if (widget.nova && s != _b.text.trim()) return setState(() => _erro = 'As duas senhas estão diferentes.');
    if (s.isNotEmpty) Navigator.pop(context, s);
  }

  Widget _campo(TextEditingController c, String dica) => TextField(
    controller: c,
    obscureText: !_ver,
    enableSuggestions: false,
    autocorrect: false,
    onSubmitted: (_) => _pronto(),
    decoration: InputDecoration(hintText: dica),
  );

  @override
  Widget build(BuildContext context) => AlertDialog(
    scrollable: true,
    title: Text(widget.nova ? 'Crie a senha da cópia' : 'Senha da cópia'),
    content: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      spacing: 12,
      children: [
        if (widget.nova)
          Text(
            'Anote em um lugar seguro. Se esquecer, ninguém consegue abrir a cópia.\n\n'
            '${Platform.isAndroid ? 'Depois, escolha o Google Drive como lugar.' : 'Depois, escolha uma pasta do OneDrive ou do Google Drive.'}',
          )
        else
          const Text('O que está na cópia será juntado ao diário. Nada do que já está aqui será apagado.'),
        _campo(_a, 'Senha'),
        if (widget.nova) _campo(_b, 'Repita a senha'),
        CheckboxListTile(
          contentPadding: EdgeInsets.zero,
          controlAffinity: ListTileControlAffinity.leading,
          title: const Text('Mostrar'),
          value: _ver,
          onChanged: (v) => setState(() => _ver = v!),
        ),
        if (_erro != null) Text(_erro!, style: TextStyle(color: Theme.of(context).colorScheme.error)),
      ],
    ),
    actions: [
      TextButton(onPressed: () => Navigator.pop(context), child: const Text('Voltar')),
      FilledButton(onPressed: _pronto, child: Text(widget.nova ? 'Escolher o lugar' : 'Recuperar')),
    ],
  );
}
