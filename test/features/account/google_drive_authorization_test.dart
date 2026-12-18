import 'package:efetivei/features/account/data/google_drive_authorization.dart';
import 'package:flutter_test/flutter_test.dart';
// ignore: depend_on_referenced_packages
import 'package:google_sign_in_platform_interface/google_sign_in_platform_interface.dart';

class _Google extends GoogleSignInPlatform {
  String sub = 'google-a';

  @override
  Future<AuthenticationResults?> attemptLightweightAuthentication(
    AttemptLightweightAuthenticationParameters params,
  ) async => AuthenticationResults(
    user: GoogleSignInUserData(email: 'student@example.com', id: sub),
    authenticationTokens: const AuthenticationTokenData(idToken: null),
  );

  @override
  Future<ClientAuthorizationTokenData?> clientAuthorizationTokensForScopes(
    ClientAuthorizationTokensForScopesParameters params,
  ) async => ClientAuthorizationTokenData(accessToken: params.request.userId!);

  @override
  Future<void> signOut(SignOutParams params) async {}

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  test('troca de sessão descarta a conta Google em cache', () async {
    final original = GoogleSignInPlatform.instance;
    final google = _Google();
    GoogleSignInPlatform.instance = google;
    addTearDown(() => GoogleSignInPlatform.instance = original);
    var identity = (id: 'supabase-a', sub: 'google-a');
    final drive = GoogleDriveAuthorization(
      identity: () => identity,
      nativeAvailable: () => true,
      initialize: () async {},
      rememberedAccount: () => null,
    );
    await drive.connect();
    expect(await drive.token(), 'google-a');
    identity = (id: 'supabase-b', sub: 'google-b');
    google.sub = 'google-b';
    await drive.connect();
    expect(await drive.token(), 'google-b');
  });
}
