import 'dart:io';

import 'package:material_ui/material_ui.dart';

import 'estado.dart';

/// Lilás e verde-sálvia, fundo creme. Mesmas cores do app do Mac.
class Cores {
  const Cores(
    this.fundo,
    this.lateral,
    this.cartao,
    this.borda,
    this.lilas,
    this.lilasClaro,
    this.salvia,
    this.salviaClara,
    this.tinta,
    this.fraca,
    this.sobre,
  );
  final Color fundo, lateral, cartao, borda, lilas, lilasClaro, salvia, salviaClara, tinta, fraca, sobre;
  static const claro = Cores(
    Color(0xFFFAF6EF),
    Color(0xFFF0EAF4),
    Color(0xFFFFFDF9),
    Color(0xFFE6DFE6),
    Color(0xFF7E63A6),
    Color(0xFFE6DCF2), //
    Color(0xFF57795F),
    Color(0xFFDCE8DC),
    Color(0xFF37313F),
    Color(0xFF6F6779),
    Color(0xFFFFFFFF),
  );
  static const escuro = Cores(
    Color(0xFF1C1A22),
    Color(0xFF232029),
    Color(0xFF2A2632),
    Color(0xFF3A3545),
    Color(0xFFBBA3DE),
    Color(0xFF40364F), //
    Color(0xFF9DC0A3),
    Color(0xFF304036),
    Color(0xFFEFEAF4),
    Color(0xFFAAA2B5),
    Color(0xFF1C1A22),
  );
  static Cores of(BuildContext c) => Theme.of(c).brightness == Brightness.dark ? escuro : claro;
}

ThemeData tema(Brightness b) {
  final c = b == Brightness.dark ? Cores.escuro : Cores.claro;
  final forma = RoundedRectangleBorder(borderRadius: BorderRadius.circular(12));
  return ThemeData(
    brightness: b,
    scaffoldBackgroundColor: c.fundo,
    colorScheme: ColorScheme.fromSeed(seedColor: c.lilas, brightness: b).copyWith(
      primary: c.lilas,
      onPrimary: c.sobre,
      surface: c.cartao,
      onSurface: c.tinta,
      onSurfaceVariant: c.fraca,
      secondaryContainer: c.lilasClaro,
      onSecondaryContainer: c.tinta,
      outline: c.borda,
      outlineVariant: c.borda, //
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(shape: forma, minimumSize: const Size(48, 48)),
    ),
    inputDecorationTheme: InputDecorationThemeData(
      filled: true,
      fillColor: c.fundo,
      hintStyle: TextStyle(color: c.fraca),
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(10),
        borderSide: BorderSide(color: c.borda),
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(10),
        borderSide: BorderSide(color: c.borda),
      ),
    ),
    switchTheme: SwitchThemeData(
      thumbColor: WidgetStateProperty.resolveWith((e) => e.contains(WidgetState.selected) ? c.sobre : c.fraca),
      trackOutlineColor: WidgetStateProperty.resolveWith((e) => e.contains(WidgetState.selected) ? c.lilas : c.fraca),
    ),
    dialogTheme: DialogThemeData(backgroundColor: c.fundo),
    dividerTheme: DividerThemeData(color: c.borda),
  );
}

/// Letra com serifa que já vem em cada sistema.
final serifa = TextStyle(fontFamily: Platform.isWindows ? 'Georgia' : 'serif', height: 1.5);

class Cartao extends StatelessWidget {
  const Cartao({super.key, this.titulo, required this.filhos, this.aoTocar});
  final String? titulo;
  final List<Widget> filhos;
  final VoidCallback? aoTocar;
  @override
  Widget build(BuildContext context) {
    final c = Cores.of(context);
    return Material(
      color: c.cartao,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(14),
        side: BorderSide(color: c.borda),
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: aoTocar,
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            spacing: 12,
            children: [
              if (titulo != null) Text(titulo!, style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 16)),
              ...filhos,
            ],
          ),
        ),
      ),
    );
  }
}

class Cheio extends StatelessWidget {
  const Cheio(this.texto, this.acao, {super.key, this.icone, this.verde = false});
  final String texto;
  final VoidCallback? acao;
  final IconData? icone;
  final bool verde;
  @override
  Widget build(BuildContext context) => FilledButton.icon(
    onPressed: acao,
    style: verde ? FilledButton.styleFrom(backgroundColor: Cores.of(context).salvia) : null,
    icon: icone == null ? null : Icon(icone, size: 20),
    label: Text(texto),
  );
}

class Suave extends StatelessWidget {
  const Suave(this.texto, this.acao, {super.key, this.icone, this.cor});
  final String texto;
  final VoidCallback? acao;
  final IconData? icone;
  final Color? cor;
  @override
  Widget build(BuildContext context) {
    final c = Cores.of(context);
    return FilledButton.icon(
      onPressed: acao,
      style: FilledButton.styleFrom(
        backgroundColor: cor ?? c.lilasClaro,
        foregroundColor: c.tinta,
        padding: const EdgeInsets.symmetric(horizontal: 14),
      ),
      icon: icone == null ? null : Icon(icone, size: 18),
      label: Text(texto),
    );
  }
}

