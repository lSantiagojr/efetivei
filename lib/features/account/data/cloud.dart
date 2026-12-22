import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:google_sign_in/google_sign_in.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../domain/account.dart';
import '../domain/managed_account.dart';
import '../domain/sync_account.dart';
import 'google_drive_authorization.dart';
import 'platform/google_sdk.dart';
import 'web_google_initialization.dart';

Future<Account?> connectAccount() async {
  const url = String.fromEnvironment('SUPABASE_URL');
  const key = String.fromEnvironment('SUPABASE_PUBLISHABLE_KEY');
  if (!validCloud(url, key)) return null;
  try {
    final service = await Supabase.initialize(
      url: url,
      publishableKey: key,
      debug: false,
    );
    final account = _Cloud(service.client);
    if (kIsWeb && _webClientId.isNotEmpty) {
      account._webInitialization.warmUp(
        hasSession: account.auth.currentSession != null,
      );
      account.auth.onAuthStateChange.listen((event) {
        account._webInitialization.warmUp(hasSession: event.session != null);
      });
    }
    return account;
  } on Exception {
    return null;
  }
}

/// ID do cliente OAuth **Web** do Google. É público (vai no token como `aud`).
const _webClientId = String.fromEnvironment('GOOGLE_WEB_CLIENT_ID');

/// No Android com o ID configurado, usa a folha de contas nativa do Google.
/// Na Web, ou sem o ID, cai no fluxo pelo navegador.
bool get _nativeGoogle =>
    !kIsWeb &&
    defaultTargetPlatform == TargetPlatform.android &&
    _webClientId.endsWith('.apps.googleusercontent.com');

class _Cloud implements Account, ManagedAccount, SyncAccount {
  _Cloud(this.client);
  final SupabaseClient client;
  GoTrueClient get auth => client.auth;
  bool _googleReady = false;
  late final _webInitialization = WebGoogleInitialization(() async {
    await loadGoogleSdk();
    await GoogleSignIn.instance.initialize(clientId: _webClientId);
    _googleReady = true;
  });
  bool _nativeUnavailable = false;
  GoogleSignInAccount? _nativeAccount;

  @override
  String? get socialUserId => _identity()?.id;

  ({String id, String sub})? _identity() {
    final user = auth.currentUser;
    if (user == null || user.isAnonymous) return null;
    for (final identity in user.identities ?? <UserIdentity>[]) {
      final sub =
          identity.identityData?['sub'] ??
          identity.identityData?['provider_id'];
      if (identity.provider == 'google' && sub is String && sub.isNotEmpty) {
        return (id: user.id, sub: sub);
      }
    }
    return null;
  }

  @override
  late final GoogleDriveAuthorization driveAuthorization =
      GoogleDriveAuthorization(
        identity: _identity,
        nativeAvailable: () => _nativeGoogle && !_nativeUnavailable,
        webClientId: kIsWeb ? _webClientId : null,
        webReady: () => _webInitialization.ready,
        initialize: _initializeGoogle,
        rememberedAccount: () => _nativeAccount,
      );

  @override
  late final GoogleDriveAuthorization syncAuthorization =
      GoogleDriveAuthorization(
        identity: _identity,
        nativeAvailable: () => _nativeGoogle && !_nativeUnavailable,
        webClientId: kIsWeb ? _webClientId : null,
        webReady: () => _webInitialization.ready,
        initialize: _initializeGoogle,
        rememberedAccount: () => _nativeAccount,
        scopes: const ['https://www.googleapis.com/auth/drive.appdata'],
      );

  @override
  Future<Object?> socialRpc(String name, Map<String, dynamic> params) async {
    if (socialUserId == null) throw const AuthException('google_required');
    return client.rpc(name, params: params);
  }

  @override
  Future<void> deleteAccount() async {
    final result = await socialRpc('delete_account', {});
    if (result is! Map || result['ok'] != true) {
      throw const AuthException('delete_account_failed');
    }
    try {
      await _logout();
    } on Exception {
      if (auth.currentSession != null) rethrow;
    }
  }

  @override
  bool get googleEnabled => const bool.fromEnvironment('AUTH_GOOGLE');
  @override
  bool get codeEnabled => const bool.fromEnvironment('AUTH_EMAIL_OTP');
  @override
  String? get email => auth.currentUser?.email;
  @override
  String? get name =>
      _text(auth.currentUser?.userMetadata, const ['full_name', 'name']);
  @override
  String? get photoUrl {
    final url = _text(auth.currentUser?.userMetadata, const [
      'avatar_url',
      'picture',
    ]);
    return url != null && url.startsWith('https://') ? url : null;
  }

  @override
  Stream<String?> get changes =>
      auth.onAuthStateChange.map((event) => event.session?.user.email);

  @override
  Future<void> submit(LoginRequest request) async {
    switch (request.step) {
      case LoginStep.google:
        if (_nativeGoogle && !_nativeUnavailable) {
          try {
            await _signInNative();
            return;
          } on GoogleSignInException catch (e) {
            // Fechar a folha de contas não é erro.
            if (e.code == GoogleSignInExceptionCode.canceled) return;
            // Aparelho sem Google Play ou sem conta: segue pelo navegador.
            debugPrint('Login nativo indisponível: ${e.code}');
            _nativeUnavailable = true;
          }
        }
        await _signInBrowser();
      case LoginStep.send:
        await auth.signInWithOtp(email: request.email);
      case LoginStep.verify:
        await auth.verifyOTP(
          email: request.email,
          token: request.code,
          type: OtpType.email,
        );
      case LoginStep.logout:
        await _logout();
    }
  }

  Future<void> _signInBrowser() async {
    final opened = await auth.signInWithOAuth(
      OAuthProvider.google,
      redirectTo: kIsWeb
          ? Uri.base.resolve('.').toString()
          : 'br.com.efetivei.app://login',
    );
    if (!opened) throw Exception('Navegador indisponível');
  }

  Future<void> _logout() async {
    driveAuthorization.clear();
    syncAuthorization.clear();
    _nativeAccount = null;
    try {
      await auth.signOut(scope: SignOutScope.local);
    } finally {
      if ((_nativeGoogle || kIsWeb) && _googleReady) {
        await GoogleSignIn.instance.signOut();
      }
    }
  }

  Future<void> _initializeGoogle() async {
    if (kIsWeb) {
      await _webInitialization.initialize();
      return;
    }
    if (!_googleReady) {
      await GoogleSignIn.instance.initialize(serverClientId: _webClientId);
      _googleReady = true;
    }
  }

  Future<void> _signInNative() async {
    await _initializeGoogle();
    final user = await GoogleSignIn.instance.authenticate();
    final idToken = user.authentication.idToken;
    if (idToken == null) throw Exception('Google não devolveu o token');
    await auth.signInWithIdToken(
      provider: OAuthProvider.google,
      idToken: idToken,
    );
    _nativeAccount = user;
  }
}

String? _text(Map<String, dynamic>? data, List<String> keys) {
  for (final key in keys) {
    final value = data?[key];
    if (value is String && value.trim().isNotEmpty) return value.trim();
  }
  return null;
}
