import '../../../app/widgets/app_dialog.dart';

import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../../../app/widgets/app_panel.dart';
import '../domain/sync_controller.dart';

class SyncPanel extends StatelessWidget {
  const SyncPanel(this.controller, {super.key, this.disabled = false});
  final SyncController controller;
  final bool disabled;

  Future<void> _enable(BuildContext context) async {
    final owner = controller.owner;
    if (owner == null) return;
    final changed = controller.accountChanged;
    final confirmed = await showAppDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        scrollable: true,
        title: Text(
          changed ? 'Juntar estudos com esta conta?' : 'Ativar sincronização?',
        ),
        content: Text(
          '${changed ? 'A conta Google mudou. Ao confirmar, os estudos deste dispositivo serão juntados aos da nova conta. ' : ''}'
          'O espaço privado do Efetivei no seu Drive recebe suas favoritas, '
          'respostas, planos, simulados, objetivo, preferências e a lista '
          'dos seus materiais do Drive. Os enunciados do banco de questões '
          'e os PDFs que estão só neste dispositivo ficam aqui.',
        ),
        actions: [
          TextButton(
            style: _target,
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancelar'),
          ),
          FilledButton(
            style: _target,
            onPressed: () => Navigator.pop(context, true),
            child: Text(
              changed ? 'Juntar e sincronizar' : 'Ativar e sincronizar',
            ),
          ),
        ],
      ),
    );
    if (confirmed == true && context.mounted) {
      await controller.enable.run(owner);
    }
  }

  static const _target = ButtonStyle(
    minimumSize: WidgetStatePropertyAll(Size(48, 48)),
  );

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: controller,
    builder: (context, child) {
      final busy = disabled || controller.busy;
      final enabled = controller.enabled && !controller.accountChanged;
      final last = controller.lastSuccess?.toLocal();
      final l10n = MaterialLocalizations.of(context);
      return AppPanel(
        margin: EdgeInsets.zero,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              'Sincronização de estudos',
              style: Theme.of(context).textTheme.titleLarge,
            ),
            const SizedBox(height: 8),
            Semantics(
              liveRegion: true,
              child: Text(switch (controller) {
                _ when controller.busy => 'Sincronização em andamento…',
                _ when !controller.loaded =>
                  'Carregando configuração da sincronização…',
                _ when controller.accountChanged =>
                  'Pausada porque a conta Google mudou.',
                _ when enabled => 'Sincronização ligada.',
                _ => 'Sincronização desligada.',
              }),
            ),
            if (controller.owner == null)
              const Text('Entre com Google para sincronizar.')
            else if (!controller.available)
              const Text(
                'A autorização do Google Drive está indisponível neste dispositivo.',
              ),
            if (last != null)
              Text(
                'Última sincronização em ${l10n.formatCompactDate(last)} às '
                '${l10n.formatTimeOfDay(TimeOfDay.fromDateTime(last))}',
              )
            else if (controller.loaded)
              const Text('Nenhuma sincronização concluída.'),
            if (controller.error case final error?)
              Semantics(liveRegion: true, child: Text(error)),
            const SizedBox(height: 8),
            if (!controller.loaded && controller.error != null)
              OutlinedButton(
                style: _target,
                onPressed: busy ? null : () => unawaited(controller.load()),
                child: const Text('Tentar carregar novamente'),
              ),
            if (enabled)
              FilledButton(
                style: _target,
                onPressed: busy || !controller.available
                    ? null
                    : () => unawaited(controller.synchronize.run(true)),
                child: const Text('Sincronizar agora'),
              )
            else if (controller.loaded && controller.owner != null)
              FilledButton(
                style: _target,
                onPressed: busy || !controller.available
                    ? null
                    : () => _enable(context),
                child: Text(
                  controller.accountChanged
                      ? 'Revisar troca de conta'
                      : 'Ligar sincronização',
                ),
              ),
            if (controller.enabled)
              OutlinedButton(
                style: _target,
                onPressed: busy
                    ? null
                    : () => unawaited(controller.disable.run(true)),
                child: const Text('Desligar sincronização'),
              ),
          ],
        ),
      );
    },
  );
}
