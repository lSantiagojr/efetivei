import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../app/widgets/app_panel.dart';
import '../../../../app/widgets/smooth_progress.dart';

import 'package:url_launcher/url_launcher.dart';
import 'package:uuid/uuid.dart';

import '../../../../core/actions/actions.dart';
import '../../../goal/ui/goal_scope.dart';
import '../../data/notice_service.dart';
import '../../domain/notice.dart';

class NoticeReader extends ConsumerStatefulWidget {
  const NoticeReader({
    super.key,
    required this.onRead,
    required this.manual,
    required this.general,
  });
  final ValueChanged<Notice> onRead;
  final VoidCallback manual, general;

  @override
  ConsumerState<NoticeReader> createState() => _ReaderState();
}

class _ReaderState extends ConsumerState<NoticeReader> {
  static const channel = MethodChannel('efetivei/assistants');
  static const sites = {
    'ChatGPT': 'https://chatgpt.com',
    'Gemini': 'https://gemini.google.com',
    'Claude': 'https://claude.ai',
  };
  late final AppLifecycleListener lifecycle;
  Uint8List? pdf;
  String message = '', text = '', hash = '';
  int stage = 0;
  bool busy = false, warning = false, assistant = false, web = false;
  AssistantRequest? request;
  String? previousClipboard;
  bool clipboardKnown = false, pasting = false;
  List<String> apps = [];
  @override
  void initState() {
    super.initState();
    lifecycle = AppLifecycleListener(
      onResume: () {
        if (request != null && !busy && clipboardKnown) {
          unawaited(_paste(auto: true));
        }
      },
    );
  }

  @override
  void dispose() {
    lifecycle.dispose();
    super.dispose();
  }

  void show(int step, String label, {bool running = true}) {
    if (!mounted) return;
    setState(() {
      stage = step;
      message = label;
      busy = running;
    });
  }

  Future<void> _pick() async {
    final service = ref.read(serviceProvider);
    warning = assistant = web = false;
    request = null;
    apps = [];
    show(1, 'Abrindo o PDF');
    try {
      pdf = await service.pick();
      if (!mounted) return;
      if (pdf == null) return show(0, '', running: false);
      show(2, 'Lendo o texto');
      final pages = await service.read(
        pdf!,
        (i, n) => show(2, 'Lendo o texto · página $i de $n'),
      );
      if (!mounted) return;
      text = normalizePages(pages);
      if (isScanned(text, pages.length)) {
        hash = digestBytes(pdf!);
        assistant = true;
        return show(
          2,
          'Esse PDF é uma imagem; ainda não conseguimos ler. Preencha à mão ou use seu assistente.',
          running: false,
        );
      }
      show(3, 'Conferindo se é edital');
      await WidgetsBinding.instance.endOfFrame;
      if (!mounted) return;
      hash = digest(text);
      if (!looksLikeNotice(text)) {
        warning = true;
        return show(3, 'Isso não parece um edital', running: false);
      }
      await _analyze();
    } on Object catch (e) {
      show(
        1,
        e is PdfProblem
            ? e.message
            : 'Não foi possível abrir o PDF. Escolha outro arquivo sem senha.',
        running: false,
      );
    }
  }

  Future<void> _analyze() async {
    warning = false;
    show(4, 'Analisando');
    final actions = GoalScope.of(context).registry;
    try {
      final result = await actions.run('edital.analyze', (
        hash: hash,
        text: text,
      ));
      if (!mounted) return;
      if (result is! ActionSuccess) throw const FormatException();
      final data = result.value;
      if (data is Json && data.containsKey('erro')) {
        assistant = true;
        return show(4, switch (data['erro']) {
          'cota' => 'A cota de análises acabou. Tente amanhã.',
          'limite' => 'Você atingiu o limite diário de análises.',
          'invalido' => 'Não conseguimos identificar um edital válido.',
          _ => 'Serviço indisponível. Tente mais tarde.',
        }, running: false);
      }
      try {
        await _review(Notice.parse(data, text, hash: hash));
      } on FormatException {
        assistant = true;
        show(
          5,
          'Resposta inválida. Confira se é um edital e tente novamente.',
          running: false,
        );
      }
    } on Exception {
      assistant = true;
      show(
        4,
        'Sem conexão ou serviço indisponível. Tente novamente.',
        running: false,
      );
    }
  }

