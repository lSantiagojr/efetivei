import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../../app/layout/breakpoints.dart';
import '../../../app/layout/desktop_page.dart';
import '../../../app/layout/desktop_split.dart';
import '../../../app/theme/ritmo_tokens.dart';
import '../../../app/widgets/app_panel.dart';

import 'package:url_launcher/url_launcher.dart';

/// Importa um plano em texto e compartilha o modelo, sem gravar nada.
/// Devolve `({String text, bool adapt})` pelo [Navigator] após validar.
class PlanExchangeScreen extends StatefulWidget {
  const PlanExchangeScreen({
    super.key,
    required this.templateText,
    required this.assistantPrompt,
    required this.shareFile,
    required this.pickFile,
    required this.validate,
    this.initialText = '',
    this.initialAdapt = false,
    this.initialError,
    this.exportWarning,
    this.listAssistants,
    this.openAssistant,
  });

  /// Sem modelo, as opções de conferir, copiar e compartilhar ficam ocultas.
  final String? templateText;
  final String assistantPrompt;
  final String initialText;
  final bool initialAdapt;
  final String? initialError, exportWarning;

  /// Recebe o conteúdo do modelo, não um caminho.
  final Future<void> Function(String) shareFile;

  /// Devolve o conteúdo do arquivo, ou `null` se a escolha for cancelada.
  final Future<String?> Function() pickFile;

  /// Devolve a mensagem de erro, ou `null` se o texto for válido.
  final String? Function(String) validate;

  /// Assistentes instalados; sem eles, o pedido é copiado e o site abre.
  final Future<List<String>> Function()? listAssistants;
  final Future<void> Function(String app, String prompt)? openAssistant;

  @override
  State<PlanExchangeScreen> createState() => _PlanExchangeScreenState();
}

class _PlanExchangeScreenState extends State<PlanExchangeScreen> {
  final _text = TextEditingController();
  String? _error;
  bool _adapt = false;
  bool _busy = false;
  bool _closed = false;
  List<String> _apps = const [];

  static const _sites = {
    'ChatGPT': 'https://chatgpt.com',
    'Gemini': 'https://gemini.google.com',
    'Claude': 'https://claude.ai',
  };

