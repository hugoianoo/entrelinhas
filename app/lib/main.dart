import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import 'atualizador.dart';
import 'baixador.dart';
import 'estado.dart';
import 'modelos.dart';
import 'tela_calma.dart';
import 'telas.dart';
import 'tema.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
  Estado.i.iniciar();
  runApp(const App());
}

class App extends StatelessWidget {
  const App({super.key});
  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: Estado.i,
    builder: (_, _) {
      final e = Estado.i;
      return MaterialApp(
        title: 'Entrelinhas',
        debugShowCheckedModeBanner: false,
        theme: tema(Brightness.light),
        darkTheme: tema(Brightness.dark),
        themeMode: switch (e.caderno.aparencia) {
          'claro' => ThemeMode.light,
          'escuro' => ThemeMode.dark,
          _ => ThemeMode.system,
        },
        locale: const Locale('pt', 'BR'),
        supportedLocales: const [Locale('pt', 'BR')],
        localizationsDelegates: GlobalMaterialLocalizations.delegates,
        // O bloqueio cobre tudo, inclusive telas e janelas que ficaram abertas.
        builder: (_, filho) => ListenableBuilder(
          listenable: e,
          builder: (_, _) {
            final fechado = e.trancado || e.erroFatal != null;
            return Stack(
              children: [
                Offstage(
                  offstage: fechado,
                  child: ExcludeFocus(
                    excluding: fechado,
                    child: TickerMode(enabled: !fechado, child: filho!),
                  ),
                ),
                if (fechado) const _Porta(),
              ],
            );
          },
        ),
        home: const Principal(),
      );
    },
  );
}

class _Porta extends StatefulWidget {
  const _Porta();
  @override
  State<_Porta> createState() => _PortaState();
}

class _PortaState extends State<_Porta> {
  bool _pediu = false;
  @override
  Widget build(BuildContext context) {
    final e = Estado.i, c = Cores.of(context);
    if (e.carregado && !_pediu && e.erroFatal == null) {
      _pediu = true;
      WidgetsBinding.instance.addPostFrameCallback((_) => e.destrancar());
    }
    return Material(
      color: c.fundo,
      child: Center(
        child: Padding(
          padding: const EdgeInsets.all(28),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            spacing: 14,
            children: [
              Icon(e.erroFatal == null ? Icons.lock_outline : Icons.warning_amber, size: 44, color: c.lilas),
              Text('Entrelinhas', style: serifa.copyWith(fontSize: 28, fontWeight: FontWeight.w600)),
              Text(
                e.erroFatal ?? e.erroBloqueio ?? 'Seu diário está bloqueado.',
                textAlign: TextAlign.center,
                style: TextStyle(color: c.fraca),
              ),
              if (e.erroFatal == null) Cheio('Abrir com digital ou senha', e.carregado ? e.destrancar : null),
            ],
          ),
        ),
      ),
    );
  }
}

const _abas = [
  ('Hoje', Icons.wb_twilight),
  ('Diário', Icons.menu_book_outlined),
  ('Meu mês', Icons.insights),
  ('Terapia', Icons.forum_outlined),
  ('Cápsula do tempo', Icons.hourglass_bottom),
  ('Ajustes', Icons.settings_outlined),
];

class Principal extends StatefulWidget {
  const Principal({super.key, this.inicial = 0});
  final int inicial;
  @override
  State<Principal> createState() => PrincipalState();
}

class PrincipalState extends State<Principal> {
  late int aba = widget.inicial;
  void ir(int n) => setState(() => aba = n);

  @override
  void initState() {
    super.initState();
    Estado.i.aviso.addListener(_aviso);
    Estado.i.apoio.addListener(_apoio);
  }

  @override
  void dispose() {
    Estado.i.aviso.removeListener(_aviso);
    Estado.i.apoio.removeListener(_apoio);
    super.dispose();
  }

