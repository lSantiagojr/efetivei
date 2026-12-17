import 'package:material_ui/material_ui.dart';

import '../../../app/theme/ritmo_tokens.dart';

class MaterialLayout extends StatelessWidget {
  const MaterialLayout({
    super.key,
    required this.title,
    required this.children,
    this.status,
  });
  final String title;
  final List<Widget> children;
  final String? status;

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      title: Text(title, maxLines: 1, overflow: TextOverflow.ellipsis),
    ),
    body: SafeArea(
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 560),
          child: ListView(
            padding: const EdgeInsets.fromLTRB(
              RitmoTokens.pageInset,
              12,
              RitmoTokens.pageInset,
              28,
            ),
            children: [
              if (status != null) ...[
                Semantics(liveRegion: true, child: Text(status!)),
                const SizedBox(height: 12),
              ],
              for (final (index, child) in children.indexed) ...[
                if (index > 0) const SizedBox(height: 12),
                child,
              ],
            ],
          ),
        ),
      ),
    ),
  );
}
