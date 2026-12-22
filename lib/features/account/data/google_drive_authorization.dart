import 'dart:convert';

import 'package:http/http.dart' as http;
import 'package:google_sign_in/google_sign_in.dart';

import '../../../core/drive/drive_client.dart';

class GoogleDriveAuthorization implements AppDataAuthorization {
  GoogleDriveAuthorization({
    required this.identity,
    required this.nativeAvailable,
    required this.initialize,
    required this.rememberedAccount,
    this.webClientId,
    this.webReady,
    this.webTokenSubject = _tokenSubject,
    List<String> scopes = const ['https://www.googleapis.com/auth/drive.file'],
  }) : _scopes = List.unmodifiable(scopes);
  final ({String id, String sub})? Function() identity;
  final bool Function() nativeAvailable;
  final Future<void> Function() initialize;
  final GoogleSignInAccount? Function() rememberedAccount;

  final String? webClientId;
  final bool Function()? webReady;
  final Future<String?> Function(String) webTokenSubject;
  bool get _web => webClientId != null;

  final List<String> _scopes;
  @override
  bool get available => _web ? webClientId!.isNotEmpty : nativeAvailable();
  GoogleSignInAccount? _google;
  String? _owner, _accessToken, _webSubject;

  @override
  String? get ownerId => identity()?.sub;

  @override
  bool get connected =>
      _owner != null &&
      _owner == identity()?.id &&
      (_web ? _webSubject : _google?.id) == ownerId &&
      _accessToken != null;

  @override
  void clear() {
    _owner = null;
    _accessToken = null;
    _google = null;
    _webSubject = null;
  }

  @override
  Future<void> connect() => _connect(interactive: true);

  @override
  Future<void> restore() async {
    if (!connected) await _connect(interactive: false);
  }

  Future<void> _connect({required bool interactive}) async {
    final expected = identity();
    if (_owner != expected?.id ||
        (_web ? _webSubject : _google?.id) != expected?.sub) {
      clear();
    }
    if (!available || expected == null) {
      throw const DriveFailure(DriveIssue.unavailable);
    }
    try {
      if (_web) {
        if (webReady?.call() != true) {
          await initialize().timeout(const Duration(seconds: 12));
        }
        if (identity() != expected) throw const DriveFailure(DriveIssue.denied);
        await _connectWeb(expected, interactive: interactive);
        return;
      }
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
      throw DriveFailure(
        _web && !interactive ? DriveIssue.expired : DriveIssue.unavailable,
      );
    }
  }

  Future<void> _connectWeb(
    ({String id, String sub}) expected, {
    required bool interactive,
  }) async {
    // O One Tap pode mostrar interface mesmo no modo leve. O login Supabase
    // já existe; pedimos apenas autorização e verificamos o titular do token.
    final auth = GoogleSignIn.instance.authorizationClient;
    final scopes = [..._scopes, 'openid'];
    final grant = interactive
        ? await auth.authorizeScopes(scopes)
        : await auth.authorizationForScopes(scopes);
    if (grant == null) throw const DriveFailure(DriveIssue.expired);
    final subject = await webTokenSubject(grant.accessToken);
    if (subject != expected.sub || identity() != expected) {
      clear();
      await GoogleSignIn.instance.disconnect();
      throw const DriveFailure(DriveIssue.denied);
    }
    _webSubject = subject;
    _owner = expected.id;
    _accessToken = grant.accessToken;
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
    if (rejected == null || rejected != _accessToken) return _accessToken!;
    if (_web) {
      final expected = identity();
      try {
        await GoogleSignIn.instance.authorizationClient.clearAuthorizationToken(
          accessToken: rejected,
        );
      } on Exception {
        throw const DriveFailure(DriveIssue.network);
      }
      if (identity() != expected) {
        throw const DriveFailure(DriveIssue.denied);
      }
      clear();
      await restore();
      if (_accessToken == rejected) {
        clear();
        throw const DriveFailure(DriveIssue.expired);
      }
      return _accessToken!;
    }
    final account = _google!;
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

Future<String?> _tokenSubject(String token) async {
  final response = await http
      .get(
        Uri.https('openidconnect.googleapis.com', '/v1/userinfo'),
        headers: {'Authorization': 'Bearer $token'},
      )
      .timeout(const Duration(seconds: 15));
  if (response.statusCode == 401) {
    throw const DriveFailure(DriveIssue.expired);
  }
  if (response.statusCode != 200) {
    throw const DriveFailure(DriveIssue.network);
  }
  final data = jsonDecode(response.body);
  return data is Map && data['sub'] is String ? data['sub'] as String : null;
}
