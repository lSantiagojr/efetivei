import 'package:google_sign_in/google_sign_in.dart';

import '../../../core/drive/drive_client.dart';

class GoogleDriveAuthorization implements DriveAuthorization {
  GoogleDriveAuthorization({
    required this.identity,
    required this.nativeAvailable,
    required this.initialize,
    required this.rememberedAccount,
  });
  final ({String id, String sub})? Function() identity;
  final bool Function() nativeAvailable;
  final Future<void> Function() initialize;
  final GoogleSignInAccount? Function() rememberedAccount;

  static const _scopes = ['https://www.googleapis.com/auth/drive.file'];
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

  void clear() {
    _owner = null;
    _accessToken = null;
    _google = null;
  }

  @override
  Future<void> connect() async {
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
        await google.signOut();
        account = null;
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
          await auth.authorizeScopes(_scopes);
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
    if (!connected) return;
    try {
      await GoogleSignIn.instance.disconnect();
    } on Exception {
      throw const DriveFailure(DriveIssue.network);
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
    } on Exception {
      if (_google == account && _accessToken == rejected) clear();
      throw const DriveFailure(DriveIssue.expired);
    }
  }
}