  void _aviso() {
    final t = Estado.i.aviso.value;
    if (t == null || !mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(t), behavior: SnackBarBehavior.floating, duration: const Duration(seconds: 6)));
    Estado.i.aviso.value = null;
  }

  void _apoio() {
    if (!mounted) return;
    showDialog(
      context: context,
      builder: (c) => AlertDialog(
        title: const Text('Você não precisa passar por isso sozinha'),
        content: const Text(
          'O que você registrou parece muito difícil. O CVV atende de graça, 24 horas, pelo telefone 188. Em perigo imediato, ligue 192.',
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c), child: const Text('Fechar')),
          FilledButton(
            onPressed: () {
              Navigator.pop(c);
              abrirCalma(context);
            },
            child: const Text('Ver ajuda agora'),
          ),
        ],
      ),
    );
  }

  Widget _corpo() => switch (aba) {
    0 => const TelaHoje(),
    1 => const TelaDiario(),
    2 => const TelaMes(),
    3 => const TelaTerapia(),
    4 => const TelaCapsula(),
    _ => const TelaAjustes(),
  };

  @override
  Widget build(BuildContext context) {
    final c = Cores.of(context), largo = MediaQuery.sizeOf(context).width >= 760;
    final corpo = Column(
      children: [
        const _FaixaAtualizacao(),
        const _FaixaIA(),
        const _FaixaGravacao(),
        Expanded(
          child: ListenableBuilder(listenable: Estado.i, builder: (_, _) => _corpo()),
        ),
      ],
    );
    if (largo) {
      return Scaffold(
        body: Row(
          children: [
            Material(
              color: c.lateral,
              child: Container(
                width: 216,
                padding: const EdgeInsets.fromLTRB(12, 24, 12, 16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Padding(
                      padding: const EdgeInsets.only(left: 10, bottom: 16),
                      child: Text(
                        'Entrelinhas',
                        style: serifa.copyWith(fontSize: 22, fontWeight: FontWeight.w600, color: c.lilas),
                      ),
                    ),
                    for (final (i, (nome, icone)) in _abas.indexed)
                      ListTile(
                        dense: true,
                        selected: aba == i,
                        selectedTileColor: c.lilasClaro,
                        selectedColor: c.tinta,
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(9)),
                        leading: Icon(icone, size: 20),
                        title: Text(nome, style: const TextStyle(fontSize: 14)),
                        onTap: () => ir(i),
                      ),
                    const Spacer(),
                    Cheio('Preciso de calma', () => abrirCalma(context), icone: Icons.spa_outlined, verde: true),
                  ],
                ),
              ),
            ),
            Expanded(child: SafeArea(child: corpo)),
          ],
        ),
      );
    }
    return Scaffold(
      appBar: AppBar(
        backgroundColor: c.fundo,
        scrolledUnderElevation: 0,
        title: Text(
          'Entrelinhas',
          style: serifa.copyWith(fontSize: 20, fontWeight: FontWeight.w600, color: c.lilas),
        ),
        actions: [
          TextButton.icon(
            onPressed: () => abrirCalma(context),
            style: TextButton.styleFrom(foregroundColor: c.salvia),
            icon: const Icon(Icons.spa_outlined),
            label: const Text('Calma'),
          ),
          PopupMenuButton<int>(
            tooltip: 'Mais',
            onSelected: ir,
            itemBuilder: (_) => [
              for (final i in [4, 5]) PopupMenuItem(value: i, child: Text(_abas[i].$1)),
            ],
          ),
        ],
      ),
      body: SafeArea(top: false, child: corpo),
      bottomNavigationBar: NavigationBar(
        backgroundColor: c.lateral,
        indicatorColor: aba < 4 ? c.lilasClaro : Colors.transparent,
        // Em Cápsula e Ajustes, nenhuma aba de baixo parece marcada.
        labelTextStyle: aba < 4 ? null : WidgetStatePropertyAll(TextStyle(color: c.fraca, fontSize: 12)),
        selectedIndex: aba < 4 ? aba : 0,
        onDestinationSelected: ir,
        destinations: [for (final (nome, icone) in _abas.take(4)) NavigationDestination(icon: Icon(icone), label: nome)],
      ),
    );
  }
}

