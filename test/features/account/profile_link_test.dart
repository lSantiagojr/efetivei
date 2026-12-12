import 'package:efetivei/features/account/domain/profile_link.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('rejeita IDs vazios ou em branco', () {
    for (final id in ['', '   ', '\t\n']) {
      expect(
        decideProfileLink(accountId: id, localOwnerId: null),
        ProfileLinkDecision.rejectInvalidId,
      );
      expect(
        decideProfileLink(accountId: 'a', localOwnerId: id),
        ProfileLinkDecision.rejectInvalidId,
      );
      expect(
        decideProfileLink(
          accountId: 'a',
          localOwnerId: null,
          consentedAccountId: id,
        ),
        ProfileLinkDecision.rejectInvalidId,
      );
      expect(
        decideProfileLink(accountId: null, localOwnerId: id),
        ProfileLinkDecision.rejectInvalidId,
      );
    }
  });

  test('mantém o convidado separado', () {
    for (final owner in [null, 'a']) {
      for (final consent in [null, 'a']) {
        expect(
          decideProfileLink(
            accountId: null,
            localOwnerId: owner,
            consentedAccountId: consent,
          ),
          ProfileLinkDecision.keepGuestSeparate,
        );
      }
    }
  });

  test('nunca importa dados sem dono automaticamente', () {
    expect(
      decideProfileLink(accountId: 'a', localOwnerId: null),
      ProfileLinkDecision.requireConsent,
    );
  });

  test('vincula dados sem dono com consentimento explícito', () {
    expect(
      decideProfileLink(
        accountId: 'a',
        localOwnerId: null,
        consentedAccountId: 'a',
      ),
      ProfileLinkDecision.linkLocalData,
    );
  });

  test('não reaproveita consentimento de outra conta', () {
    expect(
      decideProfileLink(
        accountId: 'b',
        localOwnerId: null,
        consentedAccountId: 'a',
      ),
      ProfileLinkDecision.requireConsent,
    );
  });

  test('mesmo dono é idempotente', () {
    for (final consent in [null, 'a', 'b']) {
      expect(
        decideProfileLink(
          accountId: 'a',
          localOwnerId: 'a',
          consentedAccountId: consent,
        ),
        ProfileLinkDecision.alreadyLinked,
      );
    }
  });

  test('isola a troca de conta mesmo com consentimento', () {
    for (final consent in [null, 'a', 'b']) {
      expect(
        decideProfileLink(
          accountId: 'b',
          localOwnerId: 'a',
          consentedAccountId: consent,
        ),
        ProfileLinkDecision.isolateOtherAccount,
      );
    }
  });
}