class Etiquetas extends StatelessWidget {
  const Etiquetas({super.key, this.areas = const [], this.palavras = const []});
  final List<String> areas, palavras;
  @override
  Widget build(BuildContext context) {
    final c = Cores.of(context);
    Widget um(String t, Color cor) => Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
      decoration: BoxDecoration(color: cor, borderRadius: BorderRadius.circular(20)),
      child: Text(t, style: const TextStyle(fontSize: 12)),
    );
    return Wrap(spacing: 6, runSpacing: 6, children: [for (final a in areas) um(a, c.lilasClaro), for (final p in palavras) um(p, c.salviaClara)]);
  }
}

class Fraco extends StatelessWidget {
  const Fraco(this.texto, {super.key, this.pequeno = false});
  final String texto;
  final bool pequeno;
  @override
  Widget build(BuildContext context) => Text(
    texto,
    style: TextStyle(color: Cores.of(context).fraca, fontSize: pequeno ? 12 : 14),
  );
}

/// Modo discreto: o texto pessoal fica coberto até tocar (ou passar o mouse).
class Pessoal extends StatefulWidget {
  const Pessoal(this.filho, {super.key});
  final Widget filho;
  @override
  State<Pessoal> createState() => _PessoalState();
}

class _PessoalState extends State<Pessoal> {
  bool _ver = false;
  @override
  Widget build(BuildContext context) {
    if (!Estado.i.caderno.discreto) return widget.filho;
    return MouseRegion(
      onEnter: (_) => setState(() => _ver = true),
      onExit: (_) => setState(() => _ver = false),
      child: _ver
          ? widget.filho
          : GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: () => setState(() => _ver = true),
              child: Semantics(
                label: 'Texto coberto. Toque para mostrar.',
                button: true,
                excludeSemantics: true,
                child: DecoratedBox(
                  decoration: BoxDecoration(color: Cores.of(context).lilasClaro, borderRadius: BorderRadius.circular(6)),
                  child: Visibility(visible: false, maintainSize: true, maintainAnimation: true, maintainState: true, child: widget.filho),
                ),
              ),
            ),
    );
  }
}

class Pagina extends StatelessWidget {
  const Pagina({super.key, required this.titulo, this.sub, required this.filhos});
  final String titulo;
  final String? sub;
  final List<Widget> filhos;
  @override
  Widget build(BuildContext context) => Align(
    alignment: Alignment.topCenter,
    child: ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: 860),
      child: ListView(
        padding: const EdgeInsets.fromLTRB(16, 20, 16, 32),
        children: [
          Text(titulo, style: serifa.copyWith(fontSize: 27, fontWeight: FontWeight.w600, height: 1.2)),
          if (sub != null) Padding(padding: const EdgeInsets.only(top: 4), child: Fraco(sub!)),
          for (final f in filhos) Padding(padding: const EdgeInsets.only(top: 14), child: f),
        ],
      ),
    ),
  );
}

/// Lado a lado no computador, um embaixo do outro no celular.
class Dupla extends StatelessWidget {
  const Dupla(this.a, this.b, {super.key});
  final Widget a, b;
  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (_, l) => l.maxWidth < 600
        ? Column(crossAxisAlignment: CrossAxisAlignment.stretch, spacing: 14, children: [a, b])
        : Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            spacing: 14,
            children: [
              Expanded(child: a),
              Expanded(child: b),
            ],
          ),
  );
}

Future<bool> confirmar(BuildContext c, String titulo, String texto, String sim) async =>
    await showDialog<bool>(
      context: c,
      builder: (c) => AlertDialog(
        title: Text(titulo),
        content: Text(texto),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('Voltar')),
          TextButton(onPressed: () => Navigator.pop(c, true), child: Text(sim)),
        ],
      ),
    ) ??
    false;

/// Campo que guarda o próprio texto e avisa a cada mudança.
class Campo extends StatefulWidget {
  const Campo({super.key, required this.valor, required this.aoMudar, this.dica, this.linhas = 1, this.tipo});
  final String valor;
  final ValueChanged<String> aoMudar;
  final String? dica;
  final int linhas;
  final TextInputType? tipo;
  @override
  State<Campo> createState() => _CampoState();
}

class _CampoState extends State<Campo> {
  late final _c = TextEditingController(text: widget.valor);
  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => TextField(
    controller: _c,
    onChanged: widget.aoMudar,
    minLines: widget.linhas,
    maxLines: widget.linhas == 1 ? 1 : null,
    keyboardType: widget.tipo,
    textCapitalization: TextCapitalization.sentences,
    decoration: InputDecoration(hintText: widget.dica),
  );
}