  @override
  void initState() {
    super.initState();
    _text.text = widget.initialText;
    _adapt = widget.initialAdapt;
    _error = widget.initialError;
    final list = widget.listAssistants;
    if (list != null) {
      list().then((apps) {
        if (mounted) setState(() => _apps = apps);
      }, onError: (_) {});
    }
  }

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  /// Uma ação por vez, para toques repetidos não abrirem duas janelas.
  Future<void> _run(
    Future<void> Function() action, {
    required void Function() onError,
  }) async {
    if (_busy || _closed) return;
    setState(() => _busy = true);
    try {
      await action();
    } catch (_) {
      if (mounted) onError();
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  void _notify(String message) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message)));
  }

  Future<void> _copy(String value, String success) => _run(() async {
    await Clipboard.setData(ClipboardData(text: value));
    if (mounted) _notify(success);
  }, onError: () => _notify('Não foi possível copiar. Tente novamente.'));

  Future<void> _share(String value) => _run(
    () => widget.shareFile(value),
    onError: () => _notify('Não foi possível compartilhar. Tente novamente.'),
  );

  Future<void> _pick() => _run(
    () async {
      final content = await widget.pickFile();
      if (!mounted || content == null) return;
      setState(() {
        _text.text = content;
        _error = null;
      });
    },
    onError: () =>
        setState(() => _error = 'Não foi possível ler o arquivo. Tente outro.'),
  );

  /// Abre o app do assistente com o pedido; sem ele, copia e abre o site.
  Future<void> _ask(String name) => _run(() async {
    final open = widget.openAssistant;
    if (open != null && _apps.contains(name)) {
      await open(name, widget.assistantPrompt);
      return;
    }
    await Clipboard.setData(ClipboardData(text: widget.assistantPrompt));
    if (mounted) _notify('Pedido copiado. Cole na conversa do $name.');
    await launchUrl(
      Uri.parse(_sites[name]!),
      mode: LaunchMode.externalApplication,
    );
  }, onError: () => _notify('Não foi possível abrir o $name. Tente outro.'));

  void _preview() {
    if (_busy || _closed) return;
    if (ModalRoute.of(context)?.isCurrent == false) return;
    final text = _text.text;
    String? error;
    try {
      error = text.trim().isEmpty
          ? 'Cole o código ou abra o arquivo recebido.'
          : widget.validate(text);
    } catch (_) {
      error = 'Não foi possível validar o texto. Confira o conteúdo.';
    }
    if (error != null) {
      setState(() => _error = error);
      return;
    }
    _closed = true;
    Navigator.pop<({String text, bool adapt})>(context, (
      text: text,
      adapt: _adapt,
    ));
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final titleStyle = theme.textTheme.titleMedium;
    final hint = theme.textTheme.bodySmall;
    final template = widget.templateText;
    final sharing = <Widget>[
      AppPanel(
        margin: EdgeInsets.zero,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text('Mandar para um amigo', style: titleStyle),
            const SizedBox(height: 8),
            if (template != null) ...[
              const Text(
                'Vai só a sua rotina de estudos: matérias, dias e tempos. '
                'Seu nome e seus resultados ficam no seu celular.',
              ),
              const SizedBox(height: 8),
              if (isDesktop(context)) ...[
                DecoratedBox(
                  decoration: BoxDecoration(
                    color: theme.colorScheme.surfaceContainerHighest,
                    borderRadius: BorderRadius.circular(
                      RitmoTokens.actionRadius,
                    ),
                  ),
                  child: Padding(
                    padding: const EdgeInsets.all(12),
                    child: Text(
                      template,
                      maxLines: 3,
                      overflow: TextOverflow.ellipsis,
                      style: hint,
                    ),
                  ),
                ),
                const SizedBox(height: 8),
              ],
              FilledButton.tonalIcon(
                onPressed: _busy ? null : () => _share(template),
                icon: const Icon(Icons.send_outlined),
                label: const Text('Enviar meu cronograma'),
              ),
              TextButton.icon(
                onPressed: _busy
                    ? null
                    : () => _copy(
                        template,
                        'Código copiado. Cole numa conversa para enviar.',
                      ),
                icon: const Icon(Icons.copy_outlined),
                label: const Text('Copiar como código'),
              ),
            ] else
              Text(
                widget.exportWarning ??
                    'Crie seu cronograma primeiro para poder enviá-lo.',
              ),
          ],
        ),
      ),
      SizedBox(height: isDesktop(context) ? 12 : 24),
      AppPanel(
        margin: EdgeInsets.zero,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text('Montar com uma IA', style: titleStyle),
            const SizedBox(height: 8),
            const Text(
              'Escolha a sua IA. Ela vai conversar com você sobre sua rotina '
              'e no fim te dar um código. Copie esse código e cole aqui embaixo.',
            ),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final name in _sites.keys)
                  OutlinedButton(
                    onPressed: _busy ? null : () => _ask(name),
                    child: Text(name),
                  ),
              ],
            ),
          ],
        ),
      ),
      SizedBox(height: isDesktop(context) ? 12 : 24),
    ];
    final receiving = <Widget>[
      Text('Recebeu um cronograma?', style: titleStyle),
      const SizedBox(height: 8),
      TextField(
        controller: _text,
        readOnly: _busy,
        minLines: 3,
        maxLines: 5,
        keyboardType: TextInputType.multiline,
        autocorrect: false,
        enableSuggestions: false,
        onChanged: (_) {
          if (_error != null) setState(() => _error = null);
        },
        decoration: InputDecoration(
          labelText: 'Cole aqui o código do cronograma',
          alignLabelWithHint: true,
          border: const OutlineInputBorder(),
          errorText: _error,
          errorMaxLines: 4,
        ),
      ),
      TextButton.icon(
        onPressed: _busy ? null : _pick,
        icon: const Icon(Icons.attach_file),
        label: const Text('Ou abra o arquivo que você recebeu'),
      ),
      const SizedBox(height: 8),
      RadioGroup<bool>(
        groupValue: _adapt,
        onChanged: (value) {
          if (value != null) setState(() => _adapt = value);
        },
        child: const Column(
          children: [
            RadioListTile<bool>(
              value: false,
              contentPadding: EdgeInsets.zero,
              title: Text('Seguir como veio'),
              subtitle: Text('Mesmos dias e tempos de quem mandou.'),
            ),
            RadioListTile<bool>(
              value: true,
              contentPadding: EdgeInsets.zero,
              title: Text('Adaptar à minha rotina'),
              subtitle: Text(
                'Encaixa nos seus horários e respeita seus dias de folga.',
              ),
            ),
          ],
        ),
      ),
      const SizedBox(height: 8),
      FilledButton(
        onPressed: _busy ? null : _preview,
        child: const Text('Ver como fica'),
      ),
      const SizedBox(height: 8),
      Text(
        'Nada muda até você confirmar.',
        style: hint,
        textAlign: TextAlign.center,
      ),
    ];
    if (isDesktop(context)) {
      return Scaffold(
        body: DesktopPage(
          title: 'Compartilhar cronograma',
          body: SingleChildScrollView(
            child: DesktopSplit(
              leading: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: sharing,
              ),
              trailing: AppPanel(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: receiving,
                ),
              ),
            ),
          ),
        ),
      );
    }
    return Scaffold(
      appBar: AppBar(title: const Text('Compartilhar cronograma')),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(
            RitmoTokens.pageInset,
            12,
            RitmoTokens.pageInset,
            24,
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [...sharing, ...receiving],
          ),
        ),
      ),
    );
  }
}
