import 'package:google_sign_in/google_sign_in.dart';

import '../../../core/drive/drive_client.dart';

class GoogleDriveAuthorization implements AppDataAuthorization {
  GoogleDriveAuthorization({
    required this.identity,
    required this.nativeAvailable,
    required this.initialize,
    required this.rememberedAccount,
    List<String> scopes = const ['https://www.googleapis.com/auth/drive.file'],
  }) : _scopes = List.unmodifiable(scopes);
  final ({String id, String sub})? Function() identity;
  final bool Function() nativeAvailable;
  final Future<void> Function() initialize;
  final GoogleSignInAccount? Function() rememberedAccount;

  final List<String> _scopes;
  @override
  bool get available => nativeAvailable();
  GoogleSignInAccount? _google;
  String? _owner, _accessToken;

  @override
  String? get ownerId => identity()?.sub;

  @override
  bool get connected =>
      _owner != null &&
      _owner == identity()?.id &&
      _google?.id == ownerId &&
      _accessToken != null;

  @override
  void clear() {
    _owner = null;
    _accessToken = null;
    _google = null;
  }

  @override
  Future<void> connect() => _connect(interactive: true);

  @override
  Future<void> restore() async {
    if (!connected) await _connect(interactive: false);
  }

  Future<void> _connect({required bool interactive}) async {
    final expected = identity();
    if (_owner != expected?.id || _google?.id != expected?.sub) clear();
    if (!nativeAvailable() || expected == null) {
      throw const DriveFailure(DriveIssue.unavailable);
    }
    try {
      await initialize();
      final google = GoogleSignIn.instance;
      var account = _google ?? rememberedAccount();
      if (account?.id != expected.sub) {
        account = await google.attemptLightweightAuthentication();
      }
      if (identity() != expected) throw const DriveFailure(DriveIssue.denied);
      if (account != null && account.id != expected.sub) {
        if (!interactive) throw const DriveFailure(DriveIssue.expired);
        await google.signOut();
        account = null;
      }
      if (account == null && !interactive) {
        throw const DriveFailure(DriveIssue.expired);
      }
      account ??= await google.authenticate();
      if (identity() != expected) throw const DriveFailure(DriveIssue.denied);
      if (account.id != expected.sub) {
        await google.signOut();
        throw const DriveFailure(DriveIssue.denied);
      }
      final auth = account.authorizationClient;
      final grant =
          await auth.authorizationForScopes(_scopes) ??
          (interactive ? await auth.authorizeScopes(_scopes) : null);
      if (grant == null) throw const DriveFailure(DriveIssue.expired);
      if (identity() != expected) throw const DriveFailure(DriveIssue.denied);
      _google = account;
      _owner = expected.id;
      _accessToken = grant.accessToken;
    } on GoogleSignInException catch (error) {
      throw DriveFailure(switch (error.code) {
        GoogleSignInExceptionCode.canceled => DriveIssue.canceled,
        GoogleSignInExceptionCode.uiUnavailable ||
        GoogleSignInExceptionCode.clientConfigurationError ||
        GoogleSignInExceptionCode.providerConfigurationError =>
          DriveIssue.unavailable,
        _ => DriveIssue.denied,
      });
    } on DriveFailure {
      rethrow;
    } on Exception {
      throw const DriveFailure(DriveIssue.unavailable);
    }
  }

  @override
  Future<void> disconnect() async {
    final wasConnected = connected;
    if (_google == null &&
        _owner == null &&
        _accessToken == null &&
        rememberedAccount() == null) {
      return;
    }
    try {
      await GoogleSignIn.instance.disconnect();
    } on GoogleSignInException catch (error) {
      if (wasConnected &&
          error.code != GoogleSignInExceptionCode.userMismatch) {
        throw const DriveFailure(DriveIssue.network);
      }
    } on Exception {
      if (wasConnected) throw const DriveFailure(DriveIssue.network);
    }
    clear();
  }

  @override
  Future<String> token({String? rejected}) async {
    if (!connected) throw const DriveFailure(DriveIssue.unavailable);
    final account = _google!;
    if (rejected == null || rejected != _accessToken) return _accessToken!;
    try {
      await account.authorizationClient.clearAuthorizationToken(
        accessToken: rejected,
      );
      final grant = await account.authorizationClient.authorizationForScopes(
        _scopes,
      );
      if (grant == null ||
          !connected ||
          _google != account ||
          grant.accessToken == rejected) {
        throw const DriveFailure(DriveIssue.expired);
      }
      _accessToken = grant.accessToken;
      return grant.accessToken;
    } on DriveFailure catch (error) {
      if (error.issue == DriveIssue.expired ||
          error.issue == DriveIssue.denied) {
        if (_google == account && _accessToken == rejected) clear();
      }
      rethrow;
    } on GoogleSignInException catch (error) {
      if (error.code != GoogleSignInExceptionCode.userMismatch) {
        throw const DriveFailure(DriveIssue.network);
      }
      if (_google == account && _accessToken == rejected) clear();
      throw const DriveFailure(DriveIssue.expired);
    } on Exception {
      throw const DriveFailure(DriveIssue.network);
    }
  }
}
