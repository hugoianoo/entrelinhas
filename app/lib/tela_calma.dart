import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';

import 'estado.dart';
import 'tema.dart';

void abrirCalma(BuildContext c) => Navigator.of(c).push(MaterialPageRoute(builder: (_) => const TelaCalma()));

class TelaCalma extends StatefulWidget {
  const TelaCalma({super.key});
  @override
  State<TelaCalma> createState() => _TelaCalmaState();
}

class _TelaCalmaState extends State<TelaCalma> with SingleTickerProviderStateMixin {
  // 4 s inspirando, 2 s segurando, 6 s soltando
  late final _a = AnimationController(vsync: this, duration: const Duration(seconds: 12), animationBehavior: AnimationBehavior.preserve)..repeat();
  @override
  void dispose() {
    _a.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final c = Cores.of(context), cad = Estado.i.caderno, parado = MediaQuery.disableAnimationsOf(context);
    Widget contato(String n, String tel, String sub) => Row(
      children: [
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [Text(n), Fraco(sub, pequeno: true)]),
        ),
        Suave(tel, () => _abrir('tel:${tel.replaceAll(RegExp('[^0-9+]'), '')}', tel), icone: Icons.call),
      ],
    );
    return Scaffold(
      appBar: AppBar(backgroundColor: c.fundo, scrolledUnderElevation: 0),
      body: Pagina(
        titulo: 'Respire comigo',
        filhos: [
          Center(
            child: AnimatedBuilder(
              animation: _a,
              builder: (_, _) {
                final s = _a.value * 12;
                final (nome, resta, tam) = s < 4
                    ? ('Inspire', 4 - s, s / 4)
                    : s < 6
                    ? ('Segure', 6 - s, 1.0)
                    : ('Solte devagar', 12 - s, (12 - s) / 6);
                final d = parado ? 160.0 : 110 + 100 * tam;
                return SizedBox.square(
                  dimension: 220,
                  child: DecoratedBox(
                    decoration: BoxDecoration(color: c.salviaClara, shape: BoxShape.circle),
                    child: Center(
                      child: Container(
                        width: d,
                        height: d,
                        alignment: Alignment.center,
                        decoration: BoxDecoration(color: c.lilasClaro, shape: BoxShape.circle),
                        child: Text(
                          '$nome\n${resta.ceil()}',
                          textAlign: TextAlign.center,
                          style: const TextStyle(fontWeight: FontWeight.w600),
                        ),
                      ),
                    ),
                  ),
                );
              },
            ),
          ),
          const Fraco('Se ajudar, diga em voz alta: 5 coisas que você vê, 4 que pode tocar, 3 que ouve, 2 que cheira e 1 que prova.'),
          Cartao(
            titulo: 'Quer falar com alguém?',
            filhos: [
              contato('CVV, apoio emocional', '188', 'Ligação gratuita, 24 horas'),
              Align(alignment: Alignment.centerLeft, child: Suave('Abrir o chat do CVV', () => _abrir('https://cvv.org.br/chat/', 'cvv.org.br'))),
              contato('SAMU, em perigo imediato', '192', 'Emergência'),
              if (cad.contatoTelefone.isNotEmpty)
                contato(cad.contatoNome.isEmpty ? 'Meu contato' : cad.contatoNome, cad.contatoTelefone, 'Seu contato de confiança')
              else
                const Fraco('Você pode incluir uma pessoa de confiança em Ajustes.', pequeno: true),
            ],
          ),
        ],
      ),
    );
  }

  Future<void> _abrir(String link, String nome) async {
    var ok = false;
    try {
      ok = await launchUrl(Uri.parse(link), mode: LaunchMode.externalApplication);
    } catch (_) {}
    if (!ok && mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Não consegui abrir daqui. Use o seu telefone: $nome')));
  }
}