class _Faixa extends StatelessWidget {
  const _Faixa({required this.filho, this.cor});
  final Widget filho;
  final Color? cor;
  @override
  Widget build(BuildContext context) => Container(
    width: double.infinity,
    color: cor ?? Cores.of(context).lilasClaro,
    padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
    child: filho,
  );
}

class _FaixaAtualizacao extends StatelessWidget {
  const _FaixaAtualizacao();
  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: Atualizador.i,
    builder: (_, _) {
      final a = Atualizador.i;
      if (!a.temNova) return const SizedBox.shrink();
      return _Faixa(
        cor: Cores.of(context).salviaClara,
        filho: Row(
          spacing: 12,
          children: [
            Expanded(
              child: Text(
                a.erro ??
                    (a.baixando ? 'Baixando a versão nova: ${(a.progresso * 100).round()}%' : 'Há uma versão nova. Seus registros continuam aqui.'),
              ),
            ),
            if (!a.baixando) Cheio('Atualizar', () => a.instalar(Estado.i.prepararSaida), verde: true),
          ],
        ),
      );
    },
  );
}

class _FaixaIA extends StatelessWidget {
  const _FaixaIA();
  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: Estado.i,
    builder: (_, _) {
      if (!Estado.i.carregado) return const SizedBox.shrink();
      final b = Estado.i.baixador;
      if (b.pronto && !b.baixando) return const SizedBox.shrink();
      return _Faixa(
        filho: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          spacing: 8,
          children: [
            if (b.baixando) ...[
              Text(b.conferindo ? 'Conferindo o arquivo…' : 'Baixando a IA: ${(b.progresso * 100).toStringAsFixed(0)}%. Deixe o app aberto.'),
              LinearProgressIndicator(value: b.conferindo ? null : b.progresso),
            ] else ...[
              Text(
                b.erro ??
                    'Para transcrever e analisar, baixe a IA uma vez (${Baixador.tamanhoTexto}, use o Wi-Fi). Depois ela funciona sem internet, e nada do que você registra sai daqui.',
              ),
              Cheio('Baixar a IA', b.baixar, icone: Icons.download),
            ],
          ],
        ),
      );
    },
  );
}

class _FaixaGravacao extends StatelessWidget {
  const _FaixaGravacao();
  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: Estado.i,
    builder: (_, _) {
      final e = Estado.i, c = Cores.of(context);
      if (!e.gravando) return const SizedBox.shrink();
      return _Faixa(
        filho: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: 8,
          children: [
            if (e.perguntaGravando != null) Text(e.perguntaGravando!, style: serifa),
            Row(
              spacing: 10,
              children: [
                Icon(e.pausado ? Icons.pause : Icons.mic, color: c.lilas),
                ValueListenableBuilder(valueListenable: e.segundos, builder: (_, s, _) => Text(tempo(s))),
                Expanded(
                  child: ValueListenableBuilder(
                    valueListenable: e.nivel,
                    builder: (_, n, _) => LinearProgressIndicator(
                      value: n,
                      color: c.salvia,
                      backgroundColor: c.borda,
                      minHeight: 6,
                      borderRadius: BorderRadius.circular(4),
                    ),
                  ),
                ),
              ],
            ),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              alignment: WrapAlignment.end,
              children: [
                TextButton(
                  onPressed: () async {
                    if (await confirmar(context, 'Descartar esta gravação?', 'O áudio não poderá ser recuperado.', 'Descartar')) {
                      e.descartarGravacao();
                    }
                  },
                  child: const Text('Descartar'),
                ),
                TextButton(onPressed: e.pausarGravacao, child: Text(e.pausado ? 'Continuar' : 'Pausar')),
                Cheio('Guardar áudio', () async {
                  final p = context.findAncestorStateOfType<PrincipalState>();
                  await e.terminarGravacao();
                  p?.ir(1);
                }),
              ],
            ),
          ],
        ),
      );
    },
  );
}