  Future<void> _review(Notice notice) async {
    show(5, 'Conferindo os dados');
    await WidgetsBinding.instance.endOfFrame;
    if (!mounted) return;
    request = null;
    widget.onRead(notice);
  }

  Future<void> _paste({bool auto = false}) async {
    final current = request;
    if (current == null || pasting) return;
    pasting = true;
    try {
      final answer = (await Clipboard.getData(Clipboard.kTextPlain))?.text;
      if (!mounted || request != current) return;
      if (answer != null && answer != previousClipboard) {
        return await _review(current.parse(answer, text, hash: hash));
      }
    } on Exception {
      /* A Web pode exigir um gesto. */
    } finally {
      pasting = false;
    }
    if (!auto && request == current) {
      show(
        5,
        'Copie o JSON da resposta e tente colar novamente.',
        running: false,
      );
    }
  }

  Future<void> _assist([String? app]) async {
    show(4, 'Preparando o pedido');
    if (app == null && !kIsWeb) {
      try {
        apps = await channel.invokeListMethod<String>('list') ?? [];
        if (!mounted) return;
        if (apps.isNotEmpty) {
          return show(4, 'Escolha seu assistente', running: false);
        }
      } on Exception {
        /* O canal pode faltar fora do Android. */
      }
    }
    clipboardKnown = false;
    previousClipboard = null;
    try {
      previousClipboard = (await Clipboard.getData(Clipboard.kTextPlain))?.text;
      clipboardKnown = true;
    } on Exception {
      /* O nonce também protege a colagem manual quando a leitura inicial é bloqueada. */
    }
    if (!mounted) return;
    final current = request = AssistantRequest(const Uuid().v4());
    if (app != null) {
      try {
        await channel.invokeMethod<void>('share', {
          'app': app,
          'pdf': pdf,
          'prompt': current.prompt,
        });
        return show(4, 'Envie o pedido e copie a resposta.', running: false);
      } on Exception {
        /* O PDF pode ser anexado manualmente. */
      }
    }
    if (!mounted) return;
    web = true;
    apps = [];
    await _copyPrompt();
  }

  Future<void> _copyPrompt() async {
    final current = request;
    if (current == null) return;
    try {
      await Clipboard.setData(ClipboardData(text: current.prompt));
      if (!mounted || request != current) return;
      previousClipboard = current.prompt;
      clipboardKnown = true;
      show(4, 'Cole no seu assistente junto com o PDF', running: false);
    } on Exception {
      show(4, 'Copie o pedido abaixo e cole junto com o PDF.', running: false);
    }
  }

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      const Text(
        'Selecione apenas editais públicos. O texto será enviado para análise. Até 20 MB e 300 páginas.',
      ),
      if (stage > 0) ...[
        const SizedBox(height: 16),
        AppPanel(
          margin: const EdgeInsets.only(bottom: 16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              SmoothProgress(stage / 6),
              const SizedBox(height: 8),
              Text(
                'Passo $stage de 6 · $message',
                style: Theme.of(context).textTheme.headlineSmall,
              ),
            ],
          ),
        ),
      ],
      if (!busy) ...[
        if (warning)
          FilledButton(
            onPressed: _analyze,
            child: const Text('Seguir assim mesmo'),
          ),
        if (assistant && !web && apps.isEmpty)
          FilledButton(
            onPressed: _assist,
            child: const Text('Analisar com meu assistente'),
          ),
        for (final app in apps)
          OutlinedButton(onPressed: () => _assist(app), child: Text(app)),
        if (web) ...[
          for (final entry in sites.entries)
            TextButton(
              onPressed: () => launchUrl(Uri.parse(entry.value)),
              child: Text(entry.key),
            ),
        ],
        if (request case final current?) ...[
          ExpansionTile(
            title: const Text('Ver pedido'),
            children: [
              SelectableText(current.prompt),
              TextButton(
                onPressed: _copyPrompt,
                child: const Text('Copiar pedido'),
              ),
            ],
          ),
          FilledButton(onPressed: _paste, child: const Text('Colar resposta')),
        ],
        OutlinedButton(onPressed: _pick, child: const Text('Escolher PDF')),
        TextButton(
          onPressed: widget.manual,
          child: const Text('Preencher à mão'),
        ),
        TextButton(onPressed: widget.general, child: const Text('Geral')),
      ],
    ],
  );
}
