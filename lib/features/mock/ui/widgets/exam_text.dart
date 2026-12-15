import 'package:material_ui/material_ui.dart';

/// Texto de questão: `<u>...</u>` vira sublinhado e o resto é texto puro.
/// Se [figure] existir, é um caminho de asset mostrado logo abaixo.
class ExamText extends StatelessWidget {
  const ExamText(this.text, {super.key, this.style, this.figure});
  final String text;
  final TextStyle? style;
  final String? figure;

  static final _underline = RegExp(r'<u>(.*?)</u>', dotAll: true);

  /// Separa os trechos sublinhados. Marca solta fica como texto.
  static List<({String text, bool underlined})> parse(String text) {
    final parts = <({String text, bool underlined})>[];
    var last = 0;
    for (final m in _underline.allMatches(text)) {
      if (m.start > last) {
        parts.add((text: text.substring(last, m.start), underlined: false));
      }
      parts.add((text: m[1]!, underlined: true));
      last = m.end;
    }
    if (last < text.length) {
      parts.add((text: text.substring(last), underlined: false));
    }
    return parts;
  }

  @override
  Widget build(BuildContext context) {
    final base = style ?? Theme.of(context).textTheme.bodyLarge;
    final path = figure;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text.rich(
          TextSpan(
            style: base,
            children: [
              for (final part in parse(text))
                TextSpan(
                  text: part.text,
                  style: part.underlined
                      ? const TextStyle(decoration: TextDecoration.underline)
                      : null,
                ),
            ],
          ),
        ),
        if (path != null && path.isNotEmpty) ...[
          const SizedBox(height: 12),
          Image.asset(
            path,
            fit: BoxFit.contain,
            semanticLabel: 'Figura da questão',
            errorBuilder: (context, _, _) => Text(
              'Figura indisponível neste aparelho.',
              style: Theme.of(context).textTheme.bodySmall,
            ),
          ),
        ],
      ],
    );
  }
}
