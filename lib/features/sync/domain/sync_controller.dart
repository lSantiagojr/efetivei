import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/actions/actions.dart';
import '../../../core/drive/drive_client.dart';
import 'sync_engine.dart';

final syncProvider = Provider<SyncController?>((ref) => null);

class SyncController extends ChangeNotifier {
  SyncController(
    this.engine,
    this.clock, {
    required this.beforeSync,
    required this.afterMerge,
  });
  final SyncEngine engine;
  final DateTime Function() clock;
  final Future<void> Function() beforeSync, afterMerge;

  SyncSettings _settings = (owner: null, enabled: false, lastSuccess: null);
  Future<void>? _pending;
  bool _disposed = false;
  bool loaded = false;
  String? error;

  String? get owner => engine.drive.owner;
  bool get available => engine.drive.available && owner != null;
  bool get busy => _pending != null;
  bool get enabled => _settings.enabled;
  bool get accountChanged =>
      owner != null && _settings.owner != null && owner != _settings.owner;
  DateTime? get lastSuccess => accountChanged ? null : _settings.lastSuccess;

  void _notify() {
    if (!_disposed) notifyListeners();
  }

  Future<void> load() async {
    try {
      _settings = await engine.store.settings();
      loaded = true;
      error = null;
    } on Exception {
      error = 'Não foi possível ler a configuração da sincronização neste dispositivo.';
    }
    _notify();
  }

  Future<void> _save(SyncSettings settings) async {
    await engine.store.saveSettings(settings);
    _settings = settings;
  }

  Future<void> _exclusive(Future<void> Function() work) {
    if (_disposed) return Future.value();
    return _pending ??= Future<void>.microtask(() async {
      error = null;
      _notify();
      try {
        await work();
      } on Exception catch (failure) {
        error = _message(failure);
      } finally {
        _pending = null;
        _notify();
      }
    });
  }

  late final enable = AppAction<String, bool>(
    name: 'sync.enable',
    validate: (_) => const [],
    execute: (confirmedOwner) async {
      await _exclusive(() async {
        _check(confirmedOwner);
        if (kIsWeb) {
          if (!available) throw const DriveFailure(DriveIssue.unavailable);
          await engine.drive.authorize(interactive: true);
          _check(confirmedOwner);
        }
        await _save((
          owner: confirmedOwner,
          enabled: true,
          lastSuccess: confirmedOwner == _settings.owner ? lastSuccess : null,
        ));
        await _sync(confirmedOwner, interactive: !kIsWeb);
      });
      return _result();
    },
  );

  late final disable = AppAction<bool, bool>(
    name: 'sync.disable',
    validate: (_) => const [],
    execute: (_) async {
      await _exclusive(() async {
        await _save((
          owner: _settings.owner,
          enabled: false,
          lastSuccess: lastSuccess,
        ));
        engine.drive.clear();
      });
      return _result();
    },
  );

  late final synchronize = AppAction<bool, bool>(
    name: 'sync.run',
    validate: (_) => const [],
    execute: (interactive) async {
      final current = owner;
      if (!loaded || !enabled || current == null || accountChanged) {
        return const ActionFailure(
          RuleError(
            code: 'consent_required',
            message: 'Confirme a sincronização para esta conta.',
          ),
        );
      }
      await _exclusive(() => _sync(current, interactive: interactive));
      return _result();
    },
  );

  ActionResult<bool> _result() => error == null
      ? const ActionSuccess(true)
      : ActionFailure(RuleError(code: 'sync_failed', message: error!));

  void _check(String expected) {
    if (owner != expected || _disposed) {
      throw const SyncFailure(SyncIssue.accountChanged);
    }
  }

  Future<void> _sync(String expected, {required bool interactive}) async {
    _check(expected);
    if (!available) throw const DriveFailure(DriveIssue.unavailable);
    if (kIsWeb && interactive) {
      await engine.drive.authorize(interactive: true);
      _check(expected);
    }
    await beforeSync();
    await engine.run(
      expected,
      interactive: interactive && !kIsWeb,
      checkAccount: () => _check(expected),
      afterMerge: afterMerge,
    );
    _check(expected);
    await _save((owner: expected, enabled: true, lastSuccess: clock()));
  }

  Future<void> automatic({bool afterPending = false}) async {
    if (afterPending) await _pending;
    if (loaded && enabled && owner != null && !accountChanged && available) {
      await synchronize.run(false);
    }
  }

  void identityChanged() {
    if (accountChanged || owner == null) engine.drive.clear();
    _notify();
  }

  @override
  void dispose() {
    _disposed = true;
    super.dispose();
  }
}

String _message(Exception failure) => switch (failure) {
  SyncFailure(issue: SyncIssue.corrupt) => 'Há um arquivo de sincronização inválido no Drive. O lote não foi aplicado.',
  SyncFailure(issue: SyncIssue.newerVersion) => 'O Drive tem uma versão mais nova dos seus estudos. Atualize o Efetivei para sincronizar.',
  SyncFailure(issue: SyncIssue.accountChanged) =>
    'A conta Google mudou. Revise a sincronização em Minha conta.',
  SyncFailure(issue: SyncIssue.tooLarge) =>
    'Um lote de estudos ultrapassou o limite de 64 MB da sincronização.',
  DriveFailure(issue: DriveIssue.unavailable) =>
    'A autorização do Google Drive está indisponível neste dispositivo.',
  DriveFailure(issue: DriveIssue.expired || DriveIssue.denied) => 'O Drive precisa de autorização. Toque em Sincronizar agora para reconectar.',
  DriveFailure(issue: DriveIssue.canceled) =>
    'A autorização do Drive foi cancelada.',
  DriveFailure(issue: DriveIssue.quota) =>
    'Não há espaço para enviar este lote ao Drive.',
  DriveFailure() =>
    'Falha ao acessar o Drive. Confira a conexão e tente novamente.',
  _ => 'Não foi possível sincronizar os estudos neste dispositivo.',
};
