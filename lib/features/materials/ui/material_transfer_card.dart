import 'package:material_ui/material_ui.dart';

import '../../../app/widgets/app_panel.dart';
import '../../../app/widgets/smooth_progress.dart';

class MaterialTransferCard extends StatelessWidget {
  const MaterialTransferCard({
    super.key,
    required this.progress,
    required this.cancel,
  });
  final double progress;
  final VoidCallback? cancel;

  @override
  Widget build(BuildContext context) => AppPanel(
    margin: EdgeInsets.zero,
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text('Enviando ao Drive · ${(progress * 100).round()}%'),
        const SizedBox(height: 8),
        SmoothProgress(progress, label: 'Envio ao Drive'),
        TextButton(onPressed: cancel, child: const Text('Cancelar envio')),
      ],
    ),
  );
}
