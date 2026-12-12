import 'package:flutter/foundation.dart';
import 'package:google_sign_in/google_sign_in.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../domain/account.dart';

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
    return _Cloud(service.client.auth);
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

class _Cloud implements Account {
  _Cloud(this.auth);
  final GoTrueClient auth;
  bool _googleReady = false;
  bool _nativeUnavailable = false;

  @override
  bool get googleEnabled => const bool.fromEnvironment('AUTH_GOOGLE');
  @override
  bool get codeEnabled => const bool.fromEnvironment('AUTH_EMAIL_OTP');
  @override
  String? get email => auth.currentUser?.email;
  @override
  String? get name => _text(auth.currentUser?.userMetadata, const [
    'full_name',
    'name',
  ]);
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
            debugPrint('Login nativo indisponível: ${e.code} ${e.description}');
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
        await auth.signOut(scope: SignOutScope.local);
        if (_nativeGoogle && _googleReady) {
          // Sem isso, o próximo login reusa a mesma conta sem perguntar.
          await GoogleSignIn.instance.signOut();
        }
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

  Future<void> _signInNative() async {
    final google = GoogleSignIn.instance;
    if (!_googleReady) {
      await google.initialize(serverClientId: _webClientId);
      _googleReady = true;
    }
    final user = await google.authenticate();
    final idToken = user.authentication.idToken;
    if (idToken == null) throw Exception('Google não devolveu o token');
    await auth.signInWithIdToken(
      provider: OAuthProvider.google,
      idToken: idToken,
    );
  }
}

String? _text(Map<String, dynamic>? data, List<String> keys) {
  for (final key in keys) {
    final value = data?[key];
    if (value is String && value.trim().isNotEmpty) return value.trim();
  }
  return null;
}
