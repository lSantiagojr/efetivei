import 'package:material_ui/material_ui.dart';

import '../../../app/layout/breakpoints.dart';
import '../../../app/layout/desktop_page.dart';
import '../../../app/theme/ritmo_tokens.dart';

class PlanPreviewScreen extends StatelessWidget {
  const PlanPreviewScreen({
    super.key,
    required this.content,
    required this.footer,
  });

  final WidgetBuilder content;
  final WidgetBuilder footer;

  @override
  Widget build(BuildContext context) {
    if (isDesktop(context)) {
      return Scaffold(
        body: DesktopPage(
          title: 'Prévia da semana',
          body: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Expanded(child: Builder(builder: content)),
              const SizedBox(height: RitmoTokens.sectionGap),
              Align(
                alignment: Alignment.centerRight,
                child: SizedBox(width: 280, child: Builder(builder: footer)),
              ),
            ],
          ),
        ),
      );
    }
    return Scaffold(
      appBar: AppBar(title: const Text('Prévia da semana')),
      body: SafeArea(child: Builder(builder: content)),
      bottomNavigationBar: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Builder(builder: footer),
        ),
      ),
    );
  }
}
