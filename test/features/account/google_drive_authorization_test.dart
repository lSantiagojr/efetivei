import 'package:efetivei/core/drive/drive_client.dart';
import 'package:efetivei/features/account/data/google_drive_authorization.dart';
import 'package:flutter_test/flutter_test.dart';
// ignore: depend_on_referenced_packages
import 'package:google_sign_in_platform_interface/google_sign_in_platform_interface.dart';

class _Google extends GoogleSignInPlatform {
  String sub = 'google-a';
  int disconnects = 0;
  bool disconnected = false;
  bool networkFailure = false;
  bool expired = false;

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
  ) async {
    if (networkFailure) throw Exception('network');
    return expired
        ? null
        : ClientAuthorizationTokenData(accessToken: params.request.userId!);
  }

  @override
  Future<void> clearAuthorizationToken(
    ClearAuthorizationTokenParams params,
  ) async {}

  @override
  Future<void> disconnect(DisconnectParams params) async {
    disconnects++;
    if (disconnected) throw Exception('no session');
    disconnected = true;
  }

  @override
  Future<void> signOut(SignOutParams params) async {}

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  test(
    'desconecta mesmo com identidade alterada e estado Google em cache',
    () async {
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
      identity = (id: 'supabase-b', sub: 'google-b');
      expect(drive.connected, isFalse);
      google.disconnected = true;
      await drive.disconnect();
      expect(google.disconnects, 1);
      identity = (id: 'supabase-a', sub: 'google-a');
      expect(drive.connected, isFalse);
    },
  );

  test(
    'falha de rede ao renovar preserva a sessão até expiração confirmada',
    () async {
      final original = GoogleSignInPlatform.instance;
      final google = _Google();
      GoogleSignInPlatform.instance = google;
      addTearDown(() => GoogleSignInPlatform.instance = original);
      final drive = GoogleDriveAuthorization(
        identity: () => (id: 'supabase-a', sub: 'google-a'),
        nativeAvailable: () => true,
        initialize: () async {},
        rememberedAccount: () => null,
      );
      await drive.connect();
      final token = await drive.token();
      google.networkFailure = true;
      await expectLater(
        drive.token(rejected: token),
        throwsA(
          isA<DriveFailure>().having(
            (e) => e.issue,
            'issue',
            DriveIssue.network,
          ),
        ),
      );
      expect(drive.connected, isTrue);
      expect(await drive.token(), token);
      google.networkFailure = false;
      google.expired = true;
      await expectLater(
        drive.token(rejected: token),
        throwsA(
          isA<DriveFailure>().having(
            (e) => e.issue,
            'issue',
            DriveIssue.expired,
          ),
        ),
      );
      expect(drive.connected, isFalse);
    },
  );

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
