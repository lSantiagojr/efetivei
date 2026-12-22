import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../../../app/layout/breakpoints.dart';
import '../../../../app/theme/ritmo_tokens.dart';
import '../../../../app/widgets/app_dialog.dart';
import '../../../../app/widgets/press_feedback.dart';
import 'assistant_question.dart';

export 'assistant_question.dart';

class ExplainWithAssistantButton extends StatelessWidget {
  const ExplainWithAssistantButton({super.key, required this.question});

  final AssistantQuestion question;

  Future<void> _show(BuildContext context) async {
    final request = question.request;
    if (isDesktop(context)) {
      await showAppDialog<void>(
        context: context,
        builder: (context) => Dialog(
          constraints: BoxConstraints(
            maxWidth: 560,
            maxHeight: MediaQuery.sizeOf(context).height * .9,
          ),
          child: _AssistantPanel(request: request),
        ),
      );
    } else {
      await showAppBottomSheet<void>(
        context: context,
        useSafeArea: true,
        isScrollControlled: true,
        showDragHandle: true,
        builder: (_) => _AssistantPanel(request: request),
      );
    }
  }

  @override
  Widget build(BuildContext context) => PressFeedback(
    onPressed: () => _show(context),
    builder: (press) => TextButton.icon(
      onPressed: press,
      icon: const Icon(Icons.auto_awesome_outlined),
      label: const Text('Explicar com meu assistente'),
    ),
  );
}

class _AssistantPanel extends StatefulWidget {
  const _AssistantPanel({required this.request});

  final String request;

  @override
  State<_AssistantPanel> createState() => _AssistantPanelState();
}

class _AssistantPanelState extends State<_AssistantPanel> {
  static const _sites = {
    'ChatGPT': 'https://chatgpt.com/',
    'Claude': 'https://claude.ai/',
    'Gemini': 'https://gemini.google.com/',
  };

  late final _text = TextEditingController(text: widget.request);
  final _focus = FocusNode();
  String? _status;
  bool _busy = false;

  @override
  void dispose() {
    _text.dispose();
    _focus.dispose();
    super.dispose();
  }

  Future<void> _open(String name, String site) async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      await Clipboard.setData(ClipboardData(text: widget.request));
      if (!mounted) return;
      setState(() => _status = 'Pedido copiado. Cole na conversa.');
    } catch (_) {
      if (!mounted) return;
      _focus.requestFocus();
      _text.selection = TextSelection(
        baseOffset: 0,
        extentOffset: _text.text.length,
      );
      setState(() {
        _status = 'Cópia bloqueada. Copie o texto selecionado manualmente.';
      });
    }

    bool opened;
    try {
      opened = await launchUrl(
        Uri.parse(site),
        mode: LaunchMode.externalApplication,
      );
    } catch (_) {
      opened = false;
    }
    if (!mounted) return;
    setState(() {
      if (!opened) _status = '$_status Não foi possível abrir $name.';
      _busy = false;
    });
  }

  @override
  Widget build(BuildContext context) => SafeArea(
    top: false,
    child: SingleChildScrollView(
      padding: const EdgeInsets.all(RitmoTokens.pageInset),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  'Explicar com meu assistente',
                  style: Theme.of(context).textTheme.titleLarge,
                ),
              ),
              IconButton(
                tooltip: 'Fechar',
                onPressed: () => Navigator.of(context).pop(),
                icon: const Icon(Icons.close),
              ),
            ],
          ),
          const SizedBox(height: RitmoTokens.columnGap),
          const Text(
            'Escolha onde abrir. Copiamos o pedido abaixo para você colar na conversa.',
          ),
          const SizedBox(height: RitmoTokens.sectionGap),
          TextField(
            controller: _text,
            focusNode: _focus,
            readOnly: true,
            maxLines: 6,
            decoration: const InputDecoration(labelText: 'Pedido pronto'),
          ),
          const SizedBox(height: RitmoTokens.sectionGap),
          Wrap(
            spacing: RitmoTokens.columnGap,
            runSpacing: RitmoTokens.columnGap,
            children: [
              for (final entry in _sites.entries)
                PressFeedback(
                  onPressed: _busy ? null : () => _open(entry.key, entry.value),
                  builder: (press) =>
                      OutlinedButton(onPressed: press, child: Text(entry.key)),
                ),
            ],
          ),
          if (_status != null) ...[
            const SizedBox(height: RitmoTokens.columnGap),
            Semantics(liveRegion: true, child: Text(_status!)),
          ],
        ],
      ),
    ),
  );
}
